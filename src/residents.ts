import type {Obstacle,Segment} from './world-layout.ts';
import type {Dwelling} from './dwelling-plan.ts';
import type {Vec2} from './missions.ts';
import type {Station,Service} from './market-layout.ts';
import type {Target} from './interactions.ts';
import type {Terrain} from './terrain.ts';
import type {ResidentPose} from './resident-actor.ts';
import {ACTIVITY,type Density} from './simulation-settings.ts';
import {StreetNeighbours} from './street-neighbours.ts';
import {PEDESTRIAN_RADIUS as RADIUS,StreetSpace,squared as dist2} from './street-space.ts';
import {planRoutines} from './street-routines.ts';
import {StreetMotion,type Other} from './street-motion.ts';

export const RESIDENT_RADIUS=RADIUS;
export type Occupant=Vec2&{radius:number};
export type Resident=ResidentPose&{
  partner:number|null;purpose:'vendor'|'shopper'|'traveller'|'neighbour'|'conversation'|'shore';
  watch:Vec2|null;deck:boolean;direction:number;detour:Vec2|null;retry:number;
  id:number;model:number;palette:number;route:Vec2[];next:number;wait:number;pace:number;
  station:Station|null;occupation:number;attention:number;stuck:number;greeted:boolean;
};
export type StreetPlan={
  homes:Dwelling[];market:Station[];obstacles:Obstacle[];routes:Segment[];terrain:Terrain;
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

export function residentPlan(plan:StreetPlan,models:readonly Wardrobe[]){
  return planRoutines(plan,models,new StreetSpace(plan),new StreetNeighbours());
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
  private models:Map<number,Wardrobe>;
  private last:Vec2={x:Infinity,z:Infinity};
  private neighbours:Resident[]=[];
  private distance:Float64Array;
  private ranked:Resident[]=[];
  private selected:Uint8Array;

  constructor(plan:StreetPlan,models:readonly Wardrobe[],compatible:boolean,ultra=false){
    this.models=new Map(models.map(m=>[m.id,m]));
    const space=new StreetSpace(plan);
    this.people=planRoutines(plan,models,space,this.bodies);
    this.motion=new StreetMotion(space,this.bodies,this.people,plan.harbor);
    this.tier=compatible?'light':ultra?'ultra':'high';
    this.budget=ACTIVITY[this.tier];
    this.distance=new Float64Array(this.people.length);
    this.selected=new Uint8Array(this.people.length);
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
  update(player:Vec2,dt:number,companions:readonly Other[]=[],eye?:Vec2){
    if(dist2(this.last,player)>2.8**2){
      this.last={x:player.x,z:player.z};
      this.neighbours=this.people.filter(r=>dist2(player,r)<(this.range+14)**2);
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
    ranked.sort((a,b)=>distance[a.id]*(selected[a.id]?.95:1)-distance[b.id]*(selected[b.id]?.95:1)||a.id-b.id);
    for(const r of this.near)selected[r.id]=0;
    this.near.length=0;
    const step=Number.isFinite(dt)?Math.max(0,Math.min(dt,.105)):0;
    this.motion.frame(player,step,companions,eye);
    for(let i=0;i<Math.min(this.limit,ranked.length);i++){
      const r=ranked[i],d2=distance[r.id];
      this.near.push(r);selected[r.id]=1;
      r.lod=d2<10**2&&i<12?0:d2<23**2&&i<40?1:2;
      if(step>0)this.motion.update(r,step,d2);
    }
  }
  occupied(x:number,z:number,radius:number){return this.bodies.blocked(x,z,radius);}
  blocks(x:number,z:number,from:Vec2){
    return this.near.some(r=>(r.x-x)**2+(r.z-z)**2<(RADIUS+.26)**2&&(r.x-x)**2+(r.z-z)**2<dist2(r,from));
  }
  label(r:Resident){return residentLabel(r,this.models.get(r.model)!);}
  targets(p:Vec2,gift=false):Target[]{
    return this.near.filter(r=>dist2(r,p)<2.5**2).flatMap(r=>{
      const common={kind:'talk' as const,anchor:{x:r.x,z:r.z},height:r.y,available:true};
      const list=[{...common,id:'resident:'+r.id,label:'Falar · '+this.label(r)}];
      if(gift)list.push({...common,id:'gift:'+r.id,label:'Oferecer figos · '+this.label(r)});
      return list;
    });
  }
  greet(id:number){
    const r=this.near.find(a=>a.id===id);if(!r)return null;
    r.attention=4.8;r.greeted=true;return r;
  }
}
