import * as THREE from 'three/webgpu';
import {FREE_BOATS,FreeBoatWater,isFreeBoat,type FreeBoat,type FloatPose,type PoseReader} from './free-boat-water.ts';
import {FreeBoatPilot} from './free-boat-pilot.ts';
import {BOATS,SKIFF,boatPose} from './harbor-fleet.ts';
import {FREE_STATION} from './free-boat-rig.ts';
import type {WaveSample} from './lake-surface.ts';
import type {Terrain} from './terrain.ts';
import type {Obstacle} from './world-layout.ts';
import type {Vec2} from './missions.ts';
import type {PilotInput,SkiffPilot} from './harbor-ride-pilot.ts';
import type {Target} from './interactions.ts';
import type {RoamView} from './hud.ts';

type Pose=ReturnType<typeof boatPose>;
type Camera={yaw:number;idle:number};
// Names are local game identifiers, not claims about historical vessels.
const moniker:Record<FreeBoat,string>={
  3:'Garça',6:'Barlavento',10:'Figueira',12:'Oliveira',13:'Andorinha',16:'Amanhecer',17:'Estrela',18:'Zéfiro',
};
export function boatName(id:number){
  if(id===SKIFF)return 'Barco de pesca';
  const sail=BOATS[id]?.sail;
  const type=sail==='full'?'Veleiro':sail==='reefed'?'Veleiro de pesca':'Barco a remo';
  return isFreeBoat(id)?type+' '+moniker[id]:type;
}

/** Boats retain their world positions throughout the visit. Nothing
 * mutates the shared fleet layout, the regional routes or campaign saves. */
export function freeBoatPlay(terrain:Terrain,solids:readonly Obstacle[],sample:WaveSample,home:SkiffPilot){
  const boats=new Map<number,FreeBoatPilot>(),poses=new Map<number,Pose>();
  const tilt=new THREE.Euler(),normal=new THREE.Vector3(),seat=new THREE.Vector3(),next=new THREE.Vector3();
  let active:FreeBoatPilot|null=null,latest:number=SKIFF;
  let time=0,story:FloatPose|undefined,water:FreeBoatWater|undefined;
  let base:FloatPose|undefined;
  const read:PoseReader=id=>id===SKIFF?base:boats.get(id);
  function ensureWater(){
    if(!water){
      water=new FreeBoatWater(terrain,solids,home.chart?.ports,story);
      home.bindFleet(water,boats);
      water.beginFrame(time,read);
    }
    return water;
  }
  function sampleSeat(id:FreeBoat,pose:Pose,v:THREE.Vector3){
    tilt.set(pose.roll,pose.yaw,pose.pitch,'YXZ');
    v.copy(FREE_STATION).multiplyScalar(BOATS[id].scale).applyEuler(tilt);
    v.x+=pose.x;v.y+=pose.y;v.z+=pose.z;
    return v;
  }
  function refresh(boat:FreeBoatPilot){
    const pose=boat.pose(time,sample);
    poses.set(boat.id,pose);
    if(boat===active){
      sampleSeat(boat.id,pose,seat);
      normal.set(0,1,0).applyEuler(tilt);
    }
    return pose;
  }
  const point=(id:FreeBoat)=>sampleSeat(id,poses.get(id)??boatPose(BOATS[id],time,id,sample),next);
  function prepare(t:number,dt:number,storyBoat:FloatPose|undefined,skiff:Pose|undefined){
    time=t;story=storyBoat;base=skiff;
    if(home.active&&!water)ensureWater();
    if(!water)return;
    water.beginFrame(t,read);
    if(!(dt>0))return;
    for(const boat of boats.values()){
      if(!boat.anchored)continue;
      boat.drift(dt);
      refresh(boat);
    }
  }
  function take(id:FreeBoat){
    if(active||home.active)return false;
    const water=ensureWater();
    let helm=boats.get(id);
    if(helm){
      if(!helm.takeHelm(time))return false;
    }else{
      helm=new FreeBoatPilot(id,water,boatPose(BOATS[id],time,id,sample),time);
      boats.set(id,helm);
    }
    latest=id;active=helm;refresh(helm);return true;
  }
  function secure(){
    if(active){active.stop();active.anchored=true;active=null;}
    latest=SKIFF;
  }
  function release(side:number){
    if(!active){
      if(!home.dropAnchor(side))return false;
      latest=SKIFF;return true;
    }
    if(!active.dropAnchor(side,seat))return false;
    latest=active.id;active=null;return true;
  }
  function tick(body:{pos:Vec2;heading:number},cam:Camera,input:PilotInput,follow:boolean,dt:number){
    const p=active;
    if(!p)return;
    p.tick(input,dt);refresh(p);
    body.pos.x=seat.x;body.pos.z=seat.z;body.heading=p.heading;
    if(follow&&cam.idle>1.05){
      // Clear the mast while keeping the bow near the middle of the view.
      const d=p.heading+(p.plan.sail==='bare'?.085:.21)-cam.yaw;
      cam.yaw+=Math.atan2(Math.sin(d),Math.cos(d))*(1-Math.exp(-dt*2.45));
    }
  }
  const floor=(x:number,z:number)=>seat.y-((x-seat.x)*normal.x+(z-seat.z)*normal.z)/normal.y;
  function targets():Target[]{
    if(!active)return [];
    const best=active.landing(seat);
    return best?[{id:'shore:off-'+best.side,label:best.mode==='swim'?'Saltar na água':'Desembarcar',kind:'act',
      anchor:{x:seat.x,z:seat.z},height:seat.y,available:true}]:[];
  }
  function view(touch:boolean):RoamView{
    const p=active!;
    const speed=Math.abs(p.speed),label=boatName(p.id);
    const reason=p.hit?.kind;
    const alert=reason==='edge'?'Limite da região':reason==='bed'?'Águas rasas':
      reason==='fleet'?'Outra embarcação':reason==='pier'?'Junto ao cais':reason==='rock'?'Pedras à vista':null;
    const guide=alert?'Dê ré e vire em direção à água livre.':touch?
      'Use o analógico para pilotar. Para sair, toque em Desembarcar ou Saltar na água.':
      'W e S para navegar. A e D para virar. E para sair pela lateral livre.';
    return {kind:'free',objective:alert??label,activity:'GALILEIA · '+(speed*3.6).toFixed(1).replace('.',',')+' km/h',
      dist:null,line:null,narrative:guide,guidance:guide,routes:[]};
  }
  return {
    markers:()=>FREE_BOATS.filter(id=>active?.id!==id).map(id=>{
      const {x,z}=boats.get(id)??BOATS[id];return {x,z,label:boatName(id)};
    }),
    get active(){return active;},get latest(){return latest;},get pose(){return active?poses.get(active.id)!:null;},
    get anchored(){return isFreeBoat(latest)?!!boats.get(latest)?.anchored:home.phase==='floating';},
    get anchor(){return isFreeBoat(latest)?point(latest):null;},
    read:(id:number)=>{
      const cached=poses.get(id),p=boats.get(id);
      return p&&(p.x!==cached?.x||p.z!==cached?.z)?refresh(p):cached;
    },floor,prepare,tick,targets,view,secure,release,point,take,seat,
    clearSide:(side:number)=>active?active.clearSide(side,seat):home.clearSide(side),
    snapshot:()=>({helm:active?.id??null,released:latest,locations:[...boats.values()].map(p=>({
      id:p.id,x:p.x,z:p.z,heading:p.heading,anchored:p.anchored,speed:p.speed,turn:p.turn,
      distance:p.distance,collision:p.hit?.kind??null,mass:p.response.massKg,
    }))}),
  };
}
