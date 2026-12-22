import {passingPath,type YardBlock} from './galilee-passing.ts';
import type {Vec2} from './missions.ts';

type WalkingContext={
  visiting:boolean;aboard:boolean;carrying:boolean;delivery:boolean;talking:boolean;leading:boolean;
};

/** Both the map and a running route must respect the same movement constraints. */
export function walkingRestriction(state:WalkingContext):string|null{
  if(!state.visiting)return 'Disponível na exploração livre';
  if(state.aboard)return 'Desembarque para seguir';
  if(state.delivery)return 'Entregue o jarro para seguir';
  if(state.carrying)return 'Apoie o objeto para seguir';
  if(state.talking)return 'Conclua a conversa para seguir';
  if(state.leading)return 'Solte o animal para seguir';
  return null;
}

export type CruiseStatus='idle'|'moving'|'arrived'|'blocked'|'invalid';
export type CruiseMove=(from:Vec2,dx:number,dz:number)=>Vec2;

const distance=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
const finite=(p:Vec2)=>Number.isFinite(p.x)&&Number.isFinite(p.z);
const EPS=1e-6;
const WAIT_SECONDS=1.6;
const RUN=5.2;
const FAST=4;
const MIN_ROUTE=200;
const WALK_IN=90;
const RAMP=24;

// Plan backwards from the destination. At constant acceleration the square
// of the pace varies linearly with distance. "normal" is the distance the
// walker would cover in the same time at 1×. Keeping it in metres lets a
// change of base speed update the ETA without rebuilding the route.
type Key={remaining:number;normal:number;pace:number};
function timetable(path:readonly Vec2[],suffix:Float64Array,remaining:number):Key[]{
  const max=FAST*FAST,slope=(max-1)/RAMP;
  const caps=[{at:WALK_IN,square:1}];
  for(let i=path.length-2;i>0&&suffix[i]<remaining;i--){
    if(suffix[i]<=WALK_IN)continue;
    const a=path[i-1],b=path[i],c=path[i+1],u=distance(a,b),v=distance(b,c);
    const cos=(b.x-a.x)/u*((c.x-b.x)/v)+(b.z-a.z)/u*((c.z-b.z)/v);
    // Gentle bends retain full pace. Approach a right-angle turn or
    // hairpin at 1× so the camera and the walk cycle can follow it.
    const pace=Math.max(1,1+4*cos);
    if(pace<FAST)caps.push({at:suffix[i],square:pace*pace});
  }
  caps.push({at:remaining,square:1});
  // Each cap constrains its neighbours in both directions. Consecutive
  // close corners cannot create a short burst of full speed in between.
  for(let i=1;i<caps.length;i++){
    const a=caps[i-1],b=caps[i];
    b.square=Math.min(b.square,a.square+(b.at-a.at)*slope);
  }
  for(let i=caps.length-2;i>=0;i--){
    const a=caps[i],b=caps[i+1];
    a.square=Math.min(a.square,b.square+(b.at-a.at)*slope);
  }
  const keys:Key[]=[{remaining:WALK_IN,normal:WALK_IN,pace:1}];
  function add(at:number,square:number){
    const prev=keys.at(-1)!,pace=Math.sqrt(square);
    if(at<=prev.remaining+EPS)return;
    keys.push({remaining:at,pace,normal:prev.normal+2*(at-prev.remaining)/(prev.pace+pace)});
  }
  for(let i=1;i<caps.length;i++){
    const a=caps[i-1],b=caps[i];
    const peak=Math.min(max,(a.square+b.square+(b.at-a.at)*slope)/2);
    add(a.at+(peak-a.square)/slope,peak);
    add(b.at-(peak-b.square)/slope,peak);
    add(b.at,b.square);
  }
  return keys;
}

/** Inverse lookups on one clock. A single tick may cross several ramps. */
function lookup(keys:readonly Key[],value:number,axis:'remaining'|'normal'):Key{
  if(value<=WALK_IN)return {remaining:value,normal:value,pace:1};
  let lo=0,hi=keys.length-1;
  const last=keys[hi];
  if(value>=last[axis]){
    // Also covers a stale first point or a slide away from the route.
    const extra=value-last[axis];
    return {remaining:last.remaining+extra,normal:last.normal+extra,pace:1};
  }
  while(hi-lo>1){
    const mid=(hi+lo)>>>1;
    if(keys[mid][axis]<value)lo=mid;else hi=mid;
  }
  const a=keys[lo],b=keys[hi],t=(value-a[axis])/(b[axis]-a[axis]);
  if(axis==='normal'){
    const pace=a.pace+(b.pace-a.pace)*t;
    return {normal:value,pace,remaining:a.remaining+(value-a.normal)*(a.pace+pace)/2};
  }
  const pace=Math.sqrt(a.pace*a.pace*(1-t)+b.pace*b.pace*t);
  return {remaining:value,pace,normal:a.normal+2*(value-a.remaining)/(a.pace+pace)};
}

/** Follow a snapshot of the route, in order. A return trip can visit the same
 * coordinate several times. Only the next waypoint counts, never the closest
 * point on another stretch. The game supplies the live collision controller. */
export class RoadCruise {
  private phase:CruiseStatus='idle';
  private path:Vec2[]=[];
  private suffix=new Float64Array(0);
  private target=0;
  private metres=0;
  private best=0;
  private stalled=0;
  private clock:Key[]=[];
  private speed=RUN;
  private pending=0;
  private wide=false;
  private count=0;
  private retry=0;
  private initial=0;
  get waiting(){return this.active&&this.pending>0;}
  get passes(){return this.count;}

  get status(){return this.phase;}
  get active(){return this.phase==='moving';}
  get remaining(){return this.metres;}
  get eligible(){return this.active&&this.initial>MIN_ROUTE&&this.metres>WALK_IN;}
  get accelerated(){return this.eligible&&this.clock.length>0;}
  get pace(){return this.accelerated?lookup(this.clock,this.metres,'remaining').pace:1;}
  get etaSeconds(){
    if(!this.active)return 0;
    return (this.accelerated?lookup(this.clock,this.metres,'remaining').normal:this.metres)/this.speed;
  }
  togglePace(){
    this.clock=this.eligible&&!this.accelerated?timetable(this.path,this.suffix,this.metres):[];
    return this.accelerated;
  }

  cancel(){
    this.wide=false;this.phase='idle';this.path=[];this.suffix=new Float64Array(0);
    this.clock=[];this.speed=RUN;this.pending=this.count=this.retry=this.initial=0;
    this.target=0;this.metres=this.best=this.stalled=0;
  }

  /** The first point is normally the player's location. If it isn't, that
   * approach goes through exactly the same collision checks as the road. */
  start(points:readonly Vec2[]):boolean{
    this.cancel();
    this.phase='invalid';
    if(!points.length)return false;
    for(const p of points){
      if(!finite(p))return false;
      const last=this.path.at(-1);
      if(!last||distance(last,p)>EPS)this.path.push({x:p.x,z:p.z});
    }
    if(this.path.length===1){this.phase='arrived';return false;}
    this.suffix=new Float64Array(this.path.length);
    for(let i=this.path.length-2;i>=0;i--)
      this.suffix[i]=this.suffix[i+1]+distance(this.path[i],this.path[i+1]);
    if(!Number.isFinite(this.suffix[0]))return false;
    this.initial=this.metres=this.suffix[0];
    this.best=Infinity;
    this.phase='moving';
    return true;
  }

  /** A frame may finish one segment and continue around the next corner.
   * All displacement, even the final centimetre, must come from move(). */
  step(pos:Vec2,dt:number,speed:number,move:CruiseMove,people?:readonly Vec2[],yard?:YardBlock):Vec2{
    let p={x:pos.x,z:pos.z};
    if(!this.active)return p;
    if(!finite(pos)){this.phase='invalid';return p;}
    if(!Number.isFinite(dt)||dt<=0||!Number.isFinite(speed)||speed<=0)return p;
    // Do not catch up after a suspended tab. Cap a step at one tenth of
    // a second at the player's normal sprint speed, including debug frames.
    const seconds=Math.min(.1,dt);
    this.speed=Math.min(RUN,speed);
    const slice=this.speed*seconds;
    let budget=slice;
    if(this.accelerated){
      // Recompute from actual progress after every collision. No unused
      // time is carried into a future frame when an obstacle clears.
      const now=lookup(this.clock,this.metres,'remaining');
      const next=lookup(this.clock,now.normal-slice,'normal');
      budget=Math.min(FAST*slice,Math.max(slice,this.metres-next.remaining));
    }
    // Both the cursor and the movement budget are monotonic. Limit work on
    // very dense polylines so a pathological loop cannot monopolise a frame.
    for(let turns=0;turns<16;turns++){
      const goal=this.path[this.target],gap=distance(p,goal);
      if(gap>EPS){
        if(budget<=0)break;
        const d=Math.min(gap,budget,slice),k=d/gap;
        const dx=(goal.x-p.x)*k,dz=(goal.z-p.z)*k;
        const q=move({...p},dx,dz);
        if(!finite(q)||distance(q,p)>d+EPS){this.phase='invalid';return p;}
        const diverted=Math.hypot(q.x-p.x-dx,q.z-p.z-dz)>EPS;
        p={x:q.x,z:q.z};
        budget-=d;
        // Consume time even when a wall prevents the requested motion.
        // Retrying the same delta would drive the actor through obstacles.
        if(distance(p,goal)>EPS){
          if(diverted||budget<=EPS)break;
          continue;
        }
      }
      this.target++;
      if(this.target===this.path.length){
        this.metres=0;this.phase='arrived';return p;
      }
    }
    this.metres=distance(p,this.path[this.target])+this.suffix[this.target];
    if(this.metres<=WALK_IN)this.clock=[];
    // Count forward progress, not distance travelled. A body oscillating
    // against a gate or sliding back and forth must eventually stop.
    this.retry=Math.max(0,this.retry-seconds);
    if(this.best-this.metres>=Math.min(.08,speed*.2)){
      this.best=this.metres;this.stalled=this.pending=0;this.wide=false;
    }else{
      this.stalled+=seconds;
      if(this.stalled>=.21&&(people?.length||yard)&&this.retry<=0){
        // A map path is computed before the farmyard is simulated. Check
        // live bodies only on a stall, without steering around static walls.
        const close=people?.some(r=>(r.x-p.x)**2+(r.z-p.z)**2<1.08**2)||yard?.(p,p,.58);
        this.pending=close?this.stalled:0;
        this.retry=.34;
        if(close){
          const detour=passingPath(p,this.path,this.target,people??[],move,this.wide,yard);
          this.wide=!detour&&!this.wide;
          if(detour){
            const fast=this.accelerated;
            this.path=[p,...detour.points,...this.path.slice(detour.join)];
            this.suffix=new Float64Array(this.path.length);
            for(let i=this.path.length-2;i>=0;i--)
              this.suffix[i]=this.suffix[i+1]+distance(this.path[i],this.path[i+1]);
            this.best=this.metres=this.suffix[0];this.target=1;this.count++;
            this.stalled=this.pending=0;
            this.clock=fast?timetable(this.path,this.suffix,this.metres):[];
          }
        }
      }
      if(this.stalled>=(this.pending?6:WAIT_SECONDS))this.phase='blocked';
    }
    return p;
  }
}
