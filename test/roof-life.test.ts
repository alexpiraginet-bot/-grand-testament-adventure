import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {test} from 'node:test';
import * as THREE from 'three/webgpu';
import {homes,maps,terrain} from '../tools/quarter/fixture.ts';
import {localPoint} from '../src/dwelling-plan.ts';
import {dwellingShell} from '../src/dwelling-shell.ts';
import {GalileeField} from '../src/galilee-field.ts';
import {galileeRoads} from '../src/galilee-roads.ts';
import {galileeTowns} from '../src/galilee-towns.ts';
import {roofLife} from '../src/roof-life.ts';
import {buildRoofArt} from '../src/roof-life-art.ts';
import {roofBounds,roofLayout} from '../src/roof-life-layout.ts';
import {Terrain} from '../src/terrain.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {buildingPoint} from '../src/world-layout.ts';

const field=new Terrain(terrain.meta,Int16Array.from(terrain.h,v=>Math.round(v*100)));
field.extend(new GalileeField(readFileSync(new URL('../public/world/galilee-r17.bin',import.meta.url)),field));
const towns=galileeTowns(field,galileeRoads(field),homes.length);
const all=[...homes,...towns.flatMap(t=>t.homes)];

test('terrace uses are stable per house and fit on the slabs, clear of coping and court',()=>{
  const layout=roofLayout(all),prior=new Map<number,{x:number;w:number}>();
  const byId=new Map(all.map(h=>[h.id,h]));
  assert.deepEqual(roofLayout([...all].reverse()).sort((a,b)=>a.home-b.home),layout);
  for(const district of [homes,...towns.map(t=>t.homes)]){
    const dressing=roofLayout(district),ratio=new Set(dressing.map(u=>u.home)).size/district.length;
    assert.ok(ratio>.3&&ratio<.55);
    assert.deepEqual(new Set(dressing.map(u=>u.kind)),new Set(Object.keys(roofBounds)));
  }
  for(const p of layout){
    const h=byId.get(p.home)!,roof=h.roofs[p.roof],local=localPoint(h.plan,p.x,p.z);
    const c=Math.abs(Math.cos(p.rot-h.plan.rot)),s=Math.abs(Math.sin(p.rot-h.plan.rot));
    const [w,d]=roofBounds[p.kind],ex=c*w*p.sx+s*d*p.sz,ez=s*w*p.sx+c*d*p.sz;
    assert.equal(p.y,h.plan.y+roof.top);
    assert.ok(Math.abs(local.x-roof.x)+ex<roof.w/2-(p.roof?.14:.40));
    assert.ok(local.z-ez>roof.z-roof.d/2+(p.roof?.31:.42));
    assert.ok(local.z+ez<roof.z+roof.d/2-(p.roof?.5:.15));
    const other=prior.get(p.home);
    if(other)assert.ok(Math.abs(other.x-local.x)>other.w+ex+.17);
    prior.set(p.home,{x:local.x,w:ex});
  }
});

test('both terrace tiers fit the placement envelope even in gusts, and the cloth returns to its rest phase',()=>{
  for(const mobile of [false,true])for(const {title,geometry:g,uses,wind} of buildRoofArt(mobile)){
    const attr=g.getAttribute('position');
    for(const a of Object.values(g.attributes))assert.ok(a.array.every(Number.isFinite),title);
    assert.ok(g.getIndex()!.array.every(i=>i<attr.count));
    const original=attr.array.slice();
    wind?.(0);
    const first=attr.array.slice();
    for(const t of [.2,.8,1.2,1.9,2.7,4.6,7.4,15.1,31,64,678]){
      wind?.(t);
      const box=new THREE.Box3().setFromBufferAttribute(attr as THREE.BufferAttribute);
      assert.ok(box.min.y>-.02&&box.max.y<2.25,title);
      for(const k of uses){
        const [w,d]=roofBounds[k];
        assert.ok(box.min.x>=-w&&box.max.x<=w&&box.min.z>=-d&&box.max.z<=d,title);
      }
    }
    if(wind){
      let moving=0;
      for(let i=0;i<attr.count;i++){
        if(attr.getZ(i)===original[i*3+2])continue;
        moving++;
        if(uses.includes('linen'))assert.ok(original[i*3+2]>.91);
        else assert.ok(original[i*3+1]<1.8);
      }
      assert.ok(moving>0&&moving<attr.count,title);
      wind(0);assert.deepEqual(attr.array,first,title);
    }
    g.dispose();
  }
});

test('aerial and street meshes agree on the clay slabs and leave the middle of every courtyard open',()=>{
  for(const style of ['court','portico','twin']){
    const h=all.find(a=>a.style===style&&a.steps.length>=4)!,b=h.plan;
    const shell=dwellingShell([h],new VillagePhysics(field,[h],[]),maps,false);
    const probe=(x:number,z:number,expected:number)=>{
      const p=buildingPoint(b,x,z);
      const ray=new THREE.Raycaster(new THREE.Vector3(p.x,b.y+10,p.z),new THREE.Vector3(0,-1,0));
      const objects:THREE.Mesh[]=[];
      shell.group.traverseVisible(m=>{if(m instanceof THREE.Mesh)objects.push(m);});
      const [first]=ray.intersectObjects(objects,false);
      assert.ok(first&&Math.abs(first.point.y-b.y-expected)<.001,style+' '+expected);
    };
    for(const offset of [90,0,90]){
      shell.sync({x:b.x+offset,z:b.z});shell.group.updateMatrixWorld(true);
      assert.equal(shell.stats.highDetail,offset?0:1);
      probe(0,(h.partition+b.d/2)/2,0);
      for(const slab of h.roofs)probe(slab.x,slab.z,slab.top);
      const last=h.steps.at(-1)!,run=h.steps.length*last.d;
      probe(h.gate.x,b.d/2+run-.01,offset?last.top*(1-.01/run):last.top);
    }
  }
});

test('the terrace pool stays bounded in all towns and releases only its own resources',()=>{
  let sharedDisposals=0;
  const disposed=()=>{sharedDisposals++;};
  maps.earth.map.addEventListener('dispose',disposed);
  for(const mobile of [false,true]){
    const roofs=roofLife(all,maps,mobile),{group,stats}=roofs;
    assert.ok(stats.batches<=12&&stats.bufferBytes<750000);
    const meshes=group.children as THREE.InstancedMesh[];
    let released=0;
    for(const m of meshes)m.geometry.addEventListener('dispose',()=>{released++;});
    for(const [i,h] of all.entries()){
      roofs.update(h.plan,i*.07);
      assert.ok(stats.near+stats.far<stats.placements/3);
      assert.ok(stats.triangles<(mobile?36000:96000));
      let triangles=0;
      for(const m of meshes){
        assert.equal(m.visible,m.count>0);
        assert.ok(m.count<=m.instanceMatrix.count);
        triangles+=m.count*m.geometry.index!.count/3;
      }
      assert.equal(stats.triangles,triangles);
    }
    roofs.update({x:14900,z:14800},68);
    assert.equal(stats.drawn,0);
    roofs.update(all[5].plan,69);
    assert.ok(stats.near>0&&stats.far>0);
    const updates=stats.updates;
    roofs.update(all[5].plan,70);
    assert.equal(stats.updates,updates);
    roofs.dispose();roofs.dispose();
    assert.equal(released,stats.batches);
    assert.equal(group.children.length,0);
    assert.equal(sharedDisposals,0);
  }
  maps.earth.map.removeEventListener('dispose',disposed);
});

test('the distant district retains unit normals and fits within six KiB of buffers per dwelling',()=>{
  const shell=dwellingShell(all,new VillagePhysics(field,all,[]),maps,true);
  assert.ok(shell.stats.bufferBytes<all.length*6144);
  const n=new THREE.Vector3();
  for(const entry of shell.group.children){
    if(!entry.name.startsWith('Quarteirões distantes'))continue;
    const geometry=(entry as THREE.Mesh).geometry,normal=geometry.getAttribute('normal');
    for(let i=0;i<normal.count;i++){
      n.fromBufferAttribute(normal,i);
      assert.ok(Math.abs(n.lengthSq()-1)<.016);
    }
  }
});

test('a shelter and its frame transition together without oscillating at the tier boundary',()=>{
  const plan=roofLayout(homes);
  const p=plan.find(a=>a.kind==='linen'&&plan.filter(b=>a.home===b.home).length===1)!;
  const roofs=roofLife([homes[p.home]],maps,false);
  for(const [i,[distance,close,far]] of [[45,0,1],[41,1,0],[45,1,0],[51,0,1],[45,0,1],[550,0,0]].entries()){
    roofs.update({x:p.x+distance,z:p.z},i);
    assert.equal(roofs.stats.near,close);
    assert.equal(roofs.stats.far,far);
    assert.equal(roofs.stats.instances,close*2+far);
  }
  roofs.dispose();
});
