import type {Obstacle,Segment} from './world-layout.ts';
import type {Dwelling} from './dwelling-plan.ts';
import type {Vec2} from './missions.ts';
import type {Station,Service} from './market-layout.ts';
import type {Hero,Target} from './interactions.ts';
import {cargoFor} from './street-cargo.ts';
import {GuidingNeighbour,guideCandidate} from './guiding-neighbour.ts';
import {wellWalk} from './street-guide-path.ts';
import type {Terrain} from './terrain.ts';
import type {GalileeRoad} from './galilee-roads.ts';
import type {GalileeTown} from './galilee-towns.ts';
import type {ResidentPose} from './resident-actor.ts';
import {ACTIVITY,type Density} from './simulation-settings.ts';
import {GalileeCaravans} from './galilee-caravans.ts';
import {StreetNeighbours} from './street-neighbours.ts';
import {PEDESTRIAN_RADIUS as RADIUS,StreetSpace,squared as dist2} from './street-space.ts';
import {planRoutines} from './street-routines.ts';
import {StreetMotion,type Other} from './street-motion.ts';
import {HERO_RADIUS,SHORT_STEP,STEP_AHEAD,StreetContact,type StreetPass} from './street-contact.ts';
import {BODY_RADIUS} from './village-physics.ts';

export const RESIDENT_RADIUS=RADIUS;
export type Occupant=Vec2&{radius:number};
export type Resident=ResidentPose&{
  loop?:boolean;travellingWith?:number;
  passing?:StreetPass;
  partner:number|null;purpose:'vendor'|'shopper'|'traveller'|'neighbour'|'conversation'|'shore';
  watch:Vec2|null;deck:boolean;direction:number;detour:(Vec2&{backstep?:boolean})|null;retry:number;
  id:number;model:number;palette:number;route:Vec2[];next:number;wait:number;pace:number;
  station:Station|null;occupation:number;attention:number;stuck:number;greeted:boolean;
};
export type StreetPlan={
  homes:Dwelling[];market:Station[];obstacles:Obstacle[];routes:Segment[];terrain:Terrain;
  roads?:readonly GalileeRoad[];towns?:readonly Pick<GalileeTown,'center'|'streets'>[];
  work?:readonly {approach:Vec2}[];story?:readonly Segment[];
  harbor?:{
    piers:readonly (Vec2&{length:number;half:number})[];
    barriers:readonly Obstacle[];lamps:readonly Vec2[];
    deckHeight:(x:number,z:number)=>number|null;
  };
};
export type Wardrobe={id:number;senior:boolean;female:boolean};

export function residentLabel(r:Resident,spec:Wardrobe){
  const jobs:Record<Service,[string,string]>={
    bakery:['Padeiro','Padeira'],fruit:['Feirante','Feirante'],grains:['Mercador','Mercadora'],
    potter:['Oleiro','Oleira'],fish:['Pescador','Pescadora'],well:['Morador','Moradora'],seat:['Morador','Moradora'],
  };
  const trades=[['Tecelão','Tecelã'],['Lavrador','Lavradora'],['Morador','Moradora'],['Artesão','Artesã'],
    ['Pastor','Pastora'],['Viajante','Viajante'],['Pescador','Pescadora'],['Vizinho','Vizinha']];
  return (r.station?jobs[r.station.kind]:trades[r.occupation])[spec.female?1:0];
}

function cast(plan:StreetPlan,models:readonly Wardrobe[],bodies:StreetNeighbours){
  const space=new StreetSpace(plan),people=planRoutines(plan,models,space,bodies);
  const caravans=plan.roads?.length?new GalileeCaravans(plan.roads,space,bodies,models,people):undefined;
  return {space,people,caravans};
}

export function residentPlan(plan:StreetPlan,models:readonly Wardrobe[]){
  return cast(plan,models,new StreetNeighbours()).people;
}

export class StreetCrowd {
  people:Resident[];
  near:Resident[]=[];
  readonly tier:'light'|'high'|'ultra';
  private budget:typeof ACTIVITY[keyof typeof ACTIVITY];
  get range():number{return this.budget.range;}
  get limit():number{return this.budget.limit;}
  private bodies=new StreetNeighbours();
  private motion:StreetMotion;
  readonly guide:GuidingNeighbour;
  private street:StreetSpace;
  private wells:Station[];
  private services:Station[];
  readonly contact:StreetContact;
  readonly caravans?:GalileeCaravans;
  private models:Map<number,Wardrobe>;
  private last:Vec2={x:Infinity,z:Infinity};
  private neighbours:Resident[]=[];
  private distance:Float64Array;
  private ranked:Resident[]=[];
  private selected:Uint8Array;

  constructor(plan:StreetPlan,models:readonly Wardrobe[],compatible:boolean,ultra=false){
    this.models=new Map(models.map(m=>[m.id,m]));
    const {space,people,caravans}=cast(plan,models,this.bodies);
    this.people=people;this.caravans=caravans;
    this.street=space;this.services=plan.market;this.wells=plan.market.filter(m=>m.kind==='well');
    this.guide=new GuidingNeighbour(space,this.bodies);
    this.motion=new StreetMotion(space,this.bodies,this.people,plan.harbor);
    this.tier=compatible?'light':ultra?'ultra':'high';
    this.budget=ACTIVITY[this.tier];
    this.distance=new Float64Array(this.people.length);
    this.selected=new Uint8Array(this.people.length);
    this.contact=new StreetContact(this.bodies,this.selected,r=>this.label(r),(r,side,dx,dz)=>{
      const x=r.x-dz*side*.63,z=r.z+dx*side*.63;
      if(this.bodies.blocked(x,z,HERO_RADIUS))return false;
      if(r.deck)return plan.harbor?.deckHeight(x,z)!=null;
      // The hero can use reserved dialogue, market and story approaches.
      if(!space.blocked({x:x-.46*dx,z:z-.46*dz},{x:x+.46*dx,z:z+.46*dz},true))return true;
      if(r.station||r.loop)return false;
      // A narrow aisle may only fit both shoulders if the walker steps
      // across. Check the proposed side before either body commits to it.
      const q={x:r.x+dx*STEP_AHEAD+dz*side*SHORT_STEP,z:r.z+dz*STEP_AHEAD-dx*side*SHORT_STEP};
      // StreetSpace already pads the wall by a walker's radius. Correct
      // for the smaller player collider, leaving a centimetre for sliding.
      const gap=BODY_RADIUS+HERO_RADIUS+.01-SHORT_STEP;
      const h={x:r.x-dz*side*gap,z:r.z+dx*side*gap};
      return !space.blocked(h,h,true)&&space.clear(r,q)&&space.clear(q,r.route[r.next]);
    });
  }
  setDensity(level:Density){
    const next=ACTIVITY[level==='auto'?this.tier:level];
    if(next===this.budget)return;
    this.budget=next;
    this.last={x:Infinity,z:Infinity};
  }
  get moving(){
    let count=0;
    for(const r of this.near)if(r.speed>.03)count++;
    return count;
  }
  update(player:Vec2,dt:number,companions:readonly Other[]=[],eye?:Vec2,inLane=true){
    if(dist2(this.last,player)>2.8**2){
      this.last={x:player.x,z:player.z};
      this.neighbours.length=0;
      const n=this.caravans?.first??this.people.length;
      for(let i=0;i<n;i++)if(dist2(player,this.people[i])<(this.range+14)**2)this.neighbours.push(this.people[i]);
    }
    // Prefer the previous occupant at the edge of a full budget. Two
    // distant passers-by should not swap visible meshes every other frame.
    const {ranked,distance,selected}=this;
    ranked.length=0;
    for(const r of this.neighbours){
      const d=dist2(player,r);
      if(d>=this.range**2)continue;
      distance[r.id]=d;ranked.push(r);
    }
    const step=Number.isFinite(dt)?Math.max(0,Math.min(dt,.105)):0;
    this.contact.tick(player,step);
    const guided=this.guide.actor;
    if(guided)this.guide.tick(player,step,companions,inLane);
    this.caravans?.update(player,this.range,step,companions);
    if(this.caravans)for(const r of this.caravans.active){
      const d=dist2(player,r);distance[r.id]=d;
      if(d<this.range**2)ranked.push(r);
    }
    ranked.sort((a,b)=>distance[a.id]*(selected[a.id]?.95:1)-distance[b.id]*(selected[b.id]?.95:1)||a.id-b.id);
    for(const r of this.near)selected[r.id]=0;
    this.near.length=0;
    this.motion.frame(player,step,companions,eye,inLane);
    for(let i=0;i<Math.min(this.limit,ranked.length);i++){
      const r=ranked[i],d2=distance[r.id];
      this.near.push(r);selected[r.id]=1;
      r.lod=d2<10**2&&i<12?0:d2<23**2&&i<40?1:2;
      if(step>0&&r!==guided)this.motion.update(r,step,d2);
    }
    // Advance the small, prewarmed ring just outside visible range too.
    if(this.caravans&&step>0)for(const r of this.caravans.active)
      if(!selected[r.id])this.motion.update(r,step,distance[r.id]);
  }
  wardrobe(r:Resident){return this.models.get(r.model);}
  canGuide(r:Resident){
    return !this.guide.actor&&guideCandidate(r)&&this.wells.some(w=>{
      const d=dist2(w,r);return d>=4**2&&d<=65**2;
    });
  }
  leadToWell(r:Resident,hero:Vec2){
    if(!this.near.includes(r)||!this.canGuide(r)||dist2(r,hero)>2.5**2)return false;
    const walk=wellWalk(r,this.services,this.street,(a,b)=>this.guide.avoid(a,b,r));
    return !!walk&&this.guide.start(r,walk,hero);
  }
  followClear(a:Vec2,b:Vec2){
    const r=this.guide.actor;
    return !!r&&this.street.clear(a,b,true)&&!this.guide.avoid(a,b,r);
  }
  occupied(x:number,z:number,radius:number){return this.bodies.blocked(x,z,radius);}
  pass(p:Vec2,dx:number,dz:number){return this.contact.pass(p,dx,dz);}
  brush(p:Vec2,vx:number,vz:number,feetY:number,clearLine?:(a:Vec2,b:Vec2)=>boolean){
    return this.contact.brush(p,vx,vz,feetY,clearLine);
  }
  blocks(x:number,z:number,from:Vec2){
    return this.near.some(r=>(r.x-x)**2+(r.z-z)**2<(RADIUS+HERO_RADIUS)**2&&(r.x-x)**2+(r.z-z)**2<dist2(r,from));
  }
  label(r:Resident){return residentLabel(r,this.models.get(r.model)!);}
  targets(p:Vec2,gift=false):Target[]{
    return this.near.filter(r=>dist2(r,p)<2.5**2).flatMap(r=>{
      const common={kind:'talk' as const,anchor:{x:r.x,z:r.z},height:r.y,available:true};
      const list:Target[]=[{...common,id:'resident:'+r.id,label:'Falar · '+this.label(r)}];
      if(gift)list.push({...common,explicit:true,id:'gift:'+r.id,label:'Oferecer figos · '+this.label(r)});
      return list;
    });
  }
  private passagePlan({pos:p,heading,height}:Hero){
    if(!Number.isFinite(p.x+p.z+heading+height)||height<=.06)return null;
    const dx=Math.sin(heading),dz=-Math.cos(heading);
    let first=Infinity,r:Resident|undefined;
    for(const a of this.near){
      if(dist2(a,p)>1.92**2)continue;
      const x=a.x-p.x,z=a.z-p.z,along=dx*x+dz*z,cross=dx*z-dz*x;
      if(along<=0||Math.abs(cross)>.43)continue;
      const until=along-Math.sqrt((RADIUS+HERO_RADIUS)**2-cross*cross);
      if(until<first){first=until;r=a;}
    }
    if(!r||r===this.guide.actor||first<.075||r.station||r.deck||r.loop||r.detour||r.y<=.06||Math.abs(r.y-height)>.31||
      cargoFor(r)||!this.contact.canAsk(r))return null;
    // A traveller already clearing the line needs no intervention.
    if(r.route.length>1&&r.wait<.52){
      const target=r.route[r.next];
      if((target.x-r.x)*dx+(target.z-r.z)*dz>=-.18)return null;
    }
    const step=this.motion.passage(r,p,dx,dz);
    return step?{r,dx,dz,...step}:null;
  }
  passageTarget(hero:Hero):Target|null{
    const plan=this.passagePlan(hero);if(!plan)return null;
    const {r}=plan;
    return {id:'passage:'+r.id,label:'Pedir passagem · '+this.label(r),kind:'talk',
      anchor:{x:r.x,z:r.z},height:r.y,available:true,explicit:true};
  }
  askPassage(id:number,hero:Hero){
    const plan=this.passagePlan(hero);
    if(!plan||plan.r.id!==id)return null;
    const {r,q,dx,dz,side}=plan;
    r.detour=q;r.stuck=0;r.retry=.58;
    return this.contact.ask(r,dx,dz,side);
  }
  greet(id:number){
    const r=this.near.find(a=>a.id===id);if(!r)return null;
    // A deliberate greeting replaces the apology, but the shoulders
    // must still separate on the side agreed at contact.
    if(r.reaction&&!r.station&&!r.deck&&r.reaction.motion!=='wait')r.passing=r.reaction;
    r.reaction=undefined;r.attention=4.8;r.greeted=true;return r;
  }
}
