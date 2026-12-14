import {BOATS,BOAT_METRES,SKIFF} from './harbor-fleet.ts';
import {PIER_SITES} from './harbor-pier.ts';
import {VISIT_BOAT} from './visit-boat.ts';
import {regionalBoatId} from './regional-boat.ts';
import {CHANNEL,mooring,deckHeight,pierCoords,pierPlans,pierPoint,PIER_END,type LakeField,type Port,type ShoreBlocker} from './lake-voyage-ports.ts';
import type {Vec2} from './missions.ts';

export type Leg=Vec2&{through?:true;arc?:{start:number;end:number;length:number}};
export type Lane={a:Vec2;b:Vec2;radius:number;boat?:number};
type Vacated=(id:number)=>boolean;
export type Margin={margin:number;nx:number;nz:number;traffic:boolean};
type Bounds={west:number;east:number;north:number;south:number};
const radius=BOAT_METRES.length*.5*BOATS[SKIFF].scale+.27;
const distance=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);

/** Reserve the swept length, beam and yaw of an entire drift cycle. Even
 * a stationary player can be left unattended next to a moving fishing boat. */
export function fleetLanes(bounds?:Bounds):Lane[]{
  return BOATS.flatMap((plan,id)=>{
    if(id===SKIFF)return [];
    const along=(plan.drift??0)+3.08*plan.scale;
    const r=radius+1.58*plan.scale;
    if(bounds&&(plan.z+along+r<bounds.north||plan.z-along-r>bounds.south||
      plan.x+along+r<bounds.west||plan.x-along-r>bounds.east))return [];
    const tip=(d:number)=>({x:plan.x+Math.cos(plan.rot)*d,z:plan.z-Math.sin(plan.rot)*d});
    return [{a:tip(-along),b:tip(along),radius:r,boat:id}];
  });
}
const tOnSegment=(x:number,z:number,a:Vec2,b:Vec2)=>{
  const dx=b.x-a.x,dz=b.z-a.z;
  return Math.min(1,Math.max(0,((x-a.x)*dx+(z-a.z)*dz)/(dx*dx+dz*dz||1)));
};
function dist2(p:Vec2,a:Vec2,b:Vec2){
  const t=tOnSegment(p.x,p.z,a,b);
  return (p.x-a.x-(b.x-a.x)*t)**2+(p.z-a.z-(b.z-a.z)*t)**2;
}
const cross=(a:Vec2,b:Vec2,c:Vec2)=>(b.x-a.x)*(c.z-a.z)-(b.z-a.z)*(c.x-a.x);
export function clearLanes(lanes:readonly Lane[],a:Vec2,b:Vec2,vacated?:Vacated){
  for(const {a:u,b:v,radius,boat} of lanes){
    if(boat!==undefined&&vacated?.(boat))continue;
    // A segment intersects a 2D capsule iff it crosses the axis or one of
    // the four endpoint projections is within the radius.
    const r2=radius*radius;
    if(dist2(a,u,v)<r2||dist2(b,u,v)<r2||dist2(u,a,b)<r2||dist2(v,a,b)<r2||
      cross(a,b,u)*cross(a,b,v)<0&&cross(u,v,a)*cross(u,v,b)<0)return false;
  }
  return true;
}
export function clearance(bounds:Bounds,lanes:readonly Lane[],x:number,z:number,nearby?:Margin[],shoals?:Vec2[],vacated?:Vacated){
  let margin=Infinity,nx=0,nz=0,traffic=false;
  const inspect=(room:number,u:number,v:number,lane:boolean)=>{
    if(nearby&&room<3.8)nearby.push({margin:room,nx:u,nz:v,traffic:lane});
    if(room<margin){margin=room;nx=u;nz=v;traffic=lane;}
  };
  inspect(x-bounds.west,1,0,false);inspect(bounds.east-x,-1,0,false);
  inspect(z-bounds.north,0,1,false);inspect(bounds.south-z,0,-1,false);
  for(const {a,b,radius,boat} of lanes){
    if(boat!==undefined&&vacated?.(boat))continue;
    const t=tOnSegment(x,z,a,b);
    const dx=x-a.x-(b.x-a.x)*t,dz=z-a.z-(b.z-a.z)*t;
    const d=Math.hypot(dx,dz);
    inspect(d-radius,dx/(d||1),dz/(d||1),true);
  }
  // A 2 m lattice contains every vertex of the two DEMs. Pad the full
  // turning radius by half its diagonal, even if only one corner is dry.
  if(shoals)for(const p of shoals){
    const dx=x-p.x,dz=z-p.z;
    if(dx*dx+dz*dz>100)continue;
    const d=Math.hypot(dx,dz);
    inspect(d-radius-Math.SQRT2,dx/(d||1),dz/(d||1),false);
  }
  return {margin,nx,nz,traffic};
}

// Deep-water marks south of the fleet and off the headland before Ginosar.
// The two spines are preflighted once against terrain and moving traffic.
const EXIT={x:21.4,z:775},TURN={x:-2300,z:4420};
const depth=.74;
export class LakeChart {
  readonly field:LakeField;
  readonly ports:readonly Port[];
  readonly sites;
  readonly gate:Vec2;
  private readonly lanes=fleetLanes();
  private vacated?:Vacated;
  private occupied?:(a:Vec2,b:Vec2)=>boolean;
  private readonly bounds:Bounds;
  private readonly direct=new Set<Port>();
  private readonly viaTurn=new Map<Port,boolean>();
  private readonly spine:boolean;
  private tileX=Infinity;private tileZ=Infinity;
  private shoals:Vec2[]=[];
  private local:Lane[]=[];
  constructor(field:LakeField,gate:Vec2,seatOffset:number,blocked:ShoreBlocker){
    this.field=field;this.gate=gate;
    // The pedestrian world has a 60 m outer margin. Reserve another
    // five metres so the entire hull and seat stay inside that boundary.
    const b=(field.extent??0)*.5-65;
    this.bounds={west:-b,east:b,north:-b,south:b};
    for(const p of PIER_SITES)
      this.lanes.push({a:{x:p.x,z:p.z},b:{x:p.x,z:p.z+p.length},radius:radius+p.half+.15});
    const story=field.meta?.points?.barco;
    if(story){
      const [x,z]=story;
      this.lanes.push({a:{x,z},b:{x,z},radius:9.5,boat:VISIT_BOAT});
    }
    const plans=(field.extent??0)>=30720?pierPlans(field,blocked,seatOffset):[];
    for(const p of plans){
      this.lanes.push({a:p.site,b:pierPoint(p,p.length+PIER_END),radius:radius+1});
      const {u,v,scale}=mooring(p),half=3.08*scale;
      this.lanes.push({a:pierPoint(p,u-half,v),b:pierPoint(p,u+half,v),radius:radius+1.58*scale,boat:regionalBoatId(p)});
    }
    const exit=plans.length>0&&this.clear(gate,EXIT);
    this.spine=exit&&this.clear(EXIT,TURN);
    this.ports=plans.filter(p=>{
      if(exit&&this.clear(EXIT,p.approach))this.direct.add(p);
      return this.direct.has(p)||this.turnPassage(p);
    });
    this.sites=this.ports.map(p=>p.site);
  }
  /** Omit only original berths whose actual hulls the moving collision
   * guard now owns. Evaluate at query time, even on a cached shore tile.
   * Removed lanes cannot invalidate preflighted crossing corridors. */
  observeFleet(vacated:Vacated,occupied?:(a:Vec2,b:Vec2)=>boolean){
    this.vacated=vacated;this.occupied=occupied;
  }
  // Validate the second route to a reachable port only if a later
  // cross-lake passage needs it. Avoid duplicate scans during startup.
  private turnPassage(p:Port){
    if(!this.spine)return false;
    if(!this.viaTurn.has(p))this.viaTurn.set(p,this.clear(TURN,p.approach));
    return this.viaTurn.get(p)!;
  }
  deckHeight(x:number,z:number){return deckHeight(this.ports,x,z);}
  atLimit(x:number,z:number){return Math.max(Math.abs(x),Math.abs(z))>this.bounds.east-4;}
  margin(x:number,z:number,contacts?:Margin[]){
    // Rebuild only when the skiff enters a new 8 m tile. No region-sized
    // collision mesh, bitmap allocation or terrain streaming at the helm.
    const i=Math.floor(x/8),j=Math.floor(z/8);
    if(i!==this.tileX||j!==this.tileZ){
      this.tileX=i;this.tileZ=j;this.shoals.length=0;this.local.length=0;
      for(const lane of this.lanes){
        const {a,b,radius}=lane;
        if(Math.max(a.x,b.x)+radius<i*8-10||Math.min(a.x,b.x)-radius>i*8+18||
          Math.max(a.z,b.z)+radius<j*8-10||Math.min(a.z,b.z)-radius>j*8+18)continue;
        this.local.push(lane);
      }
      for(let u=i*8-10;u<=i*8+18;u+=2)for(let v=j*8-10;v<=j*8+18;v+=2)
        if(!(this.field.heightAt(u,v)<-depth))this.shoals.push({x:u,z:v});
    }
    return clearance(this.bounds,this.local,x,z,contacts,this.shoals,this.vacated);
  }
  /** Sample a corridor wider than the swept hull. Entire long legs are
   * checked only on course selection, never in the autopilot's inner loop. */
  clear(a:Vec2,b:Vec2){
    const extent=Math.max(Math.abs(a.x),Math.abs(a.z),Math.abs(b.x),Math.abs(b.z));
    if(!(extent<=this.bounds.east)||!clearLanes(this.lanes,a,b,this.vacated))return false;
    const dx=b.x-a.x,dz=b.z-a.z,d=Math.hypot(dx,dz),n=Math.max(1,Math.ceil(d/3));
    const px=-dz/(d||1)*5.5,pz=dx/(d||1)*5.5;
    for(let i=0;i<=n;i++){
      const x=a.x+dx*i/n,z=a.z+dz*i/n;
      if(!(this.field.heightAt(x,z)<-depth&&this.field.heightAt(x+px,z+pz)<-depth&&
        this.field.heightAt(x-px,z-pz)<-depth))return false;
    }
    return true;
  }
  /** Round a deep-water mark with a quadratic arc. Every short chord is
   * cleared independently. Preserve the stationary turn if a headland
   * cuts into the inside of the arc or if there is too little run-up. */
  course(pos:Vec2,port:Port|null,trail:readonly Vec2[]):Leg[]{
    const raw=this.plan(pos,port,trail);
    const legs:Leg[]=[];
    for(let i=0;i<raw.length;i++){
      const a=i?raw[i-1]:pos,b=raw[i],c=raw[i+1];
      if(!c||b!==TURN&&b!==EXIT){legs.push({x:b.x,z:b.z});continue;}
      const incoming=distance(a,b),outgoing=distance(b,c);
      const reach=Math.min(122,incoming*.29,outgoing*.29);
      if(reach<48){legs.push(b);continue;}
      const u=(a.x-b.x)/incoming,v=(a.z-b.z)/incoming;
      const r=(c.x-b.x)/outgoing,s=(c.z-b.z)/outgoing;
      if(u*r+v*s>.73){legs.push(b);continue;}
      const curve:Leg[]=[];
      let clear=true,tangent=0;
      for(let j=0;j<=18;j++){
        const t=j/18,left=(1-t)**2*reach,right=t*t*reach;
        const q={x:b.x+u*left+r*right,z:b.z+v*left+s*right};
        if(j&&!this.clear(curve[j-1],q)){clear=false;break;}
        // The derivative gives the true bow bearing at each endpoint.
        // Keep it separate from the chord used for conservative collision.
        const end=Math.atan2(r*t-u*(1-t),v*(1-t)-s*t);
        const arc=j?{start:tangent,end,length:distance(curve[j-1],q)}:undefined;
        curve.push({...q,through:true,arc});
        tangent=end;
      }
      if(clear)legs.push(...curve);
      else legs.push(b);
    }
    return legs;
  }
  /** If a nearby dock is hidden by a moored hull or by its own piles,
   * try a short bypass before heading out to the deep-water marks. */
  private nearDock(pos:Vec2,port:Port|null,trail:readonly Vec2[]){
    const goal=port?.approach??this.gate;
    if(distance(pos,goal)>240)return null;
    let best:Vec2[]|null=null,budget=600;
    let fallback:Vec2[]|null=null,fallbackCost=600;
    if(port){
      const side=pierCoords(port,pos.x,pos.z).v<0?-1:1;
      for(const lateral of [8,12,24,32,46]){
        const corner=pierPoint(port,port.length+CHANNEL,side*lateral);
        const cost=distance(pos,corner)+distance(corner,goal);
        if(cost<budget&&this.clear(pos,corner)&&this.clear(corner,goal)){
          if(this.occupied?.(pos,corner)||this.occupied?.(corner,goal)){
            if(cost<fallbackCost){fallback=[corner,goal];fallbackCost=cost;}
          }else{best=[corner,goal];budget=cost;}
        }
      }
    }
    let last=pos,dist=0;
    for(let i=trail.length-1;i>=Math.max(0,trail.length-32);i--){
      const mark=trail[i];
      dist+=distance(last,mark);
      if(dist>=budget||!this.clear(last,mark)||this.occupied?.(last,mark))break;
      const toGoal=distance(mark,goal);
      if(dist+toGoal<budget&&this.clear(mark,goal)&&!this.occupied?.(mark,goal)){
        best=trail.slice(i).reverse();
        if(toGoal>1e-6)best.push(goal);
        budget=dist+toGoal;
      }
      last=mark;
    }
    return best??fallback;
  }
  /** Path in sailing order. Uncharted coves retain a breadcrumb chain
   * exactly to the last known safe leg. The home channel is never skipped. */
  private plan(pos:Vec2,port:Port|null,trail:readonly Vec2[]):Vec2[]{
    const route=port?.approach??this.gate;
    const suffix=port&&!this.direct.has(port)?[TURN,route]:[route];
    if(port&&distance(pos,this.gate)<1e-6)return [EXIT,...suffix];
    if(!port){
      const from=this.ports.find(p=>distance(pos,p.approach)<1e-6);
      if(from)return this.direct.has(from)?[EXIT,route]:[TURN,EXIT,route];
    }
    const direct=this.clear(pos,route);
    if(direct&&(!port||distance(pos,route)>240||!this.occupied?.(pos,route)))return [route];
    const local=this.nearDock(pos,port,trail);
    if(local)return local;
    if(direct)return [route];
    const via=port&&this.turnPassage(port);
    if(via&&distance(pos,TURN)<distance(pos,EXIT)&&this.clear(pos,TURN))return [TURN,route];
    if(this.clear(pos,EXIT))return [EXIT,...suffix];
    if((via||!port&&this.spine)&&this.clear(pos,TURN))return via?[TURN,route]:[TURN,EXIT,route];
    const back=trail.slice().reverse();
    if(port)back.push(EXIT,...suffix);
    return back;
  }
}
