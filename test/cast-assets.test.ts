import {test} from 'node:test';
import assert from 'node:assert/strict';
import book from '../src/data/fishermen-r16.json' with {type:'json'};
import {castEnabled,CAST_IDS,castProfile,checkCastPackage} from '../src/cast-assets.ts';
import {loadCastActor} from '../src/cast-actor.ts';

function surface(url:string,bridge=false,embedded=false){
  const w={location:new URL(url),top:null as unknown,chrome:{webview:bridge?{}:undefined}};
  if(!embedded)w.top=w;
  return w as unknown as Window;
}

test('private cast is only active in the native host or a deliberate local QA session',async()=>{
  const packaged='https://cafarnaum.example/index.html';
  assert.equal(castEnabled(surface(packaged,true)),true);
  assert.equal(castEnabled(surface(packaged)),false);
  assert.equal(castEnabled(surface(packaged,true,true)),false);
  assert.equal(castEnabled(surface(packaged+'/extra',true)),false);
  for(const addr of ['localhost','127.0.0.1','[::1]']){
    const base='http://'+addr+':4173/';
    assert.equal(castEnabled(surface(base+'?debug&cast')),true);
    for(const opt of ['','?debug','?cast','?debugcast'])assert.equal(castEnabled(surface(base+opt)),false);
    assert.equal(castEnabled(surface(base+'?debug&cast',false,true)),false);
  }
  for(const origin of ['https://public.example','https://localhost.example','https://127.0.0.1.example','file://localhost']){
    assert.equal(castEnabled(surface(origin+'/index.html?debug&cast',true)),false);
  }
  const owner=new AbortController();
  await assert.rejects(loadCastActor('andre',false,owner.signal),/local only/);
  owner.abort(new Error('cancelled'));
  await assert.rejects(loadCastActor('tiago',true,owner.signal),/cancelled/);
});

test('three distinct reviewed identities each have two independent hash-pinned profiles',()=>{
  assert.deepEqual(CAST_IDS,['andre','tiago','joao']);
  const origins=new Set<string>(),outputs=new Set<string>();
  for(const id of CAST_IDS){
    origins.add(book.actors[id].sourceSha256);
    const desktop=castProfile(id,false,'./'),mobile=castProfile(id,true,'/preview/');
    assert.equal(desktop.textureMaxSize,2048);
    assert.equal(mobile.textureMaxSize,512);
    assert.ok(desktop.expectedBytes>mobile.expectedBytes);
    assert.equal(desktop.triangles,mobile.triangles);
    assert.ok(desktop.url.startsWith('./models/elenco-r16/'));
    assert.ok(mobile.url.startsWith('/preview/models/elenco-r16/'));
    outputs.add(desktop.sha256);outputs.add(mobile.sha256);
  }
  assert.equal(origins.size,3);assert.equal(outputs.size,6);
});

test('foreign bases, swapped GLBs, unreviewed sources and excessive budgets are rejected before fetch',()=>{
  for(const base of ['//external/','https://external/','../','/../','./%2e%2e/','./?x=/','./bad\\path/']){
    assert.throws(()=>castProfile('andre',true,base),/path/);
  }
  const copy=structuredClone(book);
  copy.actors.joao.profiles.mobile=copy.actors.tiago.profiles.mobile;
  assert.throws(()=>castProfile('joao',true,'/',copy),/path/);
  copy.actors.tiago.profiles.desktop.expectedBytes=4_000_000;
  assert.throws(()=>castProfile('tiago',false,'/',copy),/budget/);
  copy.actors.andre.sourceSha256=copy.actors.tiago.sourceSha256;
  assert.throws(()=>castProfile('andre',false,'/',copy),/Unreviewed/);
  assert.throws(()=>castProfile('joao',false,'/',{...book,localOnly:false}),/catalogue/);
});

test('GLB checks reject URI dependencies, trailing bytes and truncated chunks without any private files',()=>{
  const glb=(extra:object={})=>{
    const json={buffers:[{byteLength:4}],images:[extra,{},{}],skins:[{joints:Array(65).fill(0)}],
      meshes:[{}],animations:[{},{}]};
    const s=JSON.stringify(json),n=Math.ceil(s.length/4)*4,b=new ArrayBuffer(n+32);
    const header=new DataView(b);
    [0x46546c67,2,b.byteLength,n,0x4e4f534a].forEach((v,i)=>header.setUint32(4*i,v,true));
    new Uint8Array(b,20,n).set(new TextEncoder().encode(s.padEnd(n,' ')));
    header.setUint32(n+20,4,true);header.setUint32(n+24,0x004e4942,true);
    return b;
  };
  const check=(b:ArrayBuffer)=>checkCastPackage(b,{...castProfile('andre',true),expectedBytes:b.byteLength});
  const valid=glb();
  assert.doesNotThrow(()=>check(valid));
  assert.throws(()=>check(glb({uri:'https://example.invalid/a.png'})),/resources/);
  assert.throws(()=>check(valid.slice(0,15)),/header/);
  const tail=valid.slice(0,-1);new DataView(tail).setUint32(8,tail.byteLength,true);
  assert.throws(()=>check(tail),/chunks/);
  const overflow=glb();new DataView(overflow).setUint32(12,0xfffffffc,true);
  assert.throws(()=>check(overflow),/chunks/);
});
