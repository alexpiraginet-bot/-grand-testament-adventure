import {Vector3,Euler} from 'three/webgpu';
import {PIER_SITES} from './harbor-pier.ts';
import {BOATS,type boatPose} from './harbor-fleet.ts';
import {FREE_STATION} from './free-boat-rig.ts';
import {PIER_BOATS,type PierBoat} from './first-pier-channel.ts';
import {gates} from './first-pier-gates.ts';
import type {Vec2} from './missions.ts';
import type {Target} from './interactions.ts';

type Pose=ReturnType<typeof boatPose>;
type Body={pos:Vec2;heading:number};
type Mooring={
  state:(id:PierBoat)=>string;canBoard:(id:PierBoat)=>boolean;pose:(id:PierBoat)=>Pose;
  launch:(id:PierBoat)=>boolean;complete:(id:PierBoat)=>boolean;
};
export const pierNames=['Poente','Enseada','Madrugada'] as const;
const pier=PIER_SITES[0],ready=.72;
const clamp=(t:number)=>Math.max(0,Math.min(1,t));
const ease=(t:number)=>{const k=clamp(t);return k*k*(3-2*k);};
const angle=(x:number)=>Math.atan2(Math.sin(x),Math.cos(x));
const gap=(p:Vec2,q:Vec2)=>Math.hypot(q.x-p.x,q.z-p.z);
const facing=(a:Vec2,b:Vec2)=>Math.atan2(b.x-a.x,a.z-b.z);
export function firstPierSpot(id:PierBoat){
  return {x:pier.x+gates[id].side*.83,y:pier.top,z:gates[id].z};
}

// The first three supports sit on the pier, including the raised curb.
// The rest follow the actual floating hull. The bare boat has to go
// around the forward thwart before descending to the rower's duckboards.
export function firstPierSteps(id:PierBoat,pose:Pose){
  const {side,z,rail,v}=gates[id],rot=new Euler(pose.roll,pose.yaw,pose.pitch,'YXZ');
  const local=(x:number,y:number,q:number)=>new Vector3(x,y,q*v).multiplyScalar(BOATS[id].scale).applyEuler(rot).add(pose);
  const dock=(offset:number,y:number)=>new Vector3(pier.x+side*offset,pier.top+y,z);
  return [
    dock(.83,0),dock(1.08,.06),dock(1.45,.16),
    local(rail,id===1?.845:.812,1.07),local(rail,id===1?.68:.706,id===1?.449:.352),
    ...id===1?[local(.78,.592,.206),local(.148,.542,0),local(-.11,.344,0)]:[local(-.41,.435,.142)],
    local(FREE_STATION.x,FREE_STATION.y,FREE_STATION.z),
  ];
}

// Tied boats still heave and yaw. A stale action must never create a
// bridge to a boat that has already been taken away or anchored offshore.
function moored(id:PierBoat,q:Pose){
  return gap(q,BOATS[id])<.075&&Math.abs(angle(q.yaw-BOATS[id].rot))<.044&&
    Math.abs(q.y)<.19&&Math.abs(q.pitch)<.09&&Math.abs(q.roll)<.09;
}
type Trip={
  id:PierBoat;back:boolean;steps:Vector3[];times:number[];elapsed:number;duration:number;
  heading:number;position:Vector3;start:Vector3;blocked:boolean;returning:boolean;
};
function path(id:PierBoat,back:boolean,body:Body,q:Pose):Trip{
  const steps=firstPierSteps(id,q);
  const start=back?steps[0].clone():new Vector3(body.pos.x,pier.top,body.pos.z);
  let duration=ready;
  const times=[duration];
  for(let i=0;i<steps.length;i++){
    const a=i===0?start:steps[i-1],b=steps[i];
    duration+=Math.max(gap(a,b)/1.39,Math.abs(a.y-b.y)/.94);
    times.push(duration);
  }
  duration+=ready;
  return {id,back,steps,start,times,elapsed:back?duration:0,duration,heading:body.heading,
    position:(back?steps.at(-1)!:start).clone(),returning:false,blocked:false};
}

// Times run from shore to vessel in both directions. The dock end is
// fixed, but the other end of every moving span is resampled each tick.
function at(t:Trip,elapsed:number){
  const {steps,times,start}=t;
  if(elapsed<=ready)return start.clone();
  for(let i=0;i<steps.length;i++){
    if(elapsed>times[i+1])continue;
    const a=i===0?start:steps[i-1],b=steps[i],k=clamp((elapsed-times[i])/(times[i+1]-times[i]||1));
    const v=a.clone().lerp(b,k);
    v.y=a.y+(b.y-a.y)*(.55*k+.45*ease(k));
    return v;
  }
  return steps.at(-1)!.clone();
}

export function firstPierAccess(mooring:Mooring,busy:(x:number,z:number)=>boolean=()=>false){
  let trip:Trip|null=null,speed=0;
  const free=(p:Vec2)=>!busy(p.x,p.z);
  const clear=(t:Trip)=>{
    let a=t.start;
    if(!free(a))return false;
    for(const b of t.steps){
      const n=Math.ceil(gap(a,b)/.16);
      for(let i=1;i<=n;i++)if(busy(a.x+(b.x-a.x)*i/n,a.z+(b.z-a.z)*i/n))return false;
      a=b;
    }
    return true;
  };
  function eligible(id:PierBoat,p:Vec2){
    const {side,z}=gates[id],across=side*(p.x-pier.x);
    // Leave the final bay to the fishing net. Approach on the deck side
    // of the posts, with room for the basket next to the last gate.
    return Math.abs(z-p.z)<.79&&p.z<pier.z+pier.length-1.64&&across>=-.41&&across<.95&&
      mooring.canBoard(id)&&mooring.state(id)==='tied'&&moored(id,mooring.pose(id));
  }
  function targets(p:Vec2):Target[]{
    if(trip||p.z<347||p.z>359||Math.abs(p.x-pier.x)>1)return [];
    const id=PIER_BOATS.find(i=>eligible(i,p));
    if(id===undefined||!free(firstPierSpot(id)))return [];
    return [{id:'ride:pier-'+id,kind:'act',label:'Embarcar · '+pierNames[id],
      anchor:{...p},height:pier.top,available:true}];
  }
  function use(key:string,body:Body,carrying=false,leading=false){
    const id=PIER_BOATS.find(i=>key==='ride:pier-'+i);
    if(id===undefined||trip)return null;
    if(carrying||leading)return 'Deixe a carga ou o animal em segurança antes de embarcar.';
    if(!eligible(id,body.pos))return 'Aproxime-se do barco amarrado pelo lado do cais.';
    const t=path(id,false,body,mooring.pose(id));
    if(!clear(t))return 'Aguarde a passagem ficar livre.';
    trip=t;
    return 'Passarela baixando. As amarras só serão soltas a bordo.';
  }
  function land(body:Body){
    for(const id of PIER_BOATS){
      if(mooring.state(id)!=='landing')continue;
      const q=mooring.pose(id);
      if(!moored(id,q))return;
      const t=path(id,true,body,q);
      if(gap(t.position,body.pos)<.24&&clear(t))trip=t;
      return;
    }
  }
  function tick(body:Body,dt:number){
    if(!(dt>0)||!Number.isFinite(dt))return;
    if(!trip)land(body);
    const t=trip;
    if(!t)return;
    const {id,back,duration}=t,q=mooring.pose(id);
    const towardsPier=back||t.returning;
    // Normally impossible since launch waits for the closed gate.
    // On a reset or a removed hull stop at a known point on the deck.
    if(mooring.state(id)!==(back?'landing':'tied')||!moored(id,q)){
      const safe=free(t.start)?t.start:firstPierSpot(id);
      body.pos.x=safe.x;body.pos.z=safe.z;
      trip=null;speed=0;return;
    }
    t.steps=firstPierSteps(id,q);
    let left=Math.min(dt,.15);
    const before=t.elapsed;
    while(left>1e-7){
      const d=Math.min(left,1/60),next=Math.min(duration,Math.max(0,t.elapsed+(towardsPier?-d:d)));
      const ahead=at(t,next+(towardsPier?-.17:.17));
      t.blocked=!free(at(t,next))||!free(ahead);
      if(t.blocked)break;
      t.elapsed=next;left-=d;
    }
    const v=at(t,t.elapsed),look=at(t,t.elapsed+(towardsPier?-.18:.18));
    const face=gap(v,look)>.003?facing(v,look):t.elapsed<=ready?
      (towardsPier?0:facing(t.start,gap(t.start,t.steps[0])>.05?t.steps[0]:t.steps[1])):
      towardsPier?facing(t.steps.at(-1)!,t.steps.at(-2)!):Math.PI/2-q.yaw;
    const turn=Math.min(dt,.15)*5.4;
    t.heading+=Math.max(-turn,Math.min(turn,angle(face-t.heading)));
    speed=before===t.elapsed?0:gap(v,at(t,before))/dt;
    t.position=v;body.heading=t.heading;body.pos.x=v.x;body.pos.z=v.z;
    if(t.blocked)return;
    if(t.elapsed===0&&towardsPier){
      if(back&&(!free(t.start)||!mooring.complete(id)))return;
    }else if(t.elapsed===duration&&!towardsPier){
      if(!mooring.canBoard(id)||!mooring.launch(id)){t.returning=true;return;}
    }else return;
    trip=null;speed=0;
  }
  function floor(x:number,z:number){
    if(!trip)return null;
    const {position,steps,start}=trip;
    const distance=Math.hypot(x-position.x,z-position.z);
    if(distance<.025)return position.y;
    // Before the gangway is locked the feet belong to the actual dock
    // or duckboards. No temporary floor is offered over open water.
    if(Math.min(trip.elapsed,trip.duration-trip.elapsed)<ready)return distance<.34?position.y:null;
    let a=start,best=.28*.28,y:number|null=null;
    for(const b of steps){
      const dx=b.x-a.x,dz=b.z-a.z;
      const k=clamp(((x-a.x)*dx+(z-a.z)*dz)/(dx*dx+dz*dz||1));
      const d=(x-a.x-k*dx)**2+(z-a.z-k*dz)**2;
      if(d<best){best=d;y=a.y+k*(b.y-a.y);}
      a=b;
    }
    return y;
  }
  function bridge(){
    if(!trip)return null;
    const {id,elapsed,duration,steps}=trip,edge=Math.min(elapsed,duration-elapsed);
    return {id,steps,open:ease(edge/.26),extended:ease((edge-.26)/(ready-.26))};
  }
  function clearTrip(){trip=null;speed=0;}
  return {targets,use,tick,floor,bridge,clearTrip,get vessel(){return trip?.id??null;},get active(){return !!trip;},get speed(){return speed;},
    diagnostics:()=>trip?{id:trip.id,back:trip.back,returning:trip.returning,blocked:trip.blocked,
      elapsed:trip.elapsed,duration:trip.duration,position:trip.position.toArray(),speed}:null};
}
export type FirstPierAccess=ReturnType<typeof firstPierAccess>;
