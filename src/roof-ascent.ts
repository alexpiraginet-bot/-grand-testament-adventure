import {END_FORWARD,HAND_POST,PARAPET,RAIL_HALF,RUNG_RADIUS,START_BACK,rung,type RoofLadder,type RoofPoint} from './roof-access.ts';
import {BODY_STEP,type VillagePhysics} from './village-physics.ts';

/** World-space contact. Hands target the centre of the wood, feet the ground
 * under the ball of the foot. weight is IK influence. hold is the loaded
 * fraction of the grasp / foot plant, independent of influence during swing. */
export type RoofContact=RoofPoint&{weight:number;hold:number;bar?:number};
export type RoofGrip=RoofContact&{post:number}; // 1 on vertical post, 0 on rung
export type RoofPose=RoofPoint&{
  // Origin of the player's physics body, in metres. heading is player.heading
  // (root.rotation.y = -heading). Ladder forward = dx,dz. Right = -dz,dx.
  heading:number;dx:number;dz:number;
  handL:RoofGrip;handR:RoofGrip;footL:RoofContact;footR:RoofContact;
  blend:number; // 0..1 overlay strength, also applied to the contacts by the rig
  rung:number; // fractional ascent from 0 to count
  lean:number; // radians of forward inclination
  sway:number; // lateral hip shift in metres, positive to the right
};

const REACH=.69,STEP=.46,CROSS=.65,STAND=.34;
const clamp=(v:number)=>Math.max(0,Math.min(1,v));
const ease=(v:number)=>{v=clamp(v);return v*v*(3-2*v);};
const mix=(a:number,b:number,u:number)=>a+(b-a)*u;
const ramp=(t:number,a:number,b:number)=>ease((t-a)/(b-a));
const weight=(s:number)=>1-ramp(s,0,.14)*ramp(1-s,0,.14);
const arc=(s:number)=>Math.sin(Math.PI*clamp(s))**2;

export function roofDuration(l:RoofLadder){
  return REACH+l.count*STEP+3*CROSS+STAND;
}

/** Positive along means toward the roof. The player faces local -Z. */
function point(l:RoofLadder,along:number,y:number,right=0):RoofPoint{
  return {x:l.x+along*l.dx-right*l.dz,y,z:l.z+along*l.dz+right*l.dx};
}

function tread(l:RoofLadder,i:number){
  if(i<=0)return {d:-START_BACK+.126,y:l.start.y,bar:0};
  if(i<=l.count)return {d:l.run*i/l.count,y:rung(l,i).y+RUNG_RADIUS,bar:1};
  if(i===l.count+1)return {d:l.run+.295,y:rung(l,l.count).y+RUNG_RADIUS,bar:0};
  return {d:l.run+(i===l.count+2?.794:END_FORWARD+.126),y:l.end.y,bar:0};
}

function foot(l:RoofLadder,p:number,sign:number):RoofContact{
  // The left foot takes odd rungs. Each foot passes the intervening rung
  // with its toes drawn outwards, then lands and stays fixed for one step.
  const last=l.count+3,n=Math.min(last,Math.floor(p)+1);
  const i=n-(sign===(n%2?-1:1)?0:1);
  const a=tread(l,i-2),b=tread(l,i);
  const s=clamp((p-i+1-.035)/.92),u=ease(s);
  let d=mix(a.d,b.d,u),y=mix(a.y,b.y,u);
  if(i<=l.count){
    d-=(i>2?.182:.074)*arc(s);
    y+=.043*arc(s)+.026*arc((s-.66)/.34);
  }else if(i===l.count+1){
    // Lift clear of the last rung before passing over the stone.
    d=mix(a.d,b.d,ramp(s,.37,.97))-.145*arc(s/.76);
    y=mix(a.y,b.y,ramp(s,0,.58))+.139*arc(s);
  }else{
    d=mix(a.d,b.d,ramp(s,0,.878));
    y=mix(a.y,b.y,ramp(s,.59,1))+.13*arc(s);
  }
  return {...point(l,d,y,.119*sign),bar:mix(a.bar,b.bar,u),weight:1,hold:weight(s)};
}

function grip(l:RoofLadder,i:number){
  const j=Math.min(i,l.count),post=Number(i>l.count);
  return {d:l.run*j/l.count,y:rung(l,j).y+(i-j>=3?HAND_POST-.06:(i-j)*l.step),
    side:post?RAIL_HALF:.198,post};
}

function hand(l:RoofLadder,p:number,k:number,reach:number,sign:number):RoofGrip{
  // Hands move between footfalls, with the contralateral arm leading.
  const first=sign>0?3:4;
  const i=first+2*Math.max(0,Math.floor((p-first+2.5)/2));
  const a=grip(l,Math.max(4,i)),b=grip(l,i+2);
  const s=clamp((p-i+2.5)/.8),u=ease(s),skip=a.y===b.y;
  const active=sign>0?ramp(reach,.28,.95):ramp(reach,.1,.84);
  // Open the grasp, draw the fingers off the wood towards the chest,
  // then give the free arm back to the walk. Release one post at a time.
  const leave=k-(sign===(l.count%2?1:-1)?.38:.77);
  const release=ramp(leave,.04,.38);
  const d=mix(a.d,b.d,u)-(skip?0:.122*arc(s))-.11*release;
  const side=mix(a.side,b.side,u)-.105*release;
  return {...point(l,d,mix(a.y,b.y,u),side*sign),post:mix(a.post,b.post,u),
    weight:active*(1-ramp(leave,.23,.77)),
    hold:active*(1-ramp(leave,0,.11))*(skip?1:weight(s))};
}

/** The same physical path is played backwards on descent. All phases are
 * evaluated in seconds so replay and inversion never restart a limb cycle. */
export function sampleRoofAscent(l:RoofLadder,time:number):RoofPose{
  const t=Math.max(0,Math.min(time,roofDuration(l)));
  const reach=clamp(t/REACH),crossing=REACH+l.count*STEP;
  const k=Math.max(0,(t-crossing)/CROSS);
  // Slow briefly on each change of support. The oscillation affects the
  // whole cycle, preserving planted hands and feet even at a low frame rate.
  const stride=Math.max(0,(t-REACH)/STEP);
  const p=t<crossing?stride-.016*Math.sin(2*Math.PI*stride):l.count+Math.min(3,k);
  const blend=ease(reach)*(1-ramp(t,crossing+3*CROSS,roofDuration(l)));
  // The pelvis follows the lower support, slightly smoothing the load
  // transfer as the first foot leaves the ground and the last foot plants.
  const low=p-1;
  // Ease to a stop on the last rung before any part of the body disc
  // reaches the parapet. The incoming tangent matches the climbing rate.
  const s=clamp(k/.72),v=.72*CROSS/STEP*(1-.032*Math.PI);
  const q=k>0?l.count-1+ease(s)+v*s*(1-s)**2:
    low<.31?.31*clamp((low+.31)/.62)**2:low;
  const d=q*l.run/l.count+mix(-START_BACK,-.295,ease(reach))+
    .12*ramp(k,0,1)+(END_FORWARD+.175)*ramp(k,.6,2.7);
  const rise=l.start.y+q*l.step+(l.y+RUNG_RADIUS-l.start.y)*ease(q);
  const y=mix(rise,l.end.y,ramp(k,2.20,2.94));
  return {...point(l,d,y),heading:Math.atan2(l.dx,-l.dz),dx:l.dx,dz:l.dz,
    handL:hand(l,p,k,reach,-1),handR:hand(l,p,k,reach,1),
    footL:foot(l,p,-1),footR:foot(l,p,1),blend,rung:q,
    lean:.37*(1-ramp(k,.42,2.47)),sway:.036*Math.sin(Math.PI*p)};
}

type Physics=Pick<VillagePhysics,'moveBody'|'supportAt'>;
export type RoofChoice={ladder:RoofLadder;up:boolean;distance:number};
type Route=RoofChoice&{
  origin:RoofPoint;heading:number;turn:number;approach:number;drop:number;
};
type Trip=Route&{
  elapsed:number;aligned:boolean;direction:number;rate:number;pose:RoofPose;blocked:RoofPoint|null;
};

function position(trip:Route,elapsed:number):RoofPose{
  const {ladder,up,heading,turn,origin,approach,drop}=trip;
  const t=Math.max(0,elapsed-approach);
  const p=sampleRoofAscent(ladder,up?t:roofDuration(ladder)-t);
  p.heading=heading+turn;
  if(elapsed<approach){
    // Players standing on the cap must first step back inside, then down.
    const anchor=up?ladder.start:ladder.end;
    const u=ease(elapsed/(approach-drop));
    p.x=mix(origin.x,anchor.x,u);p.z=mix(origin.z,anchor.z,u);
    p.y=mix(origin.y,anchor.y,drop?ramp(elapsed,approach-drop,approach):u);
    p.heading=heading+turn*ease(elapsed/approach);
  }
  return p;
}

/** Owns only the route clock. The caller supplies live pedestrian clearance
 * (taking the level into account) and carries the body to each returned pose.
 * A 0 delta freezes both the climb and the approach, including a blocked exit.
 */
export class RoofAscent{
  private ladders:readonly RoofLadder[];
  private physics?:Physics;
  private clear:(p:RoofPoint)=>boolean;
  private trip:Trip|null=null;
  private totals={ascents:0,descents:0,reversals:0,returns:0};
  constructor(ladders:readonly RoofLadder[],physics?:Physics,clear:(p:RoofPoint)=>boolean=()=>true){
    this.ladders=ladders;this.physics=physics;this.clear=clear;
  }
  get active(){return !!this.trip;}
  get pose(){return this.trip?.pose??null;}
  get up(){return this.trip?this.trip.up===(this.trip.direction>0):false;}
  get ladder(){return this.trip?.ladder??null;}
  get approaching(){return !!this.trip&&!this.trip.aligned;}
  get waiting(){return !!this.trip?.blocked;}

  private open(a:RoofPoint,b:RoofPoint){
    const physics=this.physics;
    if(!physics)return true;
    const q=physics.moveBody(a,b.x-a.x,b.z-a.z,a.y,true);
    return Math.hypot(q.x-b.x,q.z-b.z)<.001;
  }

  private accessible(p:RoofPoint,l:RoofLadder,up:boolean,distance:number){
    const anchor=up?l.start:l.end;
    // Test the direct approach itself, not just the destination after
    // wall sliding. A side entrance through the ladder is never valid.
    if(!this.clear(p)||!this.clear(up?l.end:l.start))return false;
    const n=Math.max(1,Math.ceil(distance/.09));
    let a=p;
    for(let i=1;i<=n;i++){
      const u=i/n,x=mix(p.x,anchor.x,u),z=mix(p.z,anchor.z,u);
      const y=this.physics?.supportAt(x,z,a.y,true)??mix(p.y,anchor.y,u);
      if(Math.abs(a.y-y)>BODY_STEP)return false;
      const b={x,y,z};
      if(!this.clear(b)||!this.open(a,b))return false;
      a=b;
    }
    return Math.abs(a.y-anchor.y)<.02;
  }

  near(p:RoofPoint,id?:number):RoofChoice|null{
    if(this.active||!Number.isFinite(p.x+p.y+p.z))return null;
    let best:RoofChoice|null=null;
    for(const l of this.ladders){
      if(id!==undefined&&l.id!==id)continue;
      const up=Math.abs(p.y-l.start.y)<=.17;
      const anchor=up?l.start:l.end;
      if(!up&&Math.abs(p.y-l.end.y)>.07&&Math.abs(p.y-l.end.y-PARAPET)>.04)continue;
      const x=p.x-anchor.x,z=p.z-anchor.z;
      if(Math.abs(x)>1.08||Math.abs(z)>1.08)continue;
      const distance=Math.hypot(x,z),ahead=x*l.dx+z*l.dz;
      if(distance>1.08||best&&best.distance<=distance||Math.abs(z*l.dx-x*l.dz)>.88)continue;
      if(up?ahead>START_BACK-.32:ahead<.13-END_FORWARD)continue;
      if(this.accessible(p,l,up,distance))best={ladder:l,up,distance};
    }
    return best;
  }

  /** Revalidate on the action frame. Passing the displayed ladder id prevents
   * a newly blocked choice from silently substituting its neighbour. */
  start(p:RoofPoint,heading:number,id?:number){
    const choice=this.near(p,id);
    if(!choice||!Number.isFinite(heading))return false;
    const {ladder:l,up,distance}=choice;
    const angle=Math.atan2(l.dx,-l.dz)-heading;
    const turn=Math.atan2(Math.sin(angle),Math.cos(angle));
    const drop=!up&&p.y-l.end.y>.16?.34:0;
    const vertical=Math.abs(p.y-(up?l.start.y:l.end.y));
    const approach=Math.max(distance/1.47,Math.abs(turn)/4.33,drop?.18:vertical/.84)+drop;
    const route={...choice,origin:{x:p.x,y:p.y,z:p.z},heading,turn,approach,drop};
    this.trip={...route,elapsed:0,aligned:approach<1e-7,direction:1,rate:1,blocked:null,
      pose:position(route,0)};
    return true;
  }

  reverse(){
    if(!this.trip)return false;
    this.trip.direction*=-1;
    this.trip.blocked=null;
    this.totals.reversals++;
    return true;
  }
  /** For a cut / restore. Use reverse() for an in-world cancellation. */
  reset(){this.trip=null;}

  /** Returns the final, grounded pose on the same update that clears active. */
  update(dt:number):RoofPose|null{
    const a=this.trip;
    if(!a)return null;
    if(!(dt>0)||!Number.isFinite(dt))return a.pose;
    // Recheck the exact failed probe. Retrying with a shorter, accelerating
    // step would allow the body to creep forward while the path stays shut.
    if(a.blocked&&(!this.clear(a.blocked)||!a.aligned&&!this.open(a.pose,a.blocked)))return a.pose;
    const duration=roofDuration(a.ladder),end=duration+a.approach;
    const elapsed=Math.min(.25,dt),n=Math.ceil(elapsed*30),h=elapsed/n;
    for(let i=0;i<n;i++){
      // Integrate the triangular velocity change exactly. Inverting mid-step
      // brakes for a tenth of a second before retracing the same holds.
      const dv=a.direction-a.rate,r=Math.min(h,Math.abs(dv)*.1);
      const rate=a.rate+Math.sign(dv)*10*r;
      const move=(a.rate+rate)*.5*r+rate*(h-r);
      const start=a.aligned?a.approach:0;
      const t=Math.min(end,Math.max(start,a.elapsed+move));
      const p=position(a,t);
      const target=!a.aligned&&a.direction<0?a.origin:this.up?a.ladder.end:a.ladder.start;
      const landing=a.direction>0?end-t:t-start;
      // Wait while both feet can still take the load. Recheck the actual
      // body as well in case someone enters the lane behind the marker.
      const gate=this.up?3*CROSS+STAND+2*STEP:REACH+5*STEP;
      a.blocked=landing<gate&&!this.clear(target)?target:
        !this.clear(p)||!a.aligned&&!this.open(a.pose,p)?p:null;
      if(a.blocked){a.rate=0;break;}
      a.pose=p;a.elapsed=t;a.rate=rate;
      if(t>=a.approach)a.aligned=true;
      if(a.direction>0?t>=end:t<=start){
        if(a.direction<0)this.totals.returns++;
        else if(a.up)this.totals.ascents++;
        else this.totals.descents++;
        this.trip=null;
        break;
      }
    }
    return a.pose;
  }

  diagnostics(){
    const a=this.trip;
    const duration=a?roofDuration(a.ladder):0;
    const t=a?Math.max(0,a.elapsed-a.approach):0;
    return {active:!!a,up:this.up,waiting:this.waiting,approaching:this.approaching,
      id:a?.ladder.id??null,home:a?.ladder.home??null,rung:a?.pose.rung??0,
      progress:a?(a.up?t:duration-t)/duration:0,elapsed:a?.elapsed??0,
      duration:duration+(a?.approach??0),...this.totals};
  }
}
