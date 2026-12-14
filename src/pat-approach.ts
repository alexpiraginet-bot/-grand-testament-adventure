import type {FaunaAgent} from './fauna-simulation.ts';
import type {Vec2} from './missions.ts';
import type {Drive,Walker} from './traversal.ts';
import {animalGap,animalSweep} from './animal-space.ts';

type Clear=(p:Vec2,q:Vec2)=>boolean;
type Side=1|-1;
type Target=Pick<FaunaAgent,'x'|'z'|'heading'|'scale'|'incline'>;
export type Approach={
  path:Vec2[];heading:number;
  phase:'walking'|'turning'|'arrived'|'blocked';
  index:number;last:Vec2;pace:number;dt:number;
  braking:boolean;elapsed:number;stalled:number;
};

export type PatPlan=Approach&{animal:FaunaAgent;side:Side};
type Sweep=(p:Vec2,q:Vec2,tracking?:boolean)=>boolean;

export function startApproach(path:Vec2[],heading:number):Approach{
  return {path,heading,phase:'walking',index:1,last:{...path[0]},pace:0,
    dt:0,braking:true,elapsed:0,stalled:0};
}

const stop:Drive=Object.freeze({x:0,z:0,run:false,jump:false});
const distance=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
const angle=(a:number)=>Math.atan2(Math.sin(a),Math.cos(a));
const TOLERANCE=.0006,TURN=.001;
const reach=(a:FaunaAgent,p:Vec2)=>a.kind==='donkey'&&a.scale>0&&Number.isFinite(a.scale+a.heading)&&distance(a,p)<=2.5;

function point(a:Target,x:number,z:number){
  const c=Math.cos(a.heading),s=Math.sin(a.heading);
  return {x:a.x+c*x-s*z,z:a.z+s*x+c*z};
}

/** World metres. The shoulder opposite the rump meets the base of the neck.
 * Keep the player's arm length constant as the animal changes size. */
export function patAnchor(a:Target,side:Side){
  // Pitch and roll project the neck away from the feet. Follow that
  // contact height, then check the resulting position against the hooves.
  const {pitch,roll}=a.incline??{pitch:0,roll:0};
  const height=.98*Math.cos(roll)+(side<0?-.06:.13)*Math.sin(roll);
  const x=side*(.408+.24*a.scale)-.98*a.scale*Math.sin(roll);
  const z=a.scale*(-.31*Math.cos(pitch)+height*Math.sin(pitch));
  const base=point(a,x,z);
  // The hooves can lie uphill of the neck. Keep the hand in reach:
  // only use the measured 2 cm of lateral slack, never shrink the body.
  const body={x:a.x,z:a.z,heading:a.heading,scale:a.scale,incline:a.incline,kind:'donkey' as const};
  const extra=roll||pitch?Math.max(0,Math.min(.02,(.012-animalGap(body,base))*1.1)):0;
  return {...(extra?point(a,x+side*extra,z):base),heading:a.heading-side*Math.PI/2};
}

// Allow up to a centimetre for the line and the corner-cutting tests.
// Following an already checked leg can use 2 mm of that reserve to absorb
// inertia. Never relax the actual body or any external collision test.
function open(a:FaunaAgent,p:Vec2,q:Vec2,clear:Clear,tracking=false){
  if(p===q)return animalGap(a,p)>=-1e-7&&clear(p,p);
  const pad=Math.min(.01,animalGap(a,p),animalGap(a,q))*(tracking ? .8 : 1);
  return pad>=-1e-7&&animalSweep(a,p,q)>=pad-1e-7&&clear(p,q);
}

/** Search only when neither flank has a direct approach. Points are placed
 * around the actual oriented collision envelope, including its ground tilt.
 * Nothing is snapped to the samples. They are visibility candidates only. */
function around(p:Vec2,a:FaunaAgent,goals:Vec2[],clear:Clear,wide=false){
  const points=[p,...goals];
  for(let i=0;i<20;i++){
    const t=i*Math.PI/10,x=Math.sin(t),z=-Math.cos(t);
    let r=.44;
    for(let j=0;j<5;j++){
      const gap=animalGap(a,point(a,x*r,z*r));
      if(gap>=.092)break;
      r+=.1-gap;
    }
    const q=point(a,x*r,z*r);
    const free=clear(q,q);
    if(free)points.push(q);
    if(!free||wide){
      const radius=Math.min(2.3,r+(wide ? .79 : .4));
      const outer=point(a,x*radius,z*radius);
      if(clear(outer,outer))points.push(outer);
    }
  }
  const costs=points.map(()=>Infinity),parent=points.map(()=>-1),closed=new Set<number>();
  const heuristic=points.map(p=>Math.min(...goals.map(q=>distance(p,q))));
  costs[0]=0;
  while(true){
    let i=-1,best=wide?5:4.6;
    for(let k=0;k<points.length;k++){
      const score=costs[k]+heuristic[k];
      if(!closed.has(k)&&score<best){i=k;best=score;}
    }
    if(i===-1)return null;
    if(i>0&&i<=goals.length){
      const path:Vec2[]=[];
      for(;i!==-1;i=parent[i])path.push(points[i]);
      return path.reverse();
    }
    closed.add(i);
    for(let k=1;k<points.length;k++){
      if(closed.has(k))continue;
      const score=costs[i]+distance(points[i],points[k])+.04;
      if(score>=costs[k]||!open(a,points[i],points[k],clear))continue;
      parent[k]=i;costs[k]=score;
    }
  }
}

/** Reserve the chosen animal until the gesture ends. clear must sweep the
 * walking body over the dry world and other actors, excluding this donkey. */
export function patApproach(hero:Vec2,a:FaunaAgent,clear:Clear):PatPlan|null{
  if(!reach(a,hero)||animalGap(a,hero)<-1e-7||!clear(hero,hero))return null;
  const start={x:hero.x,z:hero.z},left=patAnchor(a,-1),right=patAnchor(a,1);
  const goals=[left,right].filter(q=>animalGap(a,q)>=0&&clear(q,q))
    .sort((p,q)=>distance(start,p)-distance(start,q));
  if(!goals.length)return null;
  const direct=goals.find(q=>open(a,start,q,clear));
  // A pot or bystander can isolate the near ring while a wider arc remains
  // free. Pay for the extra visibility checks only when the first search fails.
  const path=direct?[start,direct]:
    around(start,a,goals,clear)??around(start,a,goals,clear,true);
  if(!path)return null;
  const side=path.at(-1)===left?-1:1;
  return {...startApproach(path,(side===1?right:left).heading),side,animal:a};
}

// Look ahead into the next segment, shaving a corner only when the whole
// chord is passable from the actual feet. Keep the original path for QA.
function aim(plan:Approach,p:Vec2,free:Sweep){
  const {path}=plan;
  while(plan.index+1<path.length){
    const b=path[plan.index],c=path[plan.index+1],d=distance(p,b);
    const dx=c.x-b.x,dz=c.z-b.z,span=distance(b,c)||1;
    const along=Math.max(0,((p.x-b.x)*dx+(p.z-b.z)*dz)/span);
    if(d>.36&&along<=0)break;
    if((d<.095||along>0)&&free(p,c)){
      plan.index++;continue;
    }
    const cross=Math.sqrt(Math.max(0,d*d-along*along));
    const t=Math.min(1,(Math.max(0,.36-cross)+along)/span);
    const q={x:b.x+dx*t,z:b.z+dz*t};
    if(free(p,q))return q;
    // A sharp corner near the muzzle may hide the full look-ahead.
    // Shorten just the visible arc, avoiding a repeated turn back to b.
    if(!free(p,b,true))return null;
    let lo=0,hi=t;
    for(let j=0;j<5;j++){
      const mid=(lo+hi)/2;
      if(free(p,{x:b.x+dx*mid,z:b.z+dz*mid}))lo=mid;
      else hi=mid;
    }
    const lead={x:b.x+dx*lo,z:b.z+dz*lo};
    if(distance(p,lead)<.005&&free(p,c,true)){
      plan.index++;return c;
    }
    return lead;
  }
  const q=path[plan.index];
  return free(p,q,true)?q:null;
}

/** Feed this into Traversal once per frame. Zero walkSpeed with an explicit
 * direction asks Traversal to turn in place without setting position, heading
 * or velocity here. A null drive is terminal: inspect plan.phase. */
export function patStep(plan:PatPlan,hero:Walker,dt:number,clear:Clear):Drive|null{
  const a=plan.animal;
  return approachStep(plan,hero,dt,(p,q,tracking)=>open(a,p,q,clear,tracking),
    ()=>patApproach(hero.pos,a,clear),()=>{
      const anchor=patAnchor(a,plan.side);
      return reach(a,hero.pos)&&distance(anchor,plan.path.at(-1)!)<=TOLERANCE&&
        Math.abs(angle(anchor.heading-plan.heading))<=TURN;
    });
}

/** Shared dry-foot controller. Each interaction supplies its own swept
 * clearance, replanning after braking, and check for a stale destination. */
export function approachStep<T extends Approach>(plan:T,hero:Walker,dt:number,free:Sweep,
    replan:()=>T|null,valid:()=>boolean):Drive|null{
  if(plan.phase==='arrived'||plan.phase==='blocked')return null;
  if(!(dt>0)||!Number.isFinite(dt))return stop;
  const p=hero.pos,goal=plan.path.at(-1)!,h=Math.min(dt,.25);
  const blocked=()=>{plan.phase='blocked';return null;};
  plan.elapsed+=h;
  if(plan.elapsed>8||!Number.isFinite(hero.heading)||!valid()||!free(goal,goal))return blocked();
  const moved=distance(p,plan.last);
  plan.last.x=p.x;plan.last.z=p.z;
  if(plan.braking){
    // An action can be requested in mid-stride. Let the normal controller
    // finish braking and re-evaluate from its actual resting location.
    if(plan.dt===0||moved>.0001){plan.dt=h;return stop;}
    if(distance(p,plan.path[0])>TOLERANCE){
      const next=replan();
      if(!next)return blocked();
      Object.assign(plan,next,{elapsed:plan.elapsed});
    }
    plan.braking=false;
  }
  plan.stalled=plan.pace>.03&&moved<plan.dt*plan.pace*.15?plan.stalled+plan.dt:0;
  if(plan.stalled>.40)return blocked();
  const speed=Math.max(plan.pace,plan.dt?moved/plan.dt:0);
  plan.dt=h;
  const finish=distance(p,plan.path.at(-1)!)<=TOLERANCE;
  const target=finish?p:aim(plan,p,free);
  if(!target||(!finish&&distance(p,target)<TOLERANCE))return blocked();
  plan.phase=finish?'turning':'walking';
  const yaw=finish?plan.heading:Math.atan2(target.x-p.x,p.z-target.z);
  const turn=angle(yaw-hero.heading);
  if(finish&&Math.abs(turn)<=TURN&&plan.pace===0&&moved<.0001){
    if(!free(p,plan.path.at(-1)!))return blocked();
    plan.phase='arrived';return null;
  }
  // Invert the dry-ground exponential steering gain and cap the visible
  // angular rate. Slow at short corners, brake before the final pivot.
  const limit=4.6*h/(1-Math.exp(-15.5*h));
  const heading=hero.heading+Math.max(-limit,Math.min(limit,turn));
  const d=distance(p,target);
  let pace=Math.min(1.38,plan.pace+4.4*h,Math.sqrt(7.6*d),d/h);
  // On a short frame the feet can still be faster than the latest command.
  // Leave enough room to stop using Traversal's 24 m/s² walking acceleration.
  const reserve=Math.max(speed,pace)**2/48;
  const x=Math.sin(heading),z=-Math.cos(heading);
  if(Math.abs(turn)>limit){
    // Follow a bend at a reduced pace when the actual turning arc is clear.
    // Stand still to turn around, or to pivot into a tight final position.
    pace=plan.pace&&d>.08&&Math.abs(turn)<1.25?Math.min(pace,Math.max(.36,speed-h*4.5)):0;
    const ahead=pace*h+reserve;
    if(pace&&!free(p,{x:p.x+x*ahead,z:p.z+z*ahead}))pace=0;
  }
  plan.pace=finish?0:Math.min(pace,Math.max(0,(d-reserve)*.99/h));
  return {x,z,walkSpeed:plan.pace,run:false,jump:false};
}
