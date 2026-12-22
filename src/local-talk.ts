import {headingTo} from './interactions.ts';
import type {Vec2} from './missions.ts';
import type {Resident,StreetCrowd} from './residents.ts';
import type {StreetBump} from './street-contact.ts';
import type {Courtesy} from './polite-pose.ts';
import type {Walker} from './traversal.ts';
import {StreetVoice} from './street-voice.ts';
import {streetAtlas,streetScript,type StreetKey} from './street-voice-bank.ts';

export type Caption={speaker:string;line:string};
type Line=Caption&{from:Vec2;key:string;at:number;until:number};
type Reaction=Courtesy&{to:Resident};

const keys=new Map(Object.entries(streetScript).map(([key,text])=>[text as string,key as StreetKey]));
const distance=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
const turn=(a:number)=>Math.atan2(Math.sin(a),Math.cos(a));

/** Non-scriptural incidental exchanges in free exploration only. Captions
 * run on the simulation clock even on a device with no audio support. */
export class LocalTalk {
  private player:Walker;
  private crowd:()=>StreetCrowd|null;
  private bus:GainNode|null=null;
  private sound:StreetVoice|null=null;
  private active:Line|null=null;
  private pending:Line|null=null;
  private gesture:Reaction|null=null;
  private last:StreetBump|null=null;
  private replied=false;
  private visited=new WeakMap<Resident,{time:number;well:boolean}>();
  private now=0;
  private played=0;
  private lastVoice='';
  private volume=-1;
  private lastActor:number|null=null;
  private lastRepeat=false;
  constructor(player:Walker,crowd:()=>StreetCrowd|null){
    this.player=player;this.crowd=crowd;
  }
  connect(context:AudioContext,master:GainNode){
    if(this.sound)return;
    const bus=context.createGain();bus.gain.value=0;bus.connect(master);
    this.bus=bus;this.sound=new StreetVoice(context,bus,streetAtlas);
  }
  sync(enabled:boolean,volume:number){
    if(!this.bus||!this.sound)return;
    const level=Math.max(0,Math.min(100,Number.isFinite(volume)?volume:0))*.01;
    const goal=enabled?level:0;
    if(this.volume===goal)return;
    this.volume=goal;
    this.bus.gain.setTargetAtTime(goal,this.bus.context.currentTime,.026);
    this.sound.setEnabled(enabled&&level>0);
  }
  get speaking(){return !!this.sound?.speaking;}
  get caption():Caption|null{return this.active;}
  get pose():Courtesy|null{return this.gesture;}
  diagnostics(){
    const {active,gesture}=this;
    return {caption:active?{speaker:active.speaker,line:active.line}:null,voice:this.sound?.stats??null,
      turn:gesture?.turn??0,gesture:gesture?.kind??null,last:this.lastVoice,id:this.lastActor,
      repeated:this.lastRepeat,lines:this.played};
  }
  rewind(){
    this.sound?.clear();this.active=this.pending=null;
    this.gesture=null;this.last=null;this.replied=false;
  }
  clear(){
    this.rewind();this.visited=new WeakMap();this.lastActor=null;this.lastRepeat=false;
  }
  dispose(){
    this.clear();this.sound?.dispose();this.sound=null;this.bus?.disconnect();this.bus=null;
  }
  tick(dt:number,yaw:number,blocked:boolean){
    const {x,z}=this.player.pos;
    this.sound?.update(dt,{x,z,yaw},blocked);
    if(blocked){this.rewind();return;}
    if(!(dt>0))return;
    this.now+=dt;
    const g=this.gesture;
    if(g){
      g.t+=dt;
      if(g.t>=2.05)this.gesture=null;
      else{
        const current=turn(headingTo(this.player.pos,g.to)-this.player.heading);
        // A passer-by crossing behind the camera must not whip the head
        // from one shoulder to the other. Keep the first side in that arc.
        if(Math.abs(current)<2.22||current*g.turn>0)
          g.turn+=(current-g.turn)*(1-Math.exp(-9*dt));
      }
    }
    if(this.pending&&this.pending.at<=this.now){
      const line=this.pending;this.pending=null;
      if(distance(line.from,this.player.pos)<11&&this.now<line.until)this.fire(line);
    }
    if(this.active&&this.now>this.active.until)this.active=null;
  }
  private remember(r:Resident,well=false){
    const old=this.visited.get(r);
    this.lastRepeat=!!old&&this.now-old.time>8;
    this.visited.set(r,{time:this.now,well:well||!!old?.well});
    this.lastActor=r.id;
    return this.lastRepeat;
  }
  private reaction(r:Resident,kind:Courtesy['kind'],strength=1){
    this.gesture={to:r,kind,t:0,strength,turn:turn(headingTo(this.player.pos,r)-this.player.heading)};
  }
  private line(key:StreetKey,r:Resident|null,seconds:number,delay=0):Line{
    const crowd=this.crowd(),at=this.now+delay;
    const role=!r?'hero':crowd?.wardrobe(r)?.female?'woman':'man';
    return {key:role+'.'+key,speaker:r&&crowd?crowd.label(r):'Você',line:streetScript[key],
      from:r??this.player.pos,at,until:at+seconds};
  }
  private fire(line:Line,hasCaption=true,priority=2){
    if(hasCaption)this.active=line;
    this.lastVoice=line.key;this.played++;
    this.sound?.say(line.key,line.from,{priority,ttl:.72});
  }
  private welcome(r:Resident,first:StreetKey,second:StreetKey,delay:number,kind:Courtesy['kind']){
    this.rewind();this.remember(r,kind==='thanks');
    this.reaction(r,kind);
    this.fire(this.line(first,null,delay));
    this.pending=this.line(second,r,1.75,delay);
  }
  ask(r:Resident){this.welcome(r,'well','come',1.13,'ask');}
  thank(r:Resident){this.welcome(r,'thank','goodbye',1.12,'thanks');}
  guide(r:Resident,key:'here'|'space'|'wait'|'sorry'){
    if((key==='space'||key==='wait')&&(this.active||this.pending))return false;
    this.active=this.pending=null;
    this.fire(this.line(key,r,key==='here'||key==='sorry'?2.36:1.63));
    return true;
  }
  /** A remembered encounter may add a greeting. Keep the merchant's actual
   * advice, trade or inventory result in its existing notice. */
  visit(r:Resident,gift:boolean){
    this.rewind();
    const old=this.visited.get(r);
    const familiar=this.remember(r);
    if(old&&!familiar&&!gift)return;
    this.fire(this.line(gift?'figs':familiar?'recognise':'greet',r,2.23));
  }
  /** The collision solver already owns the timing and text of an aside.
   * Reading the same exchange prevents duplicate subtitles and late replies. */
  aside(encounter:StreetBump|null,reply:boolean){
    if(!encounter){this.last=null;return;}
    if(this.last!==encounter){
      this.last=encounter;this.replied=false;
      if(this.active||this.pending){this.replied=true;return;}
      const r=this.crowd()?.people[encounter.id];if(!r)return;
      this.remember(r);
      this.reaction(r,encounter.strength>0?'sorry':'excuse',encounter.strength>0?.78+.22*encounter.strength:1);
      const key=keys.get(encounter.line);if(key&&!reply)this.fire(this.line(key,null,1.39),false,1);
    }
    if(reply&&!this.replied){
      this.replied=true;
      const r=this.crowd()?.people[encounter.id],key=keys.get(encounter.reply);
      if(r&&key&&!this.active&&distance(r,this.player.pos)<10.5)this.fire(this.line(key,r,1.99),false,1);
    }
  }
}
