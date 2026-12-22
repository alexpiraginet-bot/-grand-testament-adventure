import assert from 'node:assert/strict';
import {test} from 'node:test';
import {Mesh,PlaneGeometry,Texture} from 'three/webgpu';
import {createGroundSurface} from '../src/ground-surface.ts';
import {roadField} from '../src/galilee-land-surface.ts';
import {connectCoreRoads} from '../src/galilee-roads-core.ts';

test('the core terrain borrows road coverage without stacking, displacing or disposing it',()=>{
  const maps={albedo:new Texture(),normal:new Texture(),roughness:new Texture()};
  const material=createGroundSurface(maps,[]),mesh=new Mesh(new PlaneGeometry(),material);
  const {colorNode,roughnessNode,normalNode,positionNode,version}=material;
  connectCoreRoads(mesh,maps,undefined);
  assert.equal(material.version,version);

  const lines=[{points:[{x:-24,z:-456},{x:-24,z:-1600}],width:4.8}];
  const early=roadField(lines,true)!,late=roadField(lines,false)!;
  let disposed=0;
  for(const field of [early,late]){
    field.lookup.addEventListener('dispose',()=>disposed++);
    field.atlas.addEventListener('dispose',()=>disposed++);
  }
  connectCoreRoads(mesh,maps,early);
  const first=material.colorNode;
  assert.notEqual(first,colorNode);
  assert.notEqual(material.roughnessNode,roughnessNode);
  assert.equal(material.normalNode,normalNode);
  assert.equal(material.positionNode,positionNode);
  assert.equal(mesh.children.length,0);
  connectCoreRoads(mesh,maps,early);
  assert.equal(material.colorNode,first);
  assert.equal(material.version,version+1);

  connectCoreRoads(mesh,maps,late);
  assert.notEqual(material.colorNode,first);
  connectCoreRoads(mesh,maps,null);
  assert.equal(material.colorNode,colorNode);
  assert.equal(material.roughnessNode,roughnessNode);
  material.dispose();
  mesh.geometry.dispose();
  for(const map of Object.values(maps))map.dispose();
  assert.equal(disposed,0);
  early.dispose();late.dispose();
  assert.equal(disposed,4);
});
