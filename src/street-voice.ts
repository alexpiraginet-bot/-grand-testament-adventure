import {abortable,readAssetBody} from './asset-loading.ts';
import type {Vec2} from './missions.ts';

/** One local MP3. All times are in seconds on the decoded timeline. */
export type StreetVoiceAtlas={
  file:string;bytes:number;sha256?:string;
  clips:Readonly<Record<string,readonly [offset:number,duration:number,gain?:number]>>;
};
export type StreetVoiceOptions={priority?:number;after?:number;ttl?:number};
type Listener=Vec2&{yaw:number};
type Line={key:string;speaker:Vec2;priority:number;due:number;until:number;offset:number;duration:number;level:number};
type Playing={
  line:Line;source:AudioBufferSourceNode;gate:GainNode;level:GainNode;pan:StereoPannerNode|null;
  start:number;end:number;fading:boolean;
};
const clamp=(x:number,a:number,b:number)=>Math.max(a,Math.min(b,x));
const located=(p:Vec2)=>Number.isFinite(p.x)&&Number.isFinite(p.z);

/** A single foreground voice on the existing world bus. The simulation
 * decides whether a line still belongs to its gesture. The audio device
 * owns the end of a take, even if frame time and audio time drift apart. */
export class StreetVoice {
  private ctx:AudioContext;
  private output:GainNode;
  private atlas:StreetVoiceAtlas;
  private request?:typeof fetch;
  private loading:AbortController|null=null;
  private buffer:AudioBuffer|null=null;
  private error:string|null=null;
  private enabled=false;
  private disposed=false;
  private blocked=false;
  private now=0;
  private listener:Listener={x:0,z:0,yaw:0};
  private waiting:Line[]=[];
  private live:Playing|null=null;
  private played=0;
  private dropped=0;
  private last={key:null as string|null,startedAt:-1,endedAt:-1,duration:0,elapsed:0,offset:0,
    distance:0,pan:0,gain:0,x:0,z:0};
  private stateChange=()=>{
    if(!this.audible())this.halt();
    else this.preload();
  };

  constructor(context:AudioContext,output:GainNode,atlas:StreetVoiceAtlas,request?:typeof fetch){
    this.ctx=context;this.output=output;this.atlas=atlas;
    this.request=request??(typeof window!=='undefined'?window.fetch?.bind(window):undefined);
    context.addEventListener?.('statechange',this.stateChange);
  }
  get speaking(){return !!this.live&&!this.live.fading&&this.ctx.currentTime<this.live.end;}
  get stats(){
    const v=this.live;
    return {...this.last,time:this.now,audioTime:this.ctx.currentTime,listener:{...this.listener},
      elapsed:v?clamp(this.ctx.currentTime-v.start,0,this.last.duration):this.last.elapsed,
      active:this.speaking?v!.line.key:null,pending:this.waiting[0]?.key??null,due:this.waiting[0]?.due??null,
      enabled:this.enabled,ready:!!this.buffer,loading:!!this.loading,blocked:this.blocked,error:this.error,
      played:this.played,dropped:this.dropped};
  }

  /** Pass false on mute, pause or loss of visibility. Never unlock a
   * device here and never advance a conversation while it is silent. */
  setEnabled(on:boolean){
    if(this.disposed)return;
    this.enabled=on;this.stateChange();
  }
  private audible(){
    return this.enabled&&this.ctx.state==='running'&&(typeof document==='undefined'||!document.hidden);
  }
  private preload(){
    if(this.loading||this.buffer||this.error||!this.request||!this.audible())return;
    const owner=this.loading=new AbortController();
    void this.load(this.request,owner);
  }
  private async load(request:typeof fetch,owner:AbortController){
    const {signal}=owner,{file,bytes,sha256}=this.atlas;
    const timer=setTimeout(()=>owner.abort(Error('Street voice timeout')),15000);
    try{
      if(!/^(?:[\w-]+\/)*[\w.-]+\.mp3$/i.test(file))throw Error('Invalid local voice file');
      if(!Number.isSafeInteger(bytes)||bytes<=0)throw Error('Invalid voice byte count');
      const url=(import.meta.env?.BASE_URL??'/')+file;
      const response=await abortable(request(url,{mode:'same-origin',redirect:'error',signal}),signal);
      const raw=await readAssetBody(response,bytes,()=>{},signal);
      if(sha256&&globalThis.crypto?.subtle){
        const digest=await abortable(crypto.subtle.digest('SHA-256',raw),signal);
        if(Array.from(new Uint8Array(digest),v=>v.toString(16).padStart(2,'0')).join('')!==sha256.toLowerCase())
          throw Error('Street voice integrity mismatch');
      }
      signal.throwIfAborted();
      const decoded=await abortable(this.ctx.decodeAudioData(raw),signal);
      if(!(decoded.duration>0&&Number.isFinite(decoded.duration)))throw Error('Invalid street voice duration');
      // Resolving a request never starts a line. Only a live scene tick can.
      if(this.loading===owner&&!signal.aborted)this.buffer=decoded;
    }catch(error){
      if(this.loading===owner){this.error=String(error);this.clear();}
    }finally{
      clearTimeout(timer);if(this.loading===owner)this.loading=null;
    }
  }

  /** Keep a live reference to the walker. A later reply may wait for
   * a greeting, but a changed scene cannot accumulate a speech backlog. */
  say(key:string,speaker:Vec2,options:StreetVoiceOptions={}){
    const {priority=0,after=0,ttl=.85}=options;
    if(!this.audible()||this.blocked||this.error||!this.request||!located(speaker)||!Object.hasOwn(this.atlas.clips,key))return false;
    const clip=this.atlas.clips[key];if(!Array.isArray(clip))return false;
    const [offset,duration,level=.64]=clip;
    if(![priority,after,ttl,offset,duration,level].every(Number.isFinite)||after<0||ttl<0||offset<0||duration<=0||level<=0)return false;
    const due=this.now+after,until=due+ttl;
    const current=this.speaking?this.live?.line:null;
    const first=this.waiting[0];
    if((current&&current.priority>priority)||(first&&first.priority>priority)){
      this.dropped++;return false;
    }
    const duplicate=(l:Line)=>l.key===key&&l.speaker===speaker&&l.priority===priority;
    if((current&&duplicate(current))||this.waiting.some(duplicate))return false;
    const keep=!current&&first&&first.priority===priority&&first.due<due?1:0;
    this.dropped+=this.waiting.length-keep;this.waiting.length=keep;
    this.waiting.push({key,speaker,priority,due,until,offset,duration,level:Math.min(1,level)});
    return true;
  }

  update(dt:number,listener:Listener,blocked=false){
    if(this.disposed)return;
    if(!this.audible()){this.halt();return;}
    this.preload();
    if(!located(listener)||!Number.isFinite(listener.yaw)||!Number.isFinite(dt)||dt<0){this.clear();return;}
    this.now+=dt;
    this.listener.x=listener.x;this.listener.z=listener.z;this.listener.yaw=listener.yaw;
    this.blocked=blocked;
    if(this.live&&this.ctx.currentTime>=this.live.end)this.finish(this.live,false);
    if(blocked){this.clear();return;}
    if(dt===0)return;
    if(this.live&&!this.live.fading){
      const before=this.last.gain,side=this.last.pan;
      if(!this.mix(this.live.line))this.fade();
      else{
        const {level,pan}=this.live;
        if(before!==this.last.gain)level.gain.setTargetAtTime(this.last.gain,this.ctx.currentTime,.052);
        if(side!==this.last.pan)pan?.pan.setTargetAtTime(this.last.pan,this.ctx.currentTime,.036);
      }
    }
    while(this.waiting.length&&this.now>this.waiting[0].until){this.waiting.shift();this.dropped++;}
    const next=this.waiting[0];
    if(!next||next.due>this.now||!this.buffer)return;
    // An absent take or a listener who walked away cannot preempt a
    // valid exchange. Give even a lower priority voice its last syllable.
    const distance=Math.hypot(next.speaker.x-listener.x,next.speaker.z-listener.z);
    if(!(distance<12)||next.offset+next.duration>this.buffer.duration+.03||next.offset>=this.buffer.duration){
      this.waiting.shift();this.dropped++;return;
    }
    if(this.live){
      if(next.priority>this.live.line.priority&&this.live.end-this.ctx.currentTime>.18)this.fade();
      return;
    }
    this.waiting.shift();
    this.mix(next);this.play(next,this.buffer);
  }
  private mix(line:Line){
    const {speaker:p,level}=line,s=this.listener;
    const dx=p.x-s.x,dz=p.z-s.z,d=Math.hypot(dx,dz);
    if(!Number.isFinite(d)||d>=12)return false;
    const far=clamp((d-6)/6,0,1);
    this.last.distance=d;this.last.x=p.x;this.last.z=p.z;
    this.last.pan=clamp((dx*Math.cos(s.yaw)+dz*Math.sin(s.yaw))/Math.max(1,d),-.84,.84);
    this.last.gain=level*(1-far*far*(3-2*far))/Math.hypot(1,Math.max(0,d-1.4)*.36);
    return true;
  }
  private play(line:Line,buffer:AudioBuffer){
    const ctx=this.ctx,t=ctx.currentTime,d=Math.min(line.duration,buffer.duration-line.offset),edge=Math.min(.009,d*.25);
    try{
      const source=ctx.createBufferSource(),gate=ctx.createGain(),level=ctx.createGain();
      let pan:StereoPannerNode|null=null;
      try{pan=ctx.createStereoPanner?.()??null;}catch{/* Mono fallback on limited devices. */}
      const v:Playing={line,source,gate,level,pan,start:t,end:t+d,fading:false};
      this.live=v;
      source.buffer=buffer;source.connect(gate);gate.connect(level);level.connect(pan??this.output);
      if(pan){pan.pan.value=this.last.pan;pan.connect(this.output);}
      // A separate envelope keeps live panning and gain updates from
      // cancelling the two short fades at the MP3 edit boundaries.
      level.gain.value=this.last.gain;
      gate.gain.setValueAtTime(0,t);gate.gain.linearRampToValueAtTime(1,t+edge);
      gate.gain.setValueAtTime(1,t+d-edge);gate.gain.linearRampToValueAtTime(0,t+d);
      source.onended=()=>this.finish(v,false);
      source.start(t,line.offset,d);
      Object.assign(this.last,{key:line.key,offset:line.offset,duration:d,startedAt:this.now,endedAt:-1,elapsed:0});
      this.played++;
    }catch(error){
      this.error=String(error);this.halt();
    }
  }
  private finish(v:Playing,stop:boolean){
    if(this.live!==v)return;
    this.live=null;v.source.onended=null;
    this.last.endedAt=this.now;this.last.elapsed=clamp(this.ctx.currentTime-v.start,0,this.last.duration);
    if(stop)try{v.source.stop();}catch{/* The device already ended it. */}
    v.source.disconnect();v.gate.disconnect();v.level.disconnect();v.pan?.disconnect();
  }
  private fade(){
    const v=this.live;if(!v||v.fading)return;
    const t=this.ctx.currentTime;
    v.fading=true;v.end=Math.min(v.end,t+.036);
    v.level.gain.cancelScheduledValues(t);v.level.gain.setTargetAtTime(0,t,.007);
    try{v.source.stop(v.end);}catch{this.finish(v,true);}
  }
  clear(){
    this.dropped+=this.waiting.length;this.waiting.length=0;
    this.fade();
  }
  private halt(){
    this.blocked=false;
    this.loading?.abort();this.loading=null;
    this.dropped+=this.waiting.length;this.waiting.length=0;
    if(this.live)this.finish(this.live,true);
  }
  dispose(){
    if(this.disposed)return;
    this.setEnabled(false);this.disposed=true;
    this.ctx.removeEventListener?.('statechange',this.stateChange);
    this.buffer=null;
  }
}
