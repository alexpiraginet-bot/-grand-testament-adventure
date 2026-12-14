import {test} from 'node:test';
import assert from 'node:assert/strict';
import {setImmediate} from 'node:timers/promises';
import {createHash} from 'node:crypto';
import {StreetVoice,type StreetVoiceAtlas} from '../src/street-voice.ts';

class Param {
  value=0;changes:number[][]=[];
  setTargetAtTime(value:number,at:number,tau:number){this.value=value;this.changes.push([value,at,tau]);}
  cancelScheduledValues(){}
  setValueAtTime(value:number,at:number){this.value=value;this.changes.push([value,at]);}
  linearRampToValueAtTime(value:number,at:number){this.setValueAtTime(value,at);}
}
class Link {
  output:unknown=null;
  connect(output:unknown){this.output=output;}
  disconnect(){this.output=null;}
}
class Source extends Link {
  buffer:unknown;onended:(()=>void)|null=null;startAt:number[]=[];stopAt=-1;
  start(...args:number[]){this.startAt=args;}
  stop(t=0){this.stopAt=t;}
}
class Context {
  state='running';currentTime=0;
  sources:Source[]=[];gains:ReturnType<Context['gain']>[]=[];pans:Param[]=[];
  change:(()=>void)|null=null;mono=false;
  addEventListener(_:string,cb:()=>void){this.change=cb;}
  removeEventListener(_:string,cb:()=>void){assert.equal(this.change,cb);this.change=null;}
  gain(){return Object.assign(new Link(),{gain:new Param()});}
  createGain(){const g=this.gain();this.gains.push(g);return g;}
  createBufferSource(){const s=new Source();this.sources.push(s);return s;}
  createStereoPanner(){
    if(this.mono)throw Error('panner unavailable');
    const pan=new Param();this.pans.push(pan);return Object.assign(new Link(),{pan});
  }
  decoded=0;
  async decodeAudioData(raw:ArrayBuffer){
    assert.equal(raw.byteLength,4);this.decoded++;return {duration:5};
  }
}
const bytes=new Uint8Array([1,2,3,4]);
const atlas:StreetVoiceAtlas={file:'audio/vila/vizinhos.mp3',bytes:4,clips:{
  greet:[.05,1.2,.75],follow:[1.4,.94],wait:[2.5,1],there:[3.65,1.2],bad:[5,1],invalid:[-1,.5],
}};
const ear={x:0,z:0,yaw:0};
const person={x:1,z:0};
async function until(ready:()=>boolean){
  for(let i=0;i<1000&&!ready();i++)await setImmediate();
  assert.ok(ready());
}
function scene(a=atlas,fetcher?:typeof fetch){
  const ctx=new Context(),bus=ctx.gain(),requests:RequestInit[]=[];
  const request:typeof fetch=async(url,init)=>{
    assert.equal(url,'/audio/vila/vizinhos.mp3');requests.push(init!);
    return new Response(bytes);
  };
  const voice=new StreetVoice(ctx as unknown as AudioContext,bus as unknown as GainNode,a,fetcher??request);
  const tick=(dt=.016,audio=dt,blocked=false,listener=ear)=>{
    ctx.currentTime+=audio;voice.update(dt,listener,blocked);
  };
  const ready=async()=>{voice.setEnabled(true);await until(()=>voice.stats.ready);};
  return {ctx,bus,voice,requests,tick,ready};
}

test('disabled and suspended devices do not request an asset, enabling decodes once on the existing bus',async()=>{
  const {voice,requests,ctx,tick,bus}=scene({...atlas,sha256:createHash('sha256').update(bytes).digest('hex')});
  tick();assert.equal(voice.say('greet',person),false);
  ctx.state='suspended';voice.setEnabled(true);tick();assert.equal(requests.length,0);
  ctx.state='running';ctx.change!();voice.setEnabled(true);
  assert.ok(voice.say('greet',person));await until(()=>voice.stats.ready);
  assert.equal(requests.length,1);assert.equal(requests[0].mode,'same-origin');assert.equal(requests[0].redirect,'error');
  assert.equal(ctx.sources.length,0,'decode is never a playback callback');
  tick();const source=ctx.sources[0],gate=ctx.gains[0],level=ctx.gains[1];
  assert.deepEqual(source.startAt,[ctx.currentTime,.05,1.2]);
  assert.equal(source.output,gate);assert.equal(gate.output,level);
  assert.equal((level.output as Link).output,bus);assert.equal(level.gain.value,.75);
  assert.deepEqual(gate.gain.changes.map(c=>c[0]),[0,1,1,0]);
  assert.equal(voice.stats.active,'greet');assert.ok(voice.speaking);
  source.onended!();assert.equal(source.output,null);assert.equal(voice.stats.endedAt,voice.stats.time);
  voice.setEnabled(false);voice.setEnabled(true);tick();assert.equal(ctx.decoded,1);
  voice.dispose();voice.dispose();assert.equal(ctx.change,null);assert.equal(voice.stats.ready,false);
});

test('pan follows the camera right axis and the moving speaker with smooth gain and a finite range',async()=>{
  const {voice,ctx,tick,ready}=scene(),speaker={...person};await ready();
  voice.say('follow',speaker);tick();
  assert.equal(voice.stats.pan,.84);assert.equal(voice.stats.gain,.64);
  const level=ctx.gains[1].gain,pan=ctx.pans[0];tick();
  assert.equal(level.changes.length,0);assert.equal(pan.changes.length,0);
  speaker.x=0;speaker.z=-6;
  const camera={x:0,z:1,yaw:Math.PI/2};tick(.03,.03,false,camera);
  assert.equal(pan.value,-.84);assert.ok(pan.changes[0][2]>0);assert.ok(level.changes[0][2]>0);
  assert.deepEqual(voice.stats.listener,camera);assert.equal(voice.stats.distance,7);
  assert.ok(level.value>0&&level.value<.35);
  speaker.z=-12;tick();assert.equal(voice.speaking,false);
  assert.ok(ctx.sources[0].stopAt>ctx.currentTime);
  tick(.05);assert.equal(ctx.sources[0].output,null);
  voice.say('wait',speaker);tick();assert.equal(ctx.sources.length,1);
  voice.dispose();
});

test('a reply queued beside a greeting waits for audio completion despite drift, then starts once',async()=>{
  const {voice,ctx,tick,ready}=scene();await ready();
  voice.say('greet',person);voice.say('follow',person,{after:.9,ttl:1.5});tick();
  assert.equal(voice.stats.active,'greet');assert.equal(voice.stats.pending,'follow');
  assert.equal(voice.say('follow',person),false);
  tick(1.5,.86);assert.equal(ctx.sources.length,1);assert.equal(ctx.sources[0].stopAt,-1);
  assert.ok(Math.abs(voice.stats.elapsed-.86)<1e-6);
  tick(.16,.35);assert.equal(ctx.sources[0].stopAt,-1);assert.equal(ctx.sources.length,2);
  assert.equal(voice.stats.active,'follow');assert.equal(voice.stats.startedAt,voice.stats.time);
  assert.deepEqual(ctx.sources[1].startAt,[ctx.currentTime,1.4,.94]);
  tick(1);assert.equal(voice.stats.elapsed,.94);assert.equal(voice.speaking,false);
  voice.dispose();
});

test('only one reply survives, higher priority fades before takeover and a blocked exchange clears speech',async()=>{
  const {voice,ctx,tick,ready}=scene();await ready();
  voice.say('greet',person,{priority:2});tick();const first=ctx.sources[0],oldEnd=first.onended!;
  assert.equal(voice.say('wait',person,{priority:1}),false);
  voice.say('wait',person,{priority:2});voice.say('follow',person,{priority:2});
  assert.equal(voice.stats.pending,'follow');
  voice.say('there',person,{priority:3,after:.15});tick(.1);
  assert.equal(first.stopAt,-1);tick(.06);assert.ok(first.stopAt>ctx.currentTime);
  tick(.02);assert.equal(ctx.sources.length,1);tick(.02);assert.equal(voice.stats.active,'there');
  oldEnd();assert.equal(voice.stats.active,'there','late onended must not clear its successor');
  voice.say('wait',person,{priority:3,after:.4});
  tick(.01,.01,true);assert.equal(voice.stats.pending,null);assert.equal(voice.speaking,false);
  assert.equal(voice.say('greet',person),false);tick(1);assert.equal(ctx.sources.length,2);
  voice.dispose();
});

test('an inaudible or broken cue cannot interrupt a take and even priority yields to its final syllable',async()=>{
  const {voice,ctx,tick,ready}=scene();await ready();
  voice.say('greet',person);tick();
  for(const cue of ['unknown','constructor','invalid'])assert.equal(voice.say(cue,person),false);
  voice.say('bad',person,{priority:5});tick();
  voice.say('wait',{x:20,z:1},{priority:5});tick();
  assert.equal(ctx.sources[0].stopAt,-1);tick(1.04);
  voice.say('there',person,{priority:4});tick(.01);assert.equal(ctx.sources[0].stopAt,-1);
  tick(.14);assert.equal(voice.stats.active,'there');voice.dispose();
});

test('gesture delay and expiry use simulation time, never decoder or device time',async()=>{
  const {voice,ctx,tick}=scene();
  let resolve!:(clip:{duration:number})=>void;
  ctx.decodeAudioData=()=>new Promise(r=>{resolve=r;});
  voice.setEnabled(true);voice.say('wait',person,{after:.4,ttl:.2});
  await until(()=>!!resolve);tick(.15,17);assert.equal(voice.stats.pending,'wait');
  tick(.46,.01);assert.equal(voice.stats.pending,null);assert.equal(voice.stats.dropped,1);
  resolve({duration:5});await until(()=>voice.stats.ready);tick();assert.equal(ctx.sources.length,0);
  voice.say('greet',person,{after:.25});tick(.19,2);assert.equal(ctx.sources.length,0);
  tick(.07,.01);assert.equal(ctx.sources.length,1);
  voice.clear();tick(.1);assert.equal(voice.speaking,false);voice.dispose();
});

test('a muted decode cannot outlive its owner and a device interruption never replays a stale response',async()=>{
  const {voice,ctx,tick,requests}=scene();
  let late!:(clip:{duration:number})=>void;
  ctx.decodeAudioData=()=>new Promise(r=>{late=r;});
  voice.setEnabled(true);voice.say('greet',person);await until(()=>!!late);
  voice.setEnabled(false);assert.ok(requests[0].signal?.aborted);
  ctx.decodeAudioData=async()=>({duration:5});ctx.mono=true;voice.setEnabled(true);
  await until(()=>voice.stats.ready);late({duration:.1});await setImmediate();tick();
  assert.equal(ctx.sources.length,0);voice.say('there',person);tick();assert.equal(voice.stats.active,'there');
  assert.equal(ctx.pans.length,0);voice.say('wait',person);ctx.state='suspended';ctx.change!();
  assert.equal(ctx.sources[0].output,null);assert.equal(voice.stats.pending,null);
  ctx.state='running';ctx.change!();tick();assert.equal(voice.stats.played,1);
  voice.dispose();voice.setEnabled(true);assert.equal(voice.say('greet',person),false);
});

test('missing, corrupt and non-local files fail closed without blocking gameplay or retrying every tick',async()=>{
  for(const issue of ['local','missing','bytes','hash','decode']){
    let calls=0;
    const a={...atlas,file:issue==='local'?'https://example.invalid/dialog.mp3':atlas.file,
      bytes:issue==='bytes'?3:4,sha256:issue==='hash'?'0'.repeat(64):undefined};
    const {voice,ctx,tick}=scene(a,async()=>{calls++;return new Response(bytes,{status:issue==='missing'?404:200});});
    if(issue==='decode')ctx.decodeAudioData=async()=>{throw Error('codec');};
    voice.setEnabled(true);await until(()=>!!voice.stats.error);
    for(let i=0;i<20;i++){voice.say('wait',person);tick();}
    assert.equal(ctx.sources.length,0);assert.equal(calls,issue==='local'?0:1);voice.dispose();
  }
});

test('mute releases both the sounding line and delayed response without losing the decoded atlas',async()=>{
  const {voice,ctx,tick,requests,ready}=scene();await ready();
  voice.say('greet',person);tick();voice.say('follow',person,{after:1});
  const t=voice.stats.time;voice.setEnabled(false);tick(8);
  assert.equal(voice.stats.time,t);assert.equal(voice.stats.pending,null);
  assert.equal(ctx.sources[0].stopAt,0);assert.equal(ctx.sources[0].output,null);
  voice.setEnabled(true);tick(3);assert.equal(ctx.sources.length,1);
  voice.say('wait',person);tick();assert.equal(ctx.sources.length,2);assert.equal(requests.length,1);
  voice.dispose();assert.equal(ctx.sources[1].output,null);assert.equal(voice.speaking,false);
});

test('an unavailable audio source releases its nodes and leaves the world bus alone',async()=>{
  const {voice,ctx,tick,bus,ready}=scene();await ready();
  const world=new Link();bus.connect(world);
  const create=ctx.createBufferSource.bind(ctx);
  ctx.createBufferSource=()=>{const s=create();s.start=()=>{throw Error('device unavailable');};return s;};
  voice.say('greet',person);tick();assert.match(voice.stats.error??'',/device unavailable/);
  assert.equal(ctx.sources[0].output,null);assert.ok(ctx.gains.every(g=>g.output===null));
  assert.equal(voice.stats.played,0);voice.dispose();assert.equal(bus.output,world);
});
