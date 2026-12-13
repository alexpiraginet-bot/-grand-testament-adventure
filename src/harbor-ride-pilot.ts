import {BOATS,BOAT_METRES,SKIFF} from './harbor-fleet.ts';
import type {Vec2} from './missions.ts';

/** The working skiff is the bare hull alongside the *second* quay. Never
 * borrow the story boat, alter the layout, or write to a shared fleet plan. */
export const BERTH=BOATS[SKIFF];
const heading=Math.PI/2-BERTH.rot;
export const GATE={x:BERTH.x,z:369.4};
// Only the launch pilot enters the narrow channel between the second pier
// and the moored vessels. The open patch allows a complete turn everywhere.
export const ROWING_PATCH={west:-132,east:147,north:366,south:546};
const {west,east,north,south}=ROWING_PATCH;
const clamp=(x:number,a:number,b:number)=>Math.min(b,Math.max(a,x));
const angle=(a:number)=>Math.atan2(Math.sin(a),Math.cos(a));
const distance=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
const tau=Math.PI*2;
const blend=(x:number)=>x*x*(3-2*x);
const near=(x:number,y:number,k:number,dt:number)=>y+(x-y)*Math.exp(-k*dt);
const maxStep=(x:number,y:number,n:number)=>x+clamp(y-x,-n,n);

type Lane={a:Vec2;b:Vec2;radius:number};
const skiffRadius=BOAT_METRES.length*.5*BERTH.scale+.27;
/** Reserve the swept length, beam and yaw of an entire drift cycle. Even
 * a stationary player can be left unattended next to a moving fishing boat. */
const lanes:Lane[]=BOATS.flatMap((plan,id)=>{
  if(id===SKIFF)return [];
  const along=(plan.drift??0)+3.08*plan.scale;
  const r=skiffRadius+1.58*plan.scale;
  if(plan.z+along+r<north||plan.z-along-r>south||plan.x+along+r<west||plan.x-along-r>east)return [];
  const tip=(d:number)=>({x:plan.x+Math.cos(plan.rot)*d,z:plan.z-Math.sin(plan.rot)*d});
  return [{a:tip(-along),b:tip(along),radius:r}];
});
const tOnSegment=(x:number,z:number,a:Vec2,b:Vec2)=>{
  const dx=b.x-a.x,dz=b.z-a.z;
  return clamp(((x-a.x)*dx+(z-a.z)*dz)/(dx*dx+dz*dz||1),0,1);
};
function dist2(p:Vec2,a:Vec2,b:Vec2){
  const t=tOnSegment(p.x,p.z,a,b);
  return (p.x-a.x-(b.x-a.x)*t)**2+(p.z-a.z-(b.z-a.z)*t)**2;
}
const cross=(a:Vec2,b:Vec2,c:Vec2)=>(b.x-a.x)*(c.z-a.z)-(b.z-a.z)*(c.x-a.x);
function clear(a:Vec2,b:Vec2){
  for(const {a:u,b:v,radius} of lanes){
    // A segment intersects a 2D capsule iff it crosses the axis or one of
    // the four endpoint projections is within the radius.
    const r2=radius*radius;
    if(dist2(a,u,v)<r2||dist2(b,u,v)<r2||dist2(u,a,b)<r2||dist2(v,a,b)<r2||
      cross(a,b,u)*cross(a,b,v)<0&&cross(u,v,a)*cross(u,v,b)<0)return false;
  }
  return true;
}
type Margin={margin:number;nx:number;nz:number;traffic:boolean};
function clearance(x:number,z:number,nearby?:Margin[]){
  let margin=Infinity,nx=0,nz=0,traffic=false;
  const inspect=(room:number,u:number,v:number,lane:boolean)=>{
    if(nearby&&room<3.8)nearby.push({margin:room,nx:u,nz:v,traffic:lane});
    if(room<margin){margin=room;nx=u;nz=v;traffic=lane;}
  };
  inspect(x-west,1,0,false);inspect(east-x,-1,0,false);
  inspect(z-north,0,1,false);inspect(south-z,0,-1,false);
  for(const {a,b,radius} of lanes){
    const t=tOnSegment(x,z,a,b);
    const dx=x-a.x-(b.x-a.x)*t,dz=z-a.z-(b.z-a.z)*t;
    const d=Math.hypot(dx,dz);
    inspect(d-radius,dx/(d||1),dz/(d||1),true);
  }
  return {margin,nx,nz,traffic};
}
export function waterMargin(x:number,z:number){return clearance(x,z);}

export type PilotInput={move:{x:number;y:number};run:boolean};
type Phase='tied'|'board'|'launch'|'free'|'brake'|'return'|'dock'|'moored'|'land';
const legSeconds=2.25;
const WARP=BERTH.z+6.4;
export class SkiffPilot {
  phase:Phase='tied';
  x=BERTH.x;z=BERTH.z;
  heading=heading;
  speed=0;turn=0;sway=0;
  stroke=0;effort=0;
  elapsed=0;time=0;
  distance=0;excursions=0;
  alert:'fleet'|'edge'|null=null;
  private path:Vec2[]=[GATE];
  private contacts:Margin[]=[];
  private crossingSeconds=legSeconds;
  private dockedAt=0;
  private change(phase:Phase){
    this.phase=phase;this.elapsed=0;this.alert=null;
  }
  get active(){return this.phase!=='tied';}
  get secured(){return this.phase==='board'||this.phase==='land'||this.phase==='moored'||this.phase==='tied';}
  get crossing(){return this.phase==='board'||this.phase==='land';}
  get progress(){
    const k=clamp(this.elapsed/this.crossingSeconds,0,1);
    return this.phase==='land'?1-k:this.phase==='board'?k:this.active?1:0;
  }
  get reach(){return this.secured?0:blend(clamp((this.z-WARP)/1.85,0,1));}
  get rampFold(){
    if(this.phase==='launch')return blend(clamp(this.elapsed/.82,0,1));
    // Disembarking may start the instant the warp is secured. The board
    // keeps moving until lowered, while the player approaches the lip.
    if(this.phase==='moored'||this.phase==='land')return 1-blend(clamp((this.time-this.dockedAt)/.57,0,1));
    return this.secured?0:1;
  }
  get waypoints():readonly Vec2[]{return this.path;}
  get rolling(){return this.phase==='free'||this.phase==='return'||this.phase==='brake';}

  board(approach=0){
    if(this.active)return false;
    this.crossingSeconds=legSeconds+clamp(approach,0,4)*.52;
    this.change('board');this.time=0;this.distance=0;this.path=[GATE];
    return true;
  }
  returnNow(){
    if(this.phase!=='free')return false;
    this.change('brake');return true;
  }
  resume(){
    if(this.phase!=='return')return false;
    this.change('free');return true;
  }
  land(){
    if(this.phase!=='moored')return false;
    this.crossingSeconds=legSeconds;this.change('land');return true;
  }

  // Keep only corners of the outbound route that are needed to avoid the
  // fleet. The manual safety margin is wider than a physics substep. Thus
  // even the previous sample is a guaranteed safe waypoint. No reset,
  // hidden teleport, or late pathfinding failure at the edge of the lake.
  private trail(before:Vec2){
    for(let i=0;i<this.path.length;i++){
      if(clear(this,this.path[i])){this.path.length=i+1;return;}
    }
    this.path.push(before);
  }
  private manual(input:PilotInput,dt:number){
    const steering=this.phase==='free'?clamp(input.move.x,-1,1):0;
    const thrust=this.phase==='free'?clamp(input.move.y,-1,1):0;
    const power=Math.abs(thrust)>.075?thrust:0;
    const rudder=Math.abs(steering)>.075?steering:0;
    const rate=(1.17-.138*Math.min(3.7,Math.abs(this.speed)))*rudder;
    this.turn=near(this.turn,rate,3.85,dt);
    this.heading=angle(this.heading+this.turn*dt);
    // Stroke impulses, linear skin drag, and quadratic wave drag. Pulling
    // against the motion brakes before the shaft drives the hull astern.
    const force=power*(power>0?(input.run?3.55:2.3):1.46);
    const stroke=1+.53*Math.sin(this.stroke);
    const brake=(force*this.speed<0||this.phase==='brake')?1.65:0;
    this.speed+=(force*stroke-this.speed*(.277+.179*Math.abs(this.speed)+brake))*dt;
    this.sway=near(this.sway,-.26*this.speed*this.turn,3.2,dt);
    const sx=Math.sin(this.heading),cz=Math.cos(this.heading);
    let dx=(sx*this.speed+cz*this.sway)*dt,dz=(-cz*this.speed+sx*this.sway)*dt;
    const before={x:this.x,z:this.z};
    this.contacts.length=0;this.alert=null;
    const edge=clearance(this.x,this.z,this.contacts);
    // The side of a traffic lane can meet the boundary of the bay. Resolve
    // both in one step so a boat moving parallel to one can leave the other.
    for(const {margin,nx,nz,traffic} of this.contacts){
      const push=dx*nx+dz*nz;
      if(push>=-1e-6*dt)continue;
      this.alert=traffic?'fleet':'edge';
      const soften=1-blend(clamp((margin-.55)/2.3,0,1));
      if(!soften)continue;
      dx-=push*soften*nx;dz-=push*soften*nz;
      // Only the inward velocity loses energy. Resolve the contact normal
      // in the hull's frame, with drag per second independent of frame rate.
      const along=sx*nx-cz*nz,across=cz*nx+sx*nz;
      const into=this.speed*along+this.sway*across;
      if(into<0){
        const impulse=into*Math.expm1(-58*soften*dt);
        this.speed+=impulse*along;this.sway+=impulse*across;
      }
    }
    const room=waterMargin(this.x+dx,this.z+dz).margin;
    // A player who retakes the oars on an automatic shortcut can start
    // inside the extra manual buffer. Always allow motion away from it.
    if(room>.39||room>edge.margin){
      this.x+=dx;this.z+=dz;
      if(dx*dx+dz*dz>1e-12)this.trail(before);
    }else{
      // No feasible motion at a tight corner. Leave the rudder available
      // for a pivot and release both velocity components to allow backing.
      this.speed=0;this.sway=0;
    }
    if(this.phase==='brake'&&Math.hypot(this.speed,this.sway)<.11){
      this.speed=0;this.sway=0;this.change('return');
    }
    return Math.max(Math.abs(power),Math.abs(rudder)*.76);
  }

  private point(angleGoal:number,dt:number){
    const delta=angle(angleGoal-this.heading);
    const old=this.heading;
    this.heading=angle(this.heading+clamp(delta,-1.24*dt,1.24*dt));
    this.turn=near(this.turn,angle(this.heading-old)/dt,7.3,dt);
    return Math.abs(angle(angleGoal-this.heading));
  }
  private home(dt:number){
    const next=this.path[this.path.length-1];
    const d=distance(this,next);
    const error=d>.03?this.point(Math.atan2(next.x-this.x,this.z-next.z),dt):0;
    const aim=error>.71?0:Math.min(3.55,Math.sqrt(2*1.6*d));
    this.speed=maxStep(this.speed,aim,dt*(this.speed>aim?1.75:1.28));
    const step=Math.min(this.speed*dt,d);
    const k=d<1e-8?1:step/d;
    this.x+=(next.x-this.x)*k;
    this.z+=(next.z-this.z)*k;
    if(step>=d){
      this.speed=0;
      if(this.path.length>1)this.path.pop();
      else this.change('dock');
    }
    return Math.min(1,.39+this.speed*.18);
  }
  private channel(outward:boolean,dt:number){
    const dest=outward?GATE.z:BERTH.z;
    const d=Math.abs(dest-this.z);
    const want=heading+angle(Math.PI-heading)*blend(clamp((this.z-BERTH.z)/5,0,1));
    const error=this.point(want,dt);
    // Stern first on the way back, so a turn never sweeps over the jetty.
    const target=error>.15?0:Math.min(outward?2.17:1.85,Math.sqrt(2*1.12*d));
    this.speed=maxStep(this.speed,outward?target:-target,1.23*dt);
    const step=Math.min(Math.abs(this.speed)*dt,d);
    this.z+=outward?step:-step;
    if(step>=d){
      this.z=dest;this.speed=0;this.turn=0;this.sway=0;
      this.heading=outward?Math.PI:heading;
      this.change(outward?'free':'moored');
      if(!outward){this.dockedAt=this.time;this.excursions++;}
    }
    return .63;
  }
  tick(input:PilotInput,delta:number){
    if(!this.active||!Number.isFinite(delta)||delta<=0)return;
    // The game already caps real time. Keep motion stable when frames are
    // expensive and in debug builds that allow half-second deltas.
    const steps=Math.ceil(Math.min(.5,delta)*120),dt=Math.min(.5,delta)/steps;
    for(let i=0;i<steps;i++){
      if(!this.active)break;
      this.elapsed+=dt;this.time+=dt;
      const x=this.x,z=this.z;
      let desired=0;
      switch(this.phase){
        case 'board': if(this.elapsed>=this.crossingSeconds)this.change('launch');break;
        case 'launch': desired=this.channel(true,dt);break;
        case 'free':case 'brake':desired=this.manual(input,dt);break;
        case 'return': desired=this.home(dt);break;
        case 'dock': desired=this.channel(false,dt);break;
        case 'land': if(this.elapsed>=this.crossingSeconds)this.change('tied');break;
      }
      this.distance+=Math.hypot(this.x-x,this.z-z);
      this.effort=near(this.effort,desired,4.4,dt);
      const cadence=.37+.28*this.effort+.05*Math.abs(this.speed);
      this.stroke=(this.stroke+cadence*tau*dt)%tau;
    }
  }
}
