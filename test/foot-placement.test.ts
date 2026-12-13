import {test} from 'node:test';
import assert from 'node:assert/strict';
import {existsSync,readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js';
import {animatedActor} from '../src/animated-actor.ts';
import {cadence,footPath,gaitFrame,STRIDE_SECONDS} from '../src/foot-gait.ts';
import {gripLayer} from '../src/handwork-pose.ts';

test('stance cancels root travel at walk, lead, sprint and stair speeds',()=>{
  assert.equal(cadence(0),0);
  for(const grade of [0,.38,-.5])for(const speed of [.35,.95,2.5,3.5,5.2]){
    const g=gaitFrame(speed,grade),rate=cadence(speed,grade);
    assert.ok(rate>0&&rate<=2.24);
    const t=.256+.36*g.duty*STRIDE_SECONDS;
    const dt=.012;
    const a=footPath(t,false,g),b=footPath(t+dt*rate,false,g);
    assert.ok(a.stance&&b.stance&&a.lift===0&&b.lift===0);
    assert.ok(Math.abs(b.back-a.back-speed*dt)<1e-8);
    assert.ok(Math.abs(footPath(t+2*STRIDE_SECONDS,false,g).phase-a.phase)<1e-8);
    const end=footPath(.256-1e-6,false,g),start=footPath(.256,false,g);
    assert.ok(Math.abs(end.pitch-start.pitch)<1e-4&&Math.abs(end.back-start.back)<1e-4);
  }
  assert.ok(gaitFrame(2.5,.46).travel<gaitFrame(2.5).travel);
});

const file=new URL('../public/models/tripo-r1/heroi-2fe504810710.glb',import.meta.url);
const real={skip:!existsSync(file)?'Prepare the licensed runtime model for the real-rig tests.':false};
const sides=['Left','Right'] as const;
const vec=()=>new THREE.Vector3();
type Height=(x:number,z:number)=>number;

// Read native skin, clip tracks and bone hierarchy. Drop material images only
// from the in-memory copy to permit CPU skinning in Node without a browser.
async function hero(){
  const bytes=readFileSync(file),size=bytes.readUInt32LE(12);
  const meta=JSON.parse(bytes.toString('utf8',20,20+size));
  delete meta.images;delete meta.textures;meta.materials=[{}];
  for(const mesh of meta.meshes)for(const part of mesh.primitives)part.material=0;
  const json=JSON.stringify(meta);assert.ok(Buffer.byteLength(json)<=size);
  bytes.fill(32,20,20+size);bytes.write(json,20,'utf8');
  const data=bytes.buffer.slice(bytes.byteOffset,bytes.byteOffset+bytes.byteLength) as ArrayBuffer;
  const {scene,animations}=await new GLTFLoader().parseAsync(data,'');
  const actor=animatedActor(scene,animations),root=actor.root;
  root.updateMatrixWorld(true);
  const mesh=scene.getObjectByProperty('isSkinnedMesh',true) as THREE.SkinnedMesh;
  const bone=(name:string)=>scene.getObjectByName('mixamorig'+name) as THREE.Bone;
  const pos=(name:string)=>bone(name).getWorldPosition(vec());
  const at=(index:number,target:THREE.Vector3)=>mesh.getVertexPosition(index,target).applyMatrix4(mesh.matrixWorld);
  const {skinIndex:index,skinWeight:weight}=mesh.geometry.attributes;
  // Check the whole low part of the skin independently of the runtime's
  // sparse probe selection. Include weights shared with the calf.
  const soles=sides.map(side=>{
    const ankle=mesh.skeleton.bones.indexOf(bone(side+'Foot'));
    const toe=mesh.skeleton.bones.indexOf(bone(side+'ToeBase'));
    const ids:number[]=[],p=vec();
    for(let i=0;i<index.count;i++){
      let sum=0;
      for(let k=0;k<4;k++){
        const j=index.getComponent(i,k);
        if(j===ankle||j===toe)sum+=weight.getComponent(i,k);
      }
      if(sum>.1&&at(i,p).y<.147)ids.push(i);
    }
    assert.ok(ids.length>200);
    return ids;
  });
  function gap(side:number,height:Height){
    const v=vec();let min=Infinity;
    for(const i of soles[side]){at(i,v);min=Math.min(min,v.y-height(v.x,v.z));}
    return min;
  }
  return {actor,root,bone,pos,gap,animations,mesh};
}

test('real sandals conform to a cross-slope and respect pause, invitation and root position',real,async()=>{
  const {actor,root,pos,gap}=await hero();
  const height=(x:number,z:number)=>.16*x-.16*z;
  actor.setGround(height);
  root.position.set(8,height(8,12),12);root.rotation.y=-.67;
  const origin=root.position.clone(),direction=root.quaternion.clone();
  for(let i=0;i<45;i++)actor.update(0,1/60);
  const hand=pos('RightHand'),head=pos('Head'),foot=pos('LeftFoot');
  const d=actor.diagnostics();assert.ok(d.feet?.legs.every(leg=>leg.probes>10));
  for(const i of [0,1])assert.ok(Math.abs(gap(i,height))<.004);
  actor.update(5.2,0,true);
  assert.deepEqual(actor.diagnostics(),d);
  for(let i=0;i<100;i++)actor.update(0,1/60,true);
  assert.ok(pos('RightHand').y-hand.y>.2);
  assert.ok(pos('LeftFoot').distanceTo(foot)<1e-5&&pos('Head').distanceTo(head)<1e-5);
  assert.ok(root.position.equals(origin)&&root.quaternion.equals(direction));
  assert.equal(actor.walkTime,0);
});

test('real planted feet stay still in world space while the opposite foot swings',real,async()=>{
  const {actor,root,gap,pos}=await hero();
  const height=(x:number,z:number)=>.11*x-.13*z;
  actor.setGround(height);
  const dt=1/60;
  for(const speed of [.95,2.5,5.2]){
    const g=gaitFrame(speed),last=sides.map(side=>pos(side+'Foot'));
    let count=0,raised=0;
    for(let i=0;i<110;i++){
      root.position.z-=speed*dt;root.position.y=height(0,root.position.z);
      actor.update(speed,dt);
      for(let j=0;j<2;j++){
        const p=pos(sides[j]+'Foot');
        if(i>39){
          const path=footPath(actor.walkTime,j===0,g),stance=path.phase/g.duty;
          const clearance=gap(j,height);
          assert.ok(clearance>-.005,`penetration at ${speed} m/s: ${clearance}`);
          raised=Math.max(raised,clearance);
          if(stance>.35&&stance<.58){
            assert.ok(clearance<.005);
            assert.ok(p.distanceTo(last[j])<.002,'mid-stance slide exceeds 2 mm/frame');
            count++;
          }
        }
        last[j].copy(p);
      }
    }
    assert.ok(count>=6);
    assert.ok(raised>(speed>4?.155:.056));
  }
});

test('real sprint, steps, stop, sharp turns and cargo preserve native joints, handling and clips',real,async()=>{
  const {actor,root,gap,pos,bone,animations,mesh}=await hero();
  const height=(x:number,z:number)=>x>200?Number.NaN:.11*Math.floor((.1*x-z)/.6);
  const hierarchy=mesh.skeleton.bones.map(b=>[b,b.parent] as const);
  const lengths=sides.map(side=>[pos(side+'UpLeg').distanceTo(pos(side+'Leg')),pos(side+'Leg').distanceTo(pos(side+'Foot'))]);
  const clips=()=>JSON.stringify(animations.map(c=>THREE.AnimationClip.toJSON(c))),before=clips();
  actor.setGround(height);
  const hands=gripLayer(root);
  for(let i=0;i<176;i++){
    const speed=i<52?2.5:i<93?5.2:i<131?0:i<145?2.5:0;
    const dt=i>=131&&i<145?.1:1/60;
    if(i===131)root.position.x=250;
    if(i>=131)root.rotation.y+=.41;
    root.translateZ(-speed*dt);root.position.y=i>=131?2:height(root.position.x,root.position.z);
    const origin=root.position.clone(),rotation=root.quaternion.clone();
    actor.update(speed,dt);
    hands.update(i>=24&&i<95?'jar':null,dt);
    assert.ok(hands.diagnostics().error<.001);
    assert.ok(root.position.equals(origin)&&root.quaternion.equals(rotation));
    for(let j=0;j<2;j++){
      const side=sides[j],hip=pos(side+'UpLeg'),knee=pos(side+'Leg'),ankle=pos(side+'Foot');
      assert.ok(Math.abs(hip.distanceTo(knee)-lengths[j][0])<1e-5);
      assert.ok(Math.abs(knee.distanceTo(ankle)-lengths[j][1])<1e-5);
      if(i<131)assert.ok(gap(j,height)>-.015,'sandal intersects the stair');
      assert.ok(Math.abs(bone(side+'Foot').quaternion.length()-1)<1e-5);
    }
  }
  const stopped=actor.diagnostics();
  assert.ok(stopped.feet?.legs.every(leg=>leg.stance&&Math.abs(leg.gap)<.005));
  for(const [b,parent] of hierarchy)assert.equal(b.parent,parent);
  assert.equal(before,clips());
});

test('a short interruption resumes from the current foot pose',real,async()=>{
  const {actor,root,pos}=await hero();
  actor.setGround(()=>0);
  const dt=1/60;
  const step=(speed:number)=>{root.translateZ(-speed*dt);actor.update(speed,dt);};
  const feet=()=>sides.map(side=>pos(side+'Foot').sub(root.position));
  for(const speed of [2.5,5.2])for(const delay of [1,4,8,10,14]){
    for(let i=0;i<44+delay;i++)step(speed);
    for(let i=0;i<delay;i++)step(0);
    const stopped=feet();
    step(speed);
    for(const [i,p] of feet().entries())assert.ok(p.distanceTo(stopped[i])<.044,'foot snapped to an older stride');
  }
});
