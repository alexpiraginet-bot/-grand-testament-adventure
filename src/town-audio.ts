import {bakeFoley,FOLEY_RATE,type Foley,type Footing} from './foley.ts';
import type {FaunaAgent} from './fauna-simulation.ts';
import type {Vec2} from './missions.ts';
import type {Fishing} from './harbor-fishing.ts';
import {localPoint,type Dwelling} from './dwelling-plan.ts';
import {VillageTape} from './village-tape.ts';
import {STRIDE_SECONDS} from './foot-gait.ts';

type StreetPerson=Vec2&{id:number;speed:number;stride:number;station?:{kind:string}|null};
type NetState=Pick<ReturnType<Fishing['snapshot']>,'phase'|'casts'|'elapsed'>;
type Animal=Pick<FaunaAgent,'id'|'kind'|'x'|'z'|'speed'>&{
  care?:Pick<NonNullable<FaunaAgent['care']>,'response'|'elapsed'>;
};
/** The movement solver owns contact events. Land and splash are unit
 * impulses for this frame. Bump is signed in the camera's stereo field. */
export type TraversalMix={
  wet:boolean;airborne:boolean;swim:number;stroke:number;depth:number;
  land:number;splash:number;leap:boolean;bump:number;
  grabbed?:boolean;climbing?:boolean;
};
export type TownMix=Vec2&{
  yaw:number;speed:number;height:number;walkTime?:number;
  deck:boolean;inside:boolean|Pick<Dwelling,'fixtures'|'plan'>|null;night:boolean;dialogue?:boolean;
  people?:readonly StreetPerson[];animals?:readonly Animal[];fishing?:NetState;
  traversal?:TraversalMix;
};
type Voice={
  source:AudioBufferSourceNode;gain:GainNode;pan:StereoPannerNode|null;
  panel:boolean;end:number;
};
type Cue={kind:Foley;gain:number;after?:number;rate?:number};
type Options={pan?:number;after?:number;rate?:number;panel?:boolean;ambient?:boolean};
const clamp=(x:number,a:number,b:number)=>Math.max(a,Math.min(b,x));
const near=(p:Vec2,q:Vec2)=>(p.x-q.x)**2+(p.z-q.z)**2;
const loop=2*STRIDE_SECONDS,tau=2*Math.PI;
// Contacts measured on the reviewed hero's walk, in clip seconds.
const contacts=[.31,.91,1.46,2.055];
// In shallows the first water contact precedes the sole bearing weight.
const wetContacts=contacts.map((_,i)=>.256+i*STRIDE_SECONDS/2);
const movementSamples=['brush','settle','pull','plunge','skip'] as const;
// The hands touch just before maximum extension, the feet at recovery.
// Match swim-wake.ts. Comparing interval identities avoids double counts
// at exactly representable phase boundaries.
function pulling(angle:number){
  const turns=angle/tau+1e-8,phase=turns-Math.floor(turns);
  return phase>=.22&&phase<.75;
}
export function footing(s:Pick<TownMix,'x'|'z'|'deck'|'inside'|'height'|'traversal'>):Footing{
  if(s.deck)return 'deck';
  if(s.inside){
    if(typeof s.inside==='object'){
      const mat=s.inside.fixtures.find(f=>f.kind==='mat');
      if(mat){
        const p=localPoint(s.inside.plan,s.x,s.z);
        if(Math.abs(p.x-mat.x)<.61&&Math.abs(p.z-mat.z)<.786)return 'straw';
      }
    }
    return 'stone';
  }
  return (s.traversal?.wet??s.height<0)?'wade':s.height<.2?'mud':s.height<.8?'shore':'dirt';
}
function pan(s:TownMix,q:Vec2){
  const x=q.x-s.x,z=q.z-s.z;
  return clamp((x*Math.cos(s.yaw)+z*Math.sin(s.yaw))/Math.max(1,Math.hypot(x,z)),-.91,.91);
}
function merchant(service?:string):Foley{
  switch(service){
    case 'potter':return 'clay';
    case 'well':return 'pour';
    case 'fish':return 'wood';
    case 'grains':return 'grain';
    case 'seat':return 'linen';
    default:return 'basket';
  }
}

/** Called only on successful transactions. The coin follows the real
 * balance change, including a delivery to a stall that usually barters. */
export function actionCues(id:string,service?:string,coins=0):Cue[]{
  const [kind,code='']=id.split(':');
  const cues:Cue[]=[];
  const add=(kind:Foley,gain:number,after=0,rate=1)=>cues.push({kind,gain,after,rate});
  switch(kind){
    case 'journey':
    case 'station':
      add(merchant(service),service==='well'?.089:.105,service==='well'?.26:0);
      if(service==='well')add('wood',.092);
      break;
    case 'door':add('latch',.235);break;
    case 'water':add('clay',.073);add('pour',.081,.09);break;
    case 'grain':add('grain',.138);break;
    case 'mill':add('grind',.112);add('grind',.08,.74,.945);break;
    case 'oven':add('wood',.112);add('ember',.074,.17);break;
    case 'lamp':add('ember',.064);break;
    case 'mat':add('straw',.088);break;
    case 'gift':add('linen',.084);break;
    case 'animal':
      if(code==='0grain'||code==='0water')add('basket',.059);
      else add('linen',.065,0,code==='3release'?.91:1.08);
      break;
    case 'ride':
      if(code==='splash'){
        add('net',.064,0,1.32);
        add('wood',.025,.09,.83);
      }
      break;
    case 'work':
      if(code.startsWith('take-'))add('basket',.104);
      else if(code==='loose'||code==='toss')add('linen',.062,0,1.13);
      else if(code==='land'){
        if(service==='jar'||service==='bowl')add('clay',.11,0,service==='jar'?.87:1.14);
        else add(service==='basket'?'basket':'straw',.097);
        add('dirt',.089,0,.86);
      }else if(code==='crack'){
        // Only a real fracture in the solver plays the bright secondary
        // contacts. The number of voices is bounded independently of debris.
        add('stone',.128,0,.96);
        add('clay',.158,0,service==='jar'?.91:1.14);
        add('clay',.103,.067,1.61);
        add('clay',.047,.175,1.37);
      }else if(code.startsWith('sweep-'))add('grain',.112,.02,.86);
      else add(code==='down'?'dirt':'wood',.154,.29,.92);
      break;
    // Fishing contact sounds follow the cast, splash and haul states. A
    // repeated action during the wait must never replay the splash.
  }
  if(Number.isFinite(coins)&&coins!==0){
    add('coin',.102,.15,coins>0?1.02:.95);
    if(Math.abs(coins)>=2)add('coin',.063,.245,.88);
  }
  return cues;
}

/** Short effects use the already unlocked game device. Ambient events
 * cannot consume the last four voices reserved for the hero and UI. */
export class TownAudio {
  private ctx:AudioContext;
  private master:GainNode;
  private samples=new Map<Foley,AudioBuffer>();
  private tape:VillageTape;
  private voices=new Set<Voice>();
  private seed=3451891;
  private time=0;
  private walk=0;
  private standingOn:Footing|null=null;
  private stroke:number|null=null;
  private contactAt=0;
  private splashAt=0;
  private idle:number|null=null;
  private warmIndex=0;
  private warmAt=0;
  private streetAt=0;
  private marketAt=1.1;
  private netPhase:NetState['phase']='idle';
  private cast=0;
  private residentStride=new Map<number,number>();
  private heard=new Map<string,{time:number;elapsed:number;response:string;next:number}>();
  private failure:string|null=null;
  private counters={steps:0,surface:'dirt' as Footing,actions:0,people:0,market:0,animals:0,panels:0,
    leaps:0,landings:0,splashes:0,strokes:0,kicks:0,brushes:0,grabs:0,skips:0};
  constructor(ctx:AudioContext,master:GainNode){
    this.ctx=ctx;this.master=master;
    this.tape=new VillageTape(ctx);
  }
  private random(){return (this.seed=Math.imul(1664525,this.seed)+1013904223>>>0)/4294967296;}
  get stats(){return {...this.counters,active:this.voices.size,clips:this.samples.size,
    bytes:[...this.samples.values()].reduce((n,b)=>n+b.length*4,this.tape.bytes),field:this.tape.stats,error:this.failure};}
  private sample(kind:Foley){
    let b=this.samples.get(kind);
    if(!b){
      const mono=bakeFoley(kind);
      b=this.ctx.createBuffer(1,mono.length,FOLEY_RATE);
      b.getChannelData(0).set(mono);
      this.samples.set(kind,b);
    }
    return b;
  }
  /** Drawing a frame should not also have to synthesize the first
   * splash. Prepare at most one short mono clip per idle slice (~187 KiB
   * total). The same cache works on demand when no idle time is offered. */
  private warmMovement(){
    if(this.idle!==null||this.time<this.warmAt||this.warmIndex>=movementSamples.length||
      typeof window==='undefined'||typeof window.requestIdleCallback!=='function'||
      typeof window.cancelIdleCallback!=='function')return;
    this.idle=window.requestIdleCallback(deadline=>{
      this.idle=null;
      if(this.ctx.state!=='running'||this.failure)return;
      const kind=movementSamples[this.warmIndex];
      if(!this.samples.has(kind)&&deadline.timeRemaining()<(kind==='plunge'?13:8)){
        this.warmAt=this.time+.5;return;
      }
      try{this.sample(kind);this.warmIndex++;}
      catch{this.warmIndex=movementSamples.length;}
    });
  }
  private finish(v:Voice,stop:boolean){
    if(!this.voices.delete(v))return;
    v.source.onended=null;
    if(stop)try{v.source.stop();}catch{/* The clip has finished. */}
    v.source.disconnect();v.gain.disconnect();v.pan?.disconnect();
    v.source.buffer=null;
  }
  stop(worldOnly=false){
    for(const v of this.voices)if(!worldOnly||!v.panel)this.finish(v,true);
    this.residentStride.clear();this.heard.clear();this.tape.pause();
    if(this.idle!==null){window.cancelIdleCallback(this.idle);this.idle=null;}
    this.standingOn=null;this.stroke=null;this.contactAt=this.splashAt=0;
  }
  private play(kind:Foley,amp:number,opts:Options={}){
    const ctx=this.ctx;
    if(ctx.state!=='running'||this.failure||!(amp>.0025))return false;
    for(const v of this.voices)if(v.end<=ctx.currentTime)this.finish(v,false);
    if(this.voices.size>=(opts.ambient?4:8))return false;
    let voice:Voice|undefined;
    try{
      const take=this.tape.next(kind),b=take?.buffer??this.sample(kind);
      const source=ctx.createBufferSource(),gain=ctx.createGain();
      const pan=opts.pan&&ctx.createStereoPanner?ctx.createStereoPanner():null;
      const t=ctx.currentTime+(opts.after??0),rate=(opts.rate??1)*(.969+.062*this.random());
      voice={source,gain,pan,panel:!!opts.panel,end:t+(take?.duration??b.duration)/rate};
      this.voices.add(voice);
      source.buffer=b;source.playbackRate.value=rate;
      gain.gain.value=clamp(amp*(opts.panel?1.09:1.48),0,.3)*(.91+.09*this.random());
      source.connect(gain);
      const output=opts.panel?ctx.destination:this.master;
      if(pan){pan.pan.value=clamp(opts.pan!, -1,1);gain.connect(pan);pan.connect(output);}
      else gain.connect(output);
      source.onended=()=>this.finish(voice!,false);
      if(take)source.start(t,take.offset,take.duration);else source.start(t);
      return true;
    }catch(error){
      if(voice)this.finish(voice,true);
      this.failure=String(error);return false;
    }
  }
  action(id:string,service?:string,coins=0){
    let played=false;
    for(const c of actionCues(id,service,coins)){
      if(this.play(c.kind,c.gain,{after:c.after,rate:c.rate}))played=true;
    }
    if(played)this.counters.actions++;
  }
  /** One contact from the actual stone trajectory. The progressively
   * softer bounces displace less water and leave a higher-pitched cavity. */
  skip(strength:number,pan=0){
    if(!Number.isFinite(strength)||!Number.isFinite(pan)||strength<=0)return;
    const energy=Math.min(1,strength);
    if(this.play('skip',.074*Math.sqrt(energy),{rate:1.28-.42*energy,pan}))this.counters.skips++;
  }
  panel(panel:string,open:boolean){
    // Only this brief UI cue uses the interface output while the paused
    // world bus is silent. Sfx gates both paths on mute and visibility.
    if(!['worldmap','journal','biblia','feedback','photo'].includes(panel))return;
    for(const v of this.voices)if(v.panel)this.finish(v,true);
    const paper=panel==='worldmap'||panel==='biblia'||panel==='journal';
    const rate=(open?1:1.14)*(panel==='worldmap'?.91:1);
    if(this.play(paper?'page':'linen',open?.054:.038,{rate,panel:true}))this.counters.panels++;
  }
  world(dt:number,s:TownMix){
    if(this.ctx.state!=='running'||this.failure||dt<=0||![dt,s.x,s.z,s.yaw,s.height,s.speed].every(Number.isFinite))return;
    this.tape.start();
    dt=Math.min(.1,dt);this.time+=dt;
    this.hero(dt,s);
    this.fishing(s.fishing);
    this.street(s);
    this.animals(dt,s);
    if(s.traversal)this.warmMovement();
  }
  private hero(dt:number,s:TownMix){
    // Use actual mixer travel, including the wrap at the end of the clip.
    // Cap a discontinuity on resume, so stale contacts never play in a burst.
    const timed=Number.isFinite(s.walkTime);
    const fallback=dt*clamp(s.speed/2.5,.55,2.1);
    const phase=timed?s.walkTime!%loop:(this.walk+fallback)%loop;
    const delta=timed?Math.min((phase-this.walk+loop)%loop,dt*2.55):fallback;
    this.walk=phase;this.counters.surface=footing(s);
    // Advance the clock even off the ground. Resuming the walk after a
    // jump or swim cannot emit any footsteps from the skipped frames.
    if(s.traversal){
      if(this.traversal(dt,s,s.traversal))return;
    }else{
      this.standingOn=this.counters.surface;this.stroke=null;
    }
    if(s.speed<.09||this.time<this.contactAt)return;
    const depth=this.counters.surface==='wade'&&s.traversal?clamp(s.traversal.depth,0,1):0;
    const points=depth>0?wetContacts:contacts;
    for(let i=0;i<points.length;i++){
      const from=(phase-points[i]+loop+1e-7)%loop;
      if(from>=delta)continue;
      const rate=clamp(.93+s.speed*.036,.93,1.12)-depth*.16;
      const level=clamp(.071+s.speed*.021,.073,.182)*(1-.22*depth);
      if(this.play(this.counters.surface,level*(s.dialogue?.68:1),{rate,pan:i%2?-.135:.135})){
        this.counters.steps++;
        // Do not double a step when the foot crosses the waterline.
        if(s.traversal)this.contactAt=this.time+.076;
      }
    }
  }
  private traversal(dt:number,s:TownMix,m:TraversalMix){
    const surface=this.counters.surface,takeoff=this.standingOn??surface;
    const swimming=m.wet&&m.swim>.025,level=s.dialogue?.64:1;
    if(m.climbing||m.grabbed){
      this.stroke=null;this.standingOn=null;
      // At 13% of the haul the palms bear weight. The water on the
      // sleeves comes off slightly later as the shoulders rise.
      if(m.grabbed&&this.play('wood',.066*level,{rate:.91,after:.125-dt})){
        this.counters.grabs++;
        this.play(m.wet?'pull':'linen',.052*level,{rate:1.06,after:.24-dt});
      }
      return true;
    }
    const land=clamp(m.land,0,1),splash=clamp(m.splash,0,1);
    if(!m.airborne&&!swimming)this.standingOn=surface;
    const last=this.stroke;
    this.stroke=swimming&&m.swim>.45&&!m.airborne&&s.speed>.14&&Number.isFinite(m.stroke)?m.stroke:null;
    // A fall can touch the water, then transition into buoyancy a few
    // frames later. Keep that one splash, like the visible entry ring.
    if(splash>0&&this.time>=this.splashAt){
      // Short pushes disturb the surface, while a fall displaces a sheet
      // of water. Layer real lake audio after the leading contact.
      const plunge=splash>.42;
      if(this.play(plunge?'plunge':'pull',(.052+.114*splash)*level,{rate:1.14-.25*splash})){
        this.counters.splashes++;
        this.play(m.depth<.36?'wade':'pour',(.027+.061*splash)*level,{after:.048,rate:1.26-.23*splash});
      }
      this.contactAt=this.time+.17;this.splashAt=this.time+.23;
    }else if(m.leap){
      if(this.play(takeoff,.101*level,{rate:1.13})){
        this.counters.leaps++;
        this.play('linen',.045*level,{after:.043,rate:1.14});
      }
      this.contactAt=this.time+.1;
    }else if(land>0&&!swimming&&(!m.wet||this.time>=this.splashAt)){
      if(this.play(surface,(.067+.128*land)*level,{rate:1.04-.24*land})){
        this.counters.landings++;
        if(land>.12)this.play('settle',.095*land*level,{after:.008,rate:1.09-.18*land});
      }
      this.contactAt=this.time+.115;
    }
    if(Math.abs(m.bump)>0){
      const side=clamp(m.bump,-1,1);
      if(this.play('brush',(.036+.062*Math.abs(side))*level,{pan:.68*side})){
        this.counters.brushes++;
        this.play('linen',.033*level,{after:.099,rate:.86,pan:.39*side});
      }
    }
    // Breaststroke uses a single, bilateral pull followed by the kick,
    // tied to the same arm and leg phases as the rig and surface effects.
    if(last!==null&&this.stroke!==null&&this.time>=this.contactAt&&pulling(last)!==pulling(this.stroke)){
      const delta=((this.stroke-last)%tau+tau)%tau;
      // Ignore discontinuities on cuts and resume instead of catching up.
      if(delta>0&&delta<=dt*20+.001){
        const pace=clamp(s.speed/2.4,0,1),gain=level*clamp(m.swim,0,1);
        if(pulling(this.stroke)){
          if(this.play('pull',(.039+.062*pace)*gain,{rate:.91+.22*pace})){
            this.counters.strokes++;
            this.play('pour',(.019+.021*pace)*gain,{rate:1.34,after:.052,pan:.16});
          }
        }else{
          if(this.play('pull',(.021+.033*pace)*gain,{rate:.72+.12*pace,pan:-.08}))this.counters.kicks++;
        }
      }
    }
    return m.airborne||swimming;
  }
  private fishing(net?:NetState){
    if(!net||!Number.isFinite(net.elapsed))return;
    const previous=this.netPhase,newCast=this.cast!==net.casts;
    this.netPhase=net.phase;this.cast=net.casts;
    if(net.phase===previous&&!newCast)return;
    // Switching sound on mid-cast must not replay the part already seen.
    // 'strike' may occur twice, before and after the three-fish window.
    if(net.phase==='throw'&&net.elapsed<.22){
      if(this.play('linen',.066,{rate:.88,after:.22-net.elapsed}))this.counters.actions++;
    }else if(net.phase==='wait'&&previous==='throw')this.play('net',.104);
    else if(net.phase==='strike'&&previous==='wait')this.play('pour',.054,{rate:1.52});
    else if(net.phase==='full'&&previous==='strike')this.play('pour',.071,{rate:1.18});
    else if(net.phase==='haul'&&(previous==='strike'||previous==='full')){
      this.play('linen',.062,{rate:.79});
      this.play('net',.083,{rate:1.12,after:.23});
    }
  }
  private street(s:TownMix){
    const level=(s.inside?.17:1)*(s.night?.46:1)*(s.dialogue?.34:1);
    let foot:StreetPerson|undefined,stand:StreetPerson|undefined,range=8**2,marketRange=14**2;
    let walkers=0;
    for(const person of s.people??[]){
      const d=near(s,person);
      if(person.station&&d<marketRange){stand=person;marketRange=d;}
      if(person.speed<=.08||d>=8**2)continue;
      // The resident animation places the sole at the end of every
      // half-stride. Select only the nearest new landing.
      const index=Math.floor((person.stride+Math.PI*.5)/Math.PI);
      const previous=this.residentStride.get(person.id);
      this.residentStride.set(person.id,index);
      walkers++;
      if(previous!==undefined&&previous!==index&&d<range){foot=person;range=d;}
    }
    if(!walkers||this.residentStride.size>128)this.residentStride.clear();
    if(foot&&this.time>=this.streetAt){
      const amp=.072*level*(1-Math.sqrt(range)/8)**1.5;
      if(this.play('dirt',amp,{rate:.89+.24*this.random(),pan:pan(s,foot),ambient:true}))this.counters.people++;
      this.streetAt=this.time+.23;
    }
    if(stand&&this.time>=this.marketAt){
      const amp=.078*level*(1-Math.sqrt(marketRange)/14)**1.45;
      const material=this.random()<.63?merchant(stand.station?.kind):this.random()<.53?'linen':'wood';
      if(this.play(material,amp,{pan:pan(s,stand),rate:.87+.24*this.random(),ambient:true}))this.counters.market++;
      this.marketAt=this.time+2.7+this.random()*3.25;
    }
  }
  private animals(dt:number,s:TownMix){
    for(const a of s.animals??[]){
      const hen=a.kind==='chicken',dist=Math.sqrt(near(s,a));
      if((!hen&&a.kind!=='donkey')||!(dist<9))continue;
      const c=a.care;
      const level=(1-dist/9)**1.6*(s.inside?.17:1)*(s.dialogue?.56:1);
      const current=this.heard.get(a.id)??{time:this.time,elapsed:-1,response:'',next:0};
      const play=(kind:Foley,gain:number,rate=1,ambient=false)=>{
        if(this.play(kind,gain*level,{rate,ambient,pan:pan(s,a)}))this.counters.animals++;
      };
      if(c?.response==='water'||c?.response==='grain'){
        // Gate effects on the actual local gesture time, after turning.
        const crossed=(t:number)=>c.elapsed>=t&&c.elapsed<t+dt+.001&&
          (current.response!==c.response||current.elapsed<t);
        if(hen){
          if(crossed(.59))play('grain',.117);
          if(crossed(1.22)||crossed(1.74)||crossed(2.27))play('peck',.135,.93+.17*this.random());
        }else{
          if(crossed(.64))play('clay',.077,.85);
          if(crossed(1.12)||crossed(2.05))play('pour',.061,.83);
        }
      }else if(!hen&&a.speed>.11&&this.time>=current.next){
        play('hoof',.099,clamp(.88+.2*a.speed,.85,1.13),true);
        current.next=this.time+clamp(.45/a.speed,.36,1.12);
      }
      current.elapsed=c?.elapsed??-1;current.response=c?.response??'';current.time=this.time;
      this.heard.set(a.id,current);
    }
    for(const [id,event] of this.heard)if(this.time-event.time>1)this.heard.delete(id);
  }
}
