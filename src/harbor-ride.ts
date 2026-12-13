import * as THREE from 'three/webgpu';
import type {Vec2} from './missions.ts';
import type {Target} from './interactions.ts';
import type {RoamView} from './hud.ts';
import type {WaveSample} from './lake-surface.ts';
import type {HarborMaterials} from './harbor-mesh.ts';
import {boatPose,SKIFF} from './harbor-fleet.ts';
import {PIER_SITES} from './harbor-pier.ts';
import {BERTH,SkiffPilot,type PilotInput} from './harbor-ride-pilot.ts';
import {rowingRig} from './harbor-ride-rig.ts';
import {ROWER,skiffBuoyancy} from './harbor-ride-buoyancy.ts';

type Camera={yaw:number;pitch:number;idle:number};
type Player={pos:Vec2;heading:number};
const pier=PIER_SITES[1],station=ROWER.station;
export const BOAT_SPOT={x:pier.x-.16,z:BERTH.z+station*BERTH.scale,label:'Barco de pesca'};
const angle=(v:number)=>Math.atan2(Math.sin(v),Math.cos(v));
const range=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
// A full forward stick usually takes a player all the way to the end stop.
// Let them board there too, walking back to the gate before crossing.
const atPier=(p:Vec2)=>p.z>BOAT_SPOT.z-1.31&&p.z<=pier.z+pier.length&&Math.abs(p.x-pier.x)<=pier.half-.27;
const blend=(t:number)=>THREE.MathUtils.smoothstep(t,0,1);
const mix=THREE.MathUtils.lerp;

/** Optional activity in a visitor's session. The controller owns just the
 * working hull and the temporary position on its deck. No save, inventory,
 * mission, follower or cast is consumed when the skiff leaves the dock. */
export function harborRide(group:THREE.Group,mats:HarborMaterials,mobile:boolean,sample:WaveSample){
  const pilot=new SkiffPilot(),buoyancy=skiffBuoyancy();
  const normal=new THREE.Vector3(),seat=new THREE.Vector3(),rotation=new THREE.Euler();
  let rig:ReturnType<typeof rowingRig>|undefined;
  const from={x:BOAT_SPOT.x,z:BOAT_SPOT.z,heading:0};
  const threshold={x:BOAT_SPOT.x,z:BOAT_SPOT.z};
  let time=0,splashCount=0,lastSplash=-1;
  let sound:(()=>void)|undefined;
  let pose=boatPose(BERTH,time,SKIFF,sample);
  function updatePose(dt=0){
    if(pilot.secured)pose=boatPose(BERTH,time,SKIFF,sample);
    else{
      const yaw=Math.PI/2-pilot.heading+.016*Math.sin(time*.47+SKIFF*2.09)*(1-blend((pilot.z-BERTH.z)/2.6));
      const {x,z}=pilot;
      const hx=Math.cos(yaw),hz=-Math.sin(yaw);
      // Four samples on the exact mesh cells of the current graphics tier.
      const h=(u:number,v:number)=>sample(x+u*hx-v*hz,z+u*hz+v*hx,time);
      const a=2.61*BERTH.scale,b=.97*BERTH.scale;
      const stern=h(-a,0),bow=h(a,0),port=h(0,-b),starboard=h(0,b);
      const open=blend((z-BERTH.z)/3.2);
      const motion=buoyancy(pilot,Math.min(.5,dt),(stern+bow+port+starboard)*.25,
        Math.atan2(bow-stern,2*a),Math.atan2(port-starboard,2*b),open);
      pose={x,z,yaw,...motion};
    }
    rotation.set(pose.roll,pose.yaw,pose.pitch,'YXZ');
    normal.set(0,1,0).applyEuler(rotation);
    seat.set(station,.438,0).multiplyScalar(BERTH.scale).applyEuler(rotation);
    seat.x+=pose.x;seat.y+=pose.y;seat.z+=pose.z;
  }
  updatePose();

  function floor(x:number,z:number):number|null{
    if(!pilot.active)return null;
    const plane=seat.y-((x-seat.x)*normal.x+(z-seat.z)*normal.z)/normal.y;
    if(!pilot.crossing)return plane;
    // Move up the timber lip, then step down from the gunwale onto the
    // rower's raised grating. Foot IK receives the same moving surface.
    const gangway=mix(.733,pier.top,blend((x-22.69)/.94));
    return mix(plane,gangway,blend((x-21.79)/.75));
  }
  function targets(p:Vec2):Target[]{
    const target=(id:string,label:string):Target[]=>[{
      id:'ride:'+id,label,kind:'act',anchor:{...p},height:floor(p.x,p.z)??pier.top,available:true,
    }];
    switch(pilot.phase){
      case 'tied':return atPier(p)?target('board','Embarcar'):[];
      case 'free':return target('home','Voltar ao cais');
      case 'return':return target('manual','Retomar remos');
      case 'moored':return target('land','Desembarcar');
      default:return [];
    }
  }
  function use(id:string,player:Player,cam:Camera,carrying:boolean,leading:boolean){
    if(id==='ride:board'&&atPier(player.pos)){
      if(carrying)return 'Deixe a carga em terra antes de embarcar.';
      if(leading)return 'Solte o animal antes de embarcar.';
      // The first portion stays inside the posts. No diagonal cut through
      // a spring line even from the last plank at the end of the jetty.
      if(pilot.active)return 'A embarcação já está em uso.';
      threshold.x=THREE.MathUtils.clamp(player.pos.x,pier.x-.75,pier.x+.26);
      if(pilot.board(range(player.pos,threshold))){
        Object.assign(from,player.pos,{heading:player.heading});
        cam.idle=1.5;
        return 'Embarcando. Ao sair do cais, use o controle de movimento para remar.';
      }
    }
    if(id==='ride:home'&&pilot.returnNow())return 'Voltando ao cais pelo canal livre.';
    if(id==='ride:manual'&&pilot.resume())return 'Você está de volta aos remos.';
    if(id==='ride:land'&&pilot.land())return 'Atravessando para o cais.';
    return 'Aproxime-se do barco no segundo cais.';
  }

  function tick(player:Player,cam:Camera,input:PilotInput,follow:boolean,dt:number,t:number){
    if(!pilot.active||!Number.isFinite(t)||!Number.isFinite(dt)||dt<=0)return;
    time=t;
    pilot.tick(input,dt);
    updatePose(dt);
    if(pilot.crossing||!pilot.active){
      const k=pilot.progress,s=blend(k);
      const back=pilot.phase==='land'||!pilot.active;
      const approach=back?0:range(from,threshold);
      const gate=back?BOAT_SPOT:threshold;
      const split=approach/(approach+range(gate,seat));
      const step=split>0?Math.min(1,s/split):1;
      const bridge=Math.max(0,(s-split)/(1-split));
      player.pos.x=mix(mix(from.x,gate.x,step),seat.x,bridge);
      player.pos.z=mix(mix(from.z,gate.z,step),seat.z,bridge);
      const walk=back?Math.PI/2:-Math.PI/2;
      const start=back?0:from.heading;
      const first=approach>.38?Math.atan2(gate.x-from.x,from.z-gate.z):walk;
      const toward=first+angle(walk-first)*THREE.MathUtils.smoothstep(s,split-.07,split+.09);
      const crossing=start+angle(toward-start)*blend(k*5);
      player.heading=crossing+angle(pilot.heading-crossing)*blend(k*4-3);
    }else{
      player.pos.x=seat.x;player.pos.z=seat.z;player.heading=Math.PI/2-pose.yaw;
    }
    if(follow&&cam.idle>1.2){
      // No automatic orbit while stopped or looking around. The controls
      // are relative to the hull, so astern propulsion never spins the view.
      const target=pilot.phase==='land'||!pilot.active?0:pilot.heading;
      if(pilot.phase!=='free'||Math.abs(pilot.speed)+Math.abs(pilot.turn)>.05)
        cam.yaw+=angle(target-cam.yaw)*(1-Math.exp(-dt*2.28));
    }
  }

  const objective=()=>{
    if(pilot.alert)return pilot.alert==='edge'?'Limite da enseada':'Passagem de barcos';
    switch(pilot.phase){
      case 'board':return 'Embarcando';
      case 'launch':return 'Saindo do cais';
      case 'brake':case 'return':return 'De volta ao cais';
      case 'dock':return 'Atracando';
      case 'moored':return 'Barco atracado';
      case 'land':return 'Desembarcando';
      default:return 'Remando no lago';
    }
  };
  function view(touch:boolean):RoamView{
    const distance=range(seat,BOAT_SPOT);
    // Dots use the same corners the automatic pilot will follow, then
    // enter the channel stern first and cross the boarding plank.
    const way=pilot.rolling?[pilot,...pilot.waypoints.slice().reverse(),BERTH,BOAT_SPOT]:[pilot,BERTH,BOAT_SPOT];
    const routes=pilot.secured?[]:way.slice(1).map((point,i)=>({
      ax:way[i].x,az:way[i].z,bx:point.x,bz:point.z,r:1,
    }));
    const control=touch?'Mova o analógico para remar e vire para os lados.':'W e S para remar. A e D para virar. Shift dá mais força.';
    let message=control+' A distância indica o cais.';
    if(pilot.phase==='return'||pilot.phase==='brake')message='O barco refaz a rota segura. Retome os remos para mudar de rumo.';
    else if(pilot.phase==='dock')message='O barco está entrando de ré no canal de atracação.';
    else if(pilot.phase==='moored')message='Escolha Desembarcar para voltar à vila.';
    else if(pilot.alert)message=pilot.alert==='edge'?'Vire para dentro da enseada ou volte ao cais.':'Dê passagem aos barcos. Vire ou reme de ré.';
    return {kind:'free',objective:objective(),dist:pilot.secured?null:distance,
      line:null,narrative:message,guidance:message,routes};
  }
  function gesture(){
    if(pilot.secured)return undefined;
    const k=pilot.effort;
    // Independent sweeps: in a pivot the outside blade drives ahead while
    // the inside one backs water. These are wrist targets in the supplied
    // hero's local frame. Grip IK and each thole then set the shaft angle.
    const hand=(sign:number):[number,number,number]=>{
      const drive=THREE.MathUtils.clamp(pilot.speed/1.23-1.32*sign*pilot.turn,-1,1);
      const pull=.5+.5*Math.sin(pilot.stroke);
      const motion=k*(.41+.59*Math.abs(drive));
      // Move the quay-side wrist into position before exposing its oar.
      const reach=sign<0?THREE.MathUtils.smoothstep(pilot.reach,0,.34):1;
      return [
        mix(-.24,sign*(.187+.021*motion*pull),reach),
        mix(1.055,1.094+.227*motion*pull,reach),
        mix(-.184,-.335+.115*Math.cos(pilot.stroke)*k*drive,reach),
      ];
    };
    return {reach:.52,lift:.25,oars:{left:hand(-1),right:hand(1)}};
  }
  function hands(hero:THREE.Group){
    if(!rig)return;
    const splashes=rig.hands(hero,pilot,pose,time);
    if(splashes>splashCount&&time-lastSplash>.32){
      lastSplash=time;sound?.();
    }
    splashCount=splashes;
  }
  return {
    spot:BOAT_SPOT,floor,targets,use,tick,view,
    get pose(){return pilot.active?pose:undefined;},
    get secured(){return pilot.secured;},
    get active(){return pilot.active;},
    get crossing(){return pilot.crossing;},
    get gesture(){return gesture();},
    get zoom(){return blend(pilot.progress);},
    hands,onSplash:(notify:()=>void)=>{sound=notify;},
    update:(t:number,p:Vec2,light:number)=>{
      if(!rig){
        if(!pilot.active&&range(p,BERTH)>(mobile?38:64))return;
        rig=rowingRig(group,mats,mobile,sample);
      }
      if(!pilot.active){time=t;updatePose();}
      rig.update(p,light,pilot,pose,time);
    },
    snapshot:()=>({
      phase:pilot.phase,active:pilot.active,spot:BOAT_SPOT,pose:{...pose},speed:pilot.speed,heading:pilot.heading,
      rampFold:pilot.rampFold,sway:pilot.sway,turn:pilot.turn,
      effort:pilot.effort,alert:pilot.alert,travelled:pilot.distance,trips:pilot.excursions,
      path:pilot.waypoints.map(v=>({...v})),support:seat.toArray(),...rig?.snapshot()??{splashes:0,oars:[]},
    }),
  };
}
