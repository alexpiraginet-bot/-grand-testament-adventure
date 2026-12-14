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
import {Traversal,type TravelSpace} from '../src/traversal.ts';
import {Group} from 'three/webgpu';
import {BOAT_SPOT,harborRide} from '../src/harbor-ride.ts';
import type {HarborMaterials} from '../src/harbor-mesh.ts';
import {lakeElevation,lakeSampler} from '../src/lake-surface.ts';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {harborLayout} from '../src/harbor-pier.ts';
import {BOATS,boatPose} from '../src/harbor-fleet.ts';
import {firstPierAccess,firstPierSpot} from '../src/first-pier-access.ts';
import {FirstPierChannel,PIER_BOATS} from '../src/first-pier-channel.ts';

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
  const sounds:Foley[]=['dirt','stone','shore','deck','wade','mud','straw','hoof','peck','latch','grain','clay','coin','pour','grind','ember','linen','page','basket','wood','net','brush','settle','plunge','pull','skip'];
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

const grounded={wet:false,airborne:false,swim:0,stroke:0,depth:0,land:0,splash:0,leap:false,bump:0};
const floating={...grounded,wet:true,swim:1,depth:2};
test('a real dive crosses the surface once and breathes only after buoyancy takes the load',()=>{
  const water:TravelSpace={support:()=>-4,ceiling:()=>Infinity,move:(p,x,z)=>({x:p.x+x,z:p.z+z})};
  for(const hz of [12,15,24,30,60,120])for(const seat of [.17,.438,1.4]){
    const {step,audio}=setup(),m=new Traversal(),b={pos:{x:0,z:0},heading:0};
    m.jumpOverboard(b,seat,0);
    let inputs=0,breaths=0,max=0;
    for(let i=0;i<3*hz;i++){
      m.update(1/hz,b,{x:0,z:seat>.2?-1:0,run:true,jump:false},water);
      if(m.splash>0)inputs++;
      const {wet,airborne,swim,stroke,depth,landed:land,splash,leap}=m;
      step(1/hz,{speed:Math.hypot(m.vx,m.vz),height:m.y,heading:0,
        traversal:{wet,airborne,swim,stroke,depth,land,splash,leap,bump:0}});
      const a=audio.stats;
      if(a.breaths>breaths)assert.ok(m.swimming&&m.swim>.82&&!m.airborne);
      max=Math.max(max,a.active);breaths=a.breaths;
    }
    assert.equal(inputs,2);assert.equal(audio.stats.splashes,1);
    assert.equal(breaths,1);assert.equal(audio.stats.steps,0);assert.ok(max<=4);
  }
});

test('a breath is short, nonverbal and cancelled by an interrupted entry',()=>{
  const a=bakeFoley('inhale');
  assert.ok(a.byteLength<39000&&a.every(x=>Number.isFinite(x)&&Math.abs(x)<.8));
  assert.ok(Math.abs(a[0])+Math.abs(a.at(-1)!)<1e-6);
  for(const reason of ['pause','talk','dry','climb','shallow']){
    const {step,audio}=setup();
    step(.05,{traversal:{...floating,airborne:true,swim:0,depth:reason==='shallow'?.57:2,splash:.8}});
    if(reason==='pause')audio.stop();
    for(let i=0;i<25;i++)step(.08,{dialogue:reason==='talk'&&i<12,
      traversal:{...floating,wet:reason!=='dry'||i>1,climbing:reason==='climb'&&i<4}});
    assert.equal(audio.stats.breaths,0,reason);
  }
});

test('foot contacts swap ears from the front, hands and heels separate in a side view',()=>{
  function contact(yaw:number){
    const {step,ctx}=setup();
    step(.02,{speed:2.4,heading:0,yaw,walkTime:.31,traversal:grounded});
    return ctx.pans[0].pan.value;
  }
  assert.ok(contact(0)>0&&contact(Math.PI)<0);
  for(const yaw of [-Math.PI/2,Math.PI/2]){
    const {step,ctx}=setup();
    for(let i=0;i<26;i++)step(1/30,{speed:2.2,heading:0,yaw,traversal:{...floating,stroke:2*Math.PI*i/30}});
    assert.ok(ctx.pans[0].pan.value*yaw<0);
    assert.ok(ctx.pans.at(-1)!.pan.value*yaw>0);
  }
  const {step,ctx}=setup();
  step(.05,{traversal:{...grounded,climbing:true,grabbed:true,stone:true}});
  assert.equal((ctx.sources[0].buffer as AudioBuffer).length,bakeFoley('stone').length);
});

test('hard dry landings separate the impact and second support without amplifying the wet contact',()=>{
  const impact=(land:number,wet:boolean)=>{
    const {step,ctx}=setup();
    step(.05,{traversal:{...grounded,land,wet}});
    const [a,b]=ctx.sources;
    assert.equal(ctx.sources.length,2);
    return {gain:(b.connected as GainNode).gain.value,delay:b.started-a.started};
  };
  const strong=impact(1,false),light=impact(.4,false),wet=impact(1,true);
  assert.ok(strong.delay>light.delay+.03&&strong.delay<.055);
  assert.ok(strong.gain>wet.gain*1.45&&strong.gain<.23);
  assert.equal(wet.delay,light.delay);
  const {step,audio}=setup();
  step(.05,{walkTime:.05,traversal:{...grounded,land:.95}});
  for(let i=1;i<=3;i++)step(.05,{speed:3,walkTime:.05+i*.09,traversal:grounded});
  assert.equal(audio.stats.steps,0);
  for(let i=4;i<=10;i++)step(.05,{speed:3,walkTime:.05+i*.09,traversal:grounded});
  assert.equal(audio.stats.steps,1);
});
test('jump pushes off the last support and a landing on another surface replaces the simultaneous stride',()=>{
  const {step,audio,ctx}=setup();
  step(.01,{deck:true,traversal:grounded});
  step(.01,{speed:4,walkTime:.31,height:1,traversal:{...grounded,airborne:true,leap:true}});
  assert.equal(audio.stats.leaps,1);assert.equal(audio.stats.steps,0);
  assert.equal((ctx.sources[0].buffer as AudioBuffer).length,bakeFoley('deck').length);
  for(let k=1;k<=30;k++)step(.02,{speed:4,walkTime:.31+.036*k,traversal:{...grounded,airborne:true}});
  assert.equal(audio.stats.steps,0);assert.equal(ctx.sources.length,2);
  step(.05,{inside:true,speed:3,walkTime:1.46,traversal:{...grounded,land:.96}});
  assert.equal(audio.stats.landings,1);assert.equal(audio.stats.surface,'stone');
  assert.equal((ctx.sources[2].buffer as AudioBuffer).length,bakeFoley('stone').length);
  assert.equal((ctx.sources[3].buffer as AudioBuffer).length,bakeFoley('settle').length);
  assert.equal(audio.stats.steps,0);
  for(let k=1;k<=6;k++)step(.05,{speed:2.5,walkTime:1.46+.1*k,traversal:grounded});
  assert.equal(audio.stats.steps,1);
});

test('fall height changes the landing strength and water absorbs an entry without a dry impact',()=>{
  const contact=(land:number,dialogue=false)=>{
    const {step,ctx}=setup();
    step(.025,{dialogue,traversal:{...grounded,land}});
    return (ctx.sources[0].connected as GainNode).gain.value;
  };
  assert.ok(contact(.96)>2*contact(.1));
  assert.ok(contact(.7,true)<contact(.7)*.7);
  const {step,audio,ctx}=setup();
  step(.05,{height:-.5,walkTime:.26,speed:4,traversal:{...floating,splash:.8,land:.7}});
  assert.equal(audio.stats.splashes,1);assert.equal(audio.stats.landings,0);assert.equal(audio.stats.steps,0);
  assert.equal((ctx.sources[0].buffer as AudioBuffer).length,bakeFoley('plunge').length);
  step(.1,{traversal:{...floating,swim:0,airborne:true}});
  step(.1,{traversal:{...floating,splash:.23}});
  assert.equal(audio.stats.splashes,1);
  for(let i=0;i<60;i++)step(.05,{speed:0,walkTime:i*.05,traversal:{...floating,stroke:i*.32}});
  assert.equal(ctx.sources.length,2);
  step(.05,{speed:2,traversal:{...floating,splash:.28}});
  assert.equal(audio.stats.splashes,2);
  assert.equal((ctx.sources[2].buffer as AudioBuffer).length,bakeFoley('pull').length);
});

test('shallows sound as the sole touches water and do not retrigger immediately after leaving it',()=>{
  const {step,audio}=setup();
  const wet={...grounded,wet:true,depth:.24};
  step(.02,{speed:2,walkTime:.235,traversal:wet});
  step(.02,{speed:2,walkTime:.262,traversal:wet});
  assert.equal(audio.stats.steps,1);assert.equal(audio.stats.surface,'wade');
  step(.04,{speed:2,walkTime:.312,height:.01,traversal:grounded});
  assert.equal(audio.stats.steps,1);assert.equal(audio.stats.surface,'mud');
});

test('breaststroke pull and kick follow the actual phase across wrap, stalls and frame rates',()=>{
  for(const fps of [12,15,24,29,30,60,120]){
    const {step,audio,ctx}=setup();
    for(let i=0;i<=fps*8;i++){
      const phase=i/fps*2*Math.PI;
      const stroke=fps%4===0?phase:phase%(2*Math.PI);
      step(1/fps,{speed:1.75,walkTime:i/fps,traversal:{...floating,stroke}});
    }
    assert.equal(audio.stats.strokes,8,'pull at '+fps);
    assert.equal(audio.stats.kicks,8,'kick at '+fps);
    assert.equal(audio.stats.steps,0);
    assert.equal(ctx.buffers,2);
    for(let i=0;i<fps;i++)step(1/fps,{speed:1.75,traversal:floating});
    assert.equal(audio.stats.strokes,8);assert.equal(audio.stats.kicks,8);
    step(1/fps,{speed:1.75,traversal:{...floating,stroke:2.4}});
    assert.equal(audio.stats.strokes,8);
    audio.stop();
    step(1/fps,{speed:1.75,traversal:{...floating,stroke:4.78}});
    assert.equal(audio.stats.kicks,8);assert.equal(audio.stats.active,0);
  }
});

test('passing cloth uses a signed stereo field and pause stops its delayed fold',t=>{
  install(t);const sfx=new Sfx(),ctx=sfx.start()!.context as unknown as Context;
  for(const bump of [-.85,.88]){
    sfx.world(.05,{...pos,traversal:{...grounded,bump}});
    const [brush,fold]=ctx.sources.slice(-2);
    assert.equal((brush.buffer as AudioBuffer).length,bakeFoley('brush').length);
    assert.equal((fold.buffer as AudioBuffer).length,bakeFoley('linen').length);
    assert.ok(ctx.pans.at(-1)!.pan.value*bump>0);assert.ok(fold.started>brush.started);
  }
  sfx.setPaused(true);
  assert.ok(ctx.sources.every(s=>s.stopped&&!s.buffer));
  sfx.world(.05,{...pos,traversal:{...floating,splash:.9}});
  sfx.setPaused(false);sfx.setMuted(true);
  sfx.world(.05,{...pos,traversal:{...grounded,bump:.7}});
  assert.equal(sfx.stats.town?.brushes,2);assert.equal(sfx.stats.town?.splashes,0);
});

test('an optional idle slice prepares at most one effect, respects pause and reuses the cache',t=>{
  install(t);
  let id=0;
  const queue=new Map<number,IdleRequestCallback>();
  Object.assign(window,{
    requestIdleCallback(fn:IdleRequestCallback){queue.set(++id,fn);return id;},
    cancelIdleCallback(i:number){queue.delete(i);},
  });
  const pump=(ms:number)=>{
    const fn=queue.get(id)!;
    queue.delete(id);fn({didTimeout:false,timeRemaining:()=>ms});
  };
  const {step,audio,ctx}=setup();
  const frame=()=>step(.1,{traversal:grounded});
  frame();frame();assert.equal(queue.size,1);
  pump(.5);assert.equal(ctx.buffers,0);
  for(let i=0;i<6;i++)frame();
  pump(24);assert.equal(ctx.buffers,1);
  frame();audio.stop();assert.equal(queue.size,0);
  for(let i=0;i<4;i++){frame();pump(24);}
  frame();assert.equal(queue.size,0);assert.equal(ctx.sources.length,0);
  assert.equal(ctx.buffers,5);assert.ok(audio.stats.bytes<192000);
  step(.05,{traversal:{...floating,splash:.84}});
  assert.equal(ctx.buffers,6); // Cached plunge and the first field-audio fallback.
  const p={pos:firstPierSpot(0),heading:0};
  const access=firstPierAccess({state:()=> 'tied',canBoard:()=>true,pose:()=>boatPose(BOATS[0],0,0),
    launch:()=>true,complete:()=>false});
  const ride={access,helm:null,crossing:true,velocity:{x:0,z:0},helmPose:{y:0},voyage:{sail:0}};
  const advance=()=>{access.tick(p,.05);step(.05,{ride,...p.pos});};
  advance();assert.equal(queue.size,0);
  access.use('ride:pier-0',p);
  advance();pump(.1);assert.equal(ctx.buffers,6);
  advance();pump(19);assert.equal(ctx.buffers,7);
  advance();audio.stop();assert.equal(queue.size,0);
  advance();pump(19);assert.equal(ctx.buffers,8);
  for(let i=0;i<14;i++)advance();
  assert.equal(queue.size,0);assert.equal(ctx.buffers,8);assert.equal(audio.stats.extensions,1);
  // A deep entry makes the intake eligible. It must not play while
  // the idle job runs, or allocate a second buffer on surfacing.
  step(.05,{traversal:{...floating,swim:0,splash:.86}});
  pump(1);assert.equal(ctx.buffers,8);
  for(let i=0;i<3;i++)step(.05,{traversal:floating});
  pump(19);assert.equal(ctx.buffers,9);assert.equal(audio.stats.breaths,0);
  for(let i=0;i<12;i++)step(.05,{traversal:floating});
  assert.equal(queue.size,0);assert.equal(ctx.buffers,9);assert.equal(audio.stats.breaths,1);
});

test('hands and sleeves sound once on a climb, with footsteps disabled until the body is supported',()=>{
  const {step,audio,ctx}=setup();
  for(let i=0;i<20;i++){
    const state=i<9?floating:grounded;
    step(.05,{speed:1.3,walkTime:i*.066,deck:i>13,traversal:{...state,grabbed:i===0,climbing:true}});
  }
  assert.equal(audio.stats.grabs,1);assert.equal(audio.stats.steps,0);
  assert.equal(ctx.sources.length,2);
  assert.ok(ctx.sources[0].started>=.1&&ctx.sources[0].started<.18);
  assert.ok(ctx.sources[1].started>ctx.sources[0].started);
  step(.08,{speed:1.8,walkTime:1.47,deck:true,traversal:grounded});
  assert.equal(audio.stats.steps,1);assert.equal(audio.stats.surface,'deck');
});

test('each skipping stone contact is gated, spatialized and softer and higher at lower energy',t=>{
  const doc=install(t),sfx=new Sfx(),ctx=sfx.start()!.context as unknown as Context;
  sfx.skip(0);sfx.skip(-.8);sfx.skip(Infinity);sfx.skip(1,NaN);
  assert.equal(ctx.sources.length,0);
  sfx.skip(1,-.8);sfx.skip(.13,.64);
  const [a,b]=ctx.sources;
  assert.ok(a.playbackRate.value<b.playbackRate.value);
  assert.ok((a.connected as GainNode).gain.value>(b.connected as GainNode).gain.value);
  assert.ok(ctx.pans[0].pan.value<0&&ctx.pans[1].pan.value>0);
  assert.equal(ctx.buffers,1);assert.equal(sfx.stats.town?.skips,2);
  sfx.setPaused(true);sfx.skip(.6);sfx.setPaused(false);
  sfx.setMuted(true);sfx.skip(.6);sfx.setMuted(false);doc.hidden=true;sfx.skip(.6);
  assert.equal(sfx.stats.town?.skips,2);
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

test('the three mono lake effects have smooth edges and a combined 121 KiB budget',()=>{
  let size=0;
  for(const kind of ['warp','corks','handle'] as const){
    const a=bakeFoley(kind);
    size+=a.byteLength;assert.deepEqual(a,bakeFoley(kind));
    assert.equal(a[0],0);assert.ok(Math.abs(a.at(-1)!)<1e-5);
    const rms=Math.sqrt(a.reduce((s,x)=>s+x*x,0)/a.length);
    assert.ok(rms>.065&&rms<.13);
    assert.ok(a.every(x=>Number.isFinite(x)&&Math.abs(x)<.8));
  }
  assert.ok(size<=121*1024);
});

test('the real helm releases the warp once on actual motion and settles once on disembarking',()=>{
  for(const fps of [12,60,120]){
    const {audio,step}=setup(),dt=1/fps;
    const ride=harborRide(new Group(),{} as HarborMaterials,false,lakeElevation);
    const player={pos:{...BOAT_SPOT},heading:0},cam={idle:0,yaw:0,pitch:.2};
    let t=0;
    const update=(seconds:number)=>{
      for(let i=0;i<seconds*fps;i++){
        ride.tick(player,cam,{run:false,move:{x:0,y:0}},false,dt,t+=dt);
        step(dt,{ride});
      }
    };
    ride.use('ride:board',player,cam,true,false);audio.action('ride:board');update(1);
    assert.equal(ride.active,false);assert.equal(audio.stats.departures,0);
    ride.use('ride:board',player,cam,false,false);update(2);
    assert.equal(audio.stats.departures,0);
    update(3);assert.equal(audio.stats.departures,1);
    audio.stop();update(8);
    assert.equal(ride.snapshot().phase,'free');
    ride.use('ride:home',player,cam,false,false);update(13);
    assert.equal(ride.snapshot().phase,'moored');
    ride.use('ride:land',player,cam,false,false);update(4);
    assert.equal(ride.active,false);assert.equal(audio.stats.departures,1);
    assert.equal(audio.stats.moorings,1);assert.equal(audio.stats.sheets,0);
  }
});

test('the two gangway samples have soft edges and fit in 81 KiB',()=>{
  let bytes=0;
  for(const kind of ['gangway','hitch'] as const){
    const a=bakeFoley(kind);
    bytes+=a.byteLength;assert.deepEqual(a,bakeFoley(kind));
    assert.ok(a.every(x=>Number.isFinite(x)&&Math.abs(x)<.8));
    assert.ok(Math.abs(a[0])+Math.abs(a.at(-1)!)<1e-5);
    const rms=Math.sqrt(a.reduce((n,x)=>n+x*x,0)/a.length);
    assert.ok(rms>.07&&rms<.15);
  }
  assert.ok(bytes<=81*1024);
});

test('the three pier passages sound the gangway and pole without doubling hull or oar contacts',()=>{
  const read=(name:string)=>JSON.parse(readFileSync(new URL('../public/world/cafarnaum'+name+'.json',import.meta.url),'utf8'));
  const world=new Terrain(read(''),decodeHeights(read('-heights'))),layout=harborLayout(world);
  for(const hz of [12,60]){
    const dt=1/hz,mobile=hz===12;
    const ride=harborRide(new Group(),{} as HarborMaterials,mobile,lakeSampler(world,mobile),world,layout.solids);
    const cam={idle:0,yaw:0,pitch:.2},m=ride.mooring!;
    let clock=0;
    for(const id of PIER_BOATS){
      const {x,z}=firstPierSpot(id),body={pos:{x,z},heading:0};
      const {audio,step,ctx}=setup();
      let max=0;
      const tick=()=>{
        ride.prepareFleet(clock+=dt,dt);
        ride.tick(body,cam,{move:{x:0,y:m.channel?.inputSign??0},run:false},false,dt,clock);
        step(dt,{ride,deck:true,...body.pos,speed:ride.access?.speed??0});
        max=Math.max(max,audio.stats.active);
      };
      const use=(id:string)=>ride.use('ride:'+id,body,cam,false,false);
      use('pier-'+id);
      for(let k=0;k<24*hz&&m.state(id)!=='free';k++)tick();
      assert.equal(m.state(id),'free');assert.equal(audio.stats.poles,1);
      assert.equal(audio.stats.extensions,1);assert.equal(audio.stats.retractions,1);
      assert.ok(ctx.pans[0].pan.value*(id===0?-1:1)>0);
      use('moor');
      for(let k=0;k<24*hz&&ride.active;k++)tick();
      assert.equal(m.state(id),'tied');assert.equal(ride.active,false);
      const a=audio.stats;
      assert.equal(a.poles,2);assert.equal(a.extensions,2);assert.equal(a.retractions,2);
      assert.equal(a.departures,1);assert.equal(a.moorings,1);
      assert.equal(a.actions,0);assert.equal(a.splashes,0);
      assert.ok(a.steps>0&&max<=4);assert.equal(a.error,null);
    }
  }
});

test('an occupied gangway holds silently and a failed launch follows the actual walk back',()=>{
  const {audio,step,ctx}=setup(),spot=firstPierSpot(0),body={pos:{x:spot.x,z:spot.z},heading:0};
  let busy=false;
  const access=firstPierAccess({state:()=> 'tied',canBoard:()=>true,pose:()=>boatPose(BOATS[0],0,0),
    launch:()=>false,complete:()=>false},()=>busy);
  const ride={access,helm:null,crossing:true,velocity:{x:0,z:0},helmPose:{y:0},voyage:{sail:0}};
  const tick=()=>{access.tick(body,.05);step(.05,{ride,...body.pos});};
  for(const id of ['ride:pier-0','ride:moor','ride:hold','ride:assist','ride:abort'])audio.action(id);
  assert.equal(ctx.sources.length,0);
  access.use('ride:pier-0',body);
  for(let i=0;i<10;i++)tick();
  assert.equal(audio.stats.extensions,1);
  busy=true;
  for(let i=0;i<120;i++)tick();
  assert.ok(access.diagnostics()?.blocked);assert.equal(ctx.sources.length,1);
  audio.stop();assert.ok(ctx.sources.every(x=>x.stopped&&!x.buffer));
  busy=false;
  for(let i=0;i<240&&access.active;i++)tick();
  assert.ok(!access.active);assert.equal(audio.stats.departures,0);
  assert.equal(audio.stats.extensions,2);assert.equal(audio.stats.retractions,2);
  // The same blade must still sound the same after handling a board.
  const other=setup();
  audio.stop();audio.action('ride:splash');other.audio.action('ride:splash');
  const levels=(v:Src)=>[v.playbackRate.value,(v.connected as GainNode).gain.value];
  assert.deepEqual(ctx.sources.slice(-2).map(levels),other.ctx.sources.map(levels));
});

test('blocked channels and stops stay quiet, a fresh blade contact takes priority over its cradle',()=>{
  const {audio,step}=setup(),channel=FirstPierChannel.launch(2,0);
  const ride={helm:2,crossing:false,velocity:{x:0,z:0},helmPose:{y:0},voyage:{sail:0},mooring:{channel}};
  let clock=0;
  const tick=(power:number,block=false)=>{
    channel.tick({move:{x:0,y:power},run:true},.05,clock+=.05,
      ()=>block?{kind:'fleet',depth:0,nx:1,nz:0}:null);
    step(.05,{ride});
  };
  for(let i=0;i<60;i++)tick(1,true);
  assert.equal(channel.stage,'blocked');assert.equal(audio.stats.poles,0);
  for(let i=0;i<180&&channel.stowed<.96;i++)tick(1);
  assert.ok(channel.stowed>=.96);
  audio.action('ride:splash');
  for(let i=0;i<60;i++)tick(0);
  assert.equal(audio.stats.actions,1);assert.equal(audio.stats.poles,0);
  for(let i=0;i<30;i++)tick(-1);
  assert.equal(audio.stats.poles,1);
  audio.stop();step(.05,{ride});assert.equal(audio.stats.active,0);
});

test('a two-minute sail varies the water along the hull and never stacks it over the blades',()=>{
  const {audio,step,ctx}=setup();
  const ride={helm:4,velocity:{x:5.6,z:0},crossing:false,voyage:{sail:0},helmPose:{y:0}};
  const times:number[]=[],samples:number[]=[];
  let active=0;
  for(let i=0;i<3600;i++){
    const t=i/30;
    ride.voyage.sail=Math.min(1,t/2,(120-t)/2);
    ride.helmPose.y=lakeElevation(t*5.6,410,t);
    const started=audio.stats.washes;
    step(1/30,{ride});
    if(audio.stats.washes>started){
      const end=ctx.sources.at(-1)!;
      times.push(end.started);samples.push((end.buffer as AudioBuffer).length);
    }
    active=Math.max(active,audio.stats.active);
  }
  assert.equal(audio.stats.departures,0);assert.equal(audio.stats.sheets,2);
  assert.ok(active<=4);assert.equal(new Set(samples).size,3);
  assert.ok(samples.length>55&&samples.length<110);
  const gaps=times.slice(1).map((t,i)=>t-times[i]);
  assert.ok(Math.min(...gaps)>.76&&Math.max(...gaps)-Math.min(...gaps)>.75);
  const before=audio.stats.washes;
  for(let i=0;i<300;i++){
    if(i%21===0)audio.action('ride:splash');
    step(1/30,{ride});
  }
  assert.equal(audio.stats.washes,before);
  assert.equal(audio.stats.error,null);
});

test('the floating handle follows the wave, falls off at distance and swaps ears with the camera',()=>{
  function pass(x:number,yaw:number,fps=60,dialogue=false){
    const {step,ctx,audio}=setup();
    let loud=0,last=0;
    for(let i=0;i<20*fps;i++){
      const y=lakeElevation(-23,363,i/fps);
      step(1/fps,{yaw,dialogue,creel:{x,y,z:0}});
      if(!loud&&ctx.sources.length)loud=(ctx.sources[0].connected as GainNode).gain.value;
      if(ctx.sources.length>last&&last){
        assert.ok(ctx.sources[last].started-ctx.sources[last-1].started>=1.24);
      }
      last=ctx.sources.length;
    }
    for(let i=0;i<90;i++)step(1/fps,{creel:null});
    assert.equal(audio.stats.rattles,last);
    return {loud,last,pan:ctx.pans[0]?.pan.value,buffers:ctx.buffers};
  }
  const near=pass(4,0),far=pass(8,Math.PI);
  assert.ok(near.last>=5&&near.last<=9);assert.equal(near.buffers,2);
  assert.equal(near.last,far.last);assert.ok(near.pan>.8&&far.pan<-.8);
  assert.ok(near.loud>1.7*far.loud&&far.loud>.012);
  assert.ok(pass(4,0,60,true).loud<near.loud*.5);
  for(const fps of [15,30,120])assert.equal(pass(6,0,fps).last,near.last);
  assert.equal(pass(12,0).last,0);
});

test('a weak wave can guide a passing boat before the pickup radius, without rattling at rest',()=>{
  for(const fps of [15,30,60]){
    const {step,audio}=setup();
    for(let i=0;i<fps;i++)step(1/fps,{creel:{x:6,y:0,z:0}});
    assert.equal(audio.stats.rattles,0);
    for(let i=0;9-7*i/fps>2.65;i++){
      const t=i/fps;
      step(1/fps,{creel:{x:9-7*t,y:.012*Math.cos(.78*t),z:0}});
    }
    assert.equal(audio.stats.rattles,1);
  }
});

test('the pilot of an auxiliary sailboat can sheet in, ease off and correct without chatter',()=>{
  const {step,audio}=setup();
  const ride={helm:6,sailTrim:0,velocity:{x:0,z:0},crossing:false,voyage:{sail:0},helmPose:{y:0}};
  step(.1,{ride});
  for(let i=0;i<10;i++){ride.sailTrim=i%2?0:.62;step(.1,{ride});}
  assert.equal(audio.stats.sheets,1);
  for(let i=0;i<20;i++)step(.1,{ride});
  assert.equal(audio.stats.sheets,2);
});

test('still water stays quiet, pickup drains and return settles, pauses cancel each delayed tail',t=>{
  const doc=install(t),sfx=new Sfx(),ctx=sfx.start()!.context as unknown as Context;
  for(let i=0;i<100;i++)sfx.world(.1,{...pos,creel:{x:5,z:0,y:i<45?0:.1}});
  assert.equal(ctx.sources.length,0);
  const cues=(id:string)=>actionCues(id).map(c=>c.kind);
  assert.deepEqual(cues('shore:fill'),['pull','pour']);
  assert.deepEqual(cues('basket:pick'),['handle','pour']);
  assert.deepEqual(cues('basket:give'),['basket','corks']);
  assert.deepEqual(cues('basket:help'),[]);
  assert.deepEqual(cues('basket:offer'),[]);
  sfx.action('basket:pick');sfx.action('basket:give');
  assert.equal(ctx.sources.length,4);
  for(const j of [0,2])assert.ok(ctx.sources[j+1].started>ctx.sources[j].started);
  sfx.setPaused(true);assert.ok(ctx.sources.every(s=>s.stopped&&!s.buffer));
  sfx.action('basket:pick');sfx.setPaused(false);sfx.setMuted(true);sfx.action('basket:give');
  sfx.setMuted(false);doc.hidden=true;sfx.action('shore:fill');
  assert.equal(ctx.sources.length,4);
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
  for(const kind of ['dirt','stone','shore','mud','wade'] as const){
    const count=VILLAGE_CUES[kind].length,sets=count*(count-1);
    const order=Array.from({length:(sets+1)*count},()=>tape.next(kind)!.offset);
    const groups=Array.from({length:sets},(_,i)=>order.slice(i*count,(i+1)*count));
    assert.ok(order.every((x,i)=>!i||x!==order[i-1]));
    assert.ok(groups.every(g=>new Set(g).size===count));
    assert.equal(new Set(groups.map(g=>g.join())).size,sets);
    assert.deepEqual(groups[0],order.slice(-count));
  }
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
