import {test,type TestContext} from 'node:test';
import assert from 'node:assert/strict';
import * as THREE from 'three/webgpu';
import type {GLTFParser} from 'three/addons/loaders/GLTFLoader.js';
import {decodeLimitedImage,LimitedTextureLoader} from '../src/limited-textures.ts';

function pngHeader(width:number,height:number){
  const bytes=new Uint8Array(24),v=new DataView(bytes.buffer);
  v.setUint32(0,0x89504e47);v.setUint32(4,0x0d0a1a0a);v.setUint32(16,width);v.setUint32(20,height);return new Blob([bytes]);
}
function mockBitmap(t:TestContext,value:unknown){
  const original=Object.getOwnPropertyDescriptor(globalThis,'createImageBitmap');
  Object.defineProperty(globalThis,'createImageBitmap',{value,writable:true,configurable:true});
  t.after(()=>{if(original)Object.defineProperty(globalThis,'createImageBitmap',original);else Reflect.deleteProperty(globalThis,'createImageBitmap');});
}

test('bitmap resize request caps both dimensions and preserves alpha/color settings before GPU use',async t=>{
  let options:ImageBitmapOptions|undefined;
  mockBitmap(t,async (_blob:Blob,opts:ImageBitmapOptions)=>{options=opts;return{width:opts.resizeWidth,height:opts.resizeHeight,close(){}} as ImageBitmap;});
  const bitmap=await decodeLimitedImage(pngHeader(2048,1024),512,new AbortController().signal);
  assert.equal(bitmap.width,512);assert.equal(bitmap.height,256);
  assert.equal(options?.colorSpaceConversion,'none');assert.equal(options?.premultiplyAlpha,'none');
  const small=await decodeLimitedImage(pngHeader(128,64),512,new AbortController().signal);
  assert.equal(small.width,128);assert.equal(small.height,64);
});

test('bitmap completing after cancellation is closed and cannot enter a scene',async t=>{
  let finish!:(image:ImageBitmap)=>void,closed=0,started!:(v?:unknown)=>void;
  const start=new Promise(r=>started=r),controller=new AbortController();
  mockBitmap(t,()=>new Promise<ImageBitmap>(resolve=>{finish=resolve;started();}));
  const decoding=decodeLimitedImage(pngHeader(2048,2048),512,controller.signal);
  await start;controller.abort(new Error('deadline'));await assert.rejects(decoding,/deadline/);
  finish({width:512,height:512,close(){closed++;}} as ImageBitmap);
  await Promise.resolve();assert.equal(closed,1);
});

test('abort between bitmap resolution and await continuation also closes the bitmap',async t=>{
  const controller=new AbortController();let closed=0;
  mockBitmap(t,()=>{
    queueMicrotask(()=>queueMicrotask(()=>controller.abort(Error('device lost'))));
    return Promise.resolve({width:512,height:512,close(){closed++;}} as ImageBitmap);
  });
  await assert.rejects(decodeLimitedImage(pngHeader(2048,2048),512,controller.signal),/device lost/);
  assert.equal(closed,1);
});

test('embedded GLB textures decode from their buffer view once, preserving the profile and sampler clones',async t=>{
  const bytes=await pngHeader(2048,1024).arrayBuffer();
  let reads=0,decodes=0,closed=0,delegated=0,completed=0;
  const manager=new THREE.LoadingManager();
  manager.onProgress=()=>completed++;
  const limited=new LimitedTextureLoader(manager,512,new AbortController().signal);
  const parser={
    json:{images:[{bufferView:4,mimeType:'image/png',extras:{kind:'fabric'}},{uri:'other.png'}]},
    getDependency:async(type:string,id:number)=>{assert.equal(type,'bufferView');assert.equal(id,4);reads++;return bytes;},
    loadImageSource:async()=>{delegated++;return new THREE.Texture();},
  } as unknown as GLTFParser;
  limited.attach(parser);
  mockBitmap(t,async (blob:Blob,opts:ImageBitmapOptions)=>{
    assert.equal(blob.type,'image/png');decodes++;
    return {width:opts.resizeWidth,height:opts.resizeHeight,close(){closed++;}} as ImageBitmap;
  });
  const [a,b]=await Promise.all([parser.loadImageSource(0,limited),parser.loadImageSource(0,limited)]);
  assert.notEqual(a,b);assert.equal(a.image,b.image);
  const sampled=a.image as ImageBitmap;assert.equal(sampled.width,512);assert.equal(sampled.height,256);
  assert.equal(a.userData.kind,'fabric');assert.equal(b.userData.mimeType,'image/png');
  assert.deepEqual([reads,decodes,completed,delegated],[1,1,1,0]);
  (await parser.loadImageSource(1,limited)).dispose();
  (await parser.loadImageSource(0,new THREE.TextureLoader())).dispose();
  assert.equal(delegated,2,'URI and alternate loader still use GLTFLoader');
  b.dispose();limited.disposePending();assert.equal(closed,1);
});

test('aborting an embedded decode releases the queue and closes a late bitmap',async t=>{
  const bytes=await pngHeader(256,256).arrayBuffer(),owner=new AbortController();
  const manager=new THREE.LoadingManager();
  let failed=0,completed=0,closed=0,reads=0;
  manager.onError=()=>failed++;manager.onProgress=()=>completed++;
  const limited=new LimitedTextureLoader(manager,512,owner.signal);
  const parser={
    json:{images:[{bufferView:0,mimeType:'image/png'},{bufferView:1,mimeType:'image/png'}]},
    getDependency:async()=>{reads++;return bytes;},
    loadImageSource:async()=>{throw Error('unexpected fallback');},
  } as unknown as GLTFParser;
  limited.attach(parser);
  let start!:()=>void,finish!:(image:ImageBitmap)=>void;
  const decoding=new Promise<void>(resolve=>start=resolve);
  mockBitmap(t,()=>new Promise<ImageBitmap>(resolve=>{finish=resolve;start();}));
  const results=[0,1].map(index=>assert.rejects(parser.loadImageSource(index,limited),/deadline/));
  await decoding;owner.abort(new Error('deadline'));
  await Promise.all(results);
  finish({width:256,height:256,close(){closed++;}} as ImageBitmap);
  await Promise.resolve();
  assert.deepEqual([failed,completed,reads,closed,limited.pendingTextures.size],[2,2,1,1,0]);
});
