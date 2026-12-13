import {test} from 'node:test';
import assert from 'node:assert/strict';
import {DataUtils} from 'three/webgpu';
import {parseDesktopFrame,velocityEncoder} from '../src/neural-format.ts';
import {installedHost,directFrames} from '../src/neural-shared.ts';

test('neither a query flag on the hosted game nor an invalid loopback token can register a local renderer',()=>{
  const token='bf'.repeat(24);
  for(const host of ['localhost','test.example','127.0.0.1.example','[::1]','cafarnaum.example']){
    assert.equal(parseDesktopFrame(host,'#nr=1080.'+token),null);
    assert.equal(parseDesktopFrame(host,'#nr=1080.shared'),null);
  }
  for(const height of [720,1080,1440]){
    assert.deepEqual(parseDesktopFrame('127.0.0.1','#nr='+height+'.'+token),
      {width:height*16/9,height,endpoint:'/__local/frame/'+token});
  }
  for(const hash of ['#nr=0.'+token,'#nr=1080.shared','#nr=1080.','nr=720.'+token,'#nr=1080.'+token+'x','#nr=1080.'+token.slice(2)])
    assert.equal(parseDesktopFrame('127.0.0.1',hash),null);
  assert.deepEqual(parseDesktopFrame('cafarnaum.example','#nr=1080.shared',true),{width:1920,height:1080,endpoint:'shared'});
  assert.equal(parseDesktopFrame('127.0.0.1','#nr=1080.shared',true),null);
});

test('the offline bridge requires the Windows origin, the correct document and a top-level WebView',()=>{
  const bridge={},win={chrome:{webview:bridge},location:{origin:'https://cafarnaum.example',pathname:'/index.html'},top:null as object|null};
  const read=()=>installedHost(win as unknown as Window);
  assert.equal(read(),null);
  win.top=win;
  assert.equal(read(),bridge);
  win.location.origin='http://cafarnaum.example';
  assert.equal(read(),null);
  win.location.origin='https://cafarnaum.example';
  win.location.pathname='/other.html';
  assert.equal(read(),null);
});

test('motion uses previous minus current, positive Y down, with no NaNs or horizon streaks',()=>{
  const half=DataUtils.toHalfFloat;
  const encode=velocityEncoder(4,1,DataUtils);
  const rgba=new Uint16Array([
    half(.5),half(-.5),0,0,half(-1),half(1),0,0,
    0x7e00,0x7c00,0,0,half(3),half(-4),0,0
  ]);
  assert.deepEqual(Array.from(encode(rgba),v=>DataUtils.fromHalfFloat(v)),[-1,-.25,2,.5,0,0,-4,-1]);
  assert.throws(()=>encode(rgba.subarray(1)),/Resolução/);
});

type TestBridge=Parameters<typeof directFrames>[0];
function fake(length=32){
  const events=new Map<string,(e:unknown)=>void>();
  const commands:string[]=[];
  const buffer=new ArrayBuffer(length);
  const bridge={
    addEventListener(name:string,fn:(e:unknown)=>void){events.set(name,fn);},
    postMessage(s:string){
      commands.push(s);
      if(s==='nr:open')events.get('sharedbufferreceived')!({getBuffer:()=>buffer});
    }
  };
  const send=directFrames(bridge as unknown as TestBridge,{width:2,height:1,endpoint:'shared'});
  return {send,buffer,commands,message:(data:unknown)=>events.get('message')!({data})};
}
const pixels=Uint8ClampedArray.from([32,16,8,255,27,188,231,255]);
const flow=Uint16Array.from([0x3ab0,0xf420,0,0x3cbc]);

test('one mapped buffer accepts exactly one frame, preserves the local split view and changes reset flags',async()=>{
  const {send,buffer,commands,message}=fake();
  const answer=send(true,true,pixels,flow);
  await Promise.resolve();
  assert.deepEqual(commands,['nr:open','nr:3']);
  assert.deepEqual(new Uint8ClampedArray(buffer,16,8),pixels);
  assert.deepEqual(new Uint16Array(buffer,24),flow);
  await assert.rejects(send(false,false,pixels,flow),/outro quadro/);
  message('qa:saved:foto');
  new Uint8Array(buffer).fill(100);
  message('nr:done:21.2');
  const r=await answer;
  assert.equal(r.pipeMs,21.2);
  assert.equal(r.data,buffer);
  assert.equal(pixels[0],32);
  const next=send(false,false,pixels,flow);
  message('nr:done:7.125');
  assert.equal((await next).pipeMs,7.125);
  assert.deepEqual(commands,['nr:open','nr:3','nr:2']);
});

test('truncated buffers, bad dimensions and local module failures fail closed',async()=>{
  await assert.rejects(fake(30).send(false,true,pixels,flow),/memória/);
  const {send,message}=fake();
  await assert.rejects(send(false,true,pixels,flow.subarray(1)),/incompatíveis/);
  const pending=send(true,true,pixels,flow);message('nr:error:indisponível');
  await assert.rejects(pending,/indisponível/);
  const bad=send(true,true,pixels,flow);message('nr:done:NaN');
  await assert.rejects(bad,/Duração/);
});


test('the first request reserves the shared exchange before yielding to the opening handshake',async()=>{
  const {send,commands,message}=fake();
  const pending=send(true,true,pixels,flow);
  await assert.rejects(send(false,false,pixels,flow),/outro quadro/);
  assert.deepEqual(commands,['nr:open','nr:3']);
  message('nr:done:4');
  assert.equal((await pending).pipeMs,4);
});
test('early copying never overwrites the current slot or replays a discarded input',async()=>{
  const {send,buffer,commands,message}=fake(64);
  const first=send(true,true,pixels,flow);
  await Promise.resolve();
  const other=pixels.slice();other.fill(91);
  const discarded=send.preload(other,flow);
  assert.ok(discarded);
  assert.deepEqual(commands,['nr:open','nr:3','nr:preload']);
  assert.deepEqual(new Uint8ClampedArray(buffer,16,8),pixels);
  assert.deepEqual(new Uint8ClampedArray(buffer,48,8),other);
  message('nr:done:42');
  assert.equal((await first).offset,0);
  // Cancel the reserved capture. The same pool slot now holds new input.
  other.fill(133);
  const next=send(true,false,other,flow);
  assert.equal(commands.at(-1),'nr:3');
  assert.deepEqual(new Uint8ClampedArray(buffer,48,8),other);
  const ticket=send.preload(pixels,flow);
  assert.ok(ticket);message('nr:done:40');
  assert.equal((await next).offset,32);
  const prefetched=send(false,false,pixels,flow,ticket);
  assert.equal(commands.at(-1),'nr:2p');
  message('nr:done:37');
  assert.equal((await prefetched).offset,0);
});

test('legacy single-slot hosts never receive a preload',async()=>{
  const {send,buffer,commands,message}=fake();
  const pending=send(true,true,pixels,flow);
  await Promise.resolve();
  assert.equal(send.preload(pixels.slice().reverse(),flow),undefined);
  assert.deepEqual(commands,['nr:open','nr:3']);
  assert.deepEqual(new Uint8ClampedArray(buffer,16,8),pixels);
  message('nr:done:40');
  await pending;
});
