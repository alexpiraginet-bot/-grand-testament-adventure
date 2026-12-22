import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {cargoFor,Portage} from '../src/portage.ts';
import {cargoGeometry} from '../src/portage-art.ts';
import {gripBasket} from '../src/portage-grip.ts';
import {PortraitActor} from '../src/portrait-actor.ts';
import {decodePortrait,Portrait,PORTRAITS,type PortraitSpec} from '../src/portrait-geometry.ts';
import type {Resident} from '../src/residents.ts';

function load(spec:PortraitSpec){
  const get=(file:PortraitSpec['street'])=>
    decodePortrait(readFileSync(new URL('../public/'+file.url,import.meta.url)),spec,file);
  return new Portrait(spec,[...get(spec.full),...get(spec.street)],new THREE.Texture(),new THREE.Texture());
}

function walker(id:number):Resident{
  return {x:id*2,y:1,z:1,id,heading:.63,gesture:'idle',speed:.89,look:.41,stride:2.36,build:1,
    height:1.72,time:.82,phase:.7,attention:0,purpose:'traveller',route:[{x:1,z:2},{x:1,z:4}],
    occupation:1,station:null,deck:false,partner:null,model:0,palette:0,lod:0,next:1,wait:0,
    pace:1,stuck:0,watch:null,direction:1,detour:null,retry:0,greeted:false};
}

test('loads belong to selected errands, including their stops',()=>{
  const r=walker(7);
  assert.equal(cargoFor(r),'figs');
  assert.equal(cargoFor({...r,purpose:'shopper',occupation:3}),'bread');
  assert.equal(cargoFor({...r,purpose:'shopper',occupation:0}),'figs');
  assert.equal(cargoFor({...r,occupation:5}),'bread');
  assert.equal(cargoFor({...r,deck:true}),null);
  assert.equal(cargoFor({...r,route:r.route.slice(1)}),null);
  assert.equal(cargoFor({...r,partner:0}),null);
  assert.equal(cargoFor({...r,purpose:'vendor'}),null);
  assert.equal(cargoFor({...r,purpose:'shore'}),null);
  r.wait=3;r.speed=0;r.gesture='greet';
  assert.equal(cargoFor(r),'figs');
});

// Check the rendered skin against actual triangles. A fingertip vertex
// within the tolerance is sufficient evidence of contact for each hand.
function touch(surface:THREE.BufferGeometry,points:THREE.Vector3[],matrix:THREE.Matrix4,limit:number){
  const pos=surface.getAttribute('position'),index=surface.index!.array;
  const tri=new THREE.Triangle(),hit=new THREE.Vector3(),world=new THREE.Vector3();
  for(const point of points)for(let i=0;i<index.length;i+=3){
    tri.a.fromBufferAttribute(pos,index[i]);
    if(Math.abs(tri.a.x-point.x)>.45)continue;
    tri.b.fromBufferAttribute(pos,index[i+1]);tri.c.fromBufferAttribute(pos,index[i+2]);
    tri.closestPointToPoint(point,hit);
    if(hit.distanceToSquared(point)>.01)continue;
    if(hit.applyMatrix4(matrix).distanceTo(world.copy(point).applyMatrix4(matrix))<limit)return true;
  }
  return false;
}

test('two hands meet the basket through four LODs and the walking and greeting poses',()=>{
  const shapes=([0,1,2] as const).map(l=>[cargoGeometry('bread',l),cargoGeometry('figs',l)]);
  for(const [k,pair] of shapes.entries())for(const shape of pair){
    assert.ok(shape.index!.count/3<[18000,1800,700][k]);
    assert.ok(shape.boundingSphere!.radius<1.5);
    for(const a of Object.values(shape.attributes))assert.ok(a.array.every(Number.isFinite));
  }
  for(const spec of PORTRAITS){
    const model=load(spec),actor=new PortraitActor(model,2);
    const r=walker(1),matrix=new THREE.Matrix4();
    assert.equal(gripBasket(actor,matrix),false);
    for(const [lod,distance] of [3,7,12,27].entries()){
      r.lod=Math.max(0,lod-1);r.stride=1.21*lod;
      r.speed=lod%2?.89:0;r.gesture=lod%2?'idle':'greet';r.attention=3;
      r.build=lod%2?.91:1.08;r.heading=lod-.4;
      actor.update(r,1,distance);
      assert.equal(actor.lod,lod);
      const foot=actor.bones[8].quaternion.clone(),head=actor.bones[5].quaternion.clone();
      assert.ok(gripBasket(actor,matrix));
      assert.ok(foot.equals(actor.bones[8].quaternion)&&head.equals(actor.bones[5].quaternion));
      actor.root.updateMatrixWorld(true);actor.skeleton.update();
      const body=actor.meshes[0],skin=body.geometry.getAttribute('skinIndex');
      const intoBasket=matrix.clone().invert().multiply(body.matrixWorld);
      const hands:THREE.Vector3[][]=[[],[]],v=new THREE.Vector3();
      for(let i=0;i<skin.count;i++){
        body.getVertexPosition(i,v).applyMatrix4(intoBasket);
        if(Math.abs(v.z)>1.1||Math.abs(v.x)>1.15||Math.abs(v.y)>.82)continue;
        const j=skin.getX(i);
        assert.ok((j>=13&&j<=16)||(j>=25&&j<=28),spec.id+' torso intersects load');
        const t=THREE.MathUtils.clamp(v.y+.5,0,1);
        const inset=Math.hypot(v.x,v.z)-(.708+.255*t*(1.68-.68*t));
        assert.ok(Math.max(inset,Math.abs(v.y)-.5)>-.04,spec.id+' deep penetration');
        if((j>=14&&j<=16||j>=26)&&inset<.10)hands[j<20?0:1].push(v.clone());
      }
      for(const hand of hands){
        hand.sort((a,b)=>Math.abs(a.x)-Math.abs(b.x));
        for(const g of shapes[[0,1,1,2][lod]]){
          assert.ok(touch(g,hand,matrix,[.001,.003,.004,.008][lod]),spec.id+' gap at LOD '+lod);
        }
      }
    }
    actor.dispose();model.dispose();
  }
  for(const shape of shapes.flat())shape.dispose();
});

test('reordering, occlusion and pooling preserve instance ownership and clear stale loads',()=>{
  const group=new Portage(),model=load(PORTRAITS[0]);
  const roster=Array.from({length:18},(_,i)=>walker(i));
  const active=new Map(roster.map(r=>[r.id,{actor:new PortraitActor(model,0),visible:true}]));
  const ids=()=>{
    const mesh=group.root.children.find(o=>o.visible) as THREE.InstancedMesh;
    const a=new THREE.Matrix4();
    return Array.from({length:mesh.count},(_,i)=>{
      mesh.getMatrixAt(i,a);
      return Math.round(a.elements[12]/2);
    });
  };
  for(const r of roster)active.get(r.id)!.actor.update(r,1,3);
  group.update({near:roster,tier:'ultra',limit:18},active);
  const order=ids();
  assert.equal(group.counts().calls,1);
  group.update({near:roster.reverse(),tier:'ultra',limit:18},active);
  assert.deepEqual(ids(),order);
  for(let i=0;i<18;i++){
    const near=roster.filter(r=>(i*11+r.id*13)%17>i%6);
    for(const r of near)active.get(r.id)!.visible=(r.id+i)%5!==1;
    group.update({near,tier:'light',limit:18},active);
    const expected=near.filter(r=>active.get(r.id)!.visible).map(r=>r.id);
    assert.equal(group.counts().loads,expected.length);
    assert.deepEqual(new Set(ids()),new Set(expected));
    assert.ok(group.counts().triangles<=expected.length*1800);
  }
  group.update({near:[],tier:'ultra',limit:18},active);
  assert.deepEqual(group.counts(),{calls:0,loads:0,triangles:0});
  group.dispose();assert.equal(group.root.children.length,0);
  for(const {actor} of active.values())actor.dispose();
  model.dispose();
});
