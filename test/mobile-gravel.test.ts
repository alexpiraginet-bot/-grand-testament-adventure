import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {readFile} from 'node:fs/promises';
import sharp from 'sharp';
import source from '../public/textures/ground/LICENSE.json' with {type:'json'};
import mobile from '../public/textures/ground/mobile/manifest.json' with {type:'json'};

const folder=new URL('../public/textures/ground/',import.meta.url);
const sha=(bytes:Uint8Array)=>createHash('sha256').update(bytes).digest('hex');

test('mobile gravel uses the licensed originals and fits a 9 MiB base pixel budget',async()=>{
  assert.equal(mobile.license,'CC0-1.0');
  assert.equal(mobile.source,source.source);
  assert.deepEqual(mobile.authors,source.authors);
  let pixels=0,bytes=0;
  for(const role of ['albedo','normal','roughness'] as const){
    const entry=mobile.maps[role],original=source.maps[role];
    assert.equal(entry.path,'rocky-gravel-'+role+'.webp');
    const full=await readFile(new URL(entry.path,folder));
    assert.equal(sha(full),original.sha256);
    assert.equal(entry.sourceSha256,original.sha256);
    const data=await readFile(new URL('mobile/'+entry.path,folder));
    assert.equal(data.byteLength,entry.bytes);
    assert.equal(sha(data),entry.sha256);
    assert.equal(entry.colorSpace,role==='albedo'?'srgb':'linear');
    const image=await sharp(data).raw().toBuffer({resolveWithObject:true});
    assert.equal(image.info.width,role==='roughness'?512:1024);
    assert.equal(image.info.width,entry.width);
    assert.equal(image.info.height,entry.height);
    assert.equal(entry.width,entry.height);
    assert.equal(image.info.channels,3);
    pixels+=entry.width*entry.height;bytes+=data.byteLength;
    const rgb=image.data;
    if(role==='normal'){
      let maxError=0;
      for(let i=0;i<rgb.length;i+=3){
        const x=rgb[i]/127.5-1,y=rgb[i+1]/127.5-1,z=rgb[i+2]/127.5-1;
        maxError=Math.max(maxError,Math.abs(1-Math.sqrt(x*x+y*y+z*z)));
      }
      assert.ok(maxError<.007,'unit tangent normals within nearest-byte precision');
    }
    if(role==='roughness'){
      let min=255,max=0;
      for(let i=1;i<rgb.length;i+=3){min=Math.min(min,rgb[i]);max=Math.max(max,rgb[i]);}
      assert.ok(max-min>12,'retain measured roughness variation in the green channel');
    }
  }
  assert.ok(pixels*4<=9*1024*1024);
  assert.ok(bytes<3_500_000);
});
