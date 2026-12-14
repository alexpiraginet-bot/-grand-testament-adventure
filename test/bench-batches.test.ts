import assert from 'node:assert/strict';
import {test} from 'node:test';
import * as THREE from 'three/webgpu';
import {meshBatches} from '../src/bench-batches.ts';

test('debug sample separates per-instance visibility from drawn geometry without changing a batch',()=>{
  const scene=new THREE.Scene(),view=new THREE.PerspectiveCamera(60,2,.1,40);
  const m=new THREE.InstancedMesh(new THREE.BoxGeometry(),new THREE.MeshBasicMaterial(),4);
  m.name='pillars';m.position.z=-6;
  [0,3,25,49].forEach((x,i)=>m.setMatrixAt(i,new THREE.Matrix4().makeTranslation(x,0,0)));
  m.castShadow=true;scene.add(m);
  scene.updateMatrixWorld();view.updateMatrixWorld();
  const sample=meshBatches(scene,view);
  assert.deepEqual(sample,[{label:'pillars',shadow:true,triangles:48,instances:4,inside:2}]);
  assert.equal(m.count,4);
  m.visible=false;assert.deepEqual(meshBatches(scene,view),[]);
});
