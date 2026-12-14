import {test} from 'node:test';
import assert from 'node:assert/strict';
import {existsSync,readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js';
import {animatedActor} from '../src/animated-actor.ts';
import {createTraversalPose,type TraversalPoseState} from '../src/traversal-pose.ts';
import {roofDuration,sampleRoofAscent,type RoofPose} from '../src/roof-ascent.ts';
import {END_FORWARD,HAND_POST,LEAN,PARAPET,RAIL_HALF,RAIL_RADIUS,RUNG_RADIUS,START_BACK,type RoofLadder} from '../src/roof-access.ts';

const file=new URL('../public/models/tripo-r1/heroi-2fe504810710.glb',import.meta.url);
const real={skip:!existsSync(file)?'Prepare the native hero GLB first.':false};
const rest:TraversalPoseState={swim:0,speed:0,stroke:0,air:0,vy:0,land:0,bump:0};
const v=()=>new THREE.Vector3();

function ladder(count:number,step:number,yaw:number):RoofLadder{
  const x=-1267,y=4.49,z=1010,dx=Math.sin(yaw),dz=-Math.cos(yaw),run=count*step*LEAN;
  const rise=count*step+RUNG_RADIUS-PARAPET;
  return {id:2,home:4,x,y,z,dx,dz,rise,run,count,step,
    start:{x:x-dx*START_BACK,y:y-.019,z:z-dz*START_BACK},
    end:{x:x+dx*(run+END_FORWARD),y:y+rise,z:z+dz*(run+END_FORWARD)}};
}

async function fixture(){
  // Keep the original skin, inverse binds, clip and vertices. Node only
  // needs a texture-free material in this in-memory copy of the GLB.
  const bytes=readFileSync(file),length=bytes.readUInt32LE(12);
  const gltf=JSON.parse(bytes.toString('utf8',20,20+length));
  delete gltf.images;delete gltf.textures;gltf.materials=[{}];
  for(const m of gltf.meshes)for(const p of m.primitives)p.material=0;
  const json=JSON.stringify(gltf);assert.ok(Buffer.byteLength(json)<=length);
  bytes.fill(32,20,20+length);bytes.write(json,20,'utf8');
  const {scene,animations}=await new GLTFLoader().parseAsync(bytes.buffer.slice(bytes.byteOffset,bytes.byteOffset+bytes.byteLength) as ArrayBuffer,'');
  const actor=animatedActor(scene,animations),root=actor.root,pose=createTraversalPose(root);
  actor.setGround(()=>root.position.y);
  const mesh=scene.getObjectByProperty('isSkinnedMesh',true) as THREE.SkinnedMesh;
  const {skinIndex}=mesh.geometry.attributes;
  const groups={handL:[] as number[],handR:[] as number[],footL:[] as number[],footR:[] as number[]};
  for(let i=0;i<skinIndex.count;i++){
    const joint=mesh.skeleton.bones[skinIndex.getX(i)].name;
    if(/Hand/.test(joint))groups[joint.includes('Left')?'handL':'handR'].push(i);
    if(/Foot|Toe/.test(joint))groups[joint.includes('Left')?'footL':'footR'].push(i);
  }
  function tick(roof:RoofPose,dt:number,other:Partial<TraversalPoseState>={}){
    pose.restore();
    root.position.copy(roof);root.rotation.y=-roof.heading;
    actor.update(0,dt);
    pose.apply(dt,{...rest,roof,...other});
    root.updateMatrixWorld(true);
    assert.equal(root.position.distanceTo(roof),0);
    assert.equal(root.rotation.y,-roof.heading);
  }
  return {root,mesh,pose,groups,tick};
}

test('on both routes the matching skinned palm and sandal touch each loaded support',real,async()=>{
  const {mesh,pose,groups,tick}=await fixture();
  const point=v(),hips=mesh.skeleton.getBoneByName('mixamorigHips')!;
  for(const l of [ladder(11,.308,2.176),ladder(14,.286,-.85)]){
    const duration=roofDuration(l);
    const seen=new Set<string>(),prev=v();
    const descending=l.count%2===0;
    for(let i=0;i<=Math.ceil(duration*40);i++){
      const time=descending?duration-i/40:i/40;
      const p=sampleRoofAscent(l,time);tick(p,1/40);
      assert.equal(pose.diagnostics().roof,p.blend);
      const hip=hips.getWorldPosition(point);
      assert.ok(hip.y-p.y>.60&&hip.y-p.y<1.03);
      if(i)assert.ok(prev.distanceTo(hip)<.145,'continuous transfer of weight');
      prev.copy(hip);
      if(p.blend<1)continue;
      for(const id of ['footL','footR','handL','handR'] as const){
        const c=p[id];
        if(c.hold<1)continue;
        const hand=id==='handL'||id==='handR',post=hand&&p[id].post===1;
        let gap=Infinity,nearest=Infinity;
        for(const index of groups[id]){
          mesh.getVertexPosition(index,point).applyMatrix4(mesh.matrixWorld).sub(c);
          const depth=point.x*l.dx+point.z*l.dz;
          const d=post?Math.hypot(point.x,point.z)-RAIL_RADIUS:
            hand?Math.hypot(point.y,depth)-RUNG_RADIUS:
            c.bar?Math.hypot(point.y+RUNG_RADIUS,depth)-RUNG_RADIUS:point.y;
          gap=Math.min(gap,d);nearest=Math.min(nearest,point.length());
        }
        const location=post?'post':hand||c.bar?'rung':Math.abs(c.y-l.end.y)<.001?'roof':'ground';
        seen.add(id+location);
        assert.ok(Math.abs(gap)<.012&&nearest<.057,id+' '+location+' at '+time+'s, gap '+gap);
      }
    }
    for(const side of ['L','R'])for(const id of ['foot','hand']){
      assert.ok(seen.has(id+side+'rung'));
      assert.ok(seen.has(id+side+(id==='foot'?'roof':'post')),id+side);
    }
  }
});

test('pausing and reversing a climb leave no wrist, finger or hip offsets on the next action',real,async()=>{
  const {root,mesh,pose,tick}=await fixture();
  const l=ladder(13,.296,1.58);
  const snapshot=()=>[...root.children[0].position.toArray(),...mesh.skeleton.bones.flatMap(b=>b.quaternion.toArray())];
  const p=sampleRoofAscent(l,2.65);
  tick(p,1/60);const climbing=snapshot();pose.restore();
  const idle=snapshot();assert.notDeepEqual(idle,climbing);
  for(let i=0;i<2;i++){tick(p,0);assert.deepEqual(snapshot(),climbing);}
  tick(sampleRoofAscent(l,4),0);tick(p,0);assert.deepEqual(snapshot(),climbing);
  pose.restore();assert.deepEqual(snapshot(),idle);
  for(const other of [{loaded:true},{air:1},{swim:1},{climb:.6},{seat:{weight:1,surface:.49,inset:.45}}]){
    tick(p,0,other);assert.equal(pose.diagnostics().roof,0);
  }
  tick({...p,footL:{...p.footL,y:NaN}},0);
  assert.equal(pose.diagnostics().roof,0);assert.deepEqual(snapshot(),idle);
});

test('fingers clear the first reach and the robe passes between the uprights',real,async()=>{
  const {mesh,tick}=await fixture();
  const l=ladder(13,.287,1.42),cap=l.count*l.step,point=v();
  const {skinIndex}=mesh.geometry.attributes;
  const names=Array.from({length:skinIndex.count},(_,i)=>mesh.skeleton.bones[skinIndex.getX(i)].name);
  // Sample before the grip is fully loaded, at peak right knee flexion,
  // and while transferring the hips from the last tread to the parapet.
  let finger=Infinity,body=Infinity;
  for(const start of [.53,1.57,roofDuration(l)-1.84]){
    for(let i=0;i<=18;i++){
      tick(sampleRoofAscent(l,start+i/100),.01);
      for(let k=0;k<names.length;k++){
        if(/Foot|Toe/.test(names[k]))continue;
        mesh.getVertexPosition(k,point).applyMatrix4(mesh.matrixWorld).sub(l);
        const d=point.x*l.dx+point.z*l.dz;
        const side=Math.abs(point.z*l.dx-point.x*l.dz)-RAIL_HALF;
        const y=THREE.MathUtils.clamp(Math.round(point.y/l.step),1,l.count)*l.step;
        const bar=Math.hypot(point.y-y,d-y*LEAN)-RUNG_RADIUS;
        const post=Math.hypot(side,d-l.run,Math.max(0,point.y-cap-HAND_POST,cap-point.y))-RAIL_RADIUS;
        if(names[k].includes('Hand'))finger=Math.min(finger,bar,post);
        else body=Math.min(body,bar,post);
      }
    }
  }
  assert.ok(finger>-.0035,'hand penetration '+finger);
  assert.ok(body>0,'robe clearance '+body);
});
