import {test} from 'node:test';
import assert from 'node:assert/strict';
import {existsSync,readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {NodeIO} from '@gltf-transform/core';
import {ALL_EXTENSIONS} from '@gltf-transform/extensions';
import {settleRockIslands} from '../src/rock-grounding.ts';
import roster from '../src/data/tripo-assets.json' with {type:'json'};

test('a tilted stone acquires a broad base while its shape, UV seams and tangent frame survive',()=>{
  const stone=new THREE.BoxGeometry(2,.35,1.2).rotateZ(.49).rotateX(.23).translate(2,1.7,1.2);
  stone.computeTangents();
  const indices=stone.index!.array.slice(),uv=stone.attributes.uv.array.slice();
  const {position,normal,tangent}=stone.attributes;
  const get=(i:number)=>new THREE.Vector3().fromBufferAttribute(position,i);
  const prior=Array.from({length:position.count},(_,i)=>get(i));
  const result=settleRockIslands(stone,{orient:true});
  assert.equal(result.reoriented,1);
  assert.equal(stone.boundingBox!.min.y,0);
  assert.ok(stone.boundingBox!.max.y<.354);
  const base=new THREE.Box3();
  for(let i=0;i<position.count;i++){
    const p=get(i);if(p.y<.004)base.expandByPoint(p);
    for(let j=0;j<i;j++)assert.ok(Math.abs(p.distanceTo(get(j))-prior[i].distanceTo(prior[j]))<1e-5);
    const n=new THREE.Vector3().fromBufferAttribute(normal,i);
    const t=new THREE.Vector3().fromBufferAttribute(tangent,i);
    assert.ok(Math.abs(n.length()-1)<1e-5&&Math.abs(n.dot(t))<1e-5);
  }
  assert.ok(base.max.x-base.min.x>1.9&&base.max.z-base.min.z>1.1);
  assert.deepEqual(stone.index!.array,indices);assert.deepEqual(stone.attributes.uv.array,uv);
  const settled=position.array.slice();
  assert.equal(settleRockIslands(stone,{orient:true}).reoriented,0);
  assert.deepEqual(position.array,settled);
  stone.dispose();
});

const rockFile=new URL('../public/'+roster.assets['pedras-basalto'].file,import.meta.url);
test('the reviewed basalt GLB settles on five independent supports and loses its two high tips',{
  skip:!existsSync(rockFile)?'Licensed basalt cluster unavailable.':false,
},async()=>{
  const doc=await new NodeIO().registerExtensions(ALL_EXTENSIONS).readBinary(readFileSync(rockFile));
  const node=doc.getRoot().listNodes().find(o=>o.getMesh())!,p=node.getMesh()!.listPrimitives()[0];
  const mesh=new THREE.BufferGeometry();
  mesh.setAttribute('position',new THREE.Float32BufferAttribute(p.getAttribute('POSITION')!.getArray()!,3));
  mesh.setIndex(Array.from(p.getIndices()!.getArray()!));
  mesh.applyMatrix4(new THREE.Matrix4().fromArray(node.getWorldMatrix()));
  const previous=mesh.clone();settleRockIslands(previous);
  const result=settleRockIslands(mesh,{orient:true});
  assert.equal(result.islands,5);assert.ok(result.reoriented!>=2);
  assert.ok(mesh.boundingBox!.max.y<previous.boundingBox!.max.y*.72);
  assert.deepEqual(mesh.index!.array,previous.index!.array);
  const a=mesh.attributes.position,b=previous.attributes.position,index=mesh.index!;
  const v=new THREE.Vector3(),w=new THREE.Vector3();
  const edge=(p:typeof a,i:number,j:number)=>v.fromBufferAttribute(p,i).distanceTo(w.fromBufferAttribute(p,j));
  for(let k=0;k<index.count;k++){
    const i=index.getX(k),j=index.getX(k%3===2?k-2:k+1);
    assert.ok(Math.abs(edge(a,i,j)-edge(b,i,j))<1e-5);
  }
  mesh.dispose();previous.dispose();
});
