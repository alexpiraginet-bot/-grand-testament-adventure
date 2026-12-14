import {test} from 'node:test';
import assert from 'node:assert/strict';
import * as THREE from 'three/webgpu';
import {homes,maps,terrain} from '../tools/quarter/fixture.ts';
import {buildingPoint,missionRoutes} from '../src/world-layout.ts';
import {grove} from '../src/grove.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {dwellingShell} from '../src/dwelling-shell.ts';
import {Household,WORK_SECONDS} from '../src/household.ts';
import {furnishings} from '../src/village-furnishings.ts';
import {districtKit} from '../src/quarter-kit.ts';
import {hangingRug} from '../src/quarter-cloth.ts';

// Consume only the promised ranges. In the attribute path a culled object
// can go through several edits before the renderer next reads its buffers.
function mirror(mesh:THREE.InstancedMesh){
  const attr=mesh.instanceMatrix;
  assert.notEqual(attr.usage,THREE.DynamicDrawUsage,mesh.name);
  const old=attr.array.slice();
  let previous=attr.version;
  attr.clearUpdateRanges();
  return ()=>{
    if(!mesh.visible)return;
    if(attr.version!==previous){
      assert.equal(attr.updateRanges.length,1,mesh.name);
      const {start,count}=attr.updateRanges[0];
      assert.ok(start>=0&&count>0&&start+count<=old.length,mesh.name);
      old.set(attr.array.subarray(start,start+count),start);
      attr.clearUpdateRanges();previous=attr.version;
    }
    const n=mesh.count*16;
    assert.ok(n<=old.length,mesh.name);
    assert.deepEqual(old.subarray(0,n),attr.array.subarray(0,n),mesh.name);
  };
}

test('a culled grove retains all pending slot edits until its next draw',()=>{
  const obstacles=homes.map(({plan:p})=>({...p,hx:p.w/2+.04,hz:p.d/2+.04}));
  const scene=grove(terrain,missionRoutes(terrain),obstacles,true);
  const actors=new Map<THREE.InstancedBufferAttribute,THREE.InstancedMesh>();
  const move=(x:number,z:number)=>{for(const pool of scene.pools)pool.userData.update(x,z);};
  move(-9,35);
  for(const group of scene.pools)for(const m of group.children as THREE.InstancedMesh[])actors.set(m.instanceMatrix,m);
  const verify=[...actors.values()].map(mirror);
  for(let i=1;i<=80;i++){
    move(-9+i*2.5,35+4*Math.sin(i*.3));
    for(const a of actors.keys())assert.ok(a.updateRanges.length<=1);
    if(i%8===0)for(const flush of verify)flush();
  }
  move(700,-810);move(52,68);move(-9,35);
  for(const flush of verify)flush();
});

test('a swinging leaf uploads one matrix without invalidating the street or its tints',()=>{
  const physics=new VillagePhysics(terrain,homes,[]),shell=dwellingShell(homes,physics,maps,true);
  const h=homes[5],p=buildingPoint(h.plan,h.gate.x,h.plan.d/2+2);
  shell.sync(p);
  const far=shell.group.children.filter(o=>o.name.startsWith('Quarteirões distantes')) as THREE.Mesh[];
  assert.ok(far.some(o=>o.visible));
  const indices=far.map(o=>o.geometry.index!);
  for(const a of indices)assert.notEqual(a.usage,THREE.DynamicDrawUsage);
  const versions=indices.map(a=>a.version);
  const leaf=shell.group.getObjectByName('Folhas móveis') as THREE.InstancedMesh;
  const flush=mirror(leaf);
  const color=leaf.instanceColor!,v=color.version;
  assert.deepEqual(color.updateRanges,[{start:0,count:leaf.count*3}]);
  assert.equal(physics.toggle(h.id,p),'swing');
  for(let i=0;i<5;i++){
    physics.step(.04,p);shell.sync(p);
    assert.equal(leaf.instanceMatrix.updateRanges[0].count,16);
    assert.equal(color.version,v);
    flush();
  }
  assert.deepEqual(indices.map(a=>a.version),versions);
  physics.restore();shell.sync(p);flush();
});

test('a flickering flame leaves household ceramics alone while the mill, handle and oven animate',()=>{
  const physics=new VillagePhysics(terrain,homes,[]),life=new Household(physics);
  const rooms=furnishings(homes,life,maps,false);
  const get=(key:string)=>rooms.group.getObjectByName('Casa / '+key) as THREE.InstancedMesh;
  const all=rooms.group.children.filter(m=>m.name.startsWith('Casa / ')) as THREE.InstancedMesh[];
  const mill=homes.find(h=>h.fixtures.some(f=>f.kind==='mill'))!;
  const oven=homes.find(h=>h.fixtures.some(f=>f.kind==='oven'))!;
  const p=mill.plan;
  for(const h of homes)life.lamps.add(h.id);
  rooms.update(p,0);
  const checks=all.map(mirror);
  const versions=()=>all.map(m=>m.instanceMatrix.version);
  const initial=versions();
  rooms.update(p,0);
  assert.deepEqual(versions(),initial);
  assert.ok(get('flame').visible);
  rooms.update(p,.1);
  for(const [i,m] of all.entries())assert.equal(m.instanceMatrix.version,initial[i]+Number(m===get('flame')));
  for(const verify of checks)verify();
  const rotor=get('rotor').instanceMatrix,lever=get('lever').instanceMatrix;
  const a=rotor.version,b=lever.version;
  life.job={house:mill.id,kind:'mill',remaining:.55*WORK_SECONDS.mill};
  rooms.update(p,.4,{house:mill.id,axis:new THREE.Vector3(0,1,0)});
  assert.equal(rotor.version,a+1);assert.equal(lever.version,b+1);
  assert.equal(get('kernels').count,1);
  for(const verify of checks)verify();
  life.job={house:oven.id,kind:'oven',remaining:.6*WORK_SECONDS.oven};
  rooms.update(oven.plan,.5);
  assert.equal(get('kernels').count,0);assert.equal(get('embers').count,1);
  for(const verify of checks)verify();
  life.job=null;life.lamps.clear();
  rooms.update({x:4000,z:5000},.6);
  assert.ok(all.every(m=>!m.visible));
  for(let i=0;i<homes.length;i+=7){
    rooms.update(homes[i].plan,.7+i/90);
    if(i%21===0)for(const verify of checks)verify();
  }
  for(const verify of checks)verify();
});

test('cloth moves on its own clock while instance data stays unchanged',()=>{
  const group=new THREE.Group(),kit=districtKit(group,false);
  const {geometry,breeze}=hangingRug(0,true);
  const part=kit.register('Rug',geometry,new THREE.MeshStandardMaterial(),24,20,false,breeze);
  const p={x:1,y:2,z:3,rot:1};part.at(p);kit.update(p,0);
  const m=group.children[0] as THREE.InstancedMesh,a=m.instanceMatrix,b=m.instanceColor!;
  const pos=geometry.getAttribute('position') as THREE.BufferAttribute;
  for(const attr of [a,b,pos])assert.notEqual(attr.usage,THREE.DynamicDrawUsage);
  const before=[a.version,b.version,pos.version];
  kit.update(p,.012);assert.deepEqual([a.version,b.version,pos.version],before);
  kit.update(p,.030);assert.deepEqual([a.version,b.version,pos.version],[before[0],before[1],before[2]+1]);
});
