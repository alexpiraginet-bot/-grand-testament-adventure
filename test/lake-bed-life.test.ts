import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {lakeBedLife} from '../src/lake-bed-life.ts';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {GalileeField} from '../src/galilee-field.ts';
import {renderedGroundHeight} from '../src/village-house-placement.ts';

const read=(name:string)=>JSON.parse(readFileSync(new URL('../public/world/'+name+'.json',import.meta.url),'utf8'));
const terrain=new Terrain(read('cafarnaum'),decodeHeights(read('cafarnaum-heights')));
terrain.extend(new GalileeField(readFileSync(new URL('../public/world/galilee-r17.bin',import.meta.url)),terrain));
const floor=(x:number,z:number)=>renderedGroundHeight(terrain,x,z);
const textures=()=>({map:new THREE.Texture(),normalMap:new THREE.Texture(),roughnessMap:new THREE.Texture()});
const maps={stone:textures(),earth:textures(),reed:textures(),wood:textures(),paving:textures()};
type Bed=ReturnType<typeof lakeBedLife>;
const meshes=(a:Bed)=>a.group.children as THREE.InstancedMesh<THREE.BufferGeometry,THREE.MeshStandardNodeMaterial>[];

function contents(bed:Bed,x:number,z:number,range=30){
  const bodies=new Map<string,number[]>(),matrix=new THREE.Matrix4(),color=new THREE.Color();
  for(const m of meshes(bed))for(let i=0;i<m.count;i++){
    m.getMatrixAt(i,matrix);
    const [u,,v]=matrix.elements.slice(12);
    if((x-u)**2+(z-v)**2>range*range)continue;
    const key=m.name+'/'+u+'/'+v;
    assert.ok(!bodies.has(key));
    if(m.instanceColor)m.getColorAt(i,color);
    bodies.set(key,[...matrix.elements,...(m.instanceColor?color.toArray():[])]);
  }
  return bodies;
}

test('a dive follows measured slopes, including outside the town, and stays clear of swimmers',()=>{
  for(const mobile of [true,false]){
    const bed=lakeBedLife(floor,maps,mobile),matrix=new THREE.Matrix4(),point=new THREE.Vector3();
    for(const [x,z] of [[-12,390],[-184,548],[-5,473],[400,1900]]){
      assert.ok(floor(x,z)<-2);
      bed.update({x,z},0,true);
      assert.equal(bed.stats.draws,5);
      for(const m of meshes(bed)){
        const p=m.geometry.attributes.position;
        const shadow=m.name.endsWith('contact'),sand=m.name.endsWith('sand');
        assert.ok(m.count>0&&m.count<=m.instanceMatrix.count);
        for(let i=0;i<m.count;i++){
          m.getMatrixAt(i,matrix);
          const [X,Y,Z]=matrix.elements.slice(12);
          assert.ok(Math.abs(Y-floor(X,Z)-(shadow?.0026:0))<.0002);
          assert.ok(Math.hypot(x-X,z-Z)<25);
          let high=-Infinity,low=Infinity;
          for(let j=0;j<p.count;j++){
            point.fromBufferAttribute(p,j).applyMatrix4(matrix);
            assert.ok(point.y<-.1);
            const height=point.y-floor(point.x,point.z);
            low=Math.min(low,height);high=Math.max(high,height);
          }
          if(shadow)assert.ok(low>-.003&&high<.008);
          else if(sand)assert.ok(low<.004&&high<.026);
          else assert.ok(low<-.001&&high>0&&high<=.38);
        }
      }
    }
    bed.dispose();
  }
});

test('art remains deterministic across tile churn, long journeys and both quality profiles',()=>{
  const a=lakeBedLife(floor,maps,false),b=lakeBedLife(floor,maps,true);
  const p={x:-12,z:401};
  for(const bed of [a,b])bed.update(p,1,true);
  assert.deepEqual(contents(a,p.x,p.z,7),contents(b,p.x,p.z,7));
  for(const bed of [a,b]){
    const first=contents(bed,p.x,p.z),close=contents(bed,p.x,p.z,6);
    bed.update({x:p.x+2,z:p.z+.3},2,true);
    assert.deepEqual(contents(bed,p.x,p.z,6),close);
    for(let i=0;i<64;i++){
      const x=p.x+1.5*i,z=p.z+i*1.2;
      bed.update({x,z},3+i,true);
      assert.ok(bed.stats.tiles<145&&bed.stats.draws===5);
      assert.equal(contents(bed,x,z).size,bed.stats.instances);
      const mobile=bed===b;
      assert.ok(bed.stats.triangles<(mobile?30000:85000));
      assert.ok(bed.stats.bufferBytes<(mobile?180000:280000));
    }
    bed.update({x:500,z:2200},140,true);
    bed.update(p,144,true);
    assert.deepEqual(contents(bed,p.x,p.z),first);
    bed.dispose();
  }
});

test('a still swimmer changes uniforms only, an inactive dive does no work and disposal leaves PBR maps alive',()=>{
  let reads=0,released=0,shared=0;
  const bed=lakeBedLife((x,z)=>{reads++;return floor(x,z);},maps,false);
  const p={x:-12,z:401},scene=new THREE.Scene();
  scene.add(bed.group);
  const mark=()=>{shared++;};
  for(const set of Object.values(maps))for(const map of Object.values(set))map.addEventListener('dispose',mark);
  for(const m of meshes(bed)){
    m.geometry.addEventListener('dispose',()=>{released++;});
    m.material.addEventListener('dispose',()=>{released++;});
    m.addEventListener('dispose',()=>{released++;});
    if(m.name.endsWith('contact'))m.material.map!.addEventListener('dispose',()=>{released++;});
    else{
      assert.equal(m.material.metalness,0);
      assert.ok(m.material.normalMap&&m.material.roughnessMap);
      assert.ok(m.material.positionNode||m.material.opacityNode);
    }
    const {index,attributes}=m.geometry;
    assert.ok(index&&index.array.every(i=>i<attributes.position.count));
    for(const a of Object.values(attributes))assert.ok(a.array.every(Number.isFinite));
    for(let j=0;j<attributes.normal.count;j++){
      const n=new THREE.Vector3().fromBufferAttribute(attributes.normal,j);
      assert.ok(Math.abs(n.length()-1)<1e-5);
    }
  }
  bed.update(p,0,false);
  assert.equal(reads,0);assert.equal(bed.group.visible,false);
  bed.update(p,1,true);
  const before=reads,snapshot={...bed.stats};
  assert.ok(before>0&&before<6500);
  const versions=()=>meshes(bed).map(m=>[m.instanceMatrix.version,m.instanceColor?.version]);
  const first=versions();
  for(let i=0;i<60;i++)bed.update(p,1+i/60,true);
  bed.update({x:999,z:999},2,false);
  assert.equal(bed.group.visible,false);
  assert.deepEqual({...bed.stats},snapshot);
  assert.equal(reads,before);assert.deepEqual(versions(),first);
  bed.update(p,3,true);assert.ok(bed.group.visible);assert.equal(reads,before);
  bed.dispose();bed.dispose();bed.update(p,4,true);
  assert.equal(scene.children.length,0);assert.equal(bed.group.children.length,0);
  assert.equal(released,16);assert.equal(shared,0);assert.equal(reads,before);
  for(const set of Object.values(maps))for(const map of Object.values(set))map.removeEventListener('dispose',mark);
});

test('dry land, uncertain readings, steep banks and ankle-deep water stay empty',()=>{
  for(const f of [()=>1,()=>-.4,()=>NaN,(x:number)=>-3+x*.62]){
    const bed=lakeBedLife(f,maps,true);
    bed.update({x:0,z:0},10,true);
    assert.equal(bed.stats.instances,0);assert.equal(bed.stats.draws,0);
    bed.dispose();
  }
});
