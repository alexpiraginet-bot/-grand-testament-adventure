import {test} from 'node:test';
import assert from 'node:assert/strict';
import * as THREE from 'three/webgpu';
import {terrain} from '../tools/quarter/fixture.ts';
import {createSwimWake} from '../src/swim-wake.ts';

test('only referenced foam columns are transferred, at four-byte boundaries on both tiers',()=>{
  for(const mobile of [true,false]){
    const scene=new THREE.Scene(),wake=createSwimWake(scene,terrain,mobile,false);
    const foam=scene.getObjectByName('Espuma das braçadas') as THREE.Mesh;
    const g=foam.geometry,index=g.index!;
    const p={x:0,z:470,heading:0,speed:0,depth:8,wet:true,swim:1,stroke:0,splash:1};
    const columns=['position','uv','color'].map(key=>g.getAttribute(key) as THREE.BufferAttribute);
    for(const attr of [...columns,index])assert.notEqual(attr.usage,THREE.DynamicDrawUsage);
    wake.update(1/60,p);assert.ok(foam.visible);
    const indices=index.array.subarray(0,g.drawRange.count);
    const n=Math.max(...indices)+1;
    assert.deepEqual(index.updateRanges,[{start:0,count:indices.length}]);
    assert.ok(indices.length<index.count);
    for(const a of columns){
      assert.ok(n<a.count);
      assert.equal(n*a.itemSize*a.array.BYTES_PER_ELEMENT%4,0);
      assert.deepEqual(a.updateRanges,[{start:0,count:n*a.itemSize}]);
    }
    const v=index.version;
    wake.update(0,p);assert.equal(index.version,v);
    wake.dispose();
  }
});
