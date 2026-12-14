import assert from 'node:assert/strict';
import {test} from 'node:test';
import {existsSync,readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js';
import {requireHero} from '../src/character-quality.ts';
import type {Station} from '../src/market-layout.ts';
import {Traversal} from '../src/traversal.ts';
import {createTraversalPose} from '../src/traversal-pose.ts';
import {createWetCloth} from '../src/wet-cloth.ts';
import {createWellPose} from '../src/well-pose.ts';
import {wellFrame,type WellFrame,type WellSide} from '../src/well-winch.ts';

const file=new URL('../public/models/tripo-r1/heroi-2fe504810710.glb',import.meta.url);
const native={skip:existsSync(file)?false:'Prepare the native hero GLB.'};
const station:Station={id:5,kind:'well',x:172.8,y:5,z:-314.1,rot:.748,name:'Poço',
  merchant:null,approach:{x:172,z:-313},colliders:[],canopy:false,district:'Cafarnaum'};
const dt=1/60,v=()=>new THREE.Vector3();
async function fixture(){
  // Keep the shipped joints, weights, indexing and clips. Remove image
  // references only in this memory copy, so GLTFLoader runs without a DOM.
  const data=readFileSync(file),length=data.readUInt32LE(12);
  const doc=JSON.parse(data.toString('utf8',20,20+length));
  delete doc.images;delete doc.textures;doc.materials=[{}];
  for(const mesh of doc.meshes)for(const primitive of mesh.primitives)primitive.material=0;
  const json=JSON.stringify(doc);assert.ok(Buffer.byteLength(json)<=length);
  data.fill(32,20,20+length);data.write(json,20,'utf8');
  const actor=requireHero(await new GLTFLoader().parseAsync(
    data.buffer.slice(data.byteOffset,data.byteOffset+data.byteLength) as ArrayBuffer,''));
  const root=actor.root,mesh=root.getObjectByProperty('isSkinnedMesh',true) as THREE.SkinnedMesh;
  const pose=createWellPose(root),travel=createTraversalPose(root),wet=createWetCloth(root);
  const bones=mesh.skeleton.bones,rot=new THREE.Matrix4(),offset=v().copy(station);
  const snapshot=()=>[root,...bones].map(b=>[...b.position.toArray(),...b.quaternion.toArray(),...b.scale.toArray()]);
  assert.ok(pose.available&&wet.diagnostics().available);
  actor.setGround(()=>root.position.y);
  function update(side:WellSide,floor:number,motion?:Traversal,yaw=0,lateral=0){
    pose.restore();travel.restore();
    const angle=station.rot+(side<0?Math.PI:0);
    rot.makeRotationY(angle).setPosition(offset);
    root.position.set(lateral+.0004,floor+(motion?motion.y-5:0),1.1853).applyMatrix4(rot);
    root.rotation.y=angle+.0007+yaw;
    const speed=motion?Math.hypot(motion.vx,motion.vz):0;
    actor.update(speed*(1-(motion?.air??0)),dt);
    travel.apply(dt,{speed,land:motion?.land??0,bump:0,swim:0,stroke:0,air:motion?.air??0,vy:motion?.vy??0,
      loaded:false,...motion?.pose});
    root.updateMatrixWorld(true);
  }
  return {pose,root,mesh,bones,wet,update,snapshot,rot};
}

// Intersect the actual posed triangles against the cylinders of the
// jar loop, rope and horizontal bail. No IK targets as error proxies.
function gap(mesh:THREE.SkinnedMesh,rot:THREE.Matrix4,f:WellFrame,right:boolean){
  const {index,attributes:{skinIndex}}=mesh.geometry;
  const prefix=right?'mixamorigRightHand':'mixamorigLeftHand';
  const digit=mesh.skeleton.bones.map(b=>b.name.startsWith(prefix));
  const hand=(i:number)=>digit[skinIndex.getX(i)];
  const axis=right&&f.bailGrip===1?'x':'y';
  const radius=right?(axis==='x'?.015:.012):.014;
  const origin=v(),tri=new THREE.Triangle(),near=v(),centre=right?f.right:f.left;
  const local=rot.clone().invert().multiply(mesh.matrixWorld);
  const project=(i:number,p:THREE.Vector3)=>{
    mesh.getVertexPosition(i,p).applyMatrix4(local).sub(centre);p[axis]=0;
  };
  let distance=Infinity;
  for(let k=0;k<index!.count;k+=3){
    const a=index!.getX(k),b=index!.getX(k+1),c=index!.getX(k+2);
    if(!hand(a)||!hand(b)||!hand(c))continue;
    project(a,tri.a);project(b,tri.b);project(c,tri.c);
    distance=Math.min(distance,tri.closestPointToPoint(origin,near).length());
  }
  return distance-radius;
}

test('well pose declines unsupported rigs and out-of-range or damaged frames',async()=>{
  const frame=wellFrame(1,0),missing=createWellPose(new THREE.Group());
  assert.equal(missing.available,false);
  assert.equal(missing.apply(station,1,frame),false);
  missing.restore();missing.dispose();
  if(!existsSync(file))return;
  const {pose,update,snapshot,root,wet}=await fixture();
  update(1,0);const before=snapshot();
  assert.equal(pose.apply(station,-1,frame),false);
  assert.equal(pose.apply({...station,kind:'seat'},1,frame),false);
  assert.equal(pose.apply(station,1,{...frame,right:{...frame.right,x:NaN}}),false);
  assert.equal(pose.apply(station,1,wellFrame(0)),false);
  assert.equal(pose.apply(station,1,wellFrame(6.4)),false);
  assert.deepEqual(snapshot(),before);
  root.userData.character.role='npc';assert.equal(createWellPose(root).available,false);
  pose.dispose();wet.dispose();
});

test('both sides of the well keep the native hands on their supports without moving feet or root',native,async()=>{
  const {pose,update,root,bones,mesh,rot,wet}=await fixture();
  const fixed=[root,...bones.filter(b=>b.name.endsWith('Foot'))];
  for(const side of [1,-1] as const)for(const floor of [0,-.07,-.15,-.316]){
    for(const t of [.74,1.52,2.08,2.45,2.96,3.85,4.77,5.13]){
      update(side,floor);
      const f=wellFrame(t,floor),before=fixed.map(b=>b.matrixWorld.clone()),original=structuredClone(f);
      assert.equal(f.leftGrip,1);assert.equal(f.rightGrip,1);
      assert.ok(pose.apply(station,side,f));
      const d=pose.diagnostics();
      assert.ok(d.active&&d.handError<.001&&d.wristL<1.08&&d.wristR<1.1);
      for(const right of [false,true]){
        const margin=gap(mesh,rot,f,right);
        assert.ok(margin>-.00025&&margin<.003,'gap '+margin+' at '+[side,floor,t,right]);
      }
      assert.deepEqual(f,original);
      fixed.forEach((b,i)=>assert.ok(b.matrixWorld.equals(before[i])));
      wet.update(dt,false);
    }
  }
  pose.dispose();wet.dispose();
});


test('elbows stay on the same branch during approach, transfer and release on uneven ground',native,async()=>{
  const {pose,update,bones,wet}=await fixture();
  const previous=bones.map(b=>b.quaternion.clone());
  for(const floor of [0,-.035,-.07,-.16,-.24,-.316]){
    for(let i=0;i<=384;i++){
      update(1,floor);
      pose.apply(station,1,wellFrame(i*dt,floor));
      assert.ok(pose.diagnostics().handError<.001);
      for(const [j,b] of bones.entries()){
        if(i)assert.ok(previous[j].angleTo(b.quaternion)<.38,b.name+' at '+[floor,i]);
        previous[j].copy(b.quaternion);
      }
    }
  }
  pose.dispose();wet.dispose();
});

test('a jump or a turn can interrupt either grip and restore every joint, sleeve and material',native,async()=>{
  const {pose,update,snapshot,mesh,root,bones,wet}=await fixture();
  const source=mesh.geometry,material=mesh.material;
  const weights=source.attributes.skinWeight.array.slice(),index=source.index!.array.slice();
  const world={support:()=>5,ceiling:()=>Infinity,move:(p:{x:number;z:number},dx:number,dz:number)=>({x:p.x+dx,z:p.z+dz})};
  let released=0;
  for(const jump of [true,false])for(const t of [.93,2.88,3.55,4.22,5.31]){
    const f=wellFrame(t,-.16),side=-1;
    update(side,f.floor);const before=snapshot();
    assert.ok(pose.apply(station,side,f));
    assert.notEqual(mesh.geometry,source);
    if(jump&&t===.93)mesh.geometry.addEventListener('dispose',()=>released++);
    const previous=bones.map(b=>b.quaternion.clone());
    pose.restore();assert.deepEqual(snapshot(),before);
    const m=new Traversal(),walker={pos:{x:0,z:0},heading:0};
    for(let i=1;i<=15;i++){
      m.update(dt,walker,{x:jump?0:1,z:0,jump:jump&&i===1,run:false},world);
      const elapsed=i*dt,scale=1-THREE.MathUtils.smoothstep(elapsed,0,.24);
      update(side,f.floor,m,jump?0:elapsed*elapsed*4);
      root.translateX(walker.pos.x);
      const rest=snapshot(),position=root.position.clone(),direction=root.quaternion.clone();
      assert.equal(pose.apply(station,side,f,scale),scale>0);
      assert.ok(root.position.equals(position)&&root.quaternion.equals(direction));
      for(const [j,b] of bones.entries()){
        assert.ok(previous[j].angleTo(b.quaternion)<.42,b.name+' at '+[jump,t,i]);
        previous[j].copy(b.quaternion);
      }
      pose.restore();assert.deepEqual(snapshot(),rest);
      assert.equal(mesh.geometry,source);assert.equal(mesh.material,material);
    }
    if(jump)assert.ok(m.airborne&&m.y>5.65);
  }
  pose.dispose();pose.dispose();
  assert.equal(released,1);assert.equal(pose.available,false);
  assert.deepEqual(source.index!.array,index);assert.deepEqual(source.attributes.skinWeight.array,weights);
  wet.dispose();
});

test('a cancelled jump clears the stone on take-off and landing without moving either sandal',native,async()=>{
  const {pose,update,snapshot,mesh,bones,wet}=await fixture();
  const source=mesh.geometry,material=mesh.material,positions=source.attributes.position.array.slice();
  const feet=bones.filter(b=>b.name.endsWith('Foot'));
  const world={support:()=>5,ceiling:()=>Infinity,move:(p:{x:number;z:number})=>p};
  const edge=v(),near=mesh.skeleton.bones.map(b=>/(Leg|Hand|Hips)/.test(b.name));
  const indices=Array.from({length:source.attributes.position.count},(_,i)=>i)
    .filter(i=>near[source.attributes.skinIndex.getX(i)]);
  function clearance(){
    let room=1;
    for(const i of indices){
      mesh.getVertexPosition(i,edge).applyMatrix4(mesh.matrixWorld);
      const margin=Math.max(edge.y-station.y-.92,Math.hypot(edge.x-station.x,edge.z-station.z)-.858);
      room=Math.min(room,margin);
    }
    return room;
  }
  for(const [side,floor] of [[1,0],[-1,-.316]] as const){
    const frame=wellFrame(4.22,floor),motion=new Traversal(),walker={pos:{x:0,z:0},heading:0};
    let free=1,below=1,secured=1;
    update(side,floor);assert.ok(pose.apply(station,side,frame));
    for(let i=1;i<=75;i++){
      motion.update(dt,walker,{x:0,z:0,jump:i===1,run:false},world);
      update(side,floor,motion);
      const rest=snapshot(),scale=1-THREE.MathUtils.smoothstep(i*dt,0,.24);
      if(scale>0)pose.apply(station,side,frame,scale);
      const feetBefore=feet.map(b=>b.matrixWorld.clone());
      if(i===9||i===50){
        const gap=clearance();
        if(i===9)free=gap;
        else below=gap;
      }
      pose.brace(station,side,floor);
      if(i>=4&&i<=19||i>=29&&i<=62)secured=Math.min(secured,clearance());
      feet.forEach((b,j)=>assert.ok(b.matrixWorld.equals(feetBefore[j])));
      pose.restore();
      assert.equal(mesh.geometry,source);assert.equal(mesh.material,material);
      assert.deepEqual(snapshot(),rest);
    }
    if(floor<-.30)assert.ok(free<-.015&&below<-.015,'check that both collisions were exercised');
    assert.ok(secured>-.002,'minimum stone clearance '+secured+' at '+floor);
  }
  pose.dispose();wet.dispose();
  assert.deepEqual(source.attributes.position.array,positions);
});

test('jumping sideways folds the sleeve past the hanging line on either side',native,async()=>{
  const {pose,update,snapshot,rot,mesh,bones,wet}=await fixture();
  const sleeve=bones.map(b=>/Left(ForeArm|Hand)/.test(b.name)),point=v();
  const ids=Array.from({length:mesh.geometry.attributes.position.count},(_,i)=>i)
    .filter(i=>sleeve[mesh.geometry.attributes.skinIndex.getX(i)]);
  const world={support:()=>5,ceiling:()=>Infinity,move:(p:{x:number;z:number},x:number,z:number)=>({x:p.x+x,z:p.z+z})};
  function clearance(){
    const local=rot.clone().invert().multiply(mesh.matrixWorld);
    let room=1;
    for(const id of ids){
      mesh.getVertexPosition(id,point).applyMatrix4(local);
      if(point.y>1.98||point.y<1.25)continue;
      room=Math.min(room,Math.hypot(point.x-.24,point.z-.635)-.012);
    }
    return room;
  }
  for(const side of [-1,1] as const){
    const frame=wellFrame(4.22,-.316),motion=new Traversal(),walker={pos:{x:0,z:0},heading:0};
    update(side,frame.floor);assert.ok(pose.apply(station,side,frame));
    let before=1,after=1;
    const previous=bones.map(b=>b.quaternion.clone());
    for(let i=1;i<=25;i++){
      const heading=walker.heading,elapsed=(i-1)*dt;
      motion.update(dt,walker,{x:1,z:0,jump:i===1,run:false},world);
      const cap=dt*(.10+10.45*THREE.MathUtils.smoothstep(elapsed,.135,.37));
      walker.heading=Math.min(walker.heading,heading+cap);
      update(side,frame.floor,motion,-walker.heading,walker.pos.x);
      const rest=snapshot(),scale=1-THREE.MathUtils.smoothstep(i*dt,0,.24);
      if(scale>0)pose.apply(station,side,frame,scale);
      if(i>14)before=Math.min(before,clearance());
      pose.brace(station,side,frame.floor);
      if(i>14)after=Math.min(after,clearance());
      for(const [j,b] of bones.entries()){
        assert.ok(previous[j].angleTo(b.quaternion)<.4,b.name+' at '+[side,i]);
        previous[j].copy(b.quaternion);
      }
      pose.restore();assert.deepEqual(snapshot(),rest);
    }
    assert.ok(before<.01&&after>.03,'sleeve clearance '+[side,before,after]);
  }
  pose.dispose();wet.dispose();
});


test('an interrupted step clears real sandal vertices without moving the body or lifting the foot',native,async()=>{
  const {pose,root,mesh,update,bones,wet,snapshot}=await fixture();
  const feet=bones.filter(b=>b.name.endsWith('Foot')),sole=bones.map(b=>/(Foot|Toe)/.test(b.name));
  const ids=Array.from({length:mesh.geometry.attributes.position.count},(_,i)=>i)
    .filter(i=>sole[mesh.geometry.attributes.skinIndex.getX(i)]);
  const vtx=v(),quat=()=>new THREE.Quaternion();
  const gap=()=>{
    let value=1;
    for(const i of ids){
      mesh.getVertexPosition(i,vtx).applyMatrix4(mesh.matrixWorld);
      value=Math.min(value,Math.hypot(vtx.x-station.x,vtx.z-station.z)-.858);
    }
    return value;
  };
  const floor=-.15,frame=wellFrame(2.90,floor);
  const world={support:()=>5,ceiling:()=>Infinity,move:(p:{x:number;z:number},x:number,z:number)=>({x:p.x+x,z:p.z+z})};
  for(const side of [-1,1] as const){
    const mover=new Traversal(),walker={pos:{x:0,z:0},heading:0};
    update(side,floor);assert.ok(pose.apply(station,side,frame));
    let before=1,after=1;
    const prev=bones.map(b=>b.quaternion.clone());
    for(let i=1;i<=30;i++){
      const heading=walker.heading;
      mover.update(dt,walker,{x:-1,z:0,jump:false,run:false},world);
      const cap=dt*(.1+10.45*THREE.MathUtils.smoothstep((i-1)*dt,.135,.37));
      walker.heading=Math.max(walker.heading,heading-cap);
      update(side,floor,mover,-walker.heading,walker.pos.x);
      const original=snapshot(),transform=root.matrixWorld.clone(),gain=1-THREE.MathUtils.smoothstep(i*dt,0,.24);
      if(gain>0)assert.ok(pose.apply(station,side,frame,gain,true));
      const support=feet.map(foot=>({y:foot.matrixWorld.elements[13],angle:foot.getWorldQuaternion(quat()).normalize()}));
      before=Math.min(before,gap());
      pose.brace(station,side,floor,true);
      after=Math.min(after,gap());
      assert.ok(root.matrixWorld.equals(transform));
      for(const [j,foot] of feet.entries()){
        assert.ok(Math.abs(foot.matrixWorld.elements[13]-support[j].y)<.0001);
        assert.ok(foot.getWorldQuaternion(quat()).normalize().angleTo(support[j].angle)<.0001);
      }
      for(const [j,b] of bones.entries()){
        assert.ok(prev[j].angleTo(b.quaternion)<.54,b.name+' at '+[side,i]);
        prev[j].copy(b.quaternion);
      }
      pose.restore();assert.deepEqual(snapshot(),original);
    }
    assert.ok(before<-.04&&after>.002,'sandal clearance '+[side,before,after]);
  }
  pose.dispose();wet.dispose();
});
