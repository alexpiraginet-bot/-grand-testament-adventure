import type {AnimalCare} from './animal-care.ts';
import type {FaunaAgent} from './fauna-simulation.ts';
import type {Vec2} from './missions.ts';
import type {Target} from './interactions.ts';
import {patApproach,patStep,type PatPlan} from './pat-approach.ts';
import type {Walker,Drive} from './traversal.ts';

const still:Drive=Object.freeze({x:0,z:0,run:false,jump:false});
const PAT='bond:pat:',CALL='bond:call:',CANCEL='bond:stop',END=3.6,EXIT=.24;
const distance=(p:Vec2,q:Vec2)=>Math.hypot(p.x-q.x,p.z-q.z);
const smooth=(a:number)=>a*a*(3-2*a);
export type NeckTouch={animal:FaunaAgent;side:1|-1;t:number;scale:number};
type Hook={
  care:AnimalCare;
  ready:(a:FaunaAgent)=>boolean;
  clear:(a:FaunaAgent,p:Vec2,q:Vec2)=>boolean;
  tell:(msg:string,time:number)=>void;
  cue:(kind:'whistle'|'rub'|'stop')=>void;
};

/** A small, reversible encounter. A reference to the same streamed actor
 * is the only way to recognise a donkey. The player and animal keep their
 * usual collision and terrain controllers throughout the approach. */
export class DonkeyBond{
  private h:Hook;
  private plan:PatPlan|null=null;
  private friend:FaunaAgent|null=null;
  private attention=0;
  private stroke:NeckTouch|null=null;
  private release=0;
  private turning=0;
  private elapsed=0;
  private lock=0;
  private completed=0;
  private cancelled=0;
  private denied=0;
  private side:1|-1=1;
  private reason='';
  constructor(h:Hook){this.h=h;}
  get active(){return this.plan!==null;}
  get reserved(){return this.plan?.animal??this.stroke?.animal??null;}
  get touch(){return this.stroke;}
  get calling(){return this.h.care.calling;}
  get approaching(){return this.active&&!this.stroke;}
  get cameraSide(){return this.side;}
  get known(){return this.friend;}
  get waiting(){return this.attention>0?this.friend:null;}
  get seconds(){return this.waiting?-2:this.stroke?.t??-1;}
  /** Turn only an idle walker. A manual step ends the automatic look. */
  look(hero:Walker,dt:number){
    const a=this.waiting;
    if(!a||dt<=0||distance(hero.pos,a)<.45)return;
    const d=Math.atan2(a.x-hero.pos.x,hero.pos.z-a.z)-hero.heading;
    const r=Math.atan2(Math.sin(d),Math.cos(d));
    hero.heading+=Math.sign(r)*Math.min(Math.abs(r)*(1-Math.exp(-9*dt)),3.54*dt);
  }
  private available(p:Vec2){
    if(this.lock||this.stroke||this.plan||this.h.care.guiding||this.calling)return [];
    return this.h.care.riders(p).filter(a=>this.h.ready(a)&&distance(a,p)<=2.5);
  }
  /** Preserve the normal primary action. Reach and facing were already
   * checked on this animal by the context controller this frame. */
  options(list:Target[],p:Vec2,y:number,allowed:boolean):Target[]{
    const stop=(label:string):Target=>({kind:'act',anchor:{...p},id:CANCEL,label,available:true,height:y});
    if(this.plan)return [stop('Cancelar carinho')];
    if(!allowed||this.stroke)return list;
    if(this.calling)return [...list,stop('Parar de chamar')];
    if(this.lock||this.h.care.guiding)return list;
    if(!list.length&&!this.friend)return list;
    let out=list;
    if(list.some(t=>t.id.startsWith('mount:ride:')||t.id.startsWith('animal:'))){
      for(const a of this.available(p)){
        const i=list.findIndex(t=>(t.id.startsWith('mount:ride:')||t.id.startsWith('animal:'))&&t.id.endsWith(':'+a.id));
        if(i===-1)continue;
        const anchor=list[i];
        const pat={...anchor,id:PAT+a.id,label:'Fazer carinho',explicit:true};
        out=[...list.slice(0,i+1),pat,...list.slice(i+1)];
        break;
      }
    }
    if(this.friend&&this.h.care.canCall(this.friend,p)){
      const call:Target={id:CALL+this.friend.id,label:'Assobiar para o jumento',anchor:{...p},
        height:y,kind:'talk',available:true,explicit:out.some(t=>!t.explicit)};
      out=[...out,call];
    }
    if(this.waiting){
      const i=out.findIndex(t=>t.id==='mount:ride:'+this.waiting!.id);
      if(i>0)out=[out[i],...out.slice(0,i),...out.slice(i+1)];
    }
    return out;
  }
  private blocked(){
    this.denied++;
    this.h.tell('Aproxime-se pela lateral, com espaço para se mover.',3.25);
  }
  use(id:string,p:Vec2){
    if(id===CANCEL&&(this.active||this.calling)){
      if(this.active)this.cancel('cancelled',true);
      else{this.attention=0;this.h.care.stopCall();this.h.cue('stop');this.h.tell('O jumento vai esperar aqui perto.',2);}
      return true;
    }
    if(this.active||this.calling||this.stroke||this.lock)return false;
    const a=this.friend;
    if(a&&id===CALL+a.id&&this.h.care.call(a,p)){
      this.attention=2.4;
      this.h.cue('whistle');this.h.tell('O jumento ouviu o assobio.',2.1);return true;
    }
    if(!id.startsWith(PAT))return false;
    const animal=this.available(p).find(a=>PAT+a.id===id);
    if(!animal)return false;
    const plan=patApproach(p,animal,(u,v)=>this.h.clear(animal,u,v));
    if(!plan){this.blocked();return false;}
    this.attention=0;this.plan=plan;this.turning=0;this.side=plan.side;this.elapsed=0;this.reason='';return true;
  }
  cancel(reason:string,fade=false){
    if(this.plan)this.cancelled++;
    if(this.plan||this.stroke){
      this.lock=.42;this.plan=null;this.reason=reason;this.h.cue('stop');
      if(fade&&this.stroke){this.release=EXIT;this.turning=.55;}
      else{this.stroke=null;this.release=0;this.turning=0;}
    }
  }
  reset(){
    this.turning=0;this.attention=0;this.cancel('reset');this.h.care.stopCall();this.friend=null;this.lock=0;
  }
  /** A step interrupts the encounter immediately. Ease the rotation only
   * while the arm comes down, so reversing course doesn't whip the hand
   * through the animal. Keep Traversal's velocity and position untouched. */
  releaseTurn(hero:Walker,previous:number,dt:number){
    if(this.turning<=0||!(dt>0))return;
    const age=.55-this.turning,exit=smooth(Math.min(1,Math.max(0,(age-.175)/.125)));
    const limit=dt*(.15+2.4*(1-(this.stroke?.scale??0))+8.6*exit);
    const angle=hero.heading-previous;
    hero.heading=previous+Math.min(limit,Math.max(-limit,Math.atan2(Math.sin(angle),Math.cos(angle))));
    this.turning=Math.max(0,this.turning-dt);
  }
  dismiss(){this.attention=0;}
  prepare(dt:number,allowed:boolean,manual:boolean){
    if(!(dt>0))return;
    this.lock=Math.max(0,this.lock-dt);
    if(!allowed)this.turning=0;
    if(this.friend&&!this.calling&&!this.h.ready(this.friend))this.friend=null;
    if(this.attention>0){
      if(!allowed||manual||!this.friend||!this.h.ready(this.friend))this.attention=0;
      else if(!this.calling)this.attention=Math.max(0,this.attention-dt);
    }
    if(this.release>0&&this.stroke){
      this.release=allowed?Math.max(0,this.release-dt):0;
      if(this.release>0)this.stroke.scale=smooth(this.release/EXIT);
      else this.stroke=null;
    }
    if(this.calling&&!allowed){this.h.care.stopCall();this.h.cue('stop');}
    if(this.plan&&(!allowed||manual||!this.h.ready(this.plan.animal)))
      this.cancel(manual?'manual':'left',manual&&allowed);
  }
  advance(hero:Walker,dt:number):Drive{
    const plan=this.plan;
    if(!plan||!(dt>0))return still;
    const a=plan.animal;
    this.elapsed+=dt;
    if(this.stroke){
      this.stroke.t=Math.min(END,this.stroke.t+dt);
      if(this.stroke.t>=END){
        if(a.care){
          a.care.settled=Math.max(a.care.settled,9);
          a.care.postRideHold=3.6;a.care.accompanied=true;
        }
        this.friend=a;this.completed++;this.reason='done';this.lock=.5;
        this.stroke=null;this.plan=null;
        this.h.tell('Ele já conhece você. Afaste-se um pouco e assobie para chamá-lo.',4.7);
      }
      return still;
    }
    const drive=patStep(plan,hero,dt,(u,v)=>this.h.clear(a,u,v));
    if(drive)return drive;
    if(plan.phase==='arrived'){
      this.stroke={animal:a,side:this.side,t:0,scale:1};
      this.h.cue('rub');
    }else{
      this.cancel('blocked');this.blocked();
    }
    return still;
  }
  diagnostics(){
    const p=this.plan;
    return {active:this.active,id:this.reserved?.id??null,phase:this.release?'release':this.stroke?'pat':p?.phase??'idle',
      side:this.side,t:this.seconds,goal:p?.path.at(-1)??null,elapsed:this.elapsed,known:this.friend?.id??null,
      watching:this.waiting?.id??null,calling:this.calling?.id??null,completed:this.completed,denied:this.denied,cancelled:this.cancelled,reason:this.reason};
  }
}
