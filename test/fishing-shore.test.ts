import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import type {HouseMaps} from '../src/facade-materials.ts';
import {fishingShore} from '../src/fishing-shore.ts';
import {decodeHeights,Terrain} from '../src/terrain.ts';
import {renderedGroundHeight} from '../src/village-house-placement.ts';
import {distanceToSegment,missionRoutes,settlementLayout} from '../src/world-layout.ts';

const read=(name:string)=>JSON.parse(readFileSync(new URL('../public/world/'+name+'.json',import.meta.url),'utf8'));
const terrain=new Terrain(read('cafarnaum'),decodeHeights(read('cafarnaum-heights')));
const routes=missionRoutes(terrain);
const obstacles=settlementLayout(terrain,routes).map(({x,z,w,d,rot})=>({x,z,hx:w/2,hz:d/2,rot}));
const options={routes,obstacles,trees:[],doors:[],low:false,ultra:true};
const points=terrain.meta.points;

// Each plate and each piece of wrack is a separate indexed island in a
// merged mesh. An aggregate bounding box cannot catch one hovering piece.
function checkIslands(g:THREE.BufferGeometry){
  const p=g.attributes.position,idx=g.index!.array;
  const parent=Int32Array.from({length:p.count},(_,i)=>i);
  const root=(i:number)=>{
    while(parent[i]!==i){parent[i]=parent[parent[i]];i=parent[i];}
    return i;
  };
  for(let i=0;i<idx.length;i+=3){
    parent[root(idx[i+1])]=root(idx[i]);
    parent[root(idx[i+2])]=root(idx[i]);
  }
  const minima=new Map<number,number>();
  for(let i=0;i<p.count;i++){
    const h=p.getY(i)-renderedGroundHeight(terrain,p.getX(i),p.getZ(i));
    const key=root(i);
    minima.set(key,Math.min(minima.get(key)??Infinity,h));
  }
  for(const low of minima.values())assert.ok(low<-.001);
  return minima.size;
}

test('shore batches respect the measured triangles, body clearance and both mission routes',()=>{
  const before=terrain.h.slice();
  const bank=fishingShore(terrain,{} as HouseMaps,options);
  const stats=bank.stats;
  assert.deepEqual([stats.trays,stats.coils,stats.nets],[3,2,1]);
  assert.ok(stats.clumps>100&&stats.plates>250&&stats.canes>140);
  let plates=0,wrack=0;
  for(const item of bank.group.children){
    const {geometry,material,castShadow,receiveShadow}=item as THREE.Mesh<THREE.BufferGeometry,THREE.Material>;
    const pos=geometry.attributes.position;
    const soft=material.name==='Juncos da margem';
    const mask=material.transparent;
    const idx=geometry.index!;
    assert.ok(idx.count>0&&idx.count%3===0);
    assert.ok(geometry.boundingSphere&&Number.isFinite(geometry.boundingSphere.radius));
    if(item.name==='Lajes da praia')plates+=checkIslands(geometry);
    if(item.name==='Canas trazidas pelo lago')wrack+=checkIslands(geometry);
    if(!mask)assert.ok(castShadow&&receiveShadow);
    let min=1,clearance=1000,highest=0;
    for(let i=0;i<pos.count;i++){
      const x=pos.getX(i),z=pos.getZ(i),y=pos.getY(i);
      const height=y-renderedGroundHeight(terrain,x,z);
      min=Math.min(min,height);highest=Math.max(highest,height);
      for(const route of routes)clearance=Math.min(clearance,distanceToSegment(x,z,route)-route.r);
      if(soft&&height<0)assert.equal(geometry.attributes.flex.getX(i),0);
    }
    assert.ok(clearance>.24,item.name);
    if(mask)assert.ok(min>.001&&highest<.003);
    else{
      assert.ok(min<0&&min>-.044,item.name);
      assert.ok(highest<(soft?1.82:.16),item.name);
    }
  }
  assert.equal(plates,stats.plates);
  assert.ok(wrack>=stats.canes+stats.shells);
  assert.deepEqual(terrain.h,before);
  bank.dispose();
});

test('shore density scales without moving any gear, visibility and memory are bounded',()=>{
  let previous=0;
  for(const [low,ultra] of [[true,true],[false,false],[false,true]]){
    const map=new THREE.Texture();
    let disposed=0;
    map.addEventListener('dispose',()=>disposed++);
    const s=fishingShore(terrain,{wood:{map},paving:{map}} as HouseMaps,{...options,low,ultra});
    assert.deepEqual([s.stats.trays,s.stats.nets,s.stats.coils],[3,1,2]);
    assert.ok(low?s.stats.shells===0:s.stats.shells>100);
    assert.ok(s.stats.totalTriangles>previous);
    previous=s.stats.totalTriangles;
    s.update(...points.start);
    assert.equal(s.stats.draws,0);
    for(const [x,z] of [points.simao,points.barco_margem]){
      s.update(x,z,1);
      assert.equal(s.stats.draws,5);
      assert.ok(s.stats.triangles<(low?18_000:ultra?55_000:42_000));
      assert.equal(s.stats.triangles,s.group.children.filter(o=>o.visible)
        .reduce((n,o)=>n+(o as THREE.Mesh).geometry.index!.count/3,0));
    }
    s.update(...points.beach);
    assert.equal(s.stats.triangles,0);
    s.dispose();s.dispose();s.update(...points.simao,1);
    assert.equal(s.group.children.length,0);
    assert.equal(s.stats.draws,0);
    assert.equal(disposed,0);
    map.dispose();
  }
});

test('a future door, tree or obstacle can veto the nearest tackle without changing the story',()=>{
  const s=fishingShore(terrain,{} as HouseMaps,{...options,low:true,
    obstacles:[...obstacles,{x:-363.12,z:533.85,hx:1.42,hz:1.25,rot:1.5}],
    doors:[{x:-205.1,z:439.3,hx:1,hz:1,rot:.3}],
    trees:[{x:-365.51,z:526.56,r:.43}],
  });
  assert.deepEqual([s.stats.trays,s.stats.coils,s.stats.nets],[0,0,0]);
  s.dispose();
});

test('the approach and invitation shots see each participant over the banks',()=>{
  const s=fishingShore(terrain,{} as HouseMaps,options);
  // Gameplay and dialogue camera samples from the two 16:9 calls.
  const scenes=[
    {at:points.simao,eyes:[[-197.365,1.996,430.138],[-202.004,1.68,427.734]],
      people:[[-201.613,432.318],[-205.865,435.193],[-207.154,432.207]]},
    {at:points.barco_margem,eyes:[[-358.46,2.098,529.267],[-363.51,1.755,526.742]],
      people:[[-363.095,530.412],[-366.343,529.89],[-364.715,531.882]]},
  ];
  const ray=new THREE.Raycaster();
  for(const {at,eyes,people} of scenes){
    s.update(...at);
    s.group.updateMatrixWorld(true);
    const nearby=s.group.children.filter(o=>o.visible);
    for(const [ex,ey,ez] of eyes)for(const [x,z] of people)for(const h of [.09,.92,1.57]){
      const eye=new THREE.Vector3(ex,ey,ez);
      const toward=new THREE.Vector3(x,renderedGroundHeight(terrain,x,z)+h,z).sub(eye);
      ray.far=toward.length();ray.set(eye,toward.normalize());
      assert.equal(ray.intersectObjects(nearby,false).length,0);
    }
  }
  s.dispose();
});
