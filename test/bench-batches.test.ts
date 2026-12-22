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

import {rockBatches} from '../src/rock-batches.ts';

test('rock ranges cull per view and preserve every transform after long travel',()=>{
  const s=new THREE.Scene(),g=new THREE.Group();s.add(g);
  const shape=new THREE.BoxGeometry(.7,.22,.83).translate(.5,.1,0);
  const rock=new THREE.Mesh(shape,new THREE.MeshBasicMaterial());
  const pool=rockBatches(g,rock,24,'basalt',true);
  const camera=new THREE.PerspectiveCamera(65,1.8,.1,650);
  const rockAt=(i:number)=>new THREE.Matrix4().makeRotationY(i*.225).setPosition(.4*i,0,35+.1*i);
  for(let i=0;i<90;i++)pool.put(rockAt(i));
  pool.flush();s.updateMatrixWorld();camera.updateMatrixWorld();
  assert.deepEqual(meshBatches(s,camera),[]);
  camera.rotation.y=Math.PI;camera.updateMatrixWorld();
  const total=()=>meshBatches(s,camera).reduce((n,b)=>n+b.instances,0);
  assert.equal(total(),90);
  const highWater=g.children.length,actual=new THREE.Matrix4();
  assert.ok(highWater>=12&&highWater<17);
  for(let lap=0;lap<50;lap++){
    for(let i=0;i<16;i++)pool.put(rockAt(i).setPosition(1200-lap*5+i*3,0,-89));
    pool.flush();assert.equal(total(),0);
    const seen=new Set<number>();
    for(const mesh of g.children as THREE.InstancedMesh[]){
      if(!mesh.visible)continue;
      assert.ok(mesh.castShadow&&mesh.receiveShadow);
      for(let i=0;i<mesh.count;i++){
        mesh.getMatrixAt(i,actual);
        seen.add(actual.elements[12]);
        const box=shape.boundingBox!.clone().applyMatrix4(actual);
        assert.ok(mesh.boundingSphere!.containsPoint(box.min)&&mesh.boundingSphere!.containsPoint(box.max));
      }
    }
    assert.equal(seen.size,16);
  }
  assert.equal(g.children.length,highWater);
  pool.flush();assert.ok(g.children.every(c=>!c.visible));
});
