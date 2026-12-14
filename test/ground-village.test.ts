import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {buildingPoint,missionRoutes} from '../src/world-layout.ts';
import {createGroundSurface} from '../src/ground-surface.ts';
import {villageFloor,VILLAGE_FLOOR as area} from '../src/ground-village.ts';

const read=(key:string)=>JSON.parse(readFileSync(new URL('../public/world/'+key+'.json',import.meta.url),'utf8'));
const terrain=new Terrain(read('cafarnaum'),decodeHeights(read('cafarnaum-heights')));
const routes=missionRoutes(terrain);

function sample(map:THREE.DataTexture,x:number,z:number){
  const {width,height,data}=map.image;
  const i=Math.floor((x-area.x)*width/area.width),j=Math.floor((z-area.z)*height/area.depth);
  const k=2*(i+j*width);
  const pixels=data as Uint8Array;
  return {traffic:pixels[k],shelter:pixels[k+1]};
}

test('the compact terrain field covers the whole mission and leaves a neutral border on both profiles',()=>{
  for(const low of [true,false]){
    const {map,bindVillage}=villageFloor(routes,low);
    assert.equal(map.format,THREE.RGFormat);assert.equal(map.colorSpace,THREE.NoColorSpace);
    assert.ok(map.image.data!.byteLength<(low?3800000:8500000));
    for(const s of routes)for(let i=0;i<=40;i++){
      const k=i/40;
      const here=sample(map,s.ax+(s.bx-s.ax)*k,s.az+(s.bz-s.az)*k);
      assert.ok(here.traffic>225);assert.equal(here.shelter,0);
    }
    bindVillage([],[],[{x:area.x,z:11,r:1}]);
    assert.deepEqual(sample(map,area.x,11),{traffic:0,shelter:0});
    map.dispose();
  }
});

test('shelter follows oriented walls and roots while threshold wear follows the door',()=>{
  const {map,bindVillage}=villageFloor([],false);
  const wall={x:-276,z:-92,hx:3,hz:2.5,rot:1.16};
  const door={...buildingPoint(wall,.8,3.2),rot:wall.rot,hx:.86,hz:.65};
  const root={x:-314,z:70,r:.42};
  bindVillage([wall],[door],[root]);
  const at=(x:number,z:number)=>{
    const p=buildingPoint(wall,x,z);return sample(map,p.x,p.z);
  };
  assert.ok(at(0,2.49).shelter>at(0,3.1).shelter);
  assert.equal(at(0,4.19).shelter,0);
  assert.ok(at(.8,4.44).traffic>180);
  assert.ok(at(.8,4.44).traffic>at(-2.5,4.44).traffic);
  assert.ok(sample(map,root.x,root.z).shelter>120);
  assert.equal(sample(map,root.x+1.6,root.z).shelter,0);
  map.dispose();
});

test('the R16 ground uses one static field for paths and occlusion without introducing displacement',()=>{
  const maps={albedo:new THREE.Texture(),normal:new THREE.Texture(),roughness:new THREE.Texture(),
    dirtAlbedo:new THREE.Texture(),dirtNormalRoughness:new THREE.Texture(),
    sandAlbedo:new THREE.Texture(),sandNormalRoughness:new THREE.Texture()};
  const field=villageFloor(routes,true);
  const material=createGroundSurface(maps,routes,field.map);
  assert.equal(material.name,'ground-r16');
  assert.equal(material.positionNode,null);assert.equal(material.displacementMap,null);
  assert.ok(material.aoNode);
  const sampled=new Set<THREE.Texture>();
  for(const channel of [material.colorNode,material.normalNode,material.roughnessNode,material.aoNode]){
    channel!.traverse(node=>{
      const n=node as THREE.Node&{isTextureNode?:boolean;value:THREE.Texture};
      if(n.isTextureNode)sampled.add(n.value);
    });
  }
  assert.deepEqual(sampled,new Set([...Object.values(maps),field.map]));
  const diagnostics=material.userData.groundSurface;
  assert.equal(diagnostics.textureCount,sampled.size);
  assert.equal(diagnostics.staticField.bytes,field.map.image.data!.byteLength);
  material.dispose();field.map.dispose();
});
