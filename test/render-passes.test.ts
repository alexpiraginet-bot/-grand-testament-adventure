import {test} from 'node:test';
import assert from 'node:assert/strict';
import * as THREE from 'three/webgpu';
import {alternatePasses,singlePassSheets} from '../src/look.ts';

test('shadows and the lake mirror take turns only while neural rendering is on',()=>{
  const lake=new THREE.Object3D();
  const turns=[0,1,2,3].map(n=>[alternatePasses(lake,true,n),lake.userData.holdMirror]);
  assert.deepEqual(turns,[[true,true],[false,false],[true,true],[false,false]]);
  for(const n of [0,1]){assert.equal(alternatePasses(lake,false,n),true);assert.equal(lake.userData.holdMirror,false);}
  assert.equal(alternatePasses(null,true,1),false);
});

test('only transparent double-sided sheets become single pass',()=>{
  const mesh=(o:THREE.MeshStandardMaterialParameters)=>new THREE.Mesh(new THREE.BufferGeometry(),new THREE.MeshStandardMaterial(o));
  const net=mesh({name:'rede',transparent:true,side:THREE.DoubleSide}),wall=mesh({side:THREE.DoubleSide}),glass=mesh({transparent:true});
  const root=new THREE.Group();root.add(net,wall,glass);
  assert.deepEqual(singlePassSheets(root),['rede']);
  assert.deepEqual([net,wall,glass].map(m=>m.material.forceSinglePass),[true,false,false]);
  assert.deepEqual(singlePassSheets(root),[]);
});
