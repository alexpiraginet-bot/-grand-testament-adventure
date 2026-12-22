import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync,readdirSync} from 'node:fs';
import {createHash} from 'node:crypto';
import type {BufferGeometry,InstancedMesh} from 'three/webgpu';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {insideObstacle,distanceToSegment,missionRoutes,settlementLayout} from '../src/world-layout.ts';
import {districts,districtStreets} from '../src/districts.ts';
import {renderedGroundHeight} from '../src/village-house-placement.ts';
import {encodedImageSize} from '../src/asset-loading.ts';
import {textures} from '../src/grove-textures.ts';
import {treeMeshes,smallPlant} from '../src/grove-shapes.ts';
import {plantVillage} from '../src/grove-layout.ts';
import {grove} from '../src/grove.ts';
import {RUNTIME_MODELS,STARTUP_MODELS} from '../src/runtime-models.ts';

const file=(path:string)=>new URL('../public/'+path,import.meta.url);
const read=(path:string)=>JSON.parse(readFileSync(file(path),'utf8'));
const t=new Terrain(read('world/cafarnaum.json'),decodeHeights(read('world/cafarnaum-heights.json')));
const routes=missionRoutes(t);
const lots=districts(t,settlementLayout(t,routes),routes);
const buildings=lots.map(b=>({...b,hx:b.w/2+.04,hz:b.d/2+.04}));

test('all five retired scenery models stay off the startup path',()=>{
  assert.deepEqual(RUNTIME_MODELS.filter(id=>!STARTUP_MODELS.includes(id)).sort(),
    ['arbusto-seco','arvore-espinhosa','junco','oliveira-a','oliveira-b']);
  assert.ok(STARTUP_MODELS.includes('heroi'));
});

test('grove textures have pinned checksums, sizes, local resolution pairs and identified bark scans',()=>{
  const catalog=read('grove/SOURCES.json');
  assert.equal(catalog.scanLicense,'CC0-1.0');
  assert.equal(catalog.scans.length,2);
  for(const scan of catalog.scans){
    assert.ok(scan.authors.length>0);
    assert.match(scan.url,/^https:\/\/polyhaven\.com\/a\//);
    assert.deepEqual(scan.source.map((s:{layer:string})=>s.layer),['Diffuse','nor_gl']);
  }
  assert.deepEqual(readdirSync(file('grove')).filter(f=>f.endsWith('.webp')).sort(),textures.map(s=>s[2]).sort());
  const totals=[0,0];
  for(const [i,[key,width,name]] of textures.entries()){
    const image=catalog.artifacts[i];
    assert.deepEqual([image.key,image.width,image.file],[key,width,name]);
    const data=readFileSync(file('grove/'+name)),dim=encodedImageSize(data);
    assert.equal(dim?.width,width);assert.equal(dim?.height,image.height);
    assert.equal(image.height,width*(key.startsWith('palm')?2:1));
    assert.equal(data.length,image.bytes);
    assert.equal(createHash('sha256').update(data).digest('hex'),image.sha256);
    if(i%2){assert.equal(textures[i-1][0],key);assert.equal(textures[i-1][1]*2,width);}
    totals[i%2]+=data.length;
  }
  assert.ok(totals[0]<700000&&totals[1]<2000000);
});

function inspect(mesh:BufferGeometry,leaf:boolean){
  const {normal,position,uv,sway}=mesh.attributes;
  assert.ok(position.count>0);
  for(const a of Object.values(mesh.attributes)){
    assert.equal(position.count,a.count);assert.ok(a.array.every(Number.isFinite));
  }
  for(let i=0;i<normal.count;i++){
    assert.ok(Math.abs(Math.hypot(normal.getX(i),normal.getY(i),normal.getZ(i))-1)<.001);
  }
  if(leaf)assert.ok(uv.array.every(n=>n>=0&&n<=1));
  else assert.ok(sway.array.every(n=>n===0));
  const index=mesh.getIndex()!;
  assert.ok(index.array.every(n=>n<position.count));
  return index.count/3;
}

test('tree silhouettes have grounded roots, bent sprays, finite normals and cheaper distant tiers',()=>{
  for(const name of ['olive','wild','palm'] as const){
    const counts=[];
    for(const tier of ['detail','lane','ridge'] as const){
      const {bark,leaves}=treeMeshes(name,tier);
      counts.push(inspect(bark,false)+inspect(leaves,true));
      assert.ok(bark.boundingBox!.min.y<-.2);
      assert.ok(leaves.boundingBox!.max.y>3);
      if(tier==='detail')assert.ok(leaves.attributes.sway.array.some(n=>n>.008));
    }
    assert.ok(counts[0]<8000&&counts[1]<counts[0]/3&&counts[2]<counts[1]/3);
  }
  for(const name of ['grass','reed','herb','bush'] as const){
    const detail=smallPlant(name,'detail'),lane=smallPlant(name,'lane');
    assert.ok(inspect(detail,true)>inspect(lane,true));
    assert.ok(detail.boundingBox!.min.y<0);
  }
});

test('quality settings keep the same trunk collisions clear of buildings, mission and settlement streets',()=>{
  const heights=t.h.slice();
  const high=plantVillage(t,routes,buildings,false),low=plantVillage(t,routes,buildings,true);
  assert.deepEqual(high.treeSpots,low.treeSpots);assert.deepEqual(high.trunks,low.trunks);
  assert.equal(high.trunks.length,high.treeSpots.length);
  assert.ok(high.groups.grass.length>low.groups.grass.length);
  assert.ok(high.groups.palm.length>30&&high.groups.olive.length>500);
  const streets=[...routes,...districtStreets];
  for(const p of high.treeSpots){
    assert.equal(p.y,renderedGroundHeight(t,p.x,p.z));
    assert.ok(high.treeBlocked(p.x,p.z)&&low.treeBlocked(p.x+p.r+.2,p.z,.26));
    assert.equal(high.rockSite(p.x,p.z),false);
    assert.ok(!high.treeBlocked(p.x+p.r+.3,p.z,.26));
    for(const street of streets)assert.ok(distanceToSegment(p.x,p.z,street)>street.r+p.r);
    for(const b of buildings)if(Math.abs(b.x-p.x)<16&&Math.abs(b.z-p.z)<16)
      assert.ok(!insideObstacle(p.x,p.z,b,p.r+.5));
  }
  for(const b of buildings)assert.equal(high.rockSite(b.x,b.z),false);
  for(const reed of high.groups.reed)assert.ok(reed.y>=-.19&&reed.y<=.36);
  assert.deepEqual(t.h,heights);
});

test('instanced tiers stay disjoint and within capacity when walking and teleporting across the map',async()=>{
  const scene=grove(t,routes,buildings,true);
  await scene.ready;
  const trees=scene.pools.slice(0,3);
  assert.equal(scene.counts.trees,scene.treeSpots.length);
  assert.ok(trees.reduce((n,p)=>n+(p.children[0] as InstancedMesh).instanceMatrix.count,0)<scene.treeSpots.length);
  const poses=[[-9,35],[-7,38],[-5,41],[-90,19],[-93,19],[-12,335],[400,400],[-603,-135],[0,0]];
  for(const [x,z] of poses){
    const visible=new Set<string>();
    for(const pool of scene.pools){
      pool.userData.update(x,z);
      const draws=pool.children as InstancedMesh[];
      const seen=new Set<string>();
      for(let j=0;j<draws.length;j++){
        const m=draws[j];
        assert.ok(m.count<=m.instanceMatrix.count);
        assert.equal(m.count>0,m.visible);
        if(trees.includes(pool)&&j%2){
          assert.equal(m.instanceMatrix,draws[j-1].instanceMatrix);
          assert.equal(m.count,draws[j-1].count);
          continue;
        }
        const a=m.instanceMatrix.array;
        for(let i=0;i<m.count*16;i+=16){
          const key=a[i+12]+','+a[i+14];
          assert.ok(!seen.has(key));seen.add(key);
          assert.ok(a[i+5]>0&&a[i+15]===1);
          if(trees.includes(pool))visible.add(key);
        }
      }
    }
    for(const p of scene.treeSpots){
      const key=Math.fround(p.x)+','+Math.fround(p.z),d=Math.hypot(p.x-x,p.z-z);
      if(d<350)assert.ok(visible.has(key));
      if(d>351.51)assert.ok(!visible.has(key));
    }
  }
});
