import {test} from 'node:test';
import assert from 'node:assert/strict';
import {existsSync,readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js';
import {animatedActor} from '../src/animated-actor.ts';
import {createTraversalPose,type TraversalPoseState} from '../src/traversal-pose.ts';
import {MOTION} from '../src/traversal.ts';
import {anchorTie} from '../src/anchor-buoy.ts';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {renderedGroundHeight} from '../src/village-house-placement.ts';

const file=new URL('../public/models/tripo-r1/heroi-2fe504810710.glb',import.meta.url);
const real={skip:!existsSync(file)?'Requires the original animated hero.':false};
const base:TraversalPoseState={swim:1,speed:1.7,stroke:0,air:0,vy:0,land:0,bump:0};
const dive={blend:1,pitch:0};

async function swimmer(floor?:(x:number,z:number)=>number){
  // Load the real skin and inverse binds without decoding browser textures.
  const bytes=readFileSync(file),length=bytes.readUInt32LE(12);
  const model=JSON.parse(bytes.toString('utf8',20,20+length));
  delete model.images;delete model.textures;model.materials=[{}];
  for(const m of model.meshes)for(const p of m.primitives)p.material=0;
  const json=JSON.stringify(model);assert.ok(Buffer.byteLength(json)<=length);
  bytes.fill(32,20,20+length);bytes.write(json,20,'utf8');
  const buffer=bytes.buffer.slice(bytes.byteOffset,bytes.byteOffset+bytes.byteLength) as ArrayBuffer;
  const {scene,animations}=await new GLTFLoader().parseAsync(buffer,'');
  const actor=animatedActor(scene,animations),root=actor.root,pose=createTraversalPose(root);
  const mesh=root.getObjectByProperty('isSkinnedMesh',true) as THREE.SkinnedMesh;
  const bones=mesh.skeleton.bones;
  assert.ok(pose.diagnostics().available);
  root.position.set(-2083,-MOTION.waterline-.6,11907);root.rotation.y=.97;
  actor.setGround(floor??(()=>root.position.y-.75));
  function tick(state:Partial<TraversalPoseState>,dt=1/60){
    pose.restore();actor.update(0,dt);
    pose.apply(dt,{...base,depth:.75-root.position.y,...state});
    root.updateMatrixWorld(true);
  }
  function settle(speed=1.7){
    for(let i=0;i<100;i++)tick({speed});
  }
  const bone=(name:string)=>root.getObjectByName('mixamorig'+name) as THREE.Bone;
  const local=(name:string)=>root.worldToLocal(bone(name).getWorldPosition(new THREE.Vector3()));
  return {root,mesh,bones,pose,bone,local,tick,settle};
}

test('submerged glide, catch, pull, late frog kick and recovery share the stroke clock',real,async()=>{
  const {local,tick,settle,bone}=await swimmer();
  settle();tick({dive});
  const start=local('RightHand'),heel=local('RightFoot'),head=local('Head');
  assert.ok(start.z<-.84&&Math.abs(start.x)<.15&&heel.z>.86);
  assert.ok(head.y>.75&&head.y<.91&&head.z<-.5);
  const joints=['LeftArm','RightForeArm','LeftHand','RightLeg','LeftFoot'].map(bone);
  const last=joints.map(b=>b.quaternion.clone());
  for(let i=1;i<=96;i++){
    tick({dive,stroke:i*Math.PI/48});
    for(let j=0;j<joints.length;j++){
      assert.ok(last[j].angleTo(joints[j].quaternion)<.22,'smooth elbow, wrist and knee rotation');
      last[j].copy(joints[j].quaternion);
    }
    const hand=local('RightHand');
    assert.ok(hand.x-local('LeftHand').x>.17,'wrists stay apart');
    if(i===24)assert.ok(hand.x>.49);
    if(i===48)assert.ok(hand.y<.55&&hand.z>-.35);
    if(i===60)assert.ok(local('RightFoot').x>heel.x+.12);
    if(i===84)assert.ok(hand.z<-.8);
  }
  assert.ok(local('RightHand').distanceTo(start)<.001);
});

test('the real skin clears the lake bed through descent, hover, ascent and transition',real,async()=>{
  const {root,mesh,bones,local,tick,settle}=await swimmer();
  const p=new THREE.Vector3(),{skinIndex}=mesh.geometry.attributes;
  const palm=Array.from({length:skinIndex.count},(_,i)=>{
    const name=bones[skinIndex.getX(i)].name;
    return name.includes('LeftHand')?-1:name.includes('RightHand')?1:0;
  });
  const origin=root.position.clone();
  for(const speed of [0,.74,1.7]){
    settle(speed);
    for(const pitch of [-.65,0,.75])for(const blend of [0,.1,.5,1]){
      // At the surface and on entry, inspect the two closest passes
      // of the fingertips between the authored stroke keyframes.
      const phases=blend<.5?[35,62]:[0,8,16,24,32,40,48,56];
      for(const i of phases){
        tick({speed,dive:{blend,pitch},stroke:i*Math.PI/32});
        let low=Infinity,high=-Infinity,left=-Infinity,right=Infinity;
        const toRoot=root.matrixWorld.clone().invert().multiply(mesh.matrixWorld);
        for(let j=0;j<skinIndex.count;j++){
          mesh.getVertexPosition(j,p).applyMatrix4(toRoot);
          low=Math.min(low,p.y);high=Math.max(high,p.y);
          if(palm[j]<0)left=Math.max(left,p.x);
          if(palm[j]>0)right=Math.min(right,p.x);
        }
        assert.ok(low>-.25&&high<1.62,'skin stays above the floor and below the surface');
        assert.ok(right-left>.015,'fingers recover on their own side');
        if(blend===1&&pitch>.7)assert.ok(local('Head').y<.55&&local('RightFoot').y>1.05);
        if(blend===1&&pitch<-.6)assert.ok(local('Head').y>1.1&&local('RightFoot').y<.5);
        assert.deepEqual(root.position,origin);
      }
    }
  }
});

test('the swimmer releases the surface head lock smoothly and restores the live pose',real,async()=>{
  const {root,pose,local,bones,tick,settle}=await swimmer();
  for(const speed of [0,1.7]){
    settle(speed);
    for(const pitch of [.75,-.65]){
      let previous:THREE.Vector3|undefined;
      for(let i=0;i<=60;i++){
        const blend=pitch>0?i/60:1-i/60;
        root.position.y=-MOTION.waterline-.6*blend;
        tick({speed,stroke:i*.073,dive:{pitch,blend}});
        const head=local('Head');
        if(previous)assert.ok(head.distanceTo(previous)<.04,'no snap at waterline');
        if(!blend)assert.ok(head.y>MOTION.waterline);
        previous=head;
      }
    }
  }
  const snapshot=()=>[root,root.children[0],...bones].map(b=>[...b.position,...b.quaternion,...b.scale]);
  pose.restore();const initial=snapshot();
  tick({dive},0);const paused=snapshot();tick({dive},0);
  assert.deepEqual(snapshot(),paused);
  for(let i=0;i<bones.length;i++){
    const b=bones[i];
    assert.ok(Math.abs(b.quaternion.length()-1)<1e-5);
    assert.deepEqual([...b.position,...b.scale],[...initial[i+2].slice(0,3),...initial[i+2].slice(7)]);
  }
  pose.restore();assert.deepEqual(snapshot(),initial);
  for(const action of [{},{pier:true},{pier:true,climb:.15,ledgeY:1.24,ledgeZ:.42},{loaded:true},{air:.7}]){
    tick(action,0);const surface=snapshot();
    tick({...action,dive:{blend:0,pitch:.75}},0);assert.deepEqual(snapshot(),surface);
    tick({...action,dive:{blend:1,pitch:NaN}},0);assert.deepEqual(snapshot(),surface);
    if(Object.keys(action).length){
      tick({...action,dive},0);assert.deepEqual(snapshot(),surface);
    }
  }
});

test('the diver closes the right hand on the knot through swell and returns to the stroke',real,async()=>{
  const read=(name:string)=>JSON.parse(readFileSync(new URL('../public/world/'+name+'.json',import.meta.url),'utf8'));
  const terrain=new Terrain(read('cafarnaum'),decodeHeights(read('cafarnaum-heights')));
  const floor=(x:number,z:number)=>renderedGroundHeight(terrain,x,z);
  const {root,bones,mesh,pose,bone,tick}=await swimmer(floor);
  // Upper turn of the new cord in the tilted stone frame.
  const knot=anchorTie(floor);
  const target={x:knot.x,y:knot.y,z:knot.z,weight:1};
  const world=(name:string)=>bone(name).getWorldPosition(new THREE.Vector3());
  const {skinIndex}=mesh.geometry.attributes,p=new THREE.Vector3();
  const tips=Array.from({length:skinIndex.count},(_,i)=>i)
    .filter(i=>bones[skinIndex.getX(i)].name.endsWith('RightHandIndex3'));
  assert.ok(tips.length);
  const action={speed:0,dive,depth:-floor(knot.x,knot.z)};
  for(const side of [-1,1]){
    root.rotation.y=-Math.PI+.01*side;
    let head:THREE.Vector3|undefined,hand:THREE.Vector3|undefined;
    for(let i=0;i<=144;i++){
      const t=i/60,weight=THREE.MathUtils.clamp(Math.min(t/1.01,(2.39-t)/.93),0,1);
      root.position.set(knot.x+.2+.02*side,-2.815+.095*Math.sin(t*2+side),knot.z-.37-.02*side);
      const start=root.position.clone();
      tick({...action,stroke:1.82*t+side,dive:{blend:1,pitch:.1*side},anchor:{...target,weight}});
      assert.deepEqual(root.position,start);
      const h=world('Head'),r=world('RightHand');
      if(head&&hand)assert.ok(h.distanceTo(head)<.061&&r.distanceTo(hand)<.085,'smooth reach and release');
      head=h;hand=r;
      if(weight===1){
        let gap=Infinity;
        for(const j of tips){
          mesh.getVertexPosition(j,p).applyMatrix4(mesh.matrixWorld);
          gap=Math.min(gap,p.distanceTo(knot));
        }
        assert.ok(gap<.004,'the skinned index pad stays on the knot');
        assert.ok(h.y>knot.y+.43&&r.y>knot.y+.15);
      }
      if(i%12===0){
        let clearance=Infinity;
        for(let j=0;j<skinIndex.count;j++){
          mesh.getVertexPosition(j,p).applyMatrix4(mesh.matrixWorld);
          clearance=Math.min(clearance,p.y-floor(p.x,p.z));
        }
        assert.ok(clearance>.21,'the entire skin clears the actual sloping lake bed');
      }
    }
  }
  const snapshot=()=>[root,root.children[0],...bones].map(b=>[...b.position,...b.quaternion,...b.scale]);
  pose.restore();const live=snapshot();
  tick({...action,anchor:target},0);const held=snapshot();
  tick({...action,anchor:target},0);assert.deepEqual(snapshot(),held);
  pose.restore();assert.deepEqual(snapshot(),live,'fingers release back to the live animation');
  for(const state of [action,{...action,loaded:true},{...action,pier:true},{...action,dive:undefined}]){
    tick(state,0);const original=snapshot();
    for(const anchor of [{...target,weight:0},{...target,x:NaN},{...target,z:target.z+3}]){
      tick({...state,anchor},0);assert.deepEqual(snapshot(),original);
    }
    if(state!==action){tick({...state,anchor:target},0);assert.deepEqual(snapshot(),original);}
  }
});

test('the free stroke glides palms down, presses water aft and preserves wake contacts',real,async()=>{
  const {root,mesh,bones,local,settle,tick}=await swimmer();
  root.position.y=-MOTION.waterline;
  settle();
  const {skinIndex}=mesh.geometry.attributes,p=new THREE.Vector3();
  const fingers=Array.from({length:skinIndex.count},(_,i)=>i)
    .filter(i=>bones[skinIndex.getX(i)].name.includes('Hand'));
  assert.ok(fingers.length);
  for(let i=0;i<64;i++){
    const stroke=i*Math.PI/32;
    tick({stroke},0);
    // Include the highest possible heave at this phase relative to the
    // water directly under the swimmer. Sample real skin, not just wrists.
    const bob=.017*Math.cos(stroke-.42)+.011;
    for(const j of fingers){
      mesh.getVertexPosition(j,p).applyMatrix4(mesh.matrixWorld);
      assert.ok(p.y+bob<0,'fingers drifted above the waterline');
    }
  }
  for(const [side,sign] of [['Left',-1],['Right',1]] as const){
    const at=(n:string)=>local(side+'Hand'+n);
    function normal(){
      const wrist=at('');
      return at('Index1').sub(wrist).cross(at('Pinky1').sub(wrist)).normalize().multiplyScalar(sign);
    }
    for(const blend of [0,.25,.5,1]){
      tick({stroke:0,dive:{blend,pitch:0}},0);
      assert.ok(normal().y<-.9,'open palm faces the lake bed');
      const bend=at('Middle2').sub(at('Middle1')).angleTo(at('Middle3').sub(at('Middle2')));
      assert.ok(bend<.17,'long fingers on the glide');
    }
    tick({stroke:.625*Math.PI},0);
    assert.ok(normal().z>.85,'palm pushes back on the pull');
    // Locations used by swim-wake on the original rig.
    tick({stroke:.44*Math.PI},0);
    const palm=sign>0?[.656,1.032,-.676]:[-.677,1.051,-.665];
    assert.ok(at('Middle1').distanceTo(new THREE.Vector3().fromArray(palm))<.003);
    tick({stroke:1.5*Math.PI},0);
    const toe=sign>0?[.296,.807,.911]:[-.349,.824,.903];
    assert.ok(local(side+'ToeBase').distanceTo(new THREE.Vector3().fromArray(toe))<.003);
  }
});

test('the recovering hand clears the tunic while the walk takes over',real,async()=>{
  const {root,mesh,bones,tick,settle}=await swimmer();
  const {skinIndex}=mesh.geometry.attributes,p=new THREE.Vector3();
  const fingers:number[]=[],panel:number[]=[];
  for(let j=0;j<skinIndex.count;j++){
    const name=bones[skinIndex.getX(j)].name;
    if(name.includes('LeftHand'))fingers.push(j);
    if(name.endsWith('LeftUpLeg'))panel.push(j);
  }
  assert.ok(fingers.length&&panel.length);
  settle();
  for(let i=47;i<=51;i++){
    tick({swim:.3,stroke:i*Math.PI/48},0);
    const local=root.matrixWorld.clone().invert().multiply(mesh.matrixWorld);
    const x=(j:number)=>mesh.getVertexPosition(j,p).applyMatrix4(local).x;
    assert.ok(Math.max(...fingers.map(x))<Math.min(...panel.map(x)),'palm entered the left thigh');
  }
});
