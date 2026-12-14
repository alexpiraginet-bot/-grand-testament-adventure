import type {Vec2} from './missions.ts';
import type {Resident,StreetCrowd} from './residents.ts';
import type {Target} from './interactions.ts';
import {headingTo} from './interactions.ts';
import {yieldPlan,yieldStep} from './share-path.ts';
import {WalkInStep} from './walk-in-step.ts';
import type {Walker,Drive} from './traversal.ts';
import type {LocalTalk} from './local-talk.ts';
import type {GuidePhase} from './guiding-neighbour.ts';

const still:Drive={x:0,z:0,jump:false,run:false};
const range=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
const angle=(a:number)=>Math.atan2(Math.sin(a),Math.cos(a));
type Options={
  hero:Walker;talk:LocalTalk;crowd:()=>StreetCrowd|null;
  clear:(a:Vec2,b:Vec2)=>boolean;
  free:(p:Vec2)=>boolean;
  notice:(text:string,seconds?:number)=>void;
};

/** One companion in the street. The resident keeps an independent body
 * while the player always goes through their normal traversal controller. */
export class WellVisit{
  private o:Options;
  private pair=new WalkInStep();
  private leader:Resident|null=null;
  private justWaited=false;
  private hasPointed=false;
  private joined=false;
  private water=false;
  private reached=false;
  private lost=false;
  private givingWay:ReturnType<typeof yieldPlan>=null;
  private tried=false;
  private sideSteps=0;
  private stops=0;
  private visits=0;
  private thanked=0;
  private refills=0;
  private phase:GuidePhase='idle';
  private lastCall=0;
  private farewell:Resident|null=null;
  private linger=0;

  constructor(o:Options){this.o=o;}
  get active(){return this.leader!==null;}
  get framed(){
    return this.linger>0?this.farewell:this.joined||this.water&&this.phase==='there'?this.leader:null;
  }
  get framingPhase(){return this.linger>0?'there':this.phase;}
  get assisted(){return this.active&&this.joined;}
  get guide(){return this.o.crowd()?.guide;}
  get facing(){
    if(!this.joined)return null;
    const g=this.guide,r=this.leader;
    return r&&g?headingTo(this.o.hero.pos,g.phase==='there'&&this.reached?g.walk!.well:r):null;
  }
  get distance(){return this.leader?range(this.o.hero.pos,this.leader):null;}
  private same(){
    const g=this.guide;
    return !!g&&!!this.leader&&g.actor===this.leader&&!!g.walk&&g.phase!=='back';
  }
  private detach(){this.joined=false;this.pair.reset();this.givingWay=null;}
  private leave(){
    this.detach();this.leader=null;this.phase='idle';this.lastCall=0;
  }
  cancel(){
    if(this.leader){if(this.same())this.guide!.cancel();this.leave();this.o.talk.rewind();}
  }
  private join(r:Resident){
    this.pair.start(this.o.hero.pos,r);this.tried=false;this.joined=true;this.lost=false;
  }
  private canThank(){
    return this.phase==='there'&&this.leader&&(this.distance??Infinity)<=3.05&&this.o.clear(this.o.hero.pos,this.leader);
  }

  /** Add the question only to an already reachable addressee. It never
   * replaces a greeting or the primary button of a station or delivery. */
  options(list:Target[],height:number,offer:boolean):Target[]{
    const c=this.o.crowd();if(!c)return list;
    const r=this.leader,g=c.guide;
    if(!r){
      if(!offer||!list.length||g.actor)return list;
      for(let i=0;i<list.length;i++){
        const t=list[i];if(!t.id.startsWith('resident:'))continue;
        const p=c.people[Number(t.id.slice(9))];
        if(!p||!c.canGuide(p))continue;
        const asking={...t,id:'well:'+p.id,label:'Pedir o caminho do poço',explicit:true};
        // Preserve the existing one-switch shortcut to “Pedir passagem”.
        const next=list[i+1]?.id==='passage:'+p.id?i+2:i+1;
        return [...list.slice(0,next),asking,...list.slice(next)];
      }
      return list;
    }
    if(!this.same())return list;
    const control=(id:string,label:string,explicit=false):Target=>({
      id:'well:'+id,label,anchor:this.o.hero.pos,kind:'talk',available:true,height,explicit,
    });
    const rest=list.filter(t=>t.id!=='resident:'+r.id&&t.id!=='gift:'+r.id&&t.id!=='passage:'+r.id);
    if(g.phase==='there'){
      const actions:Target[]=[],well='station:'+g.walk!.well.id;
      const use=rest.find(t=>t.id===well);
      if(use&&!this.water)actions.push(use);
      if(this.canThank())actions.push(control('thanks','Agradecer · '+c.label(r)));
      if(use&&this.water)actions.push(use);
      if(!actions.length)actions.push(control('stop','Encerrar a caminhada',rest.length>0));
      return actions.concat(rest.filter(t=>t.id!==well));
    }
    const stop=control('stop','Dispensar guia');
    if(this.joined)return [control('manual','Seguir por conta própria'),stop,...rest];
    const again=(this.distance??Infinity)<=5.2&&this.o.clear(this.o.hero.pos,r);
    return [...(again?[control('follow','Acompanhar · '+c.label(r))]:[]),...rest,stop];
  }
  use(code:string){
    const {hero,talk,notice}=this.o,c=this.o.crowd(),p=hero.pos;
    if(!c)return false;
    if(!this.active){
      const r=c.people[Number(code)];
      if(!r||!this.o.clear(p,r)||!c.leadToWell(r,p)){
        notice('A passagem até o poço está ocupada. Tente outra pessoa ou marque um poço no mapa.',4);
        return false;
      }
      this.linger=0;this.farewell=null;
      this.leader=r;this.stops=0;this.phase='greet';this.visits++;
      this.sideSteps=0;this.justWaited=this.hasPointed=this.reached=this.water=false;
      this.join(r);talk.ask(r);return true;
    }
    if(!this.same())return false;
    if(code==='manual'){this.detach();notice('Aproxime-se para retomar a caminhada juntos.',2.7);return true;}
    if(code==='follow'&&(this.distance??Infinity)<=5.2&&this.o.clear(p,this.leader!)){this.join(this.leader!);return true;}
    if(code==='thanks'&&this.canThank()){
      const r=this.leader!;this.thanked++;
      this.cancel();this.farewell=r;this.linger=1.28;talk.thank(r);return true;
    }
    if(code==='stop'){this.cancel();notice('A caminhada terminou.',1.8);return true;}
    return false;
  }
  drawing(id:number){
    if(this.same()&&this.guide!.walk!.well.id===id){
      this.detach();
      this.guide!.stayForWater(id);
    }
  }
  filled(id:number){
    if(this.same()&&this.guide!.walk!.well.id===id){
      this.water=true;this.refills++;this.detach();
    }
  }
  /** Pause the pair with the simulation, release assistance immediately on
   * input. Jumping does not dismiss a companion waiting on dry ground. */
  prepare(dt:number,allowed:boolean,manual:boolean){
    if(!(dt>0))return;
    if(this.farewell){
      this.linger=manual||!allowed?0:Math.max(0,this.linger-dt);
      if(!this.linger)this.farewell=null;
    }
    if(!this.leader)return;
    const g=this.guide;
    if(!this.same()){
      if(g?.lastReason==='blocked'){
        if((this.distance??Infinity)<5)this.o.talk.guide(this.leader,'sorry');
        this.o.notice('A rua ficou cheia. Procure o poço no mapa.',3);
      }else if(g?.lastReason==='left')this.o.notice('O guia voltou para a praça.',2.6);
      this.leave();return;
    }
    if(!allowed){this.cancel();return;}
    if(manual&&this.joined)this.detach();
    if(g!.phase!==this.phase){
      this.phase=g!.phase;
      if(this.phase==='wait'){this.stops++;this.justWaited=false;this.tried=false;}
    }
    const t=g!.phaseTime;
    this.lastCall=Math.max(0,this.lastCall-dt);
    if(this.phase==='wait'&&!this.justWaited&&t>.5&&!this.lastCall){
      this.justWaited=this.o.talk.guide(this.leader,g!.waitingFor==='hero'?'wait':'space');
      if(this.justWaited)this.lastCall=7;
    }else if(this.phase==='there'&&t>=.14&&!this.hasPointed){
      this.o.talk.guide(this.leader,'here');this.hasPointed=true;
    }
  }
  drive(dt:number):Drive{
    const c=this.o.crowd(),g=c?.guide;
    if(!this.joined||!c||!g||!this.same()||!this.leader||!(dt>0))return still;
    const {hero}=this.o;
    if(this.givingWay||g.heroBlocking&&g.phaseTime>=(this.sideSteps?1.25:.5)&&!this.tried&&this.sideSteps<3){
      const free=(a:Vec2,b:Vec2)=>{
        if(!c.followClear(a,b))return false;
        for(let i=1;i<=5;i++)if(!this.o.free({x:a.x+(b.x-a.x)*i/5,z:a.z+(b.z-a.z)*i/5}))return false;
        return true;
      };
      if(!this.givingWay){
        this.tried=true;this.givingWay=yieldPlan(hero.pos,this.leader,free);
        if(this.givingWay)this.sideSteps++;
      }
      if(this.givingWay){
        const move=yieldStep(this.givingWay,hero.pos,this.leader,free,dt);
        if(move)return move;
        this.givingWay=null;
        this.pair.start(hero.pos,this.leader);
      }
    }
    const target=this.phase==='there'?g.walk!.path.at(-2):undefined;
    if(this.phase==='greet'||this.pair.arrived){
      const direct=this.facing;
      if(direct!==null){
        const d=angle(direct-hero.heading);
        hero.heading+=Math.sign(d)*Math.min(3.85*dt,Math.abs(d)*(1-Math.exp(-11*dt)));
      }
      return still;
    }
    const cmd=this.pair.update(hero.pos,this.leader,dt,(a,b)=>c.followClear(a,b),target);
    if(this.pair.blocked){
      this.detach();this.lost=true;
      this.o.notice('Dê um passo para o lado. Depois, escolha Acompanhar.',3.2);return still;
    }
    if(this.pair.arrived)this.reached=true;
    return cmd;
  }
  get info(){
    const r=this.leader,c=this.o.crowd();if(!r||!c||!this.same())return null;
    const g=c.guide,here=g.phase==='there',waiting=g.phase==='wait';
    const title=here?'Poço do bairro':c.label(r)+' · '+Math.round(range(this.o.hero.pos,g.walk!.well))+' m';
    const objective=g.heroBlocking?'Dê um passo para o lado':here?this.water?'Agradeça a quem ajudou':'Aproxime-se e tire água':
      waiting?g.waitingFor==='hero'?'Seu guia está esperando':'Aguarde a passagem':
      this.joined?'A caminho do poço':'Acompanhe o guia';
    const detail=g.heroBlocking?'Dê espaço ao guia e volte a acompanhá-lo.':here?'O poço fica ao lado do guia. Use a ação Tirar água.':
      waiting&&g.waitingFor==='hero'?'Aproxime-se para continuar.':
      this.lost?'Contorne o obstáculo e escolha Acompanhar.':
      this.joined?'Mova-se para assumir o controle.':'Dê alguns passos na direção do guia.';
    return {title,objective,detail};
  }
  diagnostics(){
    return {...this.guide?.diagnostics(),active:this.active,joined:this.joined,wellReached:this.reached,
      sideSteps:this.sideSteps,stepping:!!this.givingWay,distance:this.distance,waiting:this.stops,visits:this.visits,thanked:this.thanked,refills:this.refills,
      blocked:this.lost,drank:this.water,actor:this.leader&&{x:this.leader.x,z:this.leader.z,heading:this.leader.heading}};
  }
}
