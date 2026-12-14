import assert from 'node:assert/strict';
import {test} from 'node:test';
import {existsSync,readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js';
import {requireHero} from '../src/character-quality.ts';
import {createPatPose} from '../src/pat-pose.ts';
import {createNuzzle} from '../src/donkey-nuzzle.ts';
import {careRig} from '../src/fauna-gestures.ts';
import type {FaunaAgent} from '../src/fauna-simulation.ts';
import {createTraversalPose} from '../src/traversal-pose.ts';
import {createWetCloth} from '../src/wet-cloth.ts';

const hero=new URL('../public/models/tripo-r1/heroi-2fe504810710.glb',import.meta.url);
const donkey=new URL('../public/models/fauna-r8/donkey-r8-walk-1024-de6552cc3150.glb',import.meta.url);
const native={skip:existsSync(hero)&&existsSync(donkey)?false:'Prepare the native hero and R8 donkey GLBs.'};
const dt=1/60,v=()=>new THREE.Vector3();

// Keep the delivered bind matrices, geometry and motions. Only discard
// texture references in the in-memory copy so the loader needs no DOM.
async function load(file:URL){
  const data=readFileSync(file),length=data.readUInt32LE(12);
  const doc=JSON.parse(data.toString('utf8',20,20+length));
  delete doc.images;delete doc.textures;doc.materials=[{}];
  for(const mesh of doc.meshes)for(const primitive of mesh.primitives)primitive.material=0;
  const json=JSON.stringify(doc);assert.ok(Buffer.byteLength(json)<=length);
  data.fill(32,20,20+length);data.write(json,20,'utf8');
  return new GLTFLoader().parseAsync(data.buffer.slice(data.byteOffset,data.byteOffset+data.byteLength) as ArrayBuffer,'');
}

async function fixture(){
  const actor=requireHero(await load(hero)),root=actor.root,animal=await load(donkey);
  const mesh=root.getObjectByProperty('isSkinnedMesh',true) as THREE.SkinnedMesh;
  const pose=createPatPose(root),travel=createTraversalPose(root),wet=createWetCloth(root);
  const mount=new THREE.Group();
  mount.name='fauna:donkey';mount.add(animal.scene);
  const mixer=new THREE.AnimationMixer(animal.scene);
  mixer.clipAction(animal.animations[1]).play();mixer.update(0);
  const a={kind:'donkey',seed:5,x:-1037.79,y:3.1,z:647.17,heading:.92,scale:1,
    care:{attentive:true},moving:false,speed:0,time:0} as FaunaAgent;
  const care=careRig(mount,animal.scene,a)!,neck=createNuzzle(mount,animal.scene)!;
  assert.ok(pose.available&&care&&neck&&wet.diagnostics().available);
  actor.setGround(()=>a.y);
  const bones=mesh.skeleton.bones;
  const snapshot=()=>[root,...bones].map(b=>[...b.position.toArray(),...b.quaternion.toArray(),...b.scale.toArray()]);
  function update(side:1|-1,t:number,scale=1,gain=1,speed=0){
    pose.restore();travel.restore();neck.restore();care.restore();
    const h=a.heading,X=side*(.408+.24*scale),Z=-.31*scale;
    mount.position.set(a.x,a.y,a.z);mount.rotation.y=-h;mount.scale.setScalar(scale);
    root.position.set(a.x+X*Math.cos(h)-Z*Math.sin(h),a.y,a.z+X*Math.sin(h)+Z*Math.cos(h));
    root.rotation.y=side*Math.PI*.5-h;
    a.scale=scale;a.time=t;
    actor.update(speed,dt);mixer.update(dt);care.apply(a,root.position,dt);
    travel.apply(dt,{speed,land:0,bump:0,swim:0,stroke:0,air:0,vy:0,loaded:false});
    root.updateMatrixWorld(true);
    return neck.apply(side,t,gain);
  }
  return {pose,root,mesh,bones,wet,update,snapshot};
}

function handGap(mesh:THREE.SkinnedMesh,side:1|-1,p:THREE.Vector3){
  const {index,attributes:{skinIndex}}=mesh.geometry;
  const prefix='mixamorig'+(side===1?'Right':'Left')+'Hand';
  const digit=mesh.skeleton.bones.map(b=>b.name.startsWith(prefix));
  const hand=(i:number)=>digit[skinIndex.getX(i)];
  const tri=new THREE.Triangle(),near=v();
  let gap=Infinity;
  for(let k=0;k<index!.count;k+=3){
    const a=index!.getX(k),b=index!.getX(k+1),c=index!.getX(k+2);
    if(!hand(a)||!hand(b)||!hand(c))continue;
    mesh.getVertexPosition(a,tri.a).applyMatrix4(mesh.matrixWorld);
    mesh.getVertexPosition(b,tri.b).applyMatrix4(mesh.matrixWorld);
    mesh.getVertexPosition(c,tri.c).applyMatrix4(mesh.matrixWorld);
    gap=Math.min(gap,tri.closestPointToPoint(p,near).distanceTo(p));
  }
  return gap;
}

test('pat layer rejects unsupported rigs and leaves them untouched',()=>{
  const pose=createPatPose(new THREE.Group());
  assert.equal(pose.available,false);
  assert.equal(pose.apply(1,1,{point:v(),normal:v()}),false);
  pose.restore();pose.dispose();
});

test('both native hands follow the moving coat without moving the feet',native,async()=>{
  const {pose,root,mesh,bones,wet,update}=await fixture();
  for(const side of [-1,1] as const)for(const scale of [.85,1,1.15]){
    for(const t of [.70,.93,1.18,1.5,1.82,2.08,2.36,2.62,2.88]){
      const target=update(side,t,scale),point=target.point.clone(),normal=target.normal.clone();
      const feet=bones.filter(b=>b.name.endsWith('Foot'));
      const before=[root,...feet].map(b=>b.matrixWorld.clone());
      assert.ok(pose.apply(side,t,target));
      const {active,wrist,weight,error}=pose.diagnostics();
      assert.ok(active&&weight>.999&&error<.001&&wrist<1.23);
      const gap=handGap(mesh,side,point);
      assert.ok(gap<.010,'hand surface gap '+gap+' at '+side+' '+scale+' '+t);
      assert.ok(target.point.equals(point)&&target.normal.equals(normal));
      for(const [i,b] of [root,...feet].entries())assert.ok(b.matrixWorld.equals(before[i]));
      wet.update(dt,false);
    }
  }
  pose.dispose();wet.dispose();
});

test('releases are smooth and restore geometry, wet material and every animated joint',native,async()=>{
  const {pose,root,mesh,bones,wet,update,snapshot}=await fixture();
  const original=mesh.geometry,material=mesh.material;
  const source=original.index!.array.slice(),weights=original.attributes.skinWeight.array.slice();
  const target=update(-1,.93),rest=snapshot();
  assert.ok(pose.apply(-1,.93,target));
  const patched=mesh.geometry,held=snapshot();
  assert.notEqual(patched,original);
  assert.equal(patched.index?.count,source.length);
  assert.equal(patched.attributes.position.count,13003);
  for(const name of ['position','skinWeight']){
    const a=original.attributes[name],b=patched.attributes[name];
    assert.equal('data' in a,false,'foot layout must match the WebGPU stream for '+name);
    assert.equal('data' in b,false);
    assert.equal(a.array.length,b.array.length);
    assert.equal(a.itemSize,b.itemSize);
    assert.equal(a.array.constructor,b.array.constructor);
  }
  assert.equal(patched.groups.reduce((n,g)=>n+g.count,0),source.length);
  assert.ok(Array.isArray(mesh.material)&&mesh.material[0]===material);
  let released=0;
  patched.addEventListener('dispose',()=>released++);
  pose.apply(-1,.93,target);
  assert.deepEqual(snapshot(),held);
  pose.restore();
  assert.equal(mesh.geometry,original);assert.equal(mesh.material,material);
  assert.deepEqual(snapshot(),rest);
  for(const side of [-1,1] as const){
    const last=bones.map(b=>b.quaternion.clone());
    for(let i=0;i<=15;i++){
      const gain=1-THREE.MathUtils.smoothstep(i*dt,0,.24);
      const t=update(side,.7,1.15,gain);
      assert.equal(pose.apply(side,.7,t,gain),gain>0);
      for(const [k,b] of bones.entries()){
        if(i)assert.ok(last[k].angleTo(b.quaternion)<.36,b.name+' at '+i);
        last[k].copy(b.quaternion);
      }
    }
    assert.equal(mesh.geometry,original);assert.equal(mesh.material,material);
  }
  assert.equal(pose.apply(1,3.6,target),false);
  assert.equal(pose.apply(1,1,{point:v().setScalar(NaN),normal:v()}),false);
  root.userData.character.role='npc';assert.equal(createPatPose(root).available,false);
  root.userData.character.role='hero';
  pose.apply(-1,1,update(-1,1));
  pose.dispose();pose.dispose();
  assert.equal(released,1);assert.equal(pose.available,false);
  assert.equal(mesh.geometry,original);assert.equal(mesh.material,material);
  assert.deepEqual(original.index!.array,source);
  assert.deepEqual(original.attributes.skinWeight.array,weights);
  wet.dispose();
});

test('a step during release keeps manual heading, world translation and the next walk frame',native,async()=>{
  const {pose,root,bones,update,wet,snapshot}=await fixture();
  for(const side of [-1,1] as const)for(const turn of [-1,1]){
    const target=update(side,1.5,.92);
    const frozen={point:target.point.clone(),normal:target.normal.clone()};
    assert.ok(pose.apply(side,1.5,frozen));
    const previous=bones.map(b=>b.quaternion.clone());
    for(let i=1;i<=15;i++){
      const elapsed=i*dt,gain=1-THREE.MathUtils.smoothstep(elapsed,0,.24);
      update(side,1.5,.92,gain,1.6);
      root.translateX(turn*elapsed*1.2);root.translateZ(-elapsed*.28);
      root.rotation.y+=turn*elapsed*elapsed*3;
      const world=root.position.clone(),direction=root.quaternion.clone(),before=snapshot();
      assert.equal(pose.apply(side,1.5,frozen,gain),gain>0);
      assert.ok(root.position.equals(world)&&root.quaternion.equals(direction));
      for(const [j,b] of bones.entries()){
        assert.ok(previous[j].angleTo(b.quaternion)<.48,b.name+' at '+i);
        previous[j].copy(b.quaternion);
      }
      pose.restore();assert.deepEqual(snapshot(),before);
    }
  }
  pose.dispose();wet.dispose();
});
