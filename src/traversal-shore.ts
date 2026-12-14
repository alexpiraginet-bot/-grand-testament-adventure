import {visitInset,VISIT_BOAT,VISIT_BOAT_LABEL} from './visit-boat.ts';
import type {Vec2} from './missions.ts';
import {pierHold,type Dock} from './pier-grip.ts';
import type {Grip} from './traversal.ts';
import {BOATS,BOAT_METRES,SKIFF,boatPose} from './harbor-fleet.ts';
import {regionalBoatId,regionalBoatPlan} from './regional-boat.ts';
import {isFreeBoat} from './free-boat-water.ts';
import type {Port} from './lake-voyage-ports.ts';

type Frame=Vec2&{yaw:number;scale:number;id?:number;y?:number};
type Mooring={
  mooring?:{swimmable:(id:number)=>boolean};
  pose?:Vec2&{yaw:number;y:number};seat:Vec2&{y:number};anchored:boolean;released?:number;
  moved?:(id:number)=>(Vec2&{yaw:number;y:number})|undefined;
  berth?:(id:number)=>(Vec2&{y:number})|null;
};
export type BoatHint={id:number;range:number;label:string;message:string};
export function describeVessel(id:number,range:number,mayBoard:boolean,afloat=false):BoatHint{
  if(id===SKIFF||isFreeBoat(id)||afloat){
    if(!mayBoard)return {id,range,label:'Embarque indisponível',message:'Na exploração livre, deixe a carga e solte o animal antes de embarcar.'};
    return {id,range,label:id===SKIFF?'Barco de pesca':id===VISIT_BOAT?VISIT_BOAT_LABEL:'Embarcação livre',message:'Aproxime-se do meio da lateral e use Subir para assumir o leme.'};
  }
  if(id<0||id===VISIT_BOAT)return {id,range,label:'Barco de Zebedeu',message:'Esta embarcação acompanha a história dos pescadores.'};
  if(id<3||id>=41)return {id,range,label:id<3?'Barco amarrado':'Barca de carga',message:id<3?'Embarque pelo primeiro cais para soltar as amarras.':'Suba no cais e embarque pela passarela da barca.'};
  return {id,range,label:'Pescadores a bordo',message:'A tripulação está trabalhando. Dê passagem à embarcação.'};
}
const clamp=(x:number,a:number,b:number)=>Math.max(a,Math.min(b,x));
const near=(x:number,z:number,p:Vec2,r:number)=>Math.abs(x-p.x)<=r&&Math.abs(z-p.z)<=r;

// Narrow the collision envelope towards the bow. The old world reserved the
// full length of each vessel's drift path, which would block open swimming.
export function hullInset(f:Frame,x:number,z:number){
  const c=Math.cos(f.yaw),s=Math.sin(f.yaw);
  if(f.id===VISIT_BOAT)return visitInset((x-f.x)*c-(z-f.z)*s,(z-f.z)*c+(x-f.x)*s);
  const u=Math.abs((x-f.x)*c-(z-f.z)*s);
  const v=Math.abs((z-f.z)*c+(x-f.x)*s);
  const half=BOAT_METRES.length*.5*f.scale;
  const k=Math.min(1,u/half);
  const w=BOAT_METRES.beam*.5*f.scale*Math.pow(1-k*k,.66);
  return Math.min(half+.31-u,w+.34-v);
}

/** Dynamic collision candidates are collected once per frame. A grip is
 * given only when the final body disc is on a clear, occupied-safe plank. */
export class ShoreAccess {
  private docks:readonly Dock[];
  private regional:{id:number;plan:ReturnType<typeof regionalBoatPlan>;frame:Frame}[];
  private ships:Frame[]=[];
  private busy:(x:number,z:number)=>boolean;
  private deck:(x:number,z:number)=>number|null;
  private ride:Mooring;
  private pool:Frame[]=[];
  private extra:Frame|null=null;

  constructor(ports:readonly Port[],ride:Mooring,deck:(x:number,z:number)=>number|null,busy:(x:number,z:number)=>boolean,docks:readonly Dock[]=[]){
    this.regional=ports.map(p=>{
      const plan=regionalBoatPlan(p),id=regionalBoatId(p);
      return {id,plan,frame:{id,x:plan.x,z:plan.z,yaw:plan.rot,scale:plan.scale}};
    });
    this.docks=docks;this.ride=ride;this.deck=deck;this.busy=busy;
  }
  update(p:Vec2,t:number,storyBoat?:Frame){
    this.ships.length=0;this.extra=storyBoat??null;
    const visit=this.ride.moved?.(VISIT_BOAT);
    if(visit){
      this.extra=null;
      if(near(p.x,p.z,visit,24.5))this.ships.push({...visit,id:VISIT_BOAT,scale:1});
    }
    for(const {frame,id,plan} of this.regional){
      const pose=this.ride.moved?.(id);
      if(!near(p.x,p.z,pose??plan,24.5))continue;
      const data=pose??boatPose(plan,t,id,flat);
      frame.x=data.x;frame.z=data.z;frame.yaw=data.yaw;frame.y=data.y;
      this.ships.push(frame);
    }
    for(let i=0;i<BOATS.length;i++){
      const plan=BOATS[i],pose=i===SKIFF?this.ride.pose:this.ride.moved?.(i);
      if(!near(p.x,p.z,pose??plan,24.5+(plan.drift??0)))continue;
      const f=this.pool[i]??={id:i,x:0,z:0,yaw:0,scale:plan.scale};
      const data=pose??boatPose(plan,t,i,flat);
      f.x=data.x;f.z=data.z;f.yaw=data.yaw;
      f.y=data.y;
      this.ships.push(f);
    }
  }
  closest(p:Vec2,mayBoard:boolean){
    let score=-4.3,nearest:Frame|null=null;
    for(const f of this.ships){
      if(!near(p.x,p.z,f,10))continue;
      const d=hullInset(f,p.x,p.z);
      if(d>score){score=d;nearest=f;}
    }
    if(this.extra&&near(p.x,p.z,this.extra,10)){
      const d=hullInset(this.extra,p.x,p.z);
      if(d>score){score=d;nearest=this.extra;}
    }
    return nearest?describeVessel(nearest.id??-1,-score,mayBoard,nearest.id!==undefined&&this.ride.mooring?.swimmable(nearest.id)):null;
  }
  /** Only living hulls can obstruct a swimmer's camera. The gameplay
   * capsule includes the width of the swimmer. Here the eye just clears
   * the wood, and an orbit starting at a handhold can move outwards. */
  ray(a:Vec2&{y:number},b:Vec2&{y:number},own:number|null=null){
    if(Math.min(a.y,b.y)>1.34||!this.ships.length)return 1;
    const dx=b.x-a.x,dz=b.z-a.z,dy=b.y-a.y;
    const length=Math.hypot(dx,dz),steps=Math.max(2,Math.ceil(length/.13));
    let hit=1;
    for(const f of this.ships){
      if(f.id===own||!near(a.x,a.z,f,5+length))continue;
      const top=(f.y??0)+.91*f.scale;
      if(Math.min(a.y,b.y)>top)continue;
      const inside=hullInset(f,a.x,a.z)>.24;
      for(let j=1;j/steps<hit;j++){
        const k=j/steps;
        if(a.y+k*dy>top){
          if(dy>0)break;
          continue;
        }
        if(hullInset(f,a.x+dx*k,a.z+dz*k)>.24){
          if(!inside||dy<0)hit=k;
          break;
        }
      }
    }
    return hit;
  }
  blocked(x:number,z:number,from:Vec2,ignoreReleased=false){
    const hit=(f:Frame)=>{
      if(!near(x,z,f,5.5))return false;
      const depth=hullInset(f,x,z);
      // Let a swimmer already nudged by a drifting boat separate from it.
      return depth>0&&hullInset(f,from.x,from.z)<=depth;
    };
    if(this.extra&&hit(this.extra))return true;
    for(const f of this.ships)if((!ignoreReleased||f.id!==(this.ride.released??SKIFF))&&hit(f))return true;
    return false;
  }
  /** A bulky towed parcel needs a larger clearance than the hero.
   * It cannot take the exception used to escape a moving hull. */
  canFloat(x:number,z:number){
    return !this.busy(x,z)&&this.canSurface(x,z);
  }
  /** The body checks barriers at its new position. The outer swim probes
   * only need an opening in the water, not every pedestrian in the town. */
  canSurface(x:number,z:number){
    if(this.deck(x,z)!==null)return false;
    if(this.extra&&near(x,z,this.extra,7)&&hullInset(this.extra,x,z)>-.16)return false;
    for(const f of this.ships)if(near(x,z,f,5.8)&&hullInset(f,x,z)>-.16)return false;
    return true;
  }
  private embark(p:Vec2,f:Frame):Grip|null{
    const id=f.id;
    if(id===undefined||id!==SKIFF&&!isFreeBoat(id)&&!this.ride.mooring?.swimmable(id))return null;
    const c=Math.cos(f.yaw),s=Math.sin(f.yaw),dx=p.x-f.x,dz=p.z-f.z;
    const u=dx*c-dz*s,v=dx*s+dz*c;
    if(Math.abs(u)>2.12||Math.abs(v)>f.scale*1.13+1.12||Math.abs(v)<.72)return null;
    const seat=this.ride.berth?this.ride.berth(id):id===SKIFF&&this.ride.anchored?this.ride.seat:null;
    if(!seat)return null;
    const visit=id===VISIT_BOAT;
    const cross=Math.sign(v)*f.scale*(visit?1:1.1);
    const reach=visit?clamp(u,-1.07,-.57):clamp(u,id===SKIFF?-.62:-1.28,id===SKIFF?1.24:.12);
    const edge={x:f.x+c*reach+s*cross,z:f.z-s*reach+c*cross};
    if(Math.hypot(edge.x-p.x,edge.z-p.z)>1.52)return null;
    return {point:{x:seat.x,z:seat.z},top:(f.y??0)+(visit?.41:.71)*f.scale,floor:seat.y,edge,
      heading:Math.atan2(-s*cross,c*cross),helm:Math.PI/2-f.yaw,boat:true,vessel:id};
  }
  ledge(p:Vec2,y:number,heading:number,mayBoard=true):Grip|null{
    if(y>.04||this.deck(p.x,p.z)!==null)return null;
    let best=1.64,grip:Grip|null=null;
    if(mayBoard)for(const boat of this.ships){
      if(!near(p.x,p.z,boat,3.5))continue;
      const g=this.embark(p,boat);
      if(!g)continue;
      const score=Math.hypot(g.edge.x-p.x,g.edge.z-p.z)+.22*(1-Math.cos(g.heading-heading));
      if(score<best){best=score;grip=g;}
    }
    for(const d of this.docks){
      if(!near(p.x,p.z,d.origin,d.end+2))continue;
      const pick=pierHold(d,p,y,heading,best,this.deck,(x,z)=>this.busy(x,z)||this.blocked(x,z,p));
      if(pick){best=pick.score;grip=pick.grip;}
    }
    return grip;
  }
}
const flat=()=>0;
