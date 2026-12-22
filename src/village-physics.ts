import type { Vec2 } from './missions.ts';
import type { Terrain } from './terrain.ts';
import { buildingPoint, type Obstacle } from './world-layout.ts';
import { doorPose, localPoint, solid, STEP_RUN, STEP_WIDTH, type Dwelling } from './dwelling-plan.ts';
import { renderedGroundHeight } from './village-house-placement.ts';
import type { Station } from './market-layout.ts';

export const BODY_RADIUS=.30;
export const BODY_HEIGHT=1.78;
// The native rig swings a sandal 65 cm sideways in a running tuck.
export const VAULT_RADIUS=.69;
export const BODY_STEP=.26;
export const DOOR_SECONDS=.69;
const BODY_SLICE=.06,EPS=1e-5;
const CELL=8;
const EMPTY:readonly never[]=[];
const key=(x:number,z:number)=>Math.floor(x/CELL)+Math.floor(z/CELL)*65536;
const clamp=(x:number,lo:number,hi:number)=>Math.min(hi,Math.max(lo,x));
const here=(p:Vec2)=>({x:p.x,z:p.z});

class Grid<T>{
  cells=new Map<number,T[]>();
  put(o:T,p:Vec2,r:number){
    for(let z=Math.floor((p.z-r)/CELL);z<=Math.floor((p.z+r)/CELL);z++){
      for(let x=Math.floor((p.x-r)/CELL);x<=Math.floor((p.x+r)/CELL);x++){
        const k=x+z*65536;
        let items=this.cells.get(k);
        if(!items){items=[];this.cells.set(k,items);}
        items.push(o);
      }
    }
  }
  remove(o:T,p:Vec2,r:number){
    let found=false;
    for(let z=Math.floor((p.z-r)/CELL);z<=Math.floor((p.z+r)/CELL);z++){
      for(let x=Math.floor((p.x-r)/CELL);x<=Math.floor((p.x+r)/CELL);x++){
        const k=x+z*65536,list=this.cells.get(k);
        if(!list)continue;
        const i=list.indexOf(o);
        if(i<0)continue;
        list.splice(i,1);if(!list.length)this.cells.delete(k);
        found=true;
      }
    }
    return found;
  }
  at(x:number,z:number):readonly T[]{return this.cells.get(key(x,z))??EMPTY;}
}

/** Circle against an oriented rectangle. Return minimum translation, including
 * at a corner. Using inflated rectangles instead narrows diagonal openings. */
export function contact(x:number,z:number,b:Obstacle,r:number):Vec2|null{
  if(!b.hx&&!b.hz)return null; // carried: no ground footprint
  const c=Math.cos(b.rot),s=Math.sin(b.rot),dx=x-b.x,dz=z-b.z;
  const lx=c*dx-s*dz,lz=s*dx+c*dz;
  if(Math.abs(lx)>=b.hx+r||Math.abs(lz)>=b.hz+r)return null;
  let vx=lx-clamp(lx,-b.hx,b.hx),vz=lz-clamp(lz,-b.hz,b.hz);
  const d2=vx*vx+vz*vz;
  if(d2>=r*r)return null;
  if(d2<1e-18){
    if(b.hx-Math.abs(lx)<b.hz-Math.abs(lz)){
      vx=(lx<0?-1:1)*(b.hx+r+.00001)-lx;vz=0;
    }else{vx=0;vz=(lz<0?-1:1)*(b.hz+r+.00001)-lz;}
  }else{
    const k=(r+.00001)/Math.sqrt(d2)-1;vx*=k;vz*=k;
  }
  return {x:c*vx+s*vz,z:c*vz-s*vx};
}

type Point3=Vec2&{y:number};
/** First impact of a swept box on the segment, including thin shutters and lintels. */
export function impact(a:Point3,b:Point3,box:Obstacle,pad=0){
  const p=localPoint(box,a.x,a.z),q=localPoint(box,b.x,b.z);
  let lo=0,hi=1;
  const cuts=(x:number,d:number,min:number,max:number)=>{
    if(Math.abs(d)<1e-9)return x>=min-pad&&x<=max+pad;
    const i=(min-pad-x)/d,j=(max+pad-x)/d;
    lo=Math.max(lo,Math.min(i,j));hi=Math.min(hi,Math.max(i,j));return hi>=lo;
  };
  if(cuts(p.x,q.x-p.x,-box.hx,box.hx)&&cuts(p.z,q.z-p.z,-box.hz,box.hz)&&
    cuts(a.y,b.y-a.y,box.bottom??-Infinity,box.top??Infinity))return lo;
  return Infinity;
}

export type Door = {home:Dwelling; leaf:Obstacle; fraction:number; open:boolean; moving:boolean};
export type DoorResult='swing'|'stand-clear'|'moving';

function swingingInto(home:Dwelling,from:number,to:number,p:Vec2){
  // Sample at < 5 cm along the tip, including the terminal angle.
  const steps=Math.max(1,Math.ceil(Math.abs(to-from)*50));
  for(let i=1;i<=steps;i++){
    if(contact(p.x,p.z,doorPose(home,from+(to-from)*i/steps),BODY_RADIUS+.001))return true;
  }
  return false;
}

export class VillagePhysics {
  terrain:Terrain;
  segments:number;
  doors=new Map<number,Door>();
  private nearby=new Grid<Dwelling>();
  private bodies=new Grid<Obstacle>();
  private sight=new Grid<Obstacle>();
  // The guide and pedestrians keep the original footprint test. Only free
  // movement needs boxes above eye level and solid, walkable furniture tops.
  private volumes=new Grid<Obstacle>();
  private moving=new Set<Door>();
  private readonly homes:Dwelling[];
  private dirty=new Set<number>();
  private initialOpen:Set<number>;
  private obstacles=0;
  constructor(t:Terrain,homes:Dwelling[],extras:Obstacle[],segments=t.n-1){
    this.terrain=t;this.homes=homes;this.segments=segments;
    this.initialOpen=new Set(homes.filter(h=>h.id%13===7).map(h=>h.id));
    const add=(o:Obstacle,walk=true,extra=0)=>{
      const reach=Math.hypot(o.hx,o.hz)+extra;
      if(walk){this.bodies.put(o,o,reach+1);this.obstacles++;}
      this.volumes.put(o,o,reach+BODY_RADIUS);
      this.sight.put(o,o,reach+2.5);
    };
    for(const o of extras)add(o);
    for(const h of homes){
      const b=h.plan;
      this.nearby.put(h,b,Math.hypot(b.w,b.d)*.5+3);
      for(const part of [...h.walls,...h.roofs,...h.posts])add(solid(b,part),part.bottom<1.9);
      for(const f of h.fixtures){
        if(!f.radius)continue;
        add({...buildingPoint(b,f.x,f.z),rot:b.rot,hx:f.radius,hz:f.radius,bottom:b.y,top:b.y+f.h});
      }
      // The boom sees the plinth and every riser. Feet use the continuous
      // profile in heightAt: the .30 m radius would otherwise straddle two
      // .29 m treads at once and leave a walker hovering above the stairs.
      const foundation={...b,hx:b.w/2,hz:b.d/2,bottom:b.y-b.foundation,top:b.y};
      this.sight.put(foundation,foundation,Math.hypot(b.w,b.d)*.5+2.5);
      for(const step of h.steps){
        const box=solid(b,step);
        this.sight.put(box,box,Math.hypot(box.hx,box.hz)+2.5);
      }
      const open=this.initialOpen.has(h.id),fraction=Number(open);
      const leaf=doorPose(h,fraction);
      add(leaf,true,1.64);
      this.doors.set(h.id,{home:h,leaf,fraction,open,moving:false});
    }
  }

  /** Reserve a new static obstacle for walkers, the player and the camera.
   * Use addBody instead when only the 3D player capsule can reach the object. */
  addStationary(box:Obstacle){
    const reach=Math.hypot(box.hx,box.hz);
    this.bodies.put(box,box,reach+1);this.obstacles++;
    this.addBody(box);
    this.sight.put(box,box,reach+2.5);
  }
  /** Register a stationary collider for manual movement only. The caller
   * retains its ordinary camera and pathfinding tests. */
  addBody(box:Obstacle){
    this.volumes.put(box,box,Math.hypot(box.hx,box.hz)+BODY_RADIUS);
  }

  /** A moving piece retains the same obstacle reference for camera,
   * traversal and pathfinding, including the walk-only pier baskets. */
  replaceObstacle(o:Obstacle,next:Obstacle){
    const r=Math.hypot(o.hx,o.hz);
    const full=this.bodies.remove(o,o,r+1),solid=this.volumes.remove(o,o,r+BODY_RADIUS);
    const visible=this.sight.remove(o,o,r+2.5);
    Object.assign(o,next);
    const reach=Math.hypot(o.hx,o.hz);
    if(full)this.bodies.put(o,o,reach+1);
    if(solid)this.volumes.put(o,o,reach+BODY_RADIUS);
    if(visible)this.sight.put(o,o,reach+2.5);
  }

  /** Prop contacts include foundations, steps, rails and swinging doors. */
  surfaces(p:Vec2,r:number,found:Set<Obstacle>){
    for(let j=Math.floor((p.z-r)/CELL);j<=Math.floor((p.z+r)/CELL);j++){
      for(let i=Math.floor((p.x-r)/CELL);i<=Math.floor((p.x+r)/CELL);i++){
        const k=i+j*65536;
        for(const source of [this.sight,this.volumes]){
          const list=source.cells.get(k);if(!list)continue;
          for(const o of list){
            const d=r+o.hx+o.hz;
            if(Math.abs(o.x-p.x)<d&&Math.abs(o.z-p.z)<d)found.add(o);
          }
        }
      }
    }
  }

  /** Fixed rails under the draped market cloth and the well's crossbeam.
   * The original layout already registers all upright posts and counters. */
  addMarketCovers(stations:readonly Pick<Station,'x'|'y'|'z'|'rot'|'kind'|'canopy'>[]){
    for(const s of stations){
      const lintel=(z:number,hx:number,hz:number,low:number,high:number)=>{
        const beam={...buildingPoint(s,0,z),rot:s.rot,hx,hz,bottom:s.y+low,top:s.y+high};
        this.addBody(beam);
        // Crossing the roof with the orbit hides the character even during a
        // short hop. Trace the cloth in 3D without closing the lane beneath.
        this.sight.put(beam,beam,Math.hypot(hx,hz)+2.5);
      };
      if(s.kind==='well')lintel(0,.98,.121,1.959,2.201);
      else if(s.canopy){
        // marketShade spans 2.79 × 2.31 m. Its front rail is 22.6 cm
        // lower than the rear. Loose tassels can brush the player's head.
        lintel(0,1.395,.86,2.21,2.50);
        lintel(.94,1.395,.215,2.111,2.36);
        lintel(-.94,1.395,.215,2.337,2.58);
      }
    }
  }

  get diagnostics(){return {bodies:this.obstacles,doors:this.doors.size,moving:this.moving.size};}
  homesNear(p:Vec2){return this.nearby.at(p.x,p.z);}
  at(x:number,z:number){
    for(const h of this.nearby.at(x,z)){
      const b=h.plan,p=localPoint(b,x,z);
      if(Math.abs(p.x)<=b.w/2&&Math.abs(p.z)<=b.d/2)return h;
    }
    return null;
  }
  ground(x:number,z:number){return renderedGroundHeight(this.terrain,x,z,this.segments);}
  heightAt(x:number,z:number){
    const ground=this.ground(x,z);
    let y=ground;
    for(const h of this.nearby.at(x,z)){
      const b=h.plan,p=localPoint(b,x,z),out=p.z-b.d/2;
      if(Math.abs(p.x)<=b.w/2&&Math.abs(p.z)<=b.d/2)return b.y;
      if(out<0||out>STEP_RUN*h.steps.length||Math.abs(p.x-h.gate.x)>STEP_WIDTH/2)continue;
      // Interpolate only the last part of each tread to avoid popping the camera.
      const u=out/STEP_RUN,i=Math.min(h.steps.length-1,Math.floor(u));
      const top=b.y+h.steps[i].top,next=i+1<h.steps.length?b.y+h.steps[i+1].top:ground;
      y=Math.max(y,top+(next-top)*clamp((u-i-.33)/.67,0,1));
    }
    return y;
  }
  /** The character follows a smooth tread for camera stability, but
   * the leading foot can still catch the physical edge during a sprint. */
  riserAt(x:number,z:number,feetY:number){
    for(const h of this.nearby.at(x,z)){
      const b=h.plan,p=localPoint(b,x,z),u=(p.z-b.d/2)/STEP_RUN;
      if(u<0||u>=h.steps.length||Math.abs(p.x-h.gate.x)>STEP_WIDTH/2)continue;
      const i=Math.floor(u);
      if(u-i<.33)continue;
      const top=b.y+h.steps[i].top,bottom=i+1<h.steps.length?b.y+h.steps[i+1].top:this.ground(x,z);
      if(feetY<=top+.002&&feetY>=bottom-.002)return top-bottom;
    }
    return 0;
  }
  blocked(x:number,z:number,r=BODY_RADIUS){
    return this.bodies.at(x,z).some(o=>contact(x,z,o,r));
  }
  cameraSolid(x:number,y:number,z:number,r=.14){
    return this.sight.at(x,z).some(o=>y>=(o.bottom??-Infinity)-r&&y<=(o.top??Infinity)+r&&contact(x,z,o,Math.max(.00001,r)));
  }
  ray(a:Point3,b:Point3,r=.12){
    let u=1;
    const dx=b.x-a.x,dz=b.z-a.z,length=Math.hypot(dx,dz);
    const n=Math.max(1,Math.ceil(length/3.5));
    const pad=Math.abs(r)+EPS,d2=dx*dx+dz*dz;
    const low=Math.min(a.y,b.y)-pad,high=Math.max(a.y,b.y)+pad;
    let previous:readonly Obstacle[]|null=null;
    for(let i=0;i<=n&&i/n<u+1/n;i++){
      const list=this.sight.at(a.x+dx*i/n,a.z+dz*i/n);
      if(list===previous)continue;
      previous=list;
      for(const box of list){
        // Enclose each padded footprint in a disc at any door angle.
        // Reject it only if the segment up to the closest hit misses it.
        // Scale distances by length so vertical rays need no division.
        if((box.top??Infinity)<low||(box.bottom??-Infinity)>high)continue;
        const x=box.x-a.x,z=box.z-a.z,side=dx*z-dz*x,along=dx*x+dz*z;
        const beyond=Math.max(0,-along,along-u*d2),hx=box.hx+pad,hz=box.hz+pad;
        if(side*side+beyond*beyond>d2*(hx*hx+hz*hz))continue;
        u=Math.min(u,impact(a,b,box,r));
      }
    }
    return u;
  }
  clearLine(a:Vec2,b:Vec2){
    return this.ray({...a,y:this.heightAt(a.x,a.z)+1.08},{...b,y:this.heightAt(b.x,b.z)+1.08},.012)===1;
  }

  /** A short running vault needs an entirely clear lane, even below the
   * folded feet. Sweep the manual movement grid and require the exact stone
   * collider to be installed. Furniture, leaves and canopies never qualify. */
  stoneLane(a:Vec2,b:Vec2,wall:Required<Obstacle>){
    const r=VAULT_RADIUS,low=wall.bottom-.34,high=wall.top+BODY_HEIGHT+.12;
    const from={...a,y:0},to={...b,y:0};
    const overlap=(o:Obstacle)=>impact(from,to,{...o,bottom:undefined,top:undefined},r)!==Infinity;
    if(!this.volumes.at(wall.x,wall.z).includes(wall))return false;
    // Sample every covered grid cell, including neighbouring cells touched
    // only by the outstretched arm. Check the continuous segment in each.
    for(let i=Math.floor((Math.min(a.x,b.x)-r)/CELL);i<=Math.floor((Math.max(a.x,b.x)+r)/CELL);i++){
      for(let j=Math.floor((Math.min(a.z,b.z)-r)/CELL);j<=Math.floor((Math.max(a.z,b.z)+r)/CELL);j++){
        for(const o of this.volumes.at(i*CELL,j*CELL)){
          if(o===wall)continue;
          if((o.top??Infinity)>low&&(o.bottom??-Infinity)<high&&overlap(o))return false;
        }
        for(const h of this.nearby.at(i*CELL,j*CELL)){
          const p=h.plan,d=h.steps.length*STEP_RUN+.13;
          if(overlap({...p,hx:p.w/2,hz:p.d/2})||
            overlap({...buildingPoint(p,h.gate.x,p.d/2+d/2),rot:p.rot,hx:STEP_WIDTH/2,hz:d/2}))return false;
        }
      }
    }
    return true;
  }

  /** Use the old sole height when falling so a thin top cannot be skipped
   * between integration steps. Only a grounded walker can auto-step up. */
  supportAt(x:number,z:number,feetY:number,grounded:boolean){
    let floor=this.heightAt(x,z);
    const limit=feetY+(grounded?BODY_STEP:0)+EPS;
    for(const o of this.volumes.at(x,z)){
      if(o.top!==undefined&&o.top>floor&&o.top<=limit&&contact(x,z,o,BODY_RADIUS))floor=o.top;
    }
    return floor;
  }

  /** Absolute underside Y. Unbounded plan-view blockers do not have a lid. */
  ceilingAt(x:number,z:number,feetY:number){
    let ceiling=Infinity;
    for(const o of this.volumes.at(x,z)){
      if(o.bottom===undefined||o.bottom<=feetY+EPS||o.bottom>=ceiling||
        o.top===undefined||!Number.isFinite(o.top)||o.top<=o.bottom)continue;
      if(contact(x,z,o,BODY_RADIUS))ceiling=o.bottom;
    }
    return ceiling;
  }

  /** Resolve horizontal motion of an upright body. The caller integrates
   * gravity, jumps and buoyancy. The support can fall away arbitrarily far.
   * Each slice checks both the current head and the head after stepping up. */
  moveBody(start:Vec2,dx:number,dz:number,feetY:number,grounded:boolean,other:(x:number,z:number)=>boolean=()=>false){
    const out=here(start);
    const n=Math.max(1,Math.ceil(Math.hypot(dx,dz)/BODY_SLICE));
    let feet=feetY,standing=grounded;
    // A restored position might already overlap a newly loaded prop. Allow
    // strictly separating movement without ejecting the player or letting
    // them cross the centre of the collider on the next frame.
    const leaving=(o:Obstacle,push:Vec2)=>{
      const before=contact(out.x,out.z,o,BODY_RADIUS);
      return before&&before.x*push.x+before.z*push.z>=0&&
        before.x*before.x+before.z*before.z>push.x*push.x+push.z*push.z+1e-12;
    };
    const tryStep=(mx:number,mz:number)=>{
      let x=out.x+mx,z=out.z+mz;
      const low=feet+(standing?BODY_STEP:0)+EPS,high=feet+BODY_HEIGHT-EPS;
      for(let i=0;i<4;i++){
        let changed=false;
        for(const box of this.volumes.at(x,z)){
          if((box.top??Infinity)<=low||(box.bottom??-Infinity)>=high)continue;
          const push=contact(x,z,box,BODY_RADIUS);
          if(!push||leaving(box,push))continue;
          x+=push.x;z+=push.z;changed=true;
        }
        if(!changed)break;
      }
      if(Math.hypot(x-out.x,z-out.z)>BODY_SLICE+4*EPS||other(x,z))return false;
      const floor=this.supportAt(x,z,feet,standing);
      if(floor>low){
        // Gravity advances after this sweep. In flight a few millimetres
        // of uphill terrain would otherwise act like a wall on takeoff
        // or touchdown. Admit only the rendered ground, up to a 60% grade
        // and a tenth of a normal step. Solids still use the original low.
        if(standing||floor-low>Math.min(BODY_STEP*.1,.6*Math.hypot(x-out.x,z-out.z))||
           Math.abs(floor-this.ground(x,z))>EPS)return false;
      }
      const head=Math.max(feet,floor)+BODY_HEIGHT-EPS;
      for(const box of this.volumes.at(x,z)){
        if((box.top??Infinity)<=low||(box.bottom??-Infinity)>=head)continue;
        const push=contact(x,z,box,BODY_RADIUS);
        // The old footprint may be under a lintel without the old head
        // touching it. A new vertical overlap is never a separating move.
        if(push&&((box.bottom??-Infinity)>=high||!leaving(box,push)))return false;
      }
      if(standing){
        if(floor<feet-BODY_STEP-EPS)standing=false;
        else feet=floor;
      }
      out.x=x;out.z=z;
      return true;
    };
    for(let i=0;i<n;i++){
      if(!tryStep(dx/n,dz/n)&&dx&&dz&&!tryStep(dx/n,0))tryStep(0,dz/n);
    }
    return out;
  }
  /** Substeps bound travel between broad-phase queries. Iterative projections
   * slide along oblique walls and stop at the shared corner of two walls. */
  move(start:Vec2,dx:number,dz:number,other:(x:number,z:number)=>boolean=()=>false){
    const out=here(start);
    const n=Math.max(1,Math.ceil(Math.hypot(dx,dz)/.105));
    const tryStep=(mx:number,mz:number)=>{
      let x=out.x+mx,z=out.z+mz;
      for(let i=0;i<4;i++){
        let changed=false;
        for(const box of this.bodies.at(x,z)){
          const penetration=contact(x,z,box,BODY_RADIUS);
          if(penetration){x+=penetration.x;z+=penetration.z;changed=true;}
        }
        if(!changed)break;
      }
      // A tangent projection near a rounded corner can lengthen a sweep.
      // Keep its direction, cap it to the requested travel and re-test it.
      const sx=x-out.x,sz=z-out.z,travel=sx*sx+sz*sz,budget=mx*mx+mz*mz;
      if(travel>budget+1e-12){
        const scale=Math.sqrt(budget/travel);
        x=out.x+sx*scale;z=out.z+sz*scale;
      }
      if(other(x,z)||this.blocked(x,z)||Math.hypot(x-out.x,z-out.z)>.115)return false;
      if(Math.abs(this.heightAt(x,z)-this.heightAt(out.x,out.z))>.265)return false;
      out.x=x;out.z=z;return true;
    };
    for(let i=0;i<n;i++){
      if(!tryStep(dx/n,dz/n)&&!tryStep(dx/n,0))tryStep(0,dz/n);
    }
    return out;
  }

  toggle(id:number,p:Vec2):DoorResult{
    const door=this.doors.get(id);
    if(!door||door.moving)return 'moving';
    if(swingingInto(door.home,door.fraction,Number(!door.open),p))return 'stand-clear';
    door.open=!door.open;door.moving=true;this.moving.add(door);
    return 'swing';
  }
  step(dt:number,player:Vec2){
    if(dt<=0)return;
    for(const door of this.moving){
      const next=clamp(door.fraction+(door.open?1:-1)*dt/DOOR_SECONDS,0,1);
      // A person may walk into the sweep AFTER the interaction. Never
      // teleport the leaf to the other side of them, even on a long frame.
      if(swingingInto(door.home,door.fraction,next,player)){
        door.open=!door.open;
        continue;
      }
      door.fraction=next;
      Object.assign(door.leaf,doorPose(door.home,next));
      this.dirty.add(door.home.id);
      if(next===Number(door.open)){door.moving=false;this.moving.delete(door);}
    }
  }
  forChangedDoor(update:(door:Door)=>void){
    for(const id of this.dirty)update(this.doors.get(id)!);
    this.dirty.clear();
  }
  openDoors(){return [...this.doors.values()].filter(d=>d.open).map(d=>d.home.id);}
  restore(open?:readonly number[]){
    const state=open?new Set(open):this.initialOpen;
    this.moving.clear();
    for(const h of this.homes){
      const door=this.doors.get(h.id)!;
      door.open=state.has(h.id);door.fraction=Number(door.open);door.moving=false;
      Object.assign(door.leaf,doorPose(h,door.fraction));this.dirty.add(h.id);
    }
  }
}
