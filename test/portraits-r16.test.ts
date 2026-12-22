import assert from 'node:assert/strict';
import {test} from 'node:test';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {Texture,Vector3} from 'three/webgpu';
import {Portrait,decodePortrait,PORTRAITS} from '../src/portrait-geometry.ts';
import {STREET_PORTRAITS} from '../src/crowd-scene.ts';
import {PortraitActor} from '../src/portrait-actor.ts';
import {encodedImageSize} from '../src/asset-loading.ts';

const get=(entry:{url:string;bytes:number;sha256:string})=>{
  assert.match(entry.url,/^residents-hd\/[\w-]+\.(?:mesh|webp)$/);
  const bytes=readFileSync(new URL('../public/'+entry.url,import.meta.url));
  assert.equal(bytes.length,entry.bytes);
  assert.equal(createHash('sha256').update(bytes).digest('hex'),entry.sha256);
  return bytes;
};
test('each detailed merchant has an independent reconstruction and a unique identity',()=>{
  assert.equal(new Set(PORTRAITS.map(m=>m.id)).size,PORTRAITS.length);
  assert.equal(new Set(PORTRAITS.map(m=>m.sourceSha256)).size,PORTRAITS.length);
  assert.equal(new Set(PORTRAITS.map(m=>m.maps.face.sha256)).size,PORTRAITS.length);
  assert.equal(PORTRAITS.length,STREET_PORTRAITS.length);
  for(const name of STREET_PORTRAITS)assert.ok(PORTRAITS.some(m=>m.id===name));
});
for(const spec of PORTRAITS)test(spec.id+' uses verified maps and a working 31-joint skeleton at all four distances',()=>{
  for(const entry of Object.values(spec.maps)){
    const size=encodedImageSize(get(entry));
    assert.equal(size?.height,entry.size);
    assert.equal(size?.width,entry.size);
  }
  assert.deepEqual([spec.maps.light.size,spec.maps.high.size,spec.maps.ultra.size],[1024,2048,4096]);
  assert.equal(spec.rig.joints.length,31);
  spec.rig.joints.forEach((j,i)=>{assert.ok(j.parent<i);assert.ok(j.pivot.every(Number.isFinite));});
  const street=decodePortrait(get(spec.street),spec,spec.street);
  const full=decodePortrait(get(spec.full),spec,spec.full);
  const model=new Portrait(spec,[...full,...street],new Texture(),new Texture());
  assert.equal(model.levels.length,4);
  const triangles=model.levels.map(l=>l.reduce((total,g)=>total+g.index!.count/3,0));
  assert.ok(triangles.every((n,i)=>n>0&&(!i||n<triangles[i-1])));
  const person=new PortraitActor(model,1);
  const copy=new PortraitActor(model,2);
  assert.notEqual(person.skeleton,copy.skeleton);
  const point=new Vector3();
  for(const [k,dist] of [3,6,12,30].entries()){
    for(const gesture of ['idle','greet','work','carry','serve'] as const){
      person.update({x:0,y:0,z:0,heading:.35,gesture,look:.4,height:spec.rig.height,
        build:1,stride:1,speed:gesture==='idle'?1:0,attention:3,time:3,phase:.1,lod:k<2?0:k===2?1:2},.25,dist);
      person.root.updateMatrixWorld(true);person.skeleton.update();
      assert.equal(person.lod,k);
      for(const mesh of person.meshes){
        const source=mesh.geometry.getAttribute('position');
        for(let n=0;n<source.count;n+=97){
          mesh.getVertexPosition(n,point);
          assert.ok(Number.isFinite(point.length())&&point.length()<2.25);
        }
      }
    }
  }
  person.dispose();copy.dispose();model.dispose();
});
