import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {terrainHills,distantHills} from '../src/far-surface.ts';
import {createGroundSurface} from '../src/ground-surface.ts';
import {balanceHorizon} from '../src/harbor.ts';
import {VILLAGE_FLOOR,villageFloor} from '../src/ground-village.ts';
import {missionRoutes} from '../src/world-layout.ts';

const world=(name:string)=>JSON.parse(readFileSync(new URL('../public/world/'+name+'.json',import.meta.url),'utf8'));
const meta=world('cafarnaum');

function grid(n:number,size:number){
  const geometry=new THREE.PlaneGeometry(size,size,n-1,n-1);
  geometry.rotateX(-Math.PI/2);
  return geometry;
}
function farMesh(dm:Int16Array,size:number,n:number){
  const geometry=grid(n,size);
  for(let i=0;i<dm.length;i++)geometry.attributes.position.setY(i,dm[i]/10);
  return new THREE.Mesh(geometry,distantHills(geometry,new THREE.Color(0x6f6550)));
}

test('the horizon keeps all surveyed positions and the original underwater base colour',()=>{
  const dm=decodeHeights(world('far-heights')),before=dm.slice();
  const mesh=farMesh(dm,meta.far.size,meta.far.n);
  assert.ok(mesh.material instanceof THREE.MeshStandardMaterial&&mesh.material.vertexColors);
  assert.equal(mesh.material.displacementMap,null);
  const {position,color}=mesh.geometry.attributes,bed=new THREE.Color(0x6f6550);
  for(let i=0;i<dm.length;i++){
    assert.equal(position.getY(i),Math.fround(dm[i]/10));
    const sample=new THREE.Color().fromBufferAttribute(color,i);
    if(dm[i]<0)assert.deepEqual(sample.toArray(),bed.toArray().map(Math.fround));
    assert.ok(sample.toArray().every(x=>x>=0&&x<=1));
  }
  const src=position.array.slice();
  balanceHorizon(mesh);
  assert.equal(mesh.userData.harborHaze,true);
  assert.deepEqual(position.array,src);
  assert.deepEqual(dm,before);
  const map=mesh.material.map;
  assert.ok(map instanceof THREE.DataTexture);
  assert.equal(map.image.data?.byteLength,256*256*4);
  assert.equal(map.minFilter,THREE.LinearMipmapLinearFilter);
  let disposed=false;
  map.addEventListener('dispose',()=>{disposed=true;});
  mesh.geometry.dispose();mesh.material.dispose();
  assert.ok(disposed);
});

test('slope, aspect, concavity and elevation affect the horizon at matching sample positions',()=>{
  const center=(surface:(x:number,z:number)=>number)=>{
    const data=Int16Array.from({length:81},(_,i)=>Math.round(surface(i%9-4,Math.floor(i/9)-4)*10));
    const mesh=farMesh(data,800,9);
    const tint=new THREE.Color().fromBufferAttribute(mesh.geometry.attributes.color,40);
    mesh.geometry.dispose();mesh.material.dispose();return tint;
  };
  const north=center((x,z)=>220+13*z),south=center((x,z)=>220-13*z);
  const hollow=center(x=>220+11*x*x),ridge=center(x=>220-11*x*x);
  const steep=center(x=>220+42*x),level=center(()=>220);
  const raised=center(()=>840);
  const green=(c:THREE.Color)=>c.g/c.r;
  assert.ok(green(north)>green(south));
  assert.ok(green(hollow)>green(ridge));
  assert.ok(steep.b>level.b);
  assert.ok(raised.r<level.r);
  const cut=center(x=>x<0?-25:220);
  assert.deepEqual(cut.toArray(),level.toArray());
});

test('the local treatment reuses the PBR and soil field and excludes the shore and village',()=>{
  const terrain=new Terrain(meta,decodeHeights(world('cafarnaum-heights')));
  const source=terrain.h.slice();
  const maps={albedo:new THREE.Texture(),normal:new THREE.Texture(),roughness:new THREE.Texture(),
    dirtAlbedo:new THREE.Texture(),dirtNormalRoughness:new THREE.Texture(),
    sandAlbedo:new THREE.Texture(),sandNormalRoughness:new THREE.Texture()};
  const geometry=grid(terrain.n,terrain.size);
  const pos=geometry.attributes.position;
  for(let i=0;i<pos.count;i++)pos.setY(i,terrain.heightAt(pos.getX(i),pos.getZ(i)));
  const routes=missionRoutes(terrain),field=villageFloor(routes,true);
  const m=createGroundSurface(maps,routes,field.map);
  const samples=m.userData.groundSurface.textureSamples;
  terrainHills(geometry,m,maps.albedo);
  assert.equal(m.userData.groundSurface.textureSamples,samples+1);
  assert.equal(m.positionNode,null);assert.equal(m.displacementMap,null);
  const textures=new Set<THREE.Texture>();
  for(const slot of [m.colorNode,m.normalNode,m.roughnessNode,m.aoNode]){
    slot!.traverse(node=>{
      const tex=node as THREE.Node&{isTextureNode?:boolean;value:THREE.Texture};
      if(tex.isTextureNode)textures.add(tex.value);
    });
  }
  assert.deepEqual(textures,new Set([...Object.values(maps),field.map]));
  const {position,hillside}=geometry.attributes;
  assert.equal(hillside.array.byteLength,4*position.count);
  const v=VILLAGE_FLOOR;
  let accented=0;
  for(let i=0;i<position.count;i++){
    const x=position.getX(i),z=position.getZ(i),y=position.getY(i);
    assert.equal(y,Math.fround(terrain.heightAt(x,z)));
    if(y<=1.2||(x>=v.x&&x<=v.x+v.width&&z>=v.z&&z<=v.z+v.depth))assert.equal(hillside.getW(i),0);
    if(hillside.getW(i)>0)accented++;
  }
  assert.ok(accented>10000);
  assert.deepEqual(terrain.h,source);
  geometry.dispose();field.map.dispose();m.dispose();for(const map of Object.values(maps))map.dispose();
});
