import {test,type TestContext} from 'node:test';
import assert from 'node:assert/strict';
import {Sfx} from '../src/audio.ts';
import {TownAudio,type TownMix,type TraversalMix} from '../src/town-audio.ts';

class Param {
  value=0;targets:{value:number,time:number,tau:number}[]=[];
  setTargetAtTime(value:number,time:number,tau:number){this.targets.push({value,time,tau});this.value=value;}
  setValueAtTime(value:number){this.value=value;}
  linearRampToValueAtTime(value:number){this.value=value;}
  exponentialRampToValueAtTime(value:number){this.value=value;}
  cancelScheduledValues(){}
}
class Link {
  output:Link|null=null;
  connect(to:Link){this.output=to;}
  disconnect(){this.output=null;}
}
class Gain extends Link {gain=new Param();}
class LowPass extends Link {type='';frequency=new Param();Q=new Param();}
class Source extends Link {
  frequency=new Param();playbackRate=new Param();duration=0;stopped=false;
  start(_t:number,_offset?:number,duration=0){this.duration=duration;}
  stop(){this.stopped=true;}
}
class Device {
  state='running';currentTime=0;sampleRate=48000;destination=new Link();
  gains:Gain[]=[];filters:LowPass[]=[];tones:Source[]=[];voices:Source[]=[];
  createGain(){const g=new Gain();this.gains.push(g);return g;}
  createBiquadFilter(){const f=new LowPass();this.filters.push(f);return f;}
  createOscillator(){const o=new Source();this.tones.push(o);return o;}
  createBufferSource(){const v=new Source();this.voices.push(v);return v;}
  createBuffer(_channels:number,length:number,rate:number){
    const data=new Float32Array(length);
    return {length,duration:length/rate,getChannelData:()=>data};
  }
}
function install(t:TestContext,filter=true){
  const window=globalThis.window,document=globalThis.document;
  const page={hidden:false},devices:Device[]=[];
  class Context extends Device {
    constructor(){super();devices.push(this);}
    createBiquadFilter(){if(!filter)throw Error('filter unavailable');return super.createBiquadFilter();}
  }
  Object.assign(globalThis,{window:{AudioContext:Context},document:page});
  t.after(()=>Object.assign(globalThis,{window,document}));
  return {page,devices};
}
const swim:TraversalMix={wet:true,airborne:false,swim:1,stroke:0,depth:6,land:0,splash:0,leap:false,bump:0};
const scene:TownMix={x:1,z:2,speed:0,yaw:0,height:-3,inside:false,deck:false,night:false,traversal:swim};
function pool(){
  const ctx=new Device();
  const town=new TownAudio(ctx as unknown as AudioContext,ctx.createGain() as unknown as GainNode);
  const step=(immersion:number,options:Partial<TownMix>={},dt=.05)=>{
    ctx.currentTime+=dt;town.world(dt,{...scene,immersion,...options});
  };
  return {ctx,town,step};
}

test('town and fauna share one smooth underwater filter while dialogue, HUD and panels stay clear',t=>{
  const {devices,page}=install(t),sfx=new Sfx();
  sfx.world(.1,{...scene,immersion:1});sfx.line();assert.equal(devices.length,0);
  const graph=sfx.start()!,ctx=devices[0],world=graph.output as unknown as Gain,f=ctx.filters[0];
  assert.equal(world.output,f);assert.equal(f.output,ctx.destination);assert.equal(f.type,'lowpass');
  assert.equal(f.frequency.value,24000);assert.equal(world.gain.value,.7);
  for(let i=0;i<=120;i++){
    ctx.currentTime+=1/120;sfx.world(1/120,{...scene,immersion:i/120});
  }
  assert.equal(f.frequency.targets.length,32);assert.equal(world.gain.targets.length,32);
  assert.ok(f.frequency.targets.every((pt,i,a)=>pt.tau>0&&(!i||pt.value<a[i-1].value)));
  assert.ok(world.gain.targets.every((pt,i,a)=>pt.tau>0&&(!i||pt.value<a[i-1].value)));
  assert.ok(Math.abs(f.frequency.value-630)<1e-6);assert.ok(Math.abs(world.gain.value-.322)<1e-6);
  for(let i=0;i<300;i++)sfx.world(1/60,{...scene,immersion:1});
  sfx.world(0,scene);sfx.world(.1,{...scene,immersion:NaN});
  assert.equal(f.frequency.targets.length,32);assert.equal(ctx.voices.length,0);
  sfx.line();sfx.thump();sfx.tick();
  const hud=ctx.tones[0].output?.output as Gain;
  assert.equal(ctx.tones.length,5);assert.equal(hud.output,ctx.destination);assert.equal(hud.gain.value,.7);
  assert.ok(ctx.tones.every(o=>o.output?.output===hud));
  sfx.setPaused(true);sfx.world(.1,scene);sfx.line();sfx.panel('journal',true);
  assert.equal(ctx.voices[0].output?.output,ctx.destination);
  assert.equal(world.gain.value,0);assert.equal(hud.gain.value,0);
  sfx.setMuted(true);sfx.setPaused(false);sfx.panel('biblia',true);sfx.world(.1,scene);sfx.tick();
  assert.equal(ctx.voices.length,1);assert.equal(ctx.voices[0].stopped,true);
  assert.equal(world.gain.value,0);assert.equal(hud.gain.value,0);
  sfx.setMuted(false);page.hidden=true;sfx.world(.1,scene);sfx.panel('journal',true);sfx.tick();
  assert.equal(f.frequency.targets.length,32);assert.equal(ctx.tones.length,5);assert.equal(ctx.voices.length,1);
  page.hidden=false;sfx.world(.1,scene);
  assert.equal(f.frequency.value,24000);assert.equal(world.gain.value,.7);assert.equal(hud.gain.value,.7);
  assert.equal(sfx.stats.town?.breaths,0);assert.equal(sfx.start()?.output,graph.output);
  assert.equal(devices.length,1);assert.equal(ctx.filters.length,1);
});

test('the gain transition survives failure of the optional filter',t=>{
  const {devices}=install(t,false),sfx=new Sfx(),graph=sfx.start()!;
  const world=graph.output as unknown as Gain;
  assert.equal(world.output,devices[0].destination);
  sfx.world(.05,{...scene,immersion:1.3});assert.ok(world.gain.value<.33);
  sfx.world(.05,{...scene,immersion:-.1});assert.equal(world.gain.value,.7);
  assert.equal(sfx.stats.resumeError,null);assert.equal(sfx.stats.town?.breaths,1);
});

test('only the procedural hand swish follows submerged motion at 14–120 Hz, with one breath on return',()=>{
  for(const fps of [14,30,60,120]){
    const {ctx,town,step}=pool();
    for(let i=0;i<=4*fps;i++){
      step(1,{speed:1.8,traversal:{...swim,stroke:2*Math.PI*i/fps}},1/fps);
      assert.ok(town.stats.active<=4);
    }
    assert.equal(town.stats.submergedStrokes,4);assert.equal(town.stats.clips,1);
    assert.equal(ctx.voices.length,4);assert.ok(ctx.voices.every(v=>v.duration===.104&&v.playbackRate.value<.7));
    assert.equal(town.stats.strokes+town.stats.kicks+town.stats.splashes+town.stats.steps,0);
    for(const level of [.6,.3,.01,0,0,0])step(level);
    assert.equal(town.stats.breaths,1);assert.equal(town.stats.clips,2);
    assert.ok(town.stats.bytes<88*1024);assert.equal(town.stats.error,null);
  }
});

test('an active dive silences stale contacts and prevents delayed surface spray',()=>{
  const {ctx,town,step}=pool();
  step(0,{traversal:{...swim,swim:0,splash:1}});
  assert.equal(ctx.voices.length,2);
  step(.1,{},.01);
  assert.equal(ctx.voices[0].stopped,false);assert.equal(ctx.voices[1].stopped,true);
  for(let i=0;i<90;i++){
    step(1,{speed:2.5,walkTime:i/30,
      people:[{x:1,z:1,id:1,speed:2,stride:i/4}],
      traversal:{...swim,splash:.9,leap:true,land:.9,bump:1,grabbed:i%2===1,rung:1}},1/30);
    town.action('ride:splash');town.skip(.6);
  }
  assert.equal(ctx.voices.length,2);
  const a=town.stats;
  assert.equal(a.steps+a.people+a.skips+a.brushes+a.grabs+a.leaps+a.landings+a.breaths+a.actions,0);
  assert.equal(a.splashes,1);
  step(1);step(0);
  for(let i=0;i<20;i++)step(0);
  assert.equal(town.stats.breaths,1);
  step(0,{traversal:{...swim,splash:.8}});
  assert.equal(town.stats.splashes,2);
});

test('shallow reversals, cuts, pauses, dialogue and phase jumps cannot emit a stale stroke or intake',()=>{
  const {ctx,town,step}=pool();
  step(.5);step(0);
  step(1);step(0,{dialogue:true});step(0);
  step(1);town.stop(true);step(0);
  step(1);step(0,{traversal:{...swim,wet:false,swim:0}});
  step(1,{speed:2});step(1,{speed:2,traversal:{...swim,stroke:3}},.01);
  step(1,{traversal:undefined});step(0);
  assert.equal(ctx.voices.length,0);
  step(1);step(0);assert.equal(ctx.voices.length,1);
  town.stop();assert.equal(town.stats.active,0);assert.equal(ctx.voices[0].stopped,true);
});

test('submerged sounds cannot consume the last four priority voices or play late when a slot opens',()=>{
  const {ctx,town,step}=pool();
  for(let i=0;i<4;i++)town.action('door');
  assert.equal(town.stats.active,4);
  step(1,{speed:2});step(1,{speed:2,traversal:{...swim,stroke:1.6}},.09);step(0);
  assert.equal(town.stats.active,4);assert.equal(town.stats.submergedStrokes+town.stats.breaths,0);
  town.panel('worldmap',true);assert.equal(town.stats.active,5);
  ctx.currentTime+=2;step(0);assert.equal(ctx.voices.length,5);
  town.stop();assert.equal(town.stats.active,0);
});
