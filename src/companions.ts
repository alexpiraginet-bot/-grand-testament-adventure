import {StoryContact} from './story-contact.ts';
import type {Object3D} from 'three/webgpu';
import type {State,Vec2} from './missions.ts';
import {heading,type NpcSpec} from './episode.ts';
import {NpcNavigation,npcSpawn,NPC_MOTION,type NpcGround} from './npc-navigation.ts';
import {CompanionTrail,COMPANION_MOTION,clearOf,formationSlot,type CompanionId,type Contact,type Guide,type Occupancy} from './companions-trail.ts';
import type {CompanionLanding} from './companions-landing.ts';

export interface CompanionActor {
  root:Object3D;
  place(pos:Vec2,ground:number,heading:number):void;
  setGround?(sample:(x:number,z:number)=>number):void;
  update(dt:number,speed:number,visible:boolean,paused:boolean,gesture?:number):void;
  diagnostics():object;
  dispose():void;
}

type Slot={
  id:CompanionId;
  status:'pending'|'loading'|'ready'|'unavailable'|'disposed';
  admitted?:{nav:CompanionTrail;actor:CompanionActor;gesture:number;};
  error?:string;
};
type Setup={
  world:NpcGround;
  specs:readonly NpcSpec[];
  scene:Object3D;
  hero:Guide;
  state:Pick<State,'followers'|'phase'|'mission'>;
  landing:CompanionLanding|null;
  net:Vec2|null;
  mobile:boolean;
  simao:()=>NpcNavigation|null;
  visiting:()=>boolean;
  occupied?:Occupancy;
};

const distance=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
const {visible:range,radius}=COMPANION_MOTION;

/** Owns only the optional, independently approved actors. The script can
 * finish and persist without any model. No story counter creates a body. */
export class Companions {
  private readonly options:Setup;
  private readonly slots:Slot[]=[];
  private disposed=false;
  private started=false;
  private searchIn=0;
  private readonly passing:StoryContact;
  constructor(options:Setup){
    this.options=options;
    this.passing=new StoryContact(options.world,(nav,x,z)=>{
      const first=options.simao();
      if(options.occupied?.(x,z,NPC_MOTION.radius))return true;
      if(first&&first!==nav&&Math.hypot(first.pos.x-x,first.pos.z-z)<NPC_MOTION.radius+radius)return true;
      return this.slots.some(s=>{
        const a=this.active(s)?.nav;
        return !!a&&a!==nav&&Math.hypot(a.pos.x-x,a.pos.z-z)<NPC_MOTION.radius+radius;
      });
    });
  }
  brush(first:NpcNavigation|null,p:Vec2,y:number,vx:number,vz:number){
    if(this.options.visiting())return null;
    if(first){
      const hit=this.passing.brush(first,'Simão',p,y,vx,vz,NPC_MOTION.radius);
      if(hit)return hit;
    }
    for(const slot of this.slots){
      const v=this.active(slot);
      if(!v||Math.abs(v.nav.pos.x-p.x)>1||Math.abs(v.nav.pos.z-p.z)>1)continue;
      const name=this.options.specs.find(s=>s.id===slot.id)?.nome??'Pescador';
      const hit=this.passing.brush(v.nav,name,p,y,vx,vz,radius);
      if(hit)return hit;
    }
    return null;
  }
  get encounters(){return this.passing.count;}

  private spawn(id:CompanionId){
    const {specs,hero,world,simao,landing,state,net,mobile,occupied}=this.options;
    const spec=specs.find(s=>s.id===id);
    if(!spec)throw Error('Participante ausente no episódio.');
    const following=state.followers.includes(id),first=simao();
    const near=following?formationSlot(id,hero):id==='andre'?spec.pos:landing?.waiting[id];
    if(!near)throw Error('Margem de encontro indisponível.');
    const origin=npcSpawn({...world,blocked:(x,z)=>{
      const p={x,z};
      return world.blocked(x,z)||distance(hero.pos,p)<1.22||!!first&&distance(first.pos,p)<.69||
        this.slots.some(s=>s.admitted&&distance(s.admitted.nav.pos,p)<.69)||!!occupied?.(x,z,.14);
    }},near,following?7:5);
    if(!origin)throw Error('Sem lugar seco e desocupado para esta cena.');
    const face=id==='andre'?net:landing?.center;
    return new CompanionTrail(id,world,{pos:origin,heading:following?hero.heading:face?heading(origin,face):spec.facing},mobile,occupied);
  }

  async start(ids:readonly CompanionId[],load:(id:CompanionId)=>Promise<CompanionActor>,signal:AbortSignal){
    if(this.started||this.disposed||this.options.visiting()||signal.aborted)return;
    this.started=true;
    signal.addEventListener('abort',()=>this.dispose(),{once:true});
    for(const id of new Set(ids))this.slots.push({id,status:'pending'});
    for(const slot of this.slots){
      if(this.disposed||this.options.visiting())break;
      slot.status='loading';
      let actor:CompanionActor|undefined;
      try{
        actor=await load(slot.id);
        if(this.disposed||signal.aborted||this.options.visiting()){actor.dispose();slot.status='disposed';break;}
        if(this.slots.some(s=>s.admitted?.actor.root===actor!.root)){
          actor=undefined;throw Error('O encontro exige uma identidade própria.');
        }
        const nav=this.spawn(slot.id);
        const {scene,world,hero}=this.options;
        actor.setGround?.((x,z)=>world.heightAt(x,z));
        actor.place(nav.pos,world.heightAt(nav.pos.x,nav.pos.z),nav.heading);
        actor.update(0,0,distance(hero.pos,nav.pos)<=range,true,0);
        scene.add(actor.root);slot.admitted={actor,nav,gesture:0};slot.status='ready';
      }catch(error){
        actor?.dispose();
        if(this.disposed)break;
        slot.status='unavailable';slot.error=String(error);
      }
    }
  }

  private attached(s:Slot){
    return s.admitted?.actor.root.parent===this.options.scene&&!this.options.visiting()?s.admitted:undefined;
  }
  private active(s:Slot){
    return s.admitted?.actor.root.visible?this.attached(s):undefined;
  }

  /** The original Simão keeps his own stride, trail and stop policy.
   * Reject a crossing before his proposed position reaches the visual rig. */
  advanceSimao(nav:NpcNavigation,dt:number,follow:boolean,paused:boolean){
    if(!paused&&this.passing.advance(nav,dt,this.options.hero.pos))return;
    const before={...nav.pos};
    nav.update(dt,this.options.hero.pos,follow,paused);
    if(!nav.speed)return;
    for(const s of this.slots){
      const mate=this.attached(s)?.nav;
      if(!mate||clearOf(before,nav.pos,{pos:mate.pos,radius},NPC_MOTION.radius))continue;
      nav.pos.x=before.x;nav.pos.z=before.z;nav.speed=0;nav.reason='giving-way';
      mate.makeRoom(before);
      return;
    }
  }

  update(dt:number,paused:boolean,interrupted:boolean){
    if(!paused&&!interrupted)this.passing.tick(dt,this.options.hero.pos);
    if(this.disposed||!this.slots.length)return;
    const {hero,state,world,visiting}=this.options;
    const first=this.options.simao();
    const bodies:Contact[]=[{pos:hero.pos,radius:.32}];
    if(first)bodies.push({pos:first.pos,radius:NPC_MOTION.radius});
    for(const s of this.slots){
      const mate=this.attached(s);
      if(mate)bodies.push({pos:mate.nav.pos,radius});
    }
    if(!paused)this.searchIn-=Math.max(0,Math.min(.05,dt));
    const permit=()=>{if(this.searchIn>0)return false;this.searchIn=.17;return true;};
    for(const s of this.slots){
      const slot=s.admitted;if(!slot)continue;
      const {actor,nav}=slot;
      const listen=state.phase==='line'&&state.mission===(s.id==='andre'?1:2);
      const hold=paused||!this.attached(s);
      const wait=state.phase==='line'&&!listen||interrupted;
      if(hold||wait||!this.passing.advance(nav,dt,hero.pos))
        nav.update(dt,hero,state.followers.includes(s.id),bodies.filter(b=>b.pos!==nav.pos),hold||wait,listen,permit);
      if(!hold)slot.gesture+=((listen?1:0)-slot.gesture)*(1-Math.exp(-5*Math.max(0,dt)));
      actor.place(nav.pos,world.heightAt(nav.pos.x,nav.pos.z),nav.heading);
      actor.update(dt,nav.speed,!visiting()&&distance(nav.pos,hero.pos)<=range,hold,slot.gesture);
    }
  }

  position(id:string){
    const s=this.slots.find(s=>s.id===id);
    return s&&this.active(s)?.nav.pos;
  }
  occupied(x:number,z:number,pad=.3){
    return this.slots.some(s=>{
      const a=this.active(s);return !!a&&(x-a.nav.pos.x)**2+(z-a.nav.pos.z)**2<(radius+pad)**2;
    });
  }
  followers(){
    return this.slots.flatMap(s=>{
      const a=this.active(s);return a&&this.options.state.followers.includes(s.id)?
        [{id:s.id,pos:a.nav.pos,kind:'follower' as const}]:[];
    });
  }
  bodies(){
    return this.slots.flatMap(s=>{
      const a=this.active(s);return a?[{id:s.id,pos:{...a.nav.pos},radius}]:[];
    });
  }
  positions(){
    return this.slots.flatMap(s=>{
      const a=this.active(s);
      return a?[{...a.nav.diagnostics(),y:a.actor.root.position.y,
        groundHeight:this.options.world.heightAt(a.nav.pos.x,a.nav.pos.z),inBoat:false}]:[];
    });
  }
  diagnostics(){
    return this.slots.map(s=>({id:s.id,status:s.status,error:s.error??null,visible:!!this.active(s),
      actor:s.admitted?.actor.diagnostics()??null,navigation:s.admitted?.nav.diagnostics()??null}));
  }
  dispose(){
    if(this.disposed)return;
    this.disposed=true;
    for(const s of this.slots){
      s.admitted?.actor.dispose();s.admitted=undefined;s.status='disposed';
    }
  }
}
