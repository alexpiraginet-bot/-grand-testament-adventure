import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {MeshStandardMaterial,Vector3} from 'three/webgpu';
import {RESIDENT_MODELS,decodeResident,dressed} from '../src/resident-models.ts';
import {ResidentActor} from '../src/resident-actor.ts';
import {encodedImageSize} from '../src/asset-loading.ts';

const read=(file:string)=>readFileSync(new URL('../public/'+file,import.meta.url));
const bytes=(f:{url:string;sha256:string;bytes:number})=>{
  assert.match(f.url,/^residents-r16\/[a-z0-9-]+\.(webp|mesh)$/);
  const data=read(f.url);assert.equal(data.length,f.bytes);
  assert.equal(createHash('sha256').update(data).digest('hex'),f.sha256);return data;
};
test('every adult has traceable CC0 assets, three rigged LODs and bounded atlases',()=>{
  const register=JSON.parse(read('residents-r16/SOURCES.json').toString());
  assert.equal(register.license,'CC0-1.0');assert.deepEqual(register.catalog,RESIDENT_MODELS);
  assert.equal(RESIDENT_MODELS.length,10);
  const bodies=new Set<string>();
  for(const spec of RESIDENT_MODELS){
    bodies.add(spec.model.sha256);
    const levels=decodeResident(bytes(spec.model),spec);
    assert.equal(levels.length,3);
    const model={spec,levels,surface:new MeshStandardMaterial()};
    for(const [i,level] of levels.entries()){
      assert.equal(level.base.index!.count,3*spec.levels[i].triangles);
      assert.ok(spec.levels[i].triangles<=[13200,3450,1040][i]);
      const geo=dressed(model,i,0);geo.computeBoundingBox();
      assert.ok(geo.boundingBox!.max.y>1.69&&geo.boundingBox!.max.y<1.82);
      assert.ok(Math.abs(geo.boundingBox!.min.y)<.05);
      assert.notDeepEqual(geo.attributes.color.array.slice(-600),dressed(model,i,6).attributes.color.array.slice(-600));
      assert.equal(dressed(model,i,0),geo);
    }
    for(const [key,texture] of Object.entries(spec.textures)){
      const dim=encodedImageSize(bytes(texture));
      assert.equal(dim?.width,key==='mobile'?512:1024);assert.equal(dim?.height,dim?.width);
    }
  }
  assert.equal(bodies.size,RESIDENT_MODELS.length);
});

test('walking, greeting, working and stopping preserve finite skinned positions at every distance',()=>{
  const spec=RESIDENT_MODELS[0],levels=decodeResident(bytes(spec.model),spec);
  const actor=new ResidentActor({spec,levels,surface:new MeshStandardMaterial()},1);
  const pos=new Vector3();
  for(const lod of [2,1,0,1,2]){
    for(const gesture of ['idle','carry','work','greet','serve'] as const){
      actor.update({x:0,y:0,z:0,heading:Math.PI,height:1.73,build:1,stride:1.3,speed:gesture==='idle'?1.1:0,
        look:.25,gesture,time:2.7,phase:.5,lod},.4);
      actor.root.updateMatrixWorld(true);actor.mesh.skeleton.update();
      const attr=actor.mesh.geometry.attributes.position;
      for(let i=0;i<attr.count;i+=11){
        pos.fromBufferAttribute(attr,i);actor.mesh.applyBoneTransform(i,pos);
        assert.ok(Number.isFinite(pos.length())&&pos.length()<2.1);
      }
    }
  }
  actor.dispose();
});
