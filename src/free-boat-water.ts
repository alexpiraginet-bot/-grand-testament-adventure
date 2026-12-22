import {BoatContacts,OVERBOARD_SPEED} from './boat-contact.ts';
import {hullResponse} from './hull-response.ts';
import {VISIT_BOAT,VISIT_OUTLINE,VISIT_RAIL,type StoryHull} from './visit-boat.ts';
import type {Vec2} from './missions.ts';
import type {Terrain} from './terrain.ts';
import type {Obstacle} from './world-layout.ts';
import {BOATS,BOAT_METRES,SKIFF,boatPose,hull,type BoatPlan} from './harbor-fleet.ts';
import type {FreeBoatPilot} from './free-boat-pilot.ts';
import {PIER_SITES} from './harbor-pier.ts';
import {pierPoint,PIER_END,PIER_WIDTH,pierCoords,BERTH_OFFSET,CHANNEL,type Port} from './lake-voyage-ports.ts';
import {renderedGroundHeight} from './village-house-placement.ts';
import {isRegionalBoat,regionalBoatPlan,regionalBoatId,type RegionalBoat,type MooringBoat} from './regional-boat.ts';
import {PIER_BOATS,isPierBoat} from './first-pier-channel.ts';
import {isFisherBoat,type FisherBoat} from './fisher-loan.ts';

/** The original eight can be boarded from the water at any time.
 * A first-pier boat joins the same pilot pool only once untied. */
export const FREE_BOATS=[3,6,10,12,13,16,17,18] as const;
export type FreeBoat=typeof FREE_BOATS[number];
export function isFreeBoat(id:number):id is FreeBoat{return (FREE_BOATS as readonly number[]).includes(id);}
export const PILOT_BOATS=[...FREE_BOATS,...PIER_BOATS] as const;
// PILOT_BOATS remains the fixed local list. Instantiate regional vessels
// only from the ports available in this world's chart.
export type PilotBoat=FreeBoat|MooringBoat|FisherBoat|typeof VISIT_BOAT;
export function isPilotBoat(id:number):id is PilotBoat{return isFreeBoat(id)||isPierBoat(id)||isRegionalBoat(id)||isFisherBoat(id)||id===VISIT_BOAT;}
export type Helm=Vec2&{heading:number};
export type FloatPose=Vec2&{yaw:number};
export type PoseReader=(id:number)=>FloatPose|null|undefined;
export type Contact={kind:'fleet'|'pier'|'rock'|'bed'|'edge';nx:number;nz:number;depth:number;id?:number};
export type Sweep=Helm&{hit:Contact|null};
export type Landing=Helm&{side:number;mode:'swim'|'wade'|'ground';depth:number};
export type Seat=Vec2&{y?:number};

const half=BOAT_METRES.length/2,flat=()=>0;
const hullPad=.077;
const norm=(n:number)=>Math.atan2(Math.sin(n),Math.cos(n));
// The procedural hulls and rectangles are centrally symmetric in plan view.
// Store half the vertices and separating axes, reflect by |dot| on demand.
// Cosine spacing puts the tightest samples at the curved ends.
const rim=Array.from({length:13},(_,i)=>{
  const [x,,z]=hull(-Math.cos(i*Math.PI/12),1,1);
  return {x,z};
});
const keel=Array.from({length:13},(_,i)=>{
  const t=i/6-1;
  return [[0,0],[.16,-1],[.16,1],[.4,-1],[.4,1]].map(([u,side])=>{
    const [x,y,z]=hull(t,u,side);
    return {x,z,need:Math.max(0,-y)};
  });
}).flat();
// Conservative draught of the imported hull, from its 35 cm waterline.
const visitKeel=VISIT_RAIL.flatMap(([x,z])=>[-1,0,1].map(side=>({x,z:z*side,need:.35})));
// The regional boats carry a fixed starboard steering sweep and a
// hinged blade. The tip is deeper and further aft than the planking.
const cargoKeel=[...keel,{x:-4.36,z:1.06,need:.395},{x:-4.68,z:1.06,need:.44}];
const bladeAngle=Math.atan2(.40,3),bladeCos=Math.cos(bladeAngle),bladeSin=Math.sin(bladeAngle);
const box=(hx:number,hz:number)=>[{x:-hx,z:hz},{x:hx,z:hz},{x:hx,z:-hz}];

class Shape{
  x=0;z=0;
  radius=0;
  kind:Contact['kind'];
  id?:number;
  private points:{x:number;z:number;nx:number;nz:number;r:number;u:number;v:number;a:number;b:number}[];
  private blade?:Shape;
  private asymmetric:boolean;
  constructor(line:Vec2[],kind:Contact['kind'],id?:number,steering=false){
    this.asymmetric=line===VISIT_OUTLINE;
    if(steering)this.blade=new Shape(box(1.56,.16),kind,id);
    this.kind=kind;this.id=id;
    this.points=line.slice(0,-1).map(({x,z},i)=>{
      const dx=line[i+1].x-x,dz=line[i+1].z-z,d=Math.hypot(dx,dz);
      return {x:0,z:0,nx:0,nz:0,r:0,u:x,v:z,a:-dz/d,b:dx/d};
    });
  }
  set(x:number,z:number,c:number,s:number,scale=1){
    this.x=x;this.z=z;this.radius=0;
    for(const p of this.points){
      p.x=(p.u*c+p.v*s)*scale;p.z=(p.v*c-p.u*s)*scale;
      p.nx=p.a*c+p.b*s;p.nz=p.b*c-p.a*s;
      p.r=Math.abs(p.x*p.nx+p.z*p.nz);
      this.radius=Math.max(this.radius,p.x*p.x+p.z*p.z);
    }
    this.radius=Math.sqrt(this.radius);
    if(this.blade){
      const dx=(-3.18*c+.86*s)*scale,dz=(.86*c+3.18*s)*scale;
      this.blade.set(x+dx,z+dz,c*bladeCos-s*bladeSin,s*bladeCos+c*bladeSin,scale);
      this.radius=Math.hypot(dx,dz)+this.blade.radius;
    }
    return this;
  }
  extent(nx:number,nz:number){
    const r=this.section(nx,nz),b=this.blade;
    if(this.asymmetric)return Math.max(r,this.section(-nx,-nz));
    return b?Math.max(r,Math.abs((b.x-this.x)*nx+(b.z-this.z)*nz)+b.section(nx,nz)):r;
  }
  private section(nx:number,nz:number){
    let r=0;
    for(const p of this.points){
      const q=p.x*nx+p.z*nz;
      r=Math.max(r,this.asymmetric?q:Math.abs(q));
    }
    return r;
  }
  touch(other:Shape,pad:number):Contact|null{
    const x=this.x-other.x,z=this.z-other.z;
    if(x*x+z*z>(this.radius+other.radius+pad)**2)return null;
    // Only the side with the sweep gets this extra contact. A larger
    // symmetric radius would snag the opposite gunwale and the bow.
    const a=this.blade,b=other.blade;
    let hit=this.core(other,pad,x,z);
    if(!a&&!b)return hit;
    const deeper=(p:Shape,q:Shape)=>{
      const c=p.core(q,pad,p.x-q.x,p.z-q.z);
      if(c&&(!hit||c.depth>hit.depth))hit=c;
    };
    if(a)deeper(a,other);
    if(b)deeper(this,b);
    if(a&&b)deeper(a,b);
    return hit;
  }
  private core(other:Shape,pad:number,x:number,z:number):Contact|null{
    let depth=Infinity,nx=0,nz=0;
    for(let side=0;side<2;side++){
      const test=side?other.points:this.points,shape=side?this:other;
      for(const axis of test){
        const q=x*axis.nx+z*axis.nz;
        // A broad bow cannot borrow its stern's projection. Separate
        // positive and negative support only for this one measured hull.
        if(this.asymmetric||other.asymmetric){
          const a=axis.nx,b=axis.nz;
          const plus=other.section(a,b)+this.section(-a,-b)+pad-q;
          const minus=this.section(a,b)+other.section(-a,-b)+pad+q;
          if(plus<=0||minus<=0)return null;
          if(plus<depth){depth=plus;nx=a;nz=b;}
          if(minus<depth){depth=minus;nx=-a;nz=-b;}
          continue;
        }
        const r=shape.section(axis.nx,axis.nz);
        const d=axis.r+r+pad-Math.abs(q);
        if(d<=0)return null;
        if(d<depth){
          depth=d;
          const sign=q<0?-1:1;
          nx=axis.nx*sign;nz=axis.nz*sign;
        }
      }
    }
    return {kind:other.kind,depth,nx,nz,id:other.id};
  }
}

/** Manual helm uses the moving hull, not an entire shipping lane or a
 * rectangle reserved for automated departures. All queries are metric. */
export class FreeBoatWater{
  readonly field:Terrain;
  readonly contacts=new BoatContacts();
  private bounds:number;
  private barriers:Shape[]=[];
  private ships=BOATS.map((_,i)=>new Shape(rim,'fleet',i));
  private all:Shape[];
  private body=new Shape(rim,'fleet');
  private visit?:{plan:BoatPlan;ship:Shape;body:Shape};
  get visitOpen(){return !!this.visit;}
  private cargoBody=new Shape(rim,'fleet',undefined,true);
  private person=new Shape(box(.31,.31),'fleet');
  private fisherSlips:Shape[]=[];
  readonly ids:readonly PilotBoat[];
  private cargo=new Map<RegionalBoat,{plan:BoatPlan;port:Port;ship:Shape}>();
  port(id:RegionalBoat){return this.cargo.get(id)?.port;}
  plan(id:PilotBoat|typeof SKIFF):BoatPlan{
    if(id===VISIT_BOAT){
      if(!this.visit)throw new RangeError('The episode boat is reserved');
      return this.visit.plan;
    }
    if(!isRegionalBoat(id))return BOATS[id];
    const vessel=this.cargo.get(id);
    if(!vessel)throw new RangeError('No harbour for regional boat '+id);
    return vessel.plan;
  }
  private ship(id:PilotBoat|typeof SKIFF){
    if(id===VISIT_BOAT)return this.visit!.ship;
    return isRegionalBoat(id)?this.cargo.get(id)!.ship:this.ships[id];
  }
  constructor(field:Terrain,solids:readonly Obstacle[]=[],ports:readonly Port[]=[],story?:StoryHull){
    this.field=field;this.bounds=field.extent*.5-60;
    // Recovery and the end of a mooring passage may put a vessel straight
    // into its own slip. Keep the crewed hulls and the story boat clear
    // even when the normal occupant is somewhere else on the lake.
    const home=BOATS[SKIFF];
    const reserve=(p:Vec2,yaw:number,size:number,blade=false)=>
      this.fisherSlips.push(new Shape(rim,'pier',undefined,blade).set(p.x,p.z,Math.cos(yaw),Math.sin(yaw),size));
    reserve(home,home.rot,home.scale);
    for(const id of PIER_BOATS){const b=BOATS[id];reserve(b,b.rot,b.scale);}
    const add=(p:Vec2,rot:number,hx:number,hz:number,kind:Contact['kind'])=>
      this.barriers.push(new Shape(box(hx,hz),kind).set(p.x,p.z,Math.cos(rot),Math.sin(rot)));
    for(const p of PIER_SITES)add({x:p.x,z:p.z+p.length/2},-Math.PI/2,p.length/2,p.half+.06,'pier');
    // The solids list excludes legacy fixed collision boxes for boats.
    for(const b of solids)if((b.bottom??-1)<1.03&&(b.top??1)>-.44){
      const pier=PIER_SITES.some(p=>Math.abs(b.x-p.x)<=p.half+.12&&b.z>=p.z&&b.z<=p.z+p.length);
      add(b,b.rot,b.hx,b.hz,pier?'pier':'rock');
    }
    for(const p of ports){
      const len=p.length+PIER_END;
      add(pierPoint(p,len/2),-Math.atan2(p.forward.z,p.forward.x),len/2,PIER_WIDTH/2+.135,'pier');
      const id=regionalBoatId(p),ship=new Shape(rim,'fleet',id,true);
      const plan=regionalBoatPlan(p);
      this.cargo.set(id,{plan,port:p,ship});
      reserve(p.berth,Math.PI/2-p.heading,home.scale);
      reserve(plan,plan.rot,plan.scale,true);
      this.barriers.push(ship);
    }
    if(story?.id===VISIT_BOAT){
      const plan:BoatPlan={x:story.x,z:story.z,rot:story.yaw,scale:1,sail:'bare',ink:0x88512d};
      this.visit={plan,ship:new Shape(VISIT_OUTLINE,'fleet',VISIT_BOAT),body:new Shape(VISIT_OUTLINE,'fleet')};
      this.barriers.push(this.visit.ship);
    }else if(story)this.barriers.push(new Shape(rim,'fleet',-1).set(story.x,story.z,Math.cos(story.yaw),Math.sin(story.yaw)));
    this.ids=[...PILOT_BOATS,...this.cargo.keys()];
    this.all=this.ships.concat(this.barriers);
    this.beginFrame(0);
  }
  beginFrame(t:number,read?:PoseReader){
    if(!Number.isFinite(t))return;
    this.contacts.time=t;
    for(let id=0;id<BOATS.length;id++){
      const b=BOATS[id],p=read?.(id)??boatPose(b,t,id,flat);
      this.ships[id].set(p.x,p.z,Math.cos(p.yaw),Math.sin(p.yaw),b.scale);
    }
    if(this.visit){
      const {plan,ship}=this.visit,p=read?.(VISIT_BOAT)??{x:plan.x,z:plan.z,yaw:plan.rot};
      ship.set(p.x,p.z,Math.cos(p.yaw),Math.sin(p.yaw));
    }
    for(const [id,{plan,ship}] of this.cargo){
      const p=read?.(id)??boatPose(plan,t,id,flat);
      ship.set(p.x,p.z,Math.cos(p.yaw),Math.sin(p.yaw),plan.scale);
    }
  }
  track(id:PilotBoat|typeof SKIFF,p:Helm){
    this.ship(id).set(p.x,p.z,Math.sin(p.heading),Math.cos(p.heading),this.plan(id).scale);
  }
  /** The regional chart still protects every original fishing route.
   * This additional narrow phase covers only hulls the visitor relocated.
   * The chart runs at 120 simulation Hz even under travel compression. */
  skiffGuard(boats:ReadonlyMap<number,FreeBoatPilot>){
    this.contacts.boats=boats;
    const shell=new Shape(rim,'fleet',SKIFF),scale=BOATS[SKIFF].scale;
    const target=(x:number,z:number,a:number)=>shell.set(x,z,Math.sin(a),Math.cos(a),scale);
    const chosen=new WeakMap<FreeBoatPilot,Vec2>();
    const contact=(shape:Shape)=>{
      for(const boat of boats.values()){
        if(!isPilotBoat(boat.id))continue;
        if(Math.abs(shape.x-boat.x)>9||Math.abs(shape.z-boat.z)>9)continue;
        this.track(boat.id,boat);
        const h=shape.touch(this.ship(boat.id),hullPad);
        if(h)return h;
      }
      return null;
    };
    const clearSide=(p:Helm,side:number,v:Vec2)=>{
      if(!boats.size)return true;
      const s=Math.sin(p.heading),c=Math.cos(p.heading);
      const dx=c*side*OVERBOARD_SPEED+v.x,dz=s*side*OVERBOARD_SPEED+v.z;
      for(let i=1;i<=22;i++){
        const x=p.x+.442*s+dx*i/24,z=p.z-.442*c+dz*i/24;
        if(contact(this.person.set(x,z,1,0)))return false;
      }
      return true;
    };
    const slide=(p:Helm&{turn:number;speed:number;sway:number},prior:number,dx:number,dz:number,_dt:number)=>{
      if(!boats.size)return null;
      let touched=false;
      if(contact(target(p.x,p.z,p.heading))){p.heading=prior;p.turn=0;touched=true;}
      const hit=contact(target(p.x+dx,p.z+dz,p.heading));
      if(!hit)return touched?{dx,dz}:null;
      const {nx,nz}=hit;
      const push=Math.min(0,nx*dx+nz*dz);
      dx-=nx*push;dz-=nz*push;
      this.contacts.resolve(p,hullResponse(BOATS[SKIFF]).massKg,hit);
      if(contact(target(p.x+dx,p.z+dz,p.heading)))return {dx:0,dz:0};
      return {dx,dz};
    };
    // When several abandoned boats are rafted together, pressure reaches
    // the outer hull first. Bound each displacement once per substep and
    // never transmit it to a boat outside the borrowed fleet.
    const spent=new Map<number,number>();
    // IDs 10 and 42 share the low five bits. A bit mask would silently
    // truncate valid pressure chains between the village and port fleets.
    const chain=new Set<number>();
    const shift=(boat:FreeBoatPilot,mx:number,mz:number,limit:number,recovery=false):boolean=>{
      if(recovery&&(isFisherBoat(boat.id)||boat.id===VISIT_BOAT))return false;
      const used=spent.get(boat.id)??0;
      if(chain.has(boat.id)||used>=limit-1e-8)return false;
      const k=Math.min(1,(limit-used)/(Math.hypot(mx,mz)||1));
      const goal={x:boat.x+mx*k,z:boat.z+mz*k,heading:boat.heading};
      let q=this.sweep(boat.id,boat,goal);
      const hit=q.hit;
      if(hit?.kind==='fleet'&&hit.id!==undefined&&isPilotBoat(hit.id)){
        const other=boats.get(hit.id);
        if(other?.anchored){
          chain.add(boat.id);
          if(shift(other,mx,mz,limit,recovery))q=this.sweep(boat.id,boat,goal);
          chain.delete(boat.id);
        }
      }
      const moved=Math.hypot(q.x-boat.x,q.z-boat.z);
      if(moved<1e-8)return false;
      spent.set(boat.id,used+moved);
      boat.distance+=moved;boat.x=q.x;boat.z=q.z;this.track(boat.id,boat);
      return true;
    };
    /** On automatic approaches let the bow wave displace unattended
     * vessels toward a navigable side. Never move a crew member or warp
     * through a piling. A blocked step waits before consuming a waypoint. */
    const pass=(p:Helm,prior:number,dx:number,dz:number,goal:Vec2,dt:number)=>{
      if(!boats.size)return true;
      if(spent.size)spent.clear();
      const d=Math.hypot(goal.x-p.x,goal.z-p.z);
      const ux=d>.01?(goal.x-p.x)/d:Math.sin(p.heading),uz=d>.01?(goal.z-p.z)/d:-Math.cos(p.heading);
      const nx=-uz,nz=ux,reach=8.5+Math.min(d,4.8+Math.hypot(dx,dz)/dt*3.35);
      const proposed=target(p.x+dx,p.z+dz,p.heading);
      const skiff=this.ships[SKIFF].set(p.x,p.z,Math.sin(prior),Math.cos(prior),scale);
      for(const boat of boats.values()){
        if(!isPilotBoat(boat.id)||!boat.anchored)continue;
        const x=boat.x-p.x,z=boat.z-p.z;
        if(x*x+z*z>reach*reach){chosen.delete(boat);continue;}
        this.track(boat.id,boat);
        const hull=this.ship(boat.id),along=x*ux+z*uz,across=x*nx+z*nz;
        const collision=proposed.touch(hull,hullPad);
        const clear=hull.extent(nx,nz)+proposed.extent(nx,nz)+.16;
        if(!collision&&(along<0||Math.abs(across)>=clear)){chosen.delete(boat);continue;}
        // A stationary pivot can touch a loan aft of the skiff. Move
        // it radially, not back through the rotating bow on every step.
        const limit=2.16*dt;
        if(collision&&along<0&&shift(boat,-collision.nx*limit,-collision.nz*limit,limit))continue;
        let side=across<0?-1:1;
        const last=chosen.get(boat);
        if(last&&Math.abs(nx*last.x+nz*last.z)>.75)side=Math.sign(nx*last.x+nz*last.z);
        else{
          // Choose the open side of a narrow channel before drifting
          // toward it. The closer bank can be a wall of piles.
          const trial=(sign:number)=>{
            const gap=sign*clear-across;
            return this.sweep(boat.id,boat,{x:boat.x+nx*gap,z:boat.z+nz*gap,heading:boat.heading});
          };
          // In the last berth keep the narrow pocket between the
          // skiff and the piles clear, even if another loan is rafted
          // outside. Pressure travels outward through the whole raft.
          let outward=false;
          for(const {port} of this.cargo.values()){
            if(Math.abs(port.site.x-boat.x)>84||Math.abs(port.site.z-boat.z)>84)continue;
            const {u,v}=pierCoords(port,boat.x,boat.z);
            const align=nx*port.right.x+nz*port.right.z;
            if(u>port.length-6&&u<port.length+CHANNEL+7&&v>BERTH_OFFSET-.75&&v<9&&Math.abs(align)>.86){
              side=Math.sign(align);outward=true;break;
            }
          }
          const h=trial(side).hit;
          if(h&&!(outward&&h.id!==undefined&&boats.get(h.id)?.anchored)&&!trial(-side).hit)side=-side;
          chosen.set(boat,{x:nx*side,z:nz*side});
        }
        const step=Math.min(limit,Math.max(0,clear-side*across));
        if(!shift(boat,nx*side*step,nz*side*step,limit)&&collision){
          if(!shift(boat,-collision.nx*step,-collision.nz*step,limit))chosen.set(boat,{x:-nx*side,z:-nz*side});
        }
      }
      if(contact(proposed))return false;
      skiff.set(proposed.x,proposed.z,Math.sin(p.heading),Math.cos(p.heading),scale);
      return true;
    };
    // Explicit recovery can bring the visitor skiff straight to a berth.
    // Before placing it there, ease any unattended loan into the closest
    // free water. Keep testing its whole path against the pier and fleet.
    const reserve=(p:Helm)=>{
      const berth=target(p.x,p.z,p.heading),s=Math.sin(p.heading),c=Math.cos(p.heading);
      for(let attempt=0;attempt<boats.size*3;attempt++){
        const h=contact(berth);
        if(h?.id===undefined)break;
        const boat=boats.get(h.id);
        if(!boat?.anchored)break;
        const hull=this.ship(boat.id);
        const ways=[[-h.nx,-h.nz],[h.nx,h.nz],[s,-c],[-s,c],[c,s],[-c,-s],
          ...Array.from({length:16},(_,i)=>[Math.sin(i*Math.PI/8),Math.cos(i*Math.PI/8)])]
          .map(([nx,nz])=>{
            const d=berth.extent(nx,nz)+hull.extent(nx,nz)+hullPad+.03
              -(boat.x-p.x)*nx-(boat.z-p.z)*nz;
            return {x:boat.x+d*nx,z:boat.z+d*nz,heading:boat.heading,d};
          }).sort((a,b)=>a.d-b.d);
        const q=ways.find(goal=>!this.sweep(boat.id,boat,goal).hit)??ways.find(goal=>{
          const id=this.sweep(boat.id,boat,goal).hit?.id;
          return id!==undefined&&boats.get(id)?.anchored;
        });
        spent.clear();
        if(!q||!shift(boat,q.x-boat.x,q.z-boat.z,q.d,true))break;
      }
      this.track(SKIFF,p);
    };
    // A short approach from an arbitrary bearing may cross an unattended
    // loan outside the final channel. Prefer another charted corner before
    // letting the pressure guard yield it. Manual rowing stays unrestricted.
    const occupied=(a:Vec2,b:Vec2)=>{
      const dx=b.x-a.x,dz=b.z-a.z,den=dx*dx+dz*dz||1;
      for(const p of boats.values()){
        if(!p.anchored||!isRegionalBoat(p.id)&&!isFisherBoat(p.id)&&p.id!==VISIT_BOAT)continue;
        const x=p.x-a.x,z=p.z-a.z;
        const t=Math.max(0,Math.min(1,(x*dx+z*dz)/den));
        // 3.58 m stern sweep + 3.96 m skiff + 0.18 m of working room.
        if((x-dx*t)**2+(z-dz*t)**2<(isRegionalBoat(p.id)?7.72:8.5)**2)return true;
      }
      return false;
    };
    return {clearSide,slide,pass,reserve,occupied,vacated:(id:number)=>isPilotBoat(id)&&boats.has(id)};
  }
  private obstacle(id:number,shape:Shape,pad:number){
    let hit:Contact|null=null;
    for(const s of this.all){
      if(s.id===id)continue;
      const h=shape.touch(s,pad);
      if(h&&(!hit||h.depth>hit.depth))hit=h;
    }
    return hit;
  }
  private ground(x:number,z:number){
    return renderedGroundHeight(this.field,x,z);
  }
  /** The nearest lattice vertex and its eight neighbours bound every
   * triangle under a hull shorter than one cell. In open water even the
   * highest corner clears the deepest loaded section and its wave margin. */
  private deepWater(x:number,z:number,r:number){
    const step=this.field.step;
    if(!(step>=2*r))return false;
    const cx=Math.round(x/step)*step,cz=Math.round(z/step)*step;
    for(let i=-1;i<=1;i++)for(let j=-1;j<=1;j++)
      if(!(this.field.heightAt(cx+i*step,cz+j*step)<-.59))return false;
    return true;
  }
  inspect(id:PilotBoat,p:Helm):Contact|null{
    const scale=this.plan(id).scale,c=Math.sin(p.heading),s=Math.cos(p.heading);
    const cargo=isRegionalBoat(id),visitor=id===VISIT_BOAT;
    const v=(visitor?this.visit!.body:cargo?this.cargoBody:this.body).set(p.x,p.z,c,s,scale);
    const dx=Math.abs(p.x)+v.radius-this.bounds,dz=Math.abs(p.z)+v.radius-this.bounds;
    if(Math.max(dx,dz)>0)return dx>dz?{kind:'edge',depth:dx,nx:-Math.sign(p.x),nz:0}:
      {kind:'edge',depth:dz,nx:0,nz:-Math.sign(p.z)};
    let hit=this.obstacle(id,v,hullPad);
    if(isFisherBoat(id)||visitor)for(const berth of this.fisherSlips){
      // An idle hull swings by 0.016 rad, up to 7 cm at the ends.
      const h=v.touch(berth,hullPad+.07);
      if(h&&(!hit||h.depth>hit.depth))hit=h;
    }
    if(this.deepWater(p.x,p.z,v.radius))return hit;
    // A slope under the bow is allowed until the *submerged* part of the
    // shell approaches it. Leave 10 cm for crest/trough motion and ballast.
    let depth=0,ax=0,az=0;
    for(const k of visitor?visitKeel:cargo?cargoKeel:keel){
      const x=p.x+(c*k.x+s*k.z)*scale,z=p.z+(c*k.z-s*k.x)*scale;
      const d=this.ground(x,z)+k.need*scale+.10;
      if(d>depth){depth=d;ax=x;az=z;}
    }
    if(depth>0){
      const nx=this.ground(ax-.15,az)-this.ground(ax+.15,az);
      const nz=this.ground(ax,az-.15)-this.ground(ax,az+.15);
      const slope=Math.hypot(nx,nz);
      // Convert vertical overlap to a horizontal displacement for sliding.
      const d=depth/Math.max(.04,slope/.3);
      if(!hit||d>hit.depth)hit={kind:'bed',depth:d,nx:nx/(slope||1),nz:nz/(slope||1)};
    }
    return hit;
  }
  /** Clip continuous translation and rotation. An already touching vessel
   * may always reduce the inset from its current obstacle. A long debug
   * frame still samples at most 9 cm of combined translation and tip arc. */
  sweep(id:PilotBoat,from:Helm,to:Helm):Sweep{
    const dx=to.x-from.x,dz=to.z-from.z,a=norm(to.heading-from.heading);
    const count=Math.max(1,Math.ceil((Math.hypot(dx,dz)+Math.abs(a)*(isRegionalBoat(id)?4.92:half)*this.plan(id).scale)/.09));
    const result:Sweep={x:from.x,z:from.z,heading:from.heading,hit:null};
    const place=(u:number)=>{
      result.x=from.x+u*dx;result.z=from.z+u*dz;result.heading=norm(from.heading+u*a);
    };
    for(let i=1;i<=count;i++){
      place(i/count);
      const hit=this.inspect(id,result);
      if(!hit)continue;
      let lo=(i-1)/count,hi=i/count;
      place(lo);
      const old=this.inspect(id,result);
      if(old&&hit.kind===old.kind&&hit.id===old.id&&hit.depth<old.depth-1e-8){place(hi);continue;}
      result.hit=hit;
      for(let step=0;step<5;step++){
        const mid=(lo+hi)*.5;
        place(mid);
        if(this.inspect(id,result))hi=mid;else lo=mid;
      }
      place(lo);
      return result;
    }
    return result;
  }
  /** Check a human-sized corridor over either gunwale. jumpOverboard
   * supplies the impulse and gravity, so no part of this query teleports. */
  release(id:PilotBoat,p:Helm,seat:Seat=p,chosen=0,v:Vec2={x:0,z:0}):Landing|null{
    let best:Landing|null=null,cost=Infinity;
    if(chosen!==0&&Math.abs(chosen)!==1)return null;
    for(const side of [1,-1]){
      if(chosen&&chosen!==side)continue;
      const heading=p.heading+side*Math.PI/2;
      const u=Math.sin(heading),w=-Math.cos(heading);
      const vx=u*4.25+v.x,vz=w*4.25+v.z;
      // The swimmer's own collision reactivates .47 s after pushing off.
      // A sideways skid must not leave them inside this hull at that time.
      if((vx*u+vz*w)*.47<BOAT_METRES.beam*.5*this.plan(id).scale+.36)continue;
      const y=seat.y??.18*this.plan(id).scale;
      let landing:Landing|null=null;
      // Resolve a projected landing only for selecting a safe side. The
      // actor still follows its own flight, wave and shallow-water response.
      for(let i=1;i<=43;i++){
        const t=i*.025,x=seat.x+vx*t,z=seat.z+vz*t;
        const ground=this.ground(x,z),height=y+3.96*t-6.45*t*t;
        if(Math.max(Math.abs(x),Math.abs(z))>=this.bounds-.4||ground>.25||
          this.obstacle(id,this.person.set(x,z,1,0),.065))break;
        if(height>Math.max(ground,-1.24))continue;
        if(t>.49){
          const depth=Math.max(0,-ground),mode=depth>=.96?'swim':depth>0?'wade':'ground';
          landing={x,z,heading,side,depth,mode};
        }
        break;
      }
      if(!landing)continue;
      const score=Math.min(1,landing.depth);
      if(score<cost){cost=score;best=landing;}
    }
    return best;
  }
}
