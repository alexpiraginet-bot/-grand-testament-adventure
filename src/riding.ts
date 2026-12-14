import {animalSweep} from './animal-space.ts';
import {supportIncline} from './fauna-steering.ts';
import type {FaunaAgent} from './fauna-simulation.ts';
import {ridingBody} from './riding-world.ts';
import {
  MOUNT_RULES as RULE,MountReservations,mountSupport,mountTraverse,prepareMount,
  type MountBarrier,type MountedState,type MountDismountPreview,type MountFailure,type MountPosition,type MountTarget,type MountWorld,
} from './mount-controller.ts';

export type RideSide=1|-1;
export type RideTransfer=MountDismountPreview&{
  phase:'mount'|'dismount';side:RideSide;heading:number;
  /** Walking destinations in order. Before mounting, from rider to position.
   * After dismounting, optionally one step farther out from position. */
  path:MountPosition[];
};
type RideFailure={ok:false;reason:MountFailure};
type Boarding={ok:true;state:MountedState;approach:RideTransfer}|RideFailure;
type Leaving=({ok:true}&RideTransfer)|RideFailure;
type Block='terrain'|'body'|'exit'|null;
type Direction={x:number;z:number};
type Options={paused?:boolean;reverse?:boolean};

export const RIDING={
  top:4,reverse:.85,accel:3.2,brake:4.8,turn:2.7,fastTurn:1.3,yawAccel:9,
  step:1/60,maxFrame:.25,dead:.08,reverseEnter:23*Math.PI/180,reverseLeave:40*Math.PI/180,
} as const;
const clamp=(v:number,lo=0,hi=1)=>Math.max(lo,Math.min(hi,v));
const angle=(a:number)=>Math.atan2(Math.sin(a),Math.cos(a));
const pos=(p:MountPosition):MountPosition=>({x:p.x,y:p.y,z:p.z});
const distance=(a:MountPosition,b:MountPosition)=>Math.hypot(a.x-b.x,a.y-b.y,a.z-b.z);
const MAX_WALK=2.9;
const extent=(s:MountedState)=>(s.halfLength??s.radius)-s.radius;
const sides:readonly RideSide[]=[1,-1];
const offsets=[0,-.22,.22] as const;
const front=[.22,0,-.22] as const,back=[-.22,0,.22] as const;

// A disc at the saddle and at both ends of the longitudinal segment.
// Sample the exact nose/tail too, between the eight compass directions.
function footing(s:MountedState,world:MountWorld){
  const p=mountSupport(world,s.x,s.z,s.radius);
  if(!p||Math.abs(p.y-s.y)>RULE.maxFootHeightError)return null;
  const dx=Math.sin(s.heading),dz=-Math.cos(s.heading),arm=extent(s),reach=arm+s.radius;
  let grade=0;
  for(const sign of sides){
    if(arm>0){
      const end=mountSupport(world,p.x+sign*dx*arm,p.z+sign*dz*arm,s.radius);
      if(!end||Math.abs(end.y-p.y)>arm*RULE.maxSlope+RULE.groundTolerance)return null;
    }
    const x=p.x+sign*dx*reach,z=p.z+sign*dz*reach,y=world.heightAt(x,z);
    if(!world.inside(x,z)||!Number.isFinite(y)||y<RULE.dryHeight||
      Math.abs(y-p.y)>reach*RULE.maxSlope+RULE.groundTolerance)return null;
    grade+=sign*(y-p.y)/(2*reach);
  }
  return {grade};
}

function body(world:MountWorld,a:MountedState,b:MountedState){
  return world.bodyClear({phase:'ride',animalId:a.animalId,from:pos(a),to:pos(b),
    height:a.height,radius:a.radius,halfLength:a.halfLength,fromHeading:a.heading,toHeading:b.heading})===true;
}

function atSide(s:MountedState,side:RideSide,forward:number,world:MountWorld,extra=0){
  const right=side*(s.radius+RULE.riderRadius+RULE.exitGap+extra),c=Math.cos(s.heading),n=Math.sin(s.heading);
  return mountSupport(world,s.x+c*right+n*forward,s.z+n*right-c*forward,RULE.riderRadius);
}

// The animal itself is ignored by the scene sweep. Do not let an avatar
// walk through its spine to a free patch on the other side. If wildlife
// already overlaps the player, allow a step out, never a deeper incursion.
function approach(s:MountedState,rider:MountPosition,side:RideSide,forward:number){
  const c=Math.cos(s.heading),n=Math.sin(s.heading);
  const x=((rider.x-s.x)*c+(rider.z-s.z)*n)*side,z=(rider.x-s.x)*n-(rider.z-s.z)*c;
  if(x<0)return false;
  const radius=s.radius+RULE.riderRadius;
  if(x>=radius)return true;
  const arm=extent(s),dx=radius+RULE.exitGap-x,dz=forward-z;
  const excess=z-clamp(z,-arm,arm);
  const t=clamp(-(x*dx+excess*dz)/(dx*dx+dz*dz));
  return Math.hypot(x+t*dx,Math.max(0,Math.abs(z+t*dz)-arm))>=Math.min(radius,Math.hypot(x,excess))-1e-7;
}

// Before the rider is on the saddle, use the same measured R8 footprint
// as walking past this animal. No other mount is assumed to have this rig.
function unmounted(s:MountedState,world:MountWorld){
  const scale=s.halfHeight/.70;
  if(scale<.8||scale>1.2)return null;
  const b=ridingBody(scale);
  if(Math.abs(s.radius-b.radius)>1e-6||!s.halfLength||
     Math.abs(s.halfLength-b.halfLength)>1e-6||Math.abs(s.height-b.mountedHeight)>1e-6)return null;
  const a:FaunaAgent={...s,id:s.animalId,kind:'donkey',scale,radius:.91*scale,
    homeX:s.x,homeZ:s.z,phase:0,seed:0,time:0,moving:false};
  supportIncline(a,world);
  return a;
}

const bends=[[Math.PI/4,.10],[Math.PI/5,0],[Math.PI/4,0],
  [Math.PI/5,.10],[Math.PI/3,.10],[Math.PI/4,.18]] as const;

// A square turn can be blocked by a wall, a person or a hen. Try a few
// rounded corners around the nose or tail. Every segment is on the ground
// and must clear the unmounted animal as well as the entire street.
function roundEnd(s:MountedState,world:MountWorld,rider:MountPosition,p:MountPosition,
    side:RideSide,z:number,clear:(a:MountPosition,b:MountPosition)=>boolean,lock?:RideTransfer){
  const arm=extent(s);
  if(Math.abs(z)<=arm)return null;
  const a=unmounted(s,world);
  if(!a)return null;
  const c=Math.cos(s.heading),n=Math.sin(s.heading);
  for(const [theta,extra] of bends){
    const r=s.radius+RULE.riderRadius+extra;
    const x=side*r*Math.sin(theta),f=Math.sign(z)*(arm+r*Math.cos(theta));
    const bx=s.x+c*x+n*f,bz=s.z+n*x-c*f;
    const back=Math.hypot(rider.x-bx,rider.z-bz),next=Math.hypot(p.x-bx,p.z-bz);
    if(back<.07||next<.07)continue;
    const trim=Math.min(.22,.35*back,.35*next);
    const foot=(q:MountPosition,k:number)=>mountSupport(world,bx+(q.x-bx)*k,bz+(q.z-bz)*k,RULE.riderRadius);
    // Prefer two smaller changes of direction. A single corner may fit
    // when the straight chord trimmed out of that corner is obstructed.
    for(const round of [true,false]){
      if(lock&&lock.path.length!==(round?3:2))continue;
      const stops=round?[foot(rider,trim/back),foot(p,trim/next),p]:[foot(p,0),p];
      let from=rider,total=0;
      const path:MountPosition[]=[];
      for(const q of stops){
        if(!q||lock&&!(distance(q,lock.path[path.length])<.001))break;
        total+=distance(from,q);
        if(total>MAX_WALK||!(animalSweep(a,from,q,RULE.riderRadius)>=.025)||!clear(from,q))break;
        path.push(pos(q));from=q;
      }
      if(path.length===stops.length)return path;
    }
  }
  return null;
}

function walkTo(s:MountedState,world:MountWorld,rider:MountPosition,p:MountPosition,side:RideSide,u:number,lock?:RideTransfer,curve=false){
  const clear=(from:MountPosition,to:MountPosition)=>
    mountTraverse(world,from,to,RULE.riderRadius,RULE.riderHeight,s.animalId,'mount');
  if(!curve&&(!lock||lock.path.length===1)&&distance(rider,p)<=MAX_WALK&&approach(s,rider,side,u)&&clear(rider,p))return [pos(p)];
  // When the animal faces the player, a diagonal shortcut would cross its
  // head. Move out to the flank first, then walk parallel to the spine.
  const x=side*((rider.x-s.x)*Math.cos(s.heading)+(rider.z-s.z)*Math.sin(s.heading));
  const z=(rider.x-s.x)*Math.sin(s.heading)-(rider.z-s.z)*Math.cos(s.heading);
  if(curve)return roundEnd(s,world,rider,p,side,z,clear,lock);
  if(x< -1e-6&&Math.abs(z)<extent(s)+s.radius+RULE.riderRadius)return null;
  const via=atSide(s,side,z,world);
  if(!via||distance(rider,via)+distance(via,p)>MAX_WALK||!clear(rider,via)||!clear(via,p))return null;
  return [via,pos(p)];
}

function transfer(s:MountedState,world:MountWorld,rider?:MountPosition,side?:RideSide,lock?:RideTransfer,walkOff=false):RideTransfer|null{
  const phase=rider?'mount':'dismount';
  const left=rider&&(rider.x-s.x)*Math.cos(s.heading)+(rider.z-s.z)*Math.sin(s.heading)<0;
  const order=left?[-1,1] as const:sides;
  // Exhaust the established approaches on both sides before a wider
  // search. Exits never use the approach planner.
  const curves=rider&&extent(s)>0&&(!lock||lock.path.length>1);
  const first=rider&&lock&&lock.path.length>2?1:0;
  const near=curves&&(rider.x-s.x)*Math.sin(s.heading)>(rider.z-s.z)*Math.cos(s.heading)?front:back;
  for(let pass=first;pass<=(curves?1:0);pass++)for(const sign of order)for(const u of pass?near:offsets){
    if(side!==undefined&&sign!==side)continue;
    const p=atSide(s,sign,u,world);
    if(!p||Math.abs(p.y-s.y)>.35||lock&&!(distance(lock.position,p)<.001))continue;
    // Full rider height while lifting/lowering. Walking only needs standing height.
    if(!mountTraverse(world,rider?p:s,rider?s:p,RULE.riderRadius,s.height,s.animalId,phase))continue;
    const path=rider?walkTo(s,world,rider,p,sign,u,lock,pass===1):[];
    if(!path)continue;
    if(!rider&&walkOff&&(!lock||lock.path.length)){
      const away=atSide(s,sign,u,world,.45);
      if(away&&mountTraverse(world,p,away,RULE.riderRadius,RULE.riderHeight,s.animalId,phase))path.push(away);
    }
    if(lock&&(lock.path.length!==path.length||path.some((q,i)=>!(distance(q,lock.path[i])<.001))))continue;
    return {position:p,from:pos(rider??s),animal:{...s},phase,side:sign,heading:angle(s.heading-sign*Math.PI/2),path};
  }
  return null;
}

/** Real-world XZ input. The owner animates the approach and the transfer,
 * then feeds update only while riding. Snapshots never alias simulation state. */
export class Riding {
  readonly speed:number;
  private mounted:MountedState|null=null;
  private reservations:MountReservations;
  private owner=Symbol('riding');
  private velocity=0;
  private yaw=0;
  private reversing=false;
  private obstruction:Block=null;
  private contactBearing:number|null=null;
  private backingOut:{bearing:number;remaining:number}|null=null;
  private turnAssist:{bearing:number;remaining:number}|null=null;

  constructor(options:{walkSpeed:number;reservations?:MountReservations;maxSpeed?:number}){
    const {walkSpeed,maxSpeed=RIDING.top}=options;
    if(!Number.isFinite(walkSpeed)||walkSpeed<=0||walkSpeed>10||!Number.isFinite(maxSpeed)||maxSpeed<=0)
      throw Error('Invalid riding speed');
    this.speed=Math.min(RIDING.top,walkSpeed*RULE.speedMultiplier,maxSpeed);
    this.reservations=options.reservations??new MountReservations();
  }
  get state():MountedState|null{return this.mounted?{...this.mounted}:null;}
  isReserved(id:string){return this.reservations.isReserved(id);}
  private get stopped(){return this.velocity===0&&this.yaw===0;}
  diagnostics(){
    return {reverse:this.velocity<0,signedSpeed:this.velocity,turnRate:this.yaw,blocked:!!this.obstruction,
      reason:this.obstruction,canStop:!!this.mounted&&this.stopped};
  }

  private check(target:MountTarget,rider:MountPosition,world:MountWorld,side?:RideSide):Boarding{
    if(this.mounted)return{ok:false,reason:'already-mounted'};
    const candidate=prepareMount(target,rider,this.reservations);
    if(!candidate.ok)return candidate;
    const s=candidate.state;
    // The simulation stores headings on either side of a full revolution.
    // Keep the same branch for interpolation, including the first frame.
    s.heading=target.heading;
    if(!footing(s,world)||!body(world,s,s))return{ok:false,reason:'unsafe-body'};
    const spot=transfer(s,world,rider,side);
    if(!spot)return{ok:false,reason:'unsafe-approach'};
    if(!transfer(s,world))return{ok:false,reason:'no-safe-exit'};
    return {ok:true,state:s,approach:spot};
  }
  previewMount(target:MountTarget,rider:MountPosition,world:MountWorld,side?:RideSide):RideTransfer|null{
    const result=this.check(target,rider,world,side);
    return result.ok?result.approach:null;
  }
  tryMount(target:MountTarget,rider:MountPosition,world:MountWorld,side?:RideSide):Boarding{
    const result=this.check(target,rider,world,side);
    if(!result.ok)return result;
    if(!this.reservations.claim(result.state.animalId,this.owner))return{ok:false,reason:'reserved'};
    this.mounted={...result.state};
    return result;
  }
  previewDismount(world:MountWorld,side?:RideSide):RideTransfer|null{
    const s=this.mounted;
    return s&&this.stopped&&footing(s,world)&&body(world,s,s)?transfer(s,world,undefined,side,undefined,true):null;
  }

  /** During the animation, check the exact same foothold and approach.
   * A new obstacle must never switch sides or advance to a different offset. */
  validTransfer(spot:RideTransfer,world:MountWorld){
    const s=this.mounted;
    if(!s||!this.stopped||spot.animal.animalId!==s.animalId||!(distance(spot.animal,s)<.001)||
      !(Math.abs(angle(spot.animal.heading-s.heading))<.001)||!footing(s,world)||!body(world,s,s))return false;
    const rider=spot.phase==='mount'?spot.from:undefined;
    if(!rider&&!(distance(spot.from,s)<.001))return false;
    const route=transfer(s,world,rider,spot.side,spot,true);
    return !!route&&Math.abs(angle(route.heading-spot.heading))<.001;
  }
  tryDismount(world:MountWorld,choice?:RideSide|RideTransfer):Leaving{
    if(!this.mounted)return{ok:false,reason:'not-mounted'};
    const spot=typeof choice==='object'?
      choice.phase==='dismount'&&this.validTransfer(choice,world)?choice:null:this.previewDismount(world,choice);
    if(!spot)return{ok:false,reason:'no-safe-exit'};
    this.release();
    return{ok:true,...spot};
  }
  release(){
    if(this.mounted)this.reservations.release(this.mounted.animalId,this.owner);
    this.mounted=null;
    this.velocity=this.yaw=0;
    this.clearSteering();
  }
  reset(){this.release();}

  private clearSteering(){
    this.contactBearing=null;
    this.backingOut=this.turnAssist=null;
    this.reversing=false;this.obstruction=null;
  }

  // Try a small physical arc. The world sweeps the whole oriented capsule,
  // including pure turns, from the last accepted pose to this candidate.
  private arc(s:MountedState,turn:number,travel:number,world:MountWorld,gap?:number):Block{
    const a=s.heading+turn*.5,x=s.x+Math.sin(a)*travel,z=s.z-Math.cos(a)*travel;
    const y=world.heightAt(x,z);
    const next={...s,x,y,z,heading:s.heading+turn};
    if(Math.abs(y-s.y)>Math.abs(travel)*RULE.maxSlope+RULE.groundTolerance||!footing(next,world))return 'terrain';
    // Keep two centimetres to start the next turn without the extra
    // swept radius pinning the animal. Already closer? Always allow a
    // separating step, subject to the unchanged full sweep and side exit.
    if(travel>=0&&gap!==undefined&&gap<.14&&(world.barrier?.({...next})?.gap??Infinity)<Math.min(.02,gap)-1e-7)return 'body';
    if(!body(world,s,next))return 'body';
    // Keep an exit along the route. If both flanks were already obstructed
    // by a moving crowd, retain the option to back out along a clear path.
    if(!transfer(next,world)&&(travel>0||transfer(s,world)))return 'exit';
    s.x=x;s.z=z;s.y=y;s.heading=next.heading;
    return null;
  }

  // A turn in a notch may need the forefeet to step back first. Look
  // only for enough room to begin the requested turn. This does not move
  // the animal or authorise a future step. Each step still uses arc().
  private turnRoom(s:MountedState,delta:number,world:MountWorld){
    const turn=clamp(delta,-.62,.62),n=Math.sin(s.heading),c=Math.cos(s.heading);
    let prior=s,partial=0,opening=0;
    for(const d of [.22,.46,.78,1.10,1.42,1.74]){
      const x=s.x-n*d,z=s.z+c*d,y=world.heightAt(x,z);
      const at={...s,x,y,z,speed:0};
      if(!footing(at,world)||!body(world,prior,at))break;
      prior=at;
      const next={...at};
      if(!this.arc(next,turn,0,world)&&(world.barrier?.({...next})?.gap??1)>=.035)return d;
      if(!partial&&d>=.46&&!this.arc({...at},turn*.45,0,world))partial=d;
      if(!opening&&d>=.46&&!this.arc({...at},-turn,0,world))opening=d;
    }
    return partial||opening;
  }

  // Keep the spine aligned with a wall on a glancing approach. Never
  // steer into a wall more sharply than requested. A square impact has
  // no preferred side. This changes the desired yaw, not the position.
  private tangent(bearing:number,wall:MountBarrier){
    const dx=Math.sin(bearing),dz=-Math.cos(bearing);
    const into=-(dx*wall.x+dz*wall.z),along=dz*wall.x-dx*wall.z;
    if(into<=0||Math.abs(along)<=.30)return bearing;
    const k=clamp(.07-wall.gap,-Math.min(.12,into/Math.abs(along)),.10),sign=Math.sign(along);
    return Math.atan2(-sign*wall.z+k*wall.x,-sign*wall.x-k*wall.z);
  }

  private step(s:MountedState,h:number,input:Direction,world:MountWorld,reverse?:boolean){
    const support=footing(s,world);
    if(!support){
      this.obstruction='terrain';this.yaw=this.velocity=s.speed=0;
      return;
    }
    const m=Math.hypot(input.x,input.z),engaged=m>RIDING.dead;
    const power=engaged?clamp((m-RIDING.dead)/(1-RIDING.dead)):reverse?1:0;
    const bearing=engaged?Math.atan2(input.x,-input.z):s.heading;
    const steer=angle(bearing-s.heading),wall=world.barrier?.({...s});
    if(!engaged||!wall)this.contactBearing=null;
    else if(this.contactBearing===null&&this.velocity>.10)this.contactBearing=bearing;

    // One manoeuvre per directional press. Release or steer elsewhere
    // to cancel it. The last few centimetres are covered under braking.
    if(!engaged||this.turnAssist&&Math.abs(angle(this.turnAssist.bearing-bearing))>.46)this.turnAssist=null;
    const assist=this.turnAssist,stop=Math.max(0,-this.velocity)**2/(2*RIDING.brake);
    if(assist&&assist.remaining<=stop+.001)assist.remaining=0;
    const turningBack=!!assist&&assist.remaining>0;

    // S is camera-relative. Next to a wall, pulling towards the rear
    // should not ask for a U-turn. Back straight for the first half metre:
    // the obstacle nearest the nose can swap with one near the haunches.
    const behind=Math.PI-Math.abs(steer);
    if(!engaged||reverse===false||behind>=1.44)this.backingOut=null;
    else if(!this.backingOut&&(wall||this.obstruction))this.backingOut={bearing,remaining:.56};
    const exit=this.backingOut;
    if(exit&&Math.abs(angle(exit.bearing-bearing))>.46)exit.remaining=0;
    const backing=turningBack||(reverse??(!!exit||engaged&&behind<(this.reversing?RIDING.reverseLeave:RIDING.reverseEnter)));
    this.reversing=backing&&this.velocity<=.4;
    const straight=turningBack||exit&&exit.remaining>0;
    const desired=straight?s.heading+Math.PI:engaged&&wall?this.tangent(bearing,wall):bearing;
    const delta=engaged?angle(desired-s.heading+(backing?Math.PI:0)):0;
    const rate=RIDING.turn-(RIDING.turn-RIDING.fastTurn)*clamp(s.speed/RIDING.top);
    const goal=Math.sign(delta)*Math.min(rate,Math.sqrt(2*RIDING.yawAccel*Math.abs(delta)));
    const change=h*RIDING.yawAccel;
    let yaw=clamp(this.yaw+clamp(goal-this.yaw,-change,change),-rate,rate);
    let turn=h*(this.yaw+yaw)/2;
    if(engaged&&turn*delta>=0&&Math.abs(turn)>=Math.abs(delta)){turn=delta;yaw=0;}

    // Cap pace independently for direction error, actual curve and slope.
    // Uphill effort is higher, descending also requires shorter steps.
    const grade=backing?-support.grade:support.grade;
    const slope=clamp(1-Math.abs(grade)*(grade>0?1.22:.82),.46,1);
    const error=Math.abs(delta)*1.32;
    const curve=error>=Math.PI/2?0:Math.min(Math.cos(error),1-.50*Math.abs(yaw)/rate);
    const limit=backing?-Math.min(RIDING.reverse,this.speed):this.speed;
    const throttle=turningBack||exit?clamp(power/.4):power;
    const requested=limit*throttle*curve*slope;
    const target=requested*this.velocity<0?0:requested;
    const accel=Math.abs(target)<s.speed?RIDING.brake:backing?1.65:RIDING.accel;
    const dv=clamp(target-this.velocity,-accel*h,accel*h),velocity=this.velocity+dv;
    // Integrate the acceleration triangle, then coast for any time left.
    const travel=velocity*h-.5*dv*Math.abs(dv)/accel;
    this.obstruction=null;
    if(Math.abs(travel)+Math.abs(turn)>1e-12){
      const blocked=this.arc(s,turn,travel,world,wall?.gap);
      if(turningBack)assist.remaining=blocked?0:assist.remaining+travel;
      if(exit&&travel<0)exit.remaining=Math.max(0,exit.remaining+travel);
      if(blocked){
        // A glance along a wall can still turn on the spot. If the nose
        // cannot swing out, try a slow straight step, never a lateral slide.
        const pivot=Math.abs(turn)>1e-8&&Math.abs(travel)>1e-8&&!this.arc(s,turn,0,world,wall?.gap);
        const creep=clamp(travel,-.65*h,.65*h);
        const along=!pivot&&Math.abs(turn)>1e-8&&Math.abs(creep)>1e-8&&(Math.abs(delta)<.7||backing&&this.backingOut)&&
          !this.arc(s,0,creep,world,wall?.gap);
        this.obstruction=blocked;
        this.yaw=pivot?yaw:0;this.velocity=along?creep/h:0;
        s.speed=Math.abs(this.velocity);
        // A rider changing direction may need room to pivot. Merely
        // holding forward as the tangent curves must never trigger this.
        if(!this.turnAssist&&wall&&this.stopped&&!backing&&Math.abs(steer)>.55&&
          (this.contactBearing===null||Math.abs(angle(bearing-this.contactBearing))>.5)){
          this.turnAssist={bearing,remaining:this.turnRoom(s,steer,world)};
        }
        return;
      }
    }
    this.velocity=velocity;this.yaw=yaw;
    s.speed=Math.abs(velocity);
  }

  /** Supply a direction in world coordinates, after camera conversion.
   * Reverse is automatic behind the saddle. Pass false to turn around
   * instead, or true for a dedicated reverse control even without a stick. */
  update(dt:number,input:Direction,world:MountWorld,options:Options={}):MountedState|null{
    const s=this.mounted;
    if(!s)return null;
    if(options.paused||!(dt>0)||dt>RIDING.maxFrame||!Number.isFinite(input.x+input.z))return this.state;
    if(this.stopped&&!options.reverse&&Math.hypot(input.x,input.z)<=RIDING.dead){
      this.clearSteering();
      return this.state;
    }
    const maxStep=Math.min(RIDING.step,RULE.sample/(this.speed+RIDING.turn*extent(s)));
    const steps=Math.ceil(dt/maxStep);
    for(let i=0;i<steps;i++){
      this.step(s,dt/steps,input,world,options.reverse);
      if(this.obstruction&&this.stopped)break;
    }
    return this.state;
  }
}
