import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {lightMap,loadDiveLighting,needsAnalyticBed} from '../src/dive-light-map.ts';
import {encodedImageSize} from '../src/asset-loading.ts';

test('the local animated irradiance atlas has the expected dimensions and hash',()=>{
 const file=readFileSync(new URL('../public/'+lightMap.src,import.meta.url));
 assert.equal(file.length,lightMap.bytes);
 assert.equal(createHash('sha256').update(file).digest('hex'),lightMap.sha256);
 assert.deepEqual(encodedImageSize(file),{width:8*160,height:6*160});
});
test('a partial response, a failed server and a slow request all use analytic light without a decode',async t=>{
 const c=new AbortController();
 const f=t.mock.method(globalThis,'fetch',async()=>new Response(new Uint8Array(12)));
 assert.equal(await loadDiveLighting(c.signal),null);
 f.mock.mockImplementation(async()=>new Response(null,{status:503}));
 assert.equal(await loadDiveLighting(c.signal),null);
 f.mock.mockImplementation(async(_u:RequestInfo|URL,options?:RequestInit)=>new Promise<Response>((_,reject)=>{
  options!.signal!.addEventListener('abort',()=>reject(new Error('slow')));
 }));
 assert.equal(await loadDiveLighting(c.signal,3),null);
 assert.equal(c.signal.aborted,false);
 const pending=loadDiveLighting(c.signal);c.abort();
 await assert.rejects(pending,{name:'AbortError'});
 await assert.rejects(loadDiveLighting(c.signal),{name:'AbortError'});
});

test('only the two 17-sampler regional permutations omit the extra texture',()=>{
 const fallback=[];
 for(const region of [false,true])for(const shadow of ['box','csm'] as const)
  for(const fx of ['off','alto','master'] as const)for(const ao of ['final','indireta'] as const){
   if(needsAnalyticBed(region,shadow,fx,ao))fallback.push([region,shadow,fx,ao]);
  }
 assert.deepEqual(fallback,[[true,'csm','alto','indireta'],[true,'csm','master','indireta']]);
});
