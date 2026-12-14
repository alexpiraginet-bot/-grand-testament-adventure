import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {encodedImageSize} from '../src/asset-loading.ts';
import catalog from '../src/data/dwelling-materials.json' with {type:'json'};

test('courtyard materials are complete, same-origin, licensed and match the pinned source register',()=>{
  const read=(file:string)=>readFileSync(new URL('../public/'+file,import.meta.url));
  const {originals,derivation,...source}=JSON.parse(read('textures/dwellings/SOURCES.json').toString());
  assert.deepEqual(catalog,source);
  assert.equal(catalog.license,'CC0-1.0');
  assert.equal(catalog.assets.length,4);assert.equal(originals.length,12);
  assert.ok(derivation.includes('OpenGL'));
  for(const [profile,files] of Object.entries(catalog.profiles)){
    let total=0;
    for(const asset of catalog.assets){
      assert.ok(asset.url.startsWith('https://polyhaven.com/a/'));
      assert.ok(Object.keys(asset.authors).length);
      assert.deepEqual(files.filter(f=>f.key===asset.key).map(f=>f.role),['map','normalMap','roughnessMap']);
    }
    for(const f of files){
      assert.match(f.url,/^textures\/dwellings\/[a-zA-Z0-9-]+\.webp$/);
      const bytes=read(f.url);total+=bytes.length;
      assert.equal(bytes.length,f.bytes);
      assert.equal(createHash('sha256').update(bytes).digest('hex'),f.sha256);
      const size=encodedImageSize(bytes);
      assert.equal(size?.height,f.width);assert.equal(size?.width,f.width);
      assert.ok(f.width<=(profile==='mobile'?512:1024));
    }
    assert.ok(total<=(profile==='mobile'?700000:2600000));
  }
});
