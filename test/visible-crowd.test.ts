import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {CrowdScene,STREET_PORTRAITS} from '../src/crowd-scene.ts';
import {PortraitActor} from '../src/portrait-actor.ts';
import {PORTRAITS,Portrait,decodePortrait} from '../src/portrait-geometry.ts';
import {ResidentActor} from '../src/resident-actor.ts';
import {RESIDENT_MODELS,decodeResident} from '../src/resident-models.ts';
import {cargoFor} from '../src/street-cargo.ts';
import {gripBasket} from '../src/portage-grip.ts';
import type {Resident,StreetCrowd} from '../src/residents.ts';
import type {VillagePhysics} from '../src/village-physics.ts';
import {contactPatches} from '../src/quarter-ground.ts';
import {districtKit} from '../src/quarter-kit.ts';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import type {Station} from '../src/market-layout.ts';

const read=(name:string)=>readFileSync(new URL('../public/'+name,import.meta.url));
function portrait(){
  const s=PORTRAITS.find(v=>v.id===STREET_PORTRAITS[0])!;
  const load=(a:typeof s.street)=>decodePortrait(read(a.url),s,a);
  return new Portrait(s,[...load(s.full),...load(s.street)],new THREE.Texture(),new THREE.Texture());
}
function fallback(){
  const spec=RESIDENT_MODELS[0];
  return {spec,levels:decodeResident(read(spec.model.url),spec),surface:new THREE.MeshStandardMaterial()};
}
function actor():Resident{
  return {id:19,model:0,palette:1,x:14,z:0,y:1,heading:.58,height:1.72,build:.95,
    gesture:'idle',speed:.85,look:.41,stride:2.36,time:.88,phase:.7,attention:0,
    purpose:'traveller',route:[{x:1,z:2},{x:1,z:4}],occupation:1,station:null,deck:false,
    partner:null,lod:2,next:1,wait:0,pace:1,stuck:0,watch:null,direction:1,detour:null,retry:0,greeted:false};
}
const wall={ray:(eye:THREE.Vector3)=>eye.x<0 ? .42 : 1} as unknown as VillagePhysics;
const rig=(c:CrowdScene)=>c.root.children.find(o=>o.children.some(child=>child instanceof THREE.SkinnedMesh))!;
function baskets(c:CrowdScene){
  const list:THREE.InstancedMesh[]=[];
  c.root.traverseVisible(o=>{if(o instanceof THREE.InstancedMesh)list.push(o);});
  return list;
}

// Compare the hierarchy, skin palette and representative deformed vertices
// with the original unconditional Group used by actors outside StreetCrowd.
function samePose(actual:THREE.Object3D,expected:THREE.Object3D,camera:THREE.Camera){
  assert.equal(actual.children.length,expected.children.length);
  assert.deepEqual(actual.matrixWorld.elements,expected.matrixWorld.elements);
  if(actual instanceof THREE.SkinnedMesh&&expected instanceof THREE.SkinnedMesh){
    assert.equal(actual.geometry,expected.geometry);
    assert.equal(actual.castShadow,expected.castShadow);
    assert.equal(actual.receiveShadow,expected.receiveShadow);
    assert.deepEqual(actual.bindMatrixInverse.elements,expected.bindMatrixInverse.elements);
    actual.skeleton.update();expected.skeleton.update();
    assert.deepEqual(actual.skeleton.boneMatrices,expected.skeleton.boneMatrices);
    const n=actual.geometry.attributes.position.count;
    const project=(o:THREE.SkinnedMesh,j:number)=>o.getVertexPosition(j,new THREE.Vector3())
      .applyMatrix4(o.matrixWorld).project(camera).toArray();
    for(const j of [0,n>>1,n-1]){
      const a=project(actual,j);
      assert.ok(a.every(Number.isFinite));assert.deepEqual(a,project(expected,j));
    }
  }
  for(let i=0;i<actual.children.length;i++)samePose(actual.children[i],expected.children[i],camera);
}

for(const hd of [true,false])test((hd?'portrait':'fallback')+' retains its pose on cuts, slow frames and pool reuse',()=>{
  const scene=new CrowdScene(),r=actor(),near=[r],parent=new THREE.Group();
  let ticks=0;
  scene.crowd={near,tier:'ultra',limit:240,update:()=>{ticks++;}} as unknown as StreetCrowd;
  let reference:ResidentActor|PortraitActor;
  if(hd){
    const model=portrait();scene.portraits.models.set(model.spec.id,model);
    reference=new PortraitActor(model,r.palette);
  }else{
    const model=fallback();scene.library.models.set(r.model,model);
    reference=new ResidentActor(model,r.palette);
  }
  parent.add(reference.root);
  const camera=new THREE.PerspectiveCamera(54,16/9,.1,500);
  let clock=0;
  const frame=(dt:number,eyeX:number,visible:boolean,playerX=0)=>{
    clock+=dt;r.time+=dt;r.stride+=dt*4;r.z=.22*Math.sin(clock);r.heading+=dt*.25;
    const eye=new THREE.Vector3(eyeX,2.54,1.1),hero={x:playerX,z:0};
    const before=ticks;
    scene.update(hero,eye,wall,dt,[]);
    assert.equal(ticks,before+1);
    const root=rig(scene);assert.equal(root.visible,visible);
    const load=new THREE.Matrix4();
    if(visible){
      if(reference instanceof PortraitActor){
        reference.update(r,dt,Math.hypot(r.x-eye.x,r.z-eye.z));
        if(cargoFor(r))assert.ok(gripBasket(reference,load));
      }else reference.update(r,dt);
    }
    const carrying=visible&&hd&&!!cargoFor(r),cargo=baskets(scene);
    assert.equal(cargo.length,carrying?1:0);
    if(carrying){
      assert.equal(cargo[0].count,1);
      assert.deepEqual(cargo[0].instanceMatrix.array.slice(0,16),Float32Array.from(load.elements));
    }
    for(const g of [scene.root,parent]){
      g.position.set(clock,.23,5);g.rotation.y=clock*.031;
      g.updateMatrixWorld(true);
    }
    if(!visible)return root;
    // A reflected second camera pass must not advance the animation.
    for(const sign of [1,-1]){
      camera.position.set(3,sign*3,12);camera.lookAt(r.x,1.6,r.z);
      camera.updateMatrixWorld(true);
      scene.root.updateMatrixWorld(true);parent.updateMatrixWorld(true);
      samePose(root,reference.root,camera);
    }
    return root;
  };
  const first=frame(1/60,1,true);
  const previous=first.children[0].matrixWorld.clone();
  for(const dt of [1/15,.1,.25,0,1/120]){
    r.x+=.42;
    assert.equal(frame(dt,-2,false),first);
    assert.deepEqual(first.children[0].matrixWorld.elements,previous.elements);
    assert.ok(first.matrixWorldNeedsUpdate);
  }
  // A cut while the clock is paused must expose the current location.
  r.lod=0;assert.equal(frame(0,r.x-2,true),first);
  for(const [dt,lod,d] of [[1/120,0,3],[1/15,0,7],[.1,1,14],[.25,2,26],[1/60,0,3]]){
    r.lod=lod;r.x=2+d;frame(dt,2,true);
  }
  r.x=15;frame(.1,-3,false);
  near.length=0;scene.update({x:0,z:0},camera.position,wall,.08,[]);
  assert.equal(first.parent,null);assert.equal(baskets(scene).length,0);
  r.id=38;r.x=16;r.lod=1;r.occupation=0;near.push(r);
  assert.equal(frame(1/15,4,true),first);
  // Even behind the probe wall, the close bubble always wins.
  r.x=3;r.lod=0;r.occupation=1;assert.equal(frame(.1,-2,true),first);
  reference.dispose();scene.dispose();
});

test('a hidden fallback can be replaced by its loaded portrait before a paused camera cut',()=>{
  const scene=new CrowdScene(),r=actor(),p={x:0,z:0},eye=new THREE.Vector3(-2,3,1);
  scene.crowd={near:[r],tier:'ultra',limit:240,update(){}} as unknown as StreetCrowd;
  scene.library.models.set(r.model,fallback());
  scene.update(p,eye,wall,.05,[]);
  const old=rig(scene);assert.equal(old.visible,false);
  const model=portrait();scene.portraits.models.set(model.spec.id,model);
  scene.update(p,eye,wall,.05,[]);scene.root.updateMatrixWorld(true);
  const current=rig(scene);
  assert.notEqual(current,old);assert.equal(old.parent,null);assert.equal(current.visible,false);
  assert.equal(baskets(scene).length,0);
  eye.x=12;scene.update(p,eye,wall,0,[]);scene.root.updateMatrixWorld(true);
  assert.equal(current.visible,true);assert.equal(baskets(scene).length,1);
  assert.equal(current.matrixWorld.elements[12],r.x);
  assert.equal(current.children.filter(o=>o instanceof THREE.SkinnedMesh).length,2);
  // Standalone actors, including the harbour crew, retain normal Group behaviour.
  const crew=new PortraitActor(model,0);crew.root.visible=false;
  crew.root.position.x=7;crew.root.updateMatrixWorld(true);
  assert.equal(crew.meshes[0].matrixWorld.elements[12],7);
  crew.dispose();scene.dispose();
});

test('contact indices stay still at rest and refresh only the selected prefix across neighbourhoods',()=>{
  const json=(suffix:string)=>JSON.parse(read('world/cafarnaum'+suffix+'.json').toString());
  const terrain=new Terrain(json(''),decodeHeights(json('-heights')));
  for(const n of [2,4096]){
    const stations=Array.from({length:n},(_,i)=>({kind:'well',x:i%2?66:-66,z:i*.001,rot:.2} as Station));
    const layer=contactPatches(terrain,[],stations,[],false);
    const index=layer.mesh.geometry.index!,kit=districtKit(new THREE.Group(),false);
    assert.equal(index.usage,THREE.StaticDrawUsage);
    assert.equal(index.array.BYTES_PER_ELEMENT,n===2?2:4);
    const move=(x:number)=>{
      const p={x,z:0};
      if(kit.update(p,0))layer.update(p);
    };
    move(-66);
    const count=layer.mesh.geometry.drawRange.count,first=index.array.slice(0,count);
    assert.ok(count>0&&count<index.count);
    assert.deepEqual(index.updateRanges,[{start:0,count}]);
    const version=index.version;index.clearUpdateRanges();
    for(let i=0;i<90;i++)move(-66+Math.sin(i)*.25);
    assert.equal(index.version,version);assert.equal(index.updateRanges.length,0);
    move(0);assert.equal(layer.mesh.visible,false);
    move(66);assert.ok(layer.mesh.visible);
    assert.equal(index.version,version+1);
    assert.notDeepEqual(index.array.slice(0,count),first);
    assert.deepEqual(index.updateRanges,[{start:0,count}]);
    move(-66);assert.deepEqual(index.array.slice(0,count),first);
    layer.mesh.geometry.dispose();layer.mesh.material.map?.dispose();layer.mesh.material.dispose();
  }
});
