import type {DeckWalk} from './boat-deck.ts';
import type {HullImpact} from './boat-contact.ts';
import {VISIT_BOAT,VISIT_BOAT_LABEL,VISIT_STATION,type StoryHull} from './visit-boat.ts';
import * as THREE from 'three/webgpu';
import {PILOT_BOATS,FreeBoatWater,isFreeBoat,isPilotBoat,type PilotBoat,type FloatPose,type PoseReader} from './free-boat-water.ts';
import {FirstPierChannel,firstPierCapture,firstPierGate,isPierBoat,regionalCapture} from './first-pier-channel.ts';
import {regionalBoatId,regionalGate,regionalSite,isRegionalBoat,type MooringBoat,type RegionalBoat} from './regional-boat.ts';
import type {Port} from './lake-voyage-ports.ts';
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
import {FisherLoan,coastIntoLoan,isFisherBoat,type LoanContext,type FisherBoat} from './fisher-loan.ts';

type Pose=ReturnType<typeof boatPose>;
type Camera={yaw:number;idle:number};
// Names are local game identifiers, not claims about historical vessels.
export const fisherNames:Record<FisherBoat,string>={
  5:'Junco',7:'Brisa',8:'Cedro',9:'Duna',11:'Lírio',14:'Canela',15:'Orvalho',
};
const moniker:Record<typeof PILOT_BOATS[number]|FisherBoat,string>={
  ...fisherNames,
  0:'Poente',1:'Enseada',2:'Madrugada',
  3:'Garça',6:'Barlavento',10:'Figueira',12:'Oliveira',13:'Andorinha',16:'Amanhecer',17:'Estrela',18:'Zéfiro',
};
export function boatName(id:number){
  if(id===VISIT_BOAT)return VISIT_BOAT_LABEL;
  if(id===SKIFF)return 'Barco de pesca';
  if(isRegionalBoat(id))return 'Barca de carga · '+regionalSite(id).label;
  const sail=BOATS[id]?.sail;
  const type=sail==='full'?'Veleiro':sail==='reefed'?'Veleiro de pesca':'Barco a remo';
  return isFreeBoat(id)||isPierBoat(id)||isFisherBoat(id)?type+' '+moniker[id]:type;
}

/** Boats retain their world positions throughout the visit. Nothing
 * mutates the shared fleet layout, the regional routes or campaign saves. */
export function freeBoatPlay(terrain:Terrain,solids:readonly Obstacle[],sample:WaveSample,home:SkiffPilot,deck?:DeckWalk){
  const boats=new Map<number,FreeBoatPilot>(),poses=new Map<number,Pose>();
  const loan=new FisherLoan();
  let sound:((hit:HullImpact)=>void)|undefined;
  const mooredType=(id:number):id is MooringBoat=>isPierBoat(id)||isRegionalBoat(id);
  const tilt=new THREE.Euler(),normal=new THREE.Vector3(),seat=new THREE.Vector3(),next=new THREE.Vector3();
  let active:FreeBoatPilot|null=null,latest:number=SKIFF;
  let channel:FirstPierChannel|null=null;
  let time=0,story:StoryHull|undefined,water:FreeBoatWater|undefined;
  let base:FloatPose|undefined;
  const read:PoseReader=id=>id===SKIFF?base:boats.get(id);
  function ensureWater(){
    if(!water){
      water=new FreeBoatWater(terrain,solids,home.chart?.ports,story);
      home.bindFleet(water,boats);
      water.contacts.notify=hit=>sound?.(hit);
      water.beginFrame(time,read);
      if(story?.id===VISIT_BOAT&&water.visitOpen){
        const moored=new FreeBoatPilot(VISIT_BOAT,water,story,time);
        if(!water.inspect(VISIT_BOAT,moored)){
          moored.anchored=true;boats.set(VISIT_BOAT,moored);refresh(moored);
        }
      }
    }
    return water;
  }
  const port=(id:RegionalBoat)=>home.chart?.ports.find(p=>regionalBoatId(p)===id);
  const plan=(id:PilotBoat)=>id===VISIT_BOAT||isRegionalBoat(id)?ensureWater().plan(id):BOATS[id];
  const source=(id:MooringBoat)=>isPierBoat(id)?id:port(id)!;
  const gate=(id:MooringBoat)=>isPierBoat(id)?firstPierGate(id):regionalGate(port(id)!);
  const original=(id:PilotBoat)=>boatPose(plan(id),time,id,sample);
  function sampleSeat(id:PilotBoat,pose:Pose,v:THREE.Vector3){
    tilt.set(pose.roll,pose.yaw,pose.pitch,'YXZ');
    v.copy(id===VISIT_BOAT?VISIT_STATION:FREE_STATION).multiplyScalar(plan(id).scale);
    if(deck?.active&&id===active?.id){v.x+=deck.x;v.z+=deck.z;}
    v.applyEuler(tilt);
    v.x+=pose.x;v.y+=pose.y;v.z+=pose.z;
    return v;
  }
  function refresh(boat:FreeBoatPilot){
    const pose=boat.pose(time,sample);
    poses.set(boat.id,pose);
    if(boat===active){
      if(deck?.active){pose.roll+=deck.roll;pose.pitch+=deck.pitch;}
      sampleSeat(boat.id,pose,seat);
      normal.set(0,1,0).applyEuler(tilt);
    }
    return pose;
  }
  const point=(id:PilotBoat)=>sampleSeat(id,poses.get(id)??original(id),next);
  function prepare(t:number,dt:number,storyBoat:StoryHull|undefined,skiff:Pose|undefined){
    time=t;story=storyBoat;base=skiff;
    if(!water&&(home.active||story?.id===VISIT_BOAT))ensureWater();
    if(!water)return;
    water.beginFrame(t,read);
    if(!(dt>0))return;
    for(const boat of boats.values()){
      if(!boat.anchored)continue;
      boat.drift(dt);
      refresh(boat);
    }
  }
  function state(id:number){
    if(!isPilotBoat(id)||isRegionalBoat(id)&&!port(id))return 'protected';
    if(id===VISIT_BOAT&&(story?.id!==VISIT_BOAT||!boats.has(id)))return 'protected';
    if(isFisherBoat(id)&&!loan.permits(id))return 'protected';
    const boat=boats.get(id);
    if(!boat)return isFreeBoat(id)?'free':'tied';
    if(active===boat&&channel)return channel.stage==='tied'?'landing':channel.fromLake?'docking':'channel';
    return boat.anchored?'anchored':'free';
  }
  const canBoard=(id:number):id is MooringBoat=>mooredType(id)&&!active&&!home.active&&state(id)==='tied';
  const swimmable=(id:number):id is PilotBoat=>{
    if(active||home.active)return false;
    if(!isFisherBoat(id))return isFreeBoat(id)||state(id)==='anchored';
    const p=boats.get(id);
    return loan.permits(id)&&!!p?.anchored&&Math.hypot(p.speed,p.sway)<.055;
  };
  function handoff(choice:string,c:LoanContext|null,acknowledge:(id:FisherBoat)=>boolean){
    if(active||home.active||channel)return null;
    return loan.use(choice,c,(id,givingBack)=>{
      const prior=boats.get(id);
      if(prior&&!prior.anchored||givingBack&&!prior)return false;
      const w=ensureWater(),pilot=prior??new FreeBoatPilot(id,w,original(id),time);
      if(!prior&&w.inspect(id,pilot))return false;
      if(!acknowledge(id))return false;
      if(!prior){
        Object.assign(pilot,coastIntoLoan(id,time,pilot.plan,pilot.yaw));
        pilot.anchored=true;
        boats.set(id,pilot);refresh(pilot);w.track(id,pilot);
      }
      if(givingBack&&latest===id)latest=SKIFF;
      return true;
    });
  }
  function take(id:PilotBoat,fromPier=false){
    if(fromPier?!canBoard(id):!swimmable(id))return false;
    const water=ensureWater();
    let helm=boats.get(id);
    if(helm){
      if(!helm.takeHelm(time))return false;
    }else{
      helm=new FreeBoatPilot(id,water,original(id),time);
      boats.set(id,helm);
    }
    latest=id;active=helm;refresh(helm);return true;
  }
  // Access from the plank and recovery from the water are separate.
  // Only an explicit completed landing releases the boat back to the
  // original, oscillating mooring and restores the skiff's traffic lane.
  function forget(id:MooringBoat){
    boats.delete(id);poses.delete(id);channel=null;active=null;latest=SKIFF;
    const q=original(id);
    water?.track(id,{x:q.x,z:q.z,heading:Math.PI/2-q.yaw});
  }
  const mooring={
    state,canBoard,swimmable,gate,port,
    get ports():readonly Port[]{return home.chart?.ports??[];},
    seat:(id:MooringBoat)=>point(id),
    pose:(id:MooringBoat)=>poses.get(id)??original(id),
    get channel(){return channel;},
    blocker(id:MooringBoat){
      if(!canBoard(id))return null;
      const w=ensureWater();
      return FirstPierChannel.launch(source(id),time).probe((a,b)=>w.sweep(id,a,b).hit,time);
    },
    launch(id:MooringBoat){
      if(!take(id,true))return false;
      channel=FirstPierChannel.launch(source(id),time);return true;
    },
    capture(){
      if(!active||channel||!mooredType(active.id))return null;
      return isPierBoat(active.id)?firstPierCapture(active.id,active):regionalCapture(port(active.id)!,active);
    },
    dock(){
      if(!active||channel||!mooredType(active.id))return false;
      channel=FirstPierChannel.dock(source(active.id),active,time);
      if(!channel)return false;
      active.stop();refresh(active);return true;
    },
    cancel(){
      if(!channel||!channel.cancel())return false;
      active?.stop();
      if(channel.stage==='free')channel=null;
      return true;
    },
    complete(id:MooringBoat){
      if(state(id)!=='landing')return false;
      forget(id);return true;
    },
  };
  function secure(){
    loan.reset();
    if(active&&channel?.tackle.attached&&mooredType(active.id)){forget(active.id);return;}
    if(active){active.stop();active.anchored=true;active=null;}
    channel=null;latest=SKIFF;
  }
  function release(side:number){
    if(channel)return false;
    if(!active){
      if(!home.dropAnchor(side))return false;
      latest=SKIFF;return true;
    }
    if(!active.dropAnchor(side,seat))return false;
    latest=active.id;active=null;return true;
  }
  function tick(body:{pos:Vec2;heading:number},cam:Camera,input:PilotInput,follow:boolean,dt:number,t=time){
    const p=active;
    if(!p)return;
    time=t;
    if(channel){
      channel.tick(input,dt,t,(a,b)=>p.water.sweep(p.id,a,b).hit);
      channel.sync(p,t);
      if(channel.stage==='free')channel=null;
      else if(channel.stage==='tied')p.heading=Math.PI/2-boatPose(p.plan,t,p.id,sample).yaw;
      p.water.track(p.id,p);
    }else p.tick(input,dt);
    refresh(p);
    body.pos.x=seat.x;body.pos.z=seat.z;body.heading=p.heading+(deck?.facing??0);
    if(follow&&cam.idle>1.05){
      // Clear the mast while keeping the bow near the middle of the view.
      const d=p.heading+(p.plan.sail==='bare'?.085:.21)-cam.yaw;
      cam.yaw+=Math.atan2(Math.sin(d),Math.cos(d))*(1-Math.exp(-dt*2.45));
    }
  }
  const floor=(x:number,z:number)=>seat.y-((x-seat.x)*normal.x+(z-seat.z)*normal.z)/normal.y;
  function targets():Target[]{
    if(!active||channel)return [];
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
    mooring,loan,handoff,onImpact:(notify:(hit:HullImpact)=>void)=>{sound=notify;},
    markers:()=>[...(water?.ids??PILOT_BOATS),...(loan.id===null?[]:[loan.id]),
      ...(state(VISIT_BOAT)==='anchored'?[VISIT_BOAT]:[])].filter(id=>active?.id!==id&&state(id)!=='tied').map(id=>{
      const {x,z}=boats.get(id)??plan(id);return {x,z,label:boatName(id)};
    }),
    get active(){return active;},get latest(){return latest;},get pose(){return active?poses.get(active.id)!:null;},
    get anchored(){return isPilotBoat(latest)?!!boats.get(latest)?.anchored:home.phase==='floating';},
    get anchor(){return isPilotBoat(latest)?point(latest):null;},
    read:(id:number)=>{
      const cached=poses.get(id),p=boats.get(id);
      return p&&(p.x!==cached?.x||p.z!==cached?.z)?refresh(p):cached;
    },floor,prepare,tick,targets,view,secure,release,point,take:(id:PilotBoat)=>take(id),seat,
    clearSide:(side:number)=>channel?false:active?active.clearSide(side,seat):home.clearSide(side),
    snapshot:()=>({impacts:water?.contacts.count??0,lastImpact:water?.contacts.latest,channel:channel?{id:channel.id,stage:channel.stage,fraction:channel.fraction,sign:channel.inputSign,hit:channel.hit?.id??null}:null,helm:active?.id??null,released:latest,locations:[...boats.values()].map(p=>({
      id:p.id,x:p.x,z:p.z,heading:p.heading,anchored:p.anchored,speed:p.speed,turn:p.turn,
      distance:p.distance,collision:p.hit?.kind??null,mass:p.response.massKg,
    }))}),
  };
}
