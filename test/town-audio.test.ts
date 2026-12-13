import {test,type TestContext} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {VillageTape,villagePCM} from '../src/village-tape.ts';
import {VILLAGE_CUES,VILLAGE_TAPE} from '../src/foley-atlas.ts';
import {Sfx} from '../src/audio.ts';
import {FaunaAudio,faunaTake} from '../src/fauna-audio.ts';
import {faunaAudioManifest} from '../src/fauna-audio-manifest.ts';
import {bakeFoley,FOLEY_RATE,type Foley} from '../src/foley.ts';
import {TownAudio,actionCues,footing,type TownMix} from '../src/town-audio.ts';

class Param {
  value=0;
  cancelScheduledValues(){}
  setTargetAtTime(v:number){this.value=v;}
  setValueAtTime(v:number){this.value=v;}
  linearRampToValueAtTime(v:number){this.value=v;}
}
class Node {
  connected:unknown=null;
  connect(v:unknown){this.connected=v;}
  disconnect(){this.connected=null;}
}
class Src extends Node {
  onended:(()=>void)|null=null;
  playbackRate=new Param();
  started=-1;stopped=false;offset=0;duration=0;
  buffer:unknown|null=null;
  start(t:number,offset=0,duration=0){this.started=t;this.offset=offset;this.duration=duration;}
  stop(){this.stopped=true;}
}
class Pan extends Node {pan=new Param();}
class Context {
  state='running';currentTime=0;
  destination={};sources:Src[]=[];pans:Pan[]=[];buffers=0;
  createGain(){return Object.assign(new Node(),{gain:new Param()});}
  createStereoPanner(){const p=new Pan();this.pans.push(p);return p;}
  createBuffer(_channels:number,n:number,rate:number){
    this.buffers++;
    const data=new Float32Array(n);
    return {length:n,duration:n/rate,getChannelData:()=>data};
  }
  createBufferSource(){const s=new Src();this.sources.push(s);return s;}
}
const pos:TownMix={x:0,z:0,speed:0,yaw:0,height:6.5,inside:false,deck:false,night:false};
function setup(){
  const ctx=new Context();
  const audio=new TownAudio(ctx as unknown as AudioContext,ctx.createGain() as unknown as GainNode);
  const step=(dt:number,p:Partial<TownMix>={})=>{ctx.currentTime+=dt;audio.world(dt,{...pos,...p});};
  return {ctx,audio,step};
}
function install(t:TestContext){
  const win=globalThis.window,doc=globalThis.document;
  const fake={hidden:false};
  Object.assign(globalThis,{window:{AudioContext:Context},document:fake});
  t.after(()=>Object.assign(globalThis,{window:win,document:doc}));
  return fake;
}

test('original Foley samples are deterministic, finite, bounded and have quiet boundaries',()=>{
  const sounds:Foley[]=['dirt','stone','shore','deck','wade','mud','straw','hoof','peck','latch','grain','clay','coin','pour','grind','ember','linen','page','basket','wood','net'];
  let bytes=0;
  for(const sound of sounds){
    const a=bakeFoley(sound);bytes+=a.byteLength;
    assert.deepEqual(a,bakeFoley(sound));assert.ok(a.length<=FOLEY_RATE);
    let sum=0,peak=0,mean=0;
    for(const x of a){sum+=x*x;mean+=x;peak=Math.max(peak,Math.abs(x));}
    assert.ok(peak>=.77&&peak<.8,sound);
    assert.ok(Math.abs(mean/a.length)<.008,sound);
    const rms=Math.sqrt(sum/a.length);assert.ok(rms>.065&&rms<.19,sound);
    assert.ok(Math.abs(a[0])<1e-5&&Math.abs(a.at(-1)!)<1e-5,sound);
  }
  assert.ok(bytes<1024**2);
});

test('footsteps follow the four measured landings of each walk cycle at different frame rates',()=>{
  for(const fps of [30,60,120]){
    const {step,audio,ctx}=setup();
    for(let i=1;i<=fps*7;i++)step(1/fps,{walkTime:i/fps%(7/3),speed:2.5});
    assert.equal(audio.stats.steps,12);assert.equal(ctx.buffers,1);
    assert.ok(ctx.pans[0].pan.value>0&&ctx.pans[1].pan.value<0);
    for(let i=1;i<=fps*7;i++)step(1/fps,{walkTime:i/fps%(7/3),speed:0});
    assert.equal(audio.stats.steps,12);
  }
  const {step,audio}=setup();
  for(let i=0;i<140;i++)step(1/60,{speed:2.5});
  assert.equal(audio.stats.steps,4);
  for(let i=0;i<140;i++)step(1/60,{speed:5});
  assert.equal(audio.stats.steps,12);
});

test('live stride correction and a paused mixer cannot duplicate hero contacts',()=>{
  for(const fps of [15,30,60,120]){
    const {step,audio}=setup();
    let walkTime=0;
    const cycles=7/3;
    for(let i=0;i<fps*12;i++){
      const speed=i<fps*6?1.55:2.24;
      walkTime=(walkTime+speed/fps)%cycles;
      step(1/fps,{walkTime,speed:2.5});
    }
    const total=6*(1.55+2.24);
    const expected=4*Math.floor(total/cycles)+[.31,.91,1.46,2.055].filter(t=>total%cycles>=t).length;
    assert.equal(audio.stats.steps,expected);
    for(let i=0;i<fps;i++)step(1/fps,{walkTime,speed:2.5});
    assert.equal(audio.stats.steps,expected);
  }
});

test('the deck covers shallow water, indoor floor covers soil, the exposed shoreline has its own material',()=>{
  assert.equal(footing({...pos,deck:true,height:-.2}),'deck');
  assert.equal(footing({...pos,height:-.2}),'wade');
  assert.equal(footing({...pos,height:.48}),'shore');
  assert.equal(footing({...pos,height:.052}),'mud');
  const room={plan:{x:2,y:1,z:3,w:6,h:3,d:7,foundation:.6,variant:0,rot:Math.PI/2},
    fixtures:[{kind:'mat' as const,x:1,z:.2,radius:0,h:.04}]};
  assert.equal(footing({...pos,x:2.2,z:2,inside:room}),'straw');
  assert.equal(footing({...pos,x:2.2,z:1.3,inside:room}),'stone');
  assert.equal(footing({...pos,inside:true,height:.48}),'stone');
  assert.equal(footing(pos),'dirt');
});

test('coin effects require actual trade and tasks use distinct materials',()=>{
  const sounds=(id:string,service?:string,coins=0)=>actionCues(id,service,coins).map(c=>c.kind);
  assert.deepEqual(sounds('station:8','well'),['pour','wood']);
  assert.deepEqual(sounds('station:8','potter'),['clay']);
  assert.deepEqual(sounds('station:8','fruit',-1),['basket','coin']);
  assert.deepEqual(sounds('station:3','grains',2),['grain','coin','coin']);
  assert.deepEqual(sounds('door:20'),['latch']);
  assert.deepEqual(sounds('mill:1'),['grind','grind']);
  assert.deepEqual(sounds('oven:1'),['wood','ember']);
  assert.deepEqual(sounds('work:take-6'),['basket']);
  assert.deepEqual(sounds('work:table-3'),['wood']);
  assert.deepEqual(sounds('work:down'),['dirt']);
  assert.deepEqual(sounds('work:loose'),['linen']);
  assert.deepEqual(sounds('work:toss'),['linen']);
  assert.deepEqual(sounds('work:land','jar'),['clay','dirt']);
  assert.deepEqual(sounds('work:land','basket'),['basket','dirt']);
  assert.deepEqual(sounds('work:land','yarn'),['straw','dirt']);
  assert.deepEqual(sounds('work:crack','bowl'),['stone','clay','clay','clay']);
  assert.deepEqual(sounds('work:sweep-0'),['grain']);
  assert.deepEqual(sounds('ride:splash'),['net','wood']);
  assert.deepEqual(sounds('ride:other'),[]);
  assert.deepEqual(sounds('harbor:net'),[]);
  assert.deepEqual(sounds('harbor:net',undefined,1),['coin']);
  assert.deepEqual(sounds('unknown'),[]);
});

test('fishing audio follows actual contact, a single bite and the haul without rewarding repeated inputs',()=>{
  const {step,audio,ctx}=setup();
  type State=NonNullable<TownMix['fishing']>;
  const update=(phase:State['phase'],elapsed:number,casts=1)=>step(.1,{fishing:{phase,elapsed,casts}});
  update('idle',0,0);update('throw',.1);
  assert.equal(ctx.sources.length,1);
  for(let i=2;i<=12;i++)update('throw',i/10);
  assert.equal(ctx.sources.length,1);
  update('wait',1.3);
  assert.equal(ctx.sources.length,2);
  for(let i=14;i<=23;i++){
    audio.action('harbor:net');update('wait',i/10);
  }
  assert.equal(ctx.sources.length,2);
  update('strike',2.4);update('full',3.2);update('strike',4.3);
  assert.equal(ctx.sources.length,4);
  audio.action('harbor:net',undefined,1);update('haul',4.4);
  assert.equal(ctx.sources.length,7);
  update('haul',4.5);update('idle',5.6);update('throw',.9,2);
  assert.equal(ctx.sources.length,7);
});

test('only nearby residents move the stereo field and a stall must be staffed to make incidental sounds',()=>{
  const {step,audio,ctx}=setup();
  const person={x:3,z:0,id:1,speed:1.5,stride:0,station:{kind:'potter'}};
  for(let i=0;i<20;i++)step(.1,{people:[{...person,x:22,stride:i}]});
  assert.equal(ctx.sources.length,0);
  step(.1,{people:[person]});
  assert.equal(audio.stats.market,1);
  assert.ok(ctx.pans[0].pan.value>.8);
  step(.1,{yaw:Math.PI,people:[{...person,stride:Math.PI}]});
  assert.equal(audio.stats.people,1);
  assert.ok(ctx.pans[1].pan.value<-.8);
  for(let i=0;i<90;i++)step(.1,{people:[]});
  assert.equal(audio.stats.market,1);assert.equal(audio.stats.people,1);
});

test('a feeding turn is silent until grain lands, followed by three pecks, with no sound after the animal leaves',()=>{
  const {step,audio}=setup();
  const hen={x:1,z:1,id:'hen',kind:'chicken' as const,speed:0};
  for(let i=-20;i<=10;i++){
    step(.05,{animals:[{...hen,care:{response:'grain',elapsed:i*.05}}]});
  }
  assert.equal(audio.stats.animals,0);
  for(let i=11;i<54;i++)step(.05,{animals:[{...hen,care:{response:'grain',elapsed:i*.05}}]});
  assert.equal(audio.stats.animals,4);
  step(.05,{animals:[{...hen,kind:'donkey',speed:1}]});assert.equal(audio.stats.animals,5);
  for(let i=0;i<80;i++)step(.05,{animals:[{...hen,kind:'donkey',x:25,speed:1}]});
  assert.equal(audio.stats.animals,5);
});

test('audio has one unlock, bounded overlapping sounds and immediate silence when muted or hidden',t=>{
  const document=install(t),sfx=new Sfx();
  sfx.world(.1,pos);sfx.panel('worldmap',true);sfx.action('door:1');const initial=sfx.stats;assert.equal(initial.town,null);
  const ctx=sfx.start()!.context as unknown as Context;
  for(let i=0;i<50;i++)sfx.action('door:1');
  assert.equal(ctx.sources.length,8);assert.equal(ctx.buffers,1);
  sfx.setPaused(true);
  assert.ok(ctx.sources.every(s=>s.stopped&&s.connected===null&&s.buffer===null));
  sfx.world(.1,pos);sfx.action('mill:3');assert.equal(ctx.sources.length,8);
  sfx.panel('worldmap',true);assert.equal(sfx.stats.town?.panels,1);
  sfx.setMuted(true);assert.ok(ctx.sources.at(-1)?.stopped);
  sfx.panel('worldmap',false);assert.equal(ctx.sources.length,9);
  sfx.setMuted(false);sfx.panel('biblia',true);assert.equal(ctx.sources.length,10);
  document.hidden=true;sfx.setPaused(true);assert.ok(ctx.sources.at(-1)?.stopped);
  sfx.panel('biblia',false);assert.equal(ctx.sources.length,10);
  document.hidden=false;sfx.setPaused(false);
  ctx.state='suspended';sfx.action('door:1');assert.equal(ctx.sources.length,10);
  ctx.state='running';sfx.action('door:1');assert.equal(ctx.sources.length,11);
  ctx.sources.at(-1)!.onended!();assert.equal(sfx.stats.town?.active,0);
});

test('sample device failures are local to the optional effects',()=>{
  const {ctx,audio}=setup();
  ctx.createBuffer=()=>{throw Error('no PCM');};
  assert.doesNotThrow(()=>audio.action('water:5'));
  assert.match(audio.stats.error??'',/no PCM/);
  assert.equal(audio.stats.active,0);
});

test('the bray reuses three faded excerpts and protects against invalid or short material',()=>{
  const donkey=faunaAudioManifest().find(c=>c.kind==='donkey')!;
  const offsets=[0,1,2,3].map(event=>faunaTake(donkey,22.38,event).offset);
  assert.deepEqual(offsets,[.16,3.46,6.04,.16]);
  assert.equal(faunaTake(donkey,2,0).duration,2-.16);
  assert.deepEqual(faunaTake(donkey,1,2),{offset:0,duration:1});
  assert.deepEqual(faunaTake({...donkey,takes:[[NaN,2]]},3,0),{offset:0,duration:3});
});

test('nearby animals cannot stack the same recording or begin a bray with a mouthful of water',async()=>{
  const ctx=Object.assign(new Context(),{
    listener:{setPosition(){},setOrientation(){}},
    createPanner:()=>Object.assign(new Node(),{setPosition(){}}),
    decodeAudioData:async()=>({duration:22.38,sampleRate:24000,numberOfChannels:1,length:537120}),
  });
  const graph=new FaunaAudio(ctx as unknown as AudioContext,ctx.createGain() as unknown as GainNode,
    faunaAudioManifest(),{document:null,fetch:async()=>new Response(new Uint8Array([9,1,3]))});
  const ear={x:0,y:1.4,z:0,yaw:0};
  const herd=Array.from({length:5},(_,i)=>({id:String(i),x:i,y:0,z:-1,kind:'donkey' as const}));
  const advance=async(steps:number,busy:boolean)=>{
    for(let i=0;i<steps;i++){
      ctx.currentTime+=.25;
      graph.update(.25,ear,busy?herd.map(a=>({...a,care:{response:'water' as const}})):herd);
      await new Promise<void>(done=>setImmediate(done));
    }
  };
  graph.enable();await advance(35,true);
  assert.equal(graph.stats.loadedClips,0);assert.equal(ctx.sources.length,0);
  await advance(5,false);
  assert.equal(graph.stats.voices,1);assert.equal(ctx.sources[0].offset,.16);
  assert.equal(ctx.sources[0].duration,3.3);
  await advance(64,false);assert.equal(graph.stats.startedVoices,1);
  await advance(25,false);assert.equal(graph.stats.startedVoices,2);
  graph.dispose();assert.equal(graph.stats.voices,0);
});

const folder=new URL('../public/audio/vila/',import.meta.url);
const audioBytes=()=>new Uint8Array(readFileSync(new URL(VILLAGE_TAPE.file,folder)));
test('the 36 field excerpts have valid boundaries, credit records and integrity in one local PCM file',async()=>{
  const raw=audioBytes(),receipt=JSON.parse(readFileSync(new URL('SOURCES.json',folder),'utf8'));
  assert.equal(receipt.file,VILLAGE_TAPE.file);assert.equal(receipt.bytes,raw.length);
  assert.equal(createHash('sha256').update(raw).digest('hex'),VILLAGE_TAPE.sha256);
  assert.equal(receipt.sha256,VILLAGE_TAPE.sha256);
  const data=await villagePCM(raw.buffer);
  let frame=0,count=0;
  for(const [kind,cues] of Object.entries(VILLAGE_CUES)){
    for(let i=0;i<cues.length;i++){
      const [offset,n]=cues[i],meta=receipt.cues[kind][i];
      assert.deepEqual([offset,n],[meta.firstFrame,meta.frames]);assert.equal(frame,offset);
      assert.ok(n>1000&&n<VILLAGE_TAPE.rate);
      let peak=0;
      for(let j=offset;j<offset+n;j++)peak=Math.max(peak,Math.abs(data.getInt16(44+2*j,true)));
      assert.ok(peak>2100&&peak<=27100,kind);
      assert.equal(data.getInt16(44+offset*2,true),0);
      assert.equal(data.getInt16(44+(offset+n-1)*2,true),0);
      for(const [s] of meta.layers){
        const [id,file]=s.split(':'),src=receipt.sources[id];
        assert.equal(src.license,'CC0-1.0');assert.ok(src.author);assert.ok(src.sourceUrl.startsWith('https://'));
        assert.match(src.sourceSha256,/^[0-9a-f]{64}$/);
        if(file)assert.ok(src.members[file]?.sha256);
      }
      frame+=n;count++;
    }
  }
  assert.equal(count,36);assert.equal(frame*2+44,raw.length);
  raw[100]^=1;await assert.rejects(villagePCM(raw.buffer),/integrity/);
  raw[0]^=1;await assert.rejects(villagePCM(raw.buffer),/header/);
});

test('field audio is fetched once, only while running, then cycles independent slices of one shared buffer',async()=>{
  const ctx=new Context();let requests=0;
  const tape=new VillageTape(ctx as unknown as AudioContext,async url=>{
    requests++;assert.ok(String(url).endsWith('/audio/vila/'+VILLAGE_TAPE.file));
    return new Response(audioBytes());
  });
  ctx.state='suspended';tape.start();assert.equal(requests,0);
  ctx.state='running';tape.start();tape.start();
  assert.equal(requests,1);assert.equal(tape.next('dirt'),null);
  while(tape.stats.pending)await new Promise<void>(resolve=>setImmediate(resolve));
  assert.equal(tape.stats.error,null);assert.equal(tape.stats.ready,true);
  tape.start();assert.equal(requests,1);assert.equal(ctx.buffers,1);
  const takes=Array.from({length:5},()=>tape.next('deck')!);
  assert.equal(new Set(takes.map(t=>t.offset)).size,4);
  assert.equal(takes[0].offset,takes[4].offset);
  assert.ok(takes.every(t=>t.buffer===takes[0].buffer));
  assert.equal(tape.next('clay'),null);
  assert.ok(tape.bytes<1.6e6);
});

test('pausing cancels an optional transfer and a bad response leaves the synthesis fallback available',async()=>{
  const ctx=new Context();let requests=0;
  const tape=new VillageTape(ctx as unknown as AudioContext,async (_url,init)=>{
    if(++requests!==1)return new Response(new Uint8Array([1,2]));
    return new Promise((_res,rej)=>init?.signal?.addEventListener('abort',()=>rej(Error('aborted'))));
  });
  tape.start();tape.pause();tape.start();
  while(tape.stats.pending)await new Promise<void>(resolve=>setImmediate(resolve));
  assert.ok(tape.stats.error);assert.equal(tape.stats.ready,false);assert.equal(tape.next('deck'),null);
  tape.start();assert.equal(requests,2);
});
