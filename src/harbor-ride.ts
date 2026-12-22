import * as THREE from 'three/webgpu';
import type {Vec2} from './missions.ts';
import type {Target} from './interactions.ts';
import type {RoamView} from './hud.ts';
import type {WaveSample} from './lake-surface.ts';
import type {HarborMaterials} from './harbor-mesh.ts';
import {renderedGroundHeight} from './village-house-placement.ts';
import type {Terrain} from './terrain.ts';
import type {Obstacle} from './world-layout.ts';
import {firstPierHelm} from './first-pier-helm.ts';
import {freeBoatPlay} from './free-boat-play.ts';
import {isPilotBoat,type FloatPose} from './free-boat-water.ts';
import {createFreeBoatRig} from './free-boat-rig.ts';
import {boatPose,SKIFF} from './harbor-fleet.ts';
import {PIER_SITES} from './harbor-pier.ts';
import {BERTH,GATE,SkiffPilot,type PilotInput} from './harbor-ride-pilot.ts';
import {quayYards,type QuayOptions} from './lake-quay-yard.ts';
import {voyageRig} from './lake-voyage-rig.ts';
import {LakeChart} from './lake-voyage-water.ts';
import {BERTH_OFFSET,pierBlocked,pierCoords,pierTop,type LakeField,type Port,type PortSite,type ShoreBlocker} from './lake-voyage-ports.ts';
import {rowingRig} from './harbor-ride-rig.ts';
import {DeckWalk} from './boat-deck.ts';
import {ROWER,skiffBuoyancy} from './harbor-ride-buoyancy.ts';

type Camera={yaw:number;pitch:number;idle:number};
type Player={pos:Vec2;heading:number};
const pier=PIER_SITES[1],station=ROWER.station;
export const BOAT_SPOT={x:pier.x-.16,z:BERTH.z+station*BERTH.scale,label:'Barco de pesca'};
export const DECK_HINT={
  walking:'Caminhe de um bordo ao outro. Salte para o lado livre para mergulhar.',
  returning:'Voltando ao leme.',
};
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
export function harborRide(group:THREE.Group,mats:HarborMaterials,mobile:boolean,sample:WaveSample,terrain?:Terrain,solids:readonly Obstacle[]=[]){
  const pilot=new SkiffPilot(),buoyancy=skiffBuoyancy();
  const deck=new DeckWalk();
  const others=terrain?freeBoatPlay(terrain,solids,sample,pilot,deck):null;
  const pierHelm=others&&firstPierHelm(others),access=pierHelm?.access??null;
  const boarding=()=>!!access?.active||!!pierHelm?.landing();
  const isAboard=()=>pilot.active||!!others?.active||!!access?.active;
  let secondaryRig:ReturnType<typeof createFreeBoatRig>|undefined;
  const normal=new THREE.Vector3(),seat=new THREE.Vector3(),rotation=new THREE.Euler();
  let rig:ReturnType<typeof rowingRig>|undefined;
  let preferred:Port|null=null,lastDeparture:Port|null=null;
  let entryWalk=0,preferHome=false;
  let sails:ReturnType<typeof voyageRig>|undefined;
  let quays:ReturnType<typeof quayYards>|undefined;
  function useLake(field:LakeField,blocked:ShoreBlocker=()=>false,options:QuayOptions={}){
    if(pilot.chart)return true;
    if(pilot.phase!=='tied'||!Number.isFinite(field.extent)||(field.extent??0)<30720)return false;
    const chart=new LakeChart(field,GATE,station*BERTH.scale,blocked);
    if(!chart.ports.length)return false;
    pilot.chart=chart;
    sails=voyageRig(group,mats,mobile,chart.ports);
    quays=quayYards(group,mats,mobile,sample,field,chart.ports,blocked,options);
    return true;
  }
  const ports=():readonly PortSite[]=>pilot.chart?.sites??[];
  const deckHeight=(x:number,z:number)=>pilot.chart?.deckHeight(x,z)??null;
  const blocked=(x:number,z:number)=>!!pilot.chart&&(pierBlocked(pilot.chart.ports,x,z)||!!quays?.blocked(x,z));
  const quayRay=(a:THREE.Vector3,b:THREE.Vector3,r=.16)=>quays?.ray(a,b,r)??1;
  const quaySolid=(x:number,y:number,z:number,r=.16)=>!!quays?.solid(x,y,z,r);
  const spot=()=>pilot.phase==='ashore'&&pilot.port?{...pilot.port.site,label:'Barco de pesca'}:BOAT_SPOT;
  const goal=()=>{
    const p=pilot.port;
    if(!p)return BOAT_SPOT;
    if(pilot.phase==='reboard')return {...p.berth,label:'Barco de pesca'};
    if(pilot.phase==='depart')return {...p.approach,label:'Canal de saída'};
    return p.site;
  };
  const voyage=()=>({
    sailing:pilot.flying,ashore:pilot.phase==='ashore',speed:Math.abs(pilot.speed)*pilot.pace,
    portId:pilot.port?.site.id??null,landing:pilot.port?.site.label??null,landings:pilot.landings,pace:pilot.pace,
    sail:pilot.hoist,selected:preferHome?'port-capernaum':preferred?.site.id??null,
  });
  function restorePort(id:string){
    if(!pilot.restorePort(id))return false;
    preferred=null;preferHome=false;updatePose();return true;
  }
  function setDestination(p:Vec2|null){
    // A map selection promotes a contextual action. Actual movement always
    // requires the player to embark and confirm the displayed destination.
    preferred=p&&pilot.chart?pilot.chart.ports.find(port=>range(p,port.site)<30)??null:null;
    if((pilot.onPier||pilot.auto)&&preferred===pilot.port)preferred=null;
    preferHome=!!(p&&pilot.chart&&range(p,BOAT_SPOT)<3);
    return preferHome||preferred!==null;
  }
  const atLanding=(p:Vec2)=>{
    const port=pilot.port;
    if(!port||pilot.phase!=='ashore'||blocked(p.x,p.z))return false;
    return range(p,port.site)<=1.35||range(p,port.site)<port.length+2&&deckHeight(p.x,p.z)!==null;
  };
  const from={x:BOAT_SPOT.x,z:BOAT_SPOT.z,heading:0};
  const threshold={x:BOAT_SPOT.x,z:BOAT_SPOT.z};
  const lastFoot={x:0,z:0};
  let time=0,splashCount=0,lastSplash=-1;
  let sound:(()=>void)|undefined;
  let pose=boatPose(BERTH,time,SKIFF,sample);
  function updatePose(dt=0){
    if(pilot.secured)pose=boatPose(BERTH,time,SKIFF,sample);
    else{
      const inChannel=pilot.phase==='launch'||pilot.phase==='dock';
      const yaw=Math.PI/2-pilot.heading+(inChannel?.016*Math.sin(time*.47+SKIFF*2.09)*(1-blend((pilot.z-BERTH.z)/2.6)):0);
      const {x,z}=pilot;
      const hx=Math.cos(yaw),hz=-Math.sin(yaw);
      // Four samples on the exact mesh cells of the current graphics tier.
      const h=(u:number,v:number)=>sample(x+u*hx-v*hz,z+u*hz+v*hx,time);
      const a=2.61*BERTH.scale,b=.97*BERTH.scale;
      const stern=h(-a,0),bow=h(a,0),port=h(0,-b),starboard=h(0,b);
      const open=inChannel?blend((z-BERTH.z)/3.2):1;
      const motion=buoyancy(pilot,Math.min(.5,dt),(stern+bow+port+starboard)*.25,
        Math.atan2(bow-stern,2*a),Math.atan2(port-starboard,2*b),open);
      pose={x,z,yaw,...motion};
    }
    if(pilot.active&&deck.active){pose.roll+=deck.roll;pose.pitch+=deck.pitch;}
    rotation.set(pose.roll,pose.yaw,pose.pitch,'YXZ');
    normal.set(0,1,0).applyEuler(rotation);
    seat.set(station,.438,0).multiplyScalar(BERTH.scale);
    if(pilot.active&&deck.active){seat.x+=deck.x;seat.z+=deck.z;}
    seat.applyEuler(rotation);
    seat.x+=pose.x;seat.y+=pose.y;seat.z+=pose.z;
  }
  updatePose();

  function floor(x:number,z:number):number|null{
    if(access?.active)return access.floor(x,z);
    if(others?.active)return others.floor(x,z);
    if(!pilot.active)return deckHeight(x,z);
    const plane=seat.y-((x-seat.x)*normal.x+(z-seat.z)*normal.z)/normal.y;
    if(!pilot.crossing)return plane;
    if(pilot.boardingAway&&pilot.port){
      const {u,v}=pierCoords(pilot.port,x,z);
      if(pilot.phase==='reboard'&&entryWalk>0&&u<1.4&&deckHeight(x,z)===null)
        return pilot.chart!.field.heightAt(x,z);
      const lip=mix(pierTop(pilot.port,u),.727,blend((v-.76)/.58));
      return mix(lip,plane,blend((v-(BERTH_OFFSET-.99))/.76));
    }
    // Move up the timber lip, then step down from the gunwale onto the
    // rower's raised grating. Foot IK receives the same moving surface.
    const gangway=mix(.733,pier.top,blend((x-22.69)/.94));
    return mix(plane,gangway,blend((x-21.79)/.75));
  }
  const deckAvailable=()=>!boarding()&&(others?.active?!others.mooring.channel:
    pilot.phase==='free'&&!pilot.canvas&&pilot.hoist<.02);
  function targets(p:Vec2):Target[]{
    const list=deck.active?[]:helmTargets(p);
    if(deckAvailable()&&!deck.returning)list.push({id:'ride:deck',kind:'act',anchor:{...p},explicit:!deck.active&&list.length>0,
      label:deck.active?'Voltar ao leme':'Andar no convés',height:floor(p.x,p.z)??0,available:true});
    return list;
  }
  function helmTargets(p:Vec2):Target[]{
    if(pierHelm){
      const points=pierHelm.targets(p);
      if(points.length||access?.active||others?.active)return points;
    }
    const target=(id:string,label:string):Target[]=>[{
      id:'ride:'+id,label,kind:'act',anchor:{...p},height:floor(p.x,p.z)??(pilot.phase==='ashore'?pilot.chart!.field.heightAt(p.x,p.z):pier.top),available:true,
    }];
    const bind=(port:Port,priority:boolean)=>target((priority?'bound-':'travel-')+port.site.id,
      'Navegar para '+port.site.label.slice('Porto de '.length));
    switch(pilot.phase){
      case 'floating':return quays?.targets(p)??[];
      case 'tied':return atPier(p)?target('board','Embarcar'):quays?.targets(p)??[];
      case 'free':{
        if(!pilot.chart)return target('home','Voltar ao cais');
        const choices:Target[]=[];
        for(const port of pilot.chart.ports){
          const priority=preferred===port||!preferred&&!preferHome&&port!==lastDeparture&&range(pilot,port.approach)<85;
          const action=bind(port,priority);
          if(priority)choices.unshift(...action);else choices.push(...action);
        }
        const lead=choices[0]?.id.startsWith('ride:bound-')?1:0;
        choices.splice(lead,0,...target('home','Voltar a Cafarnaum'));
        if(pilot.canvas||pilot.canHoist)choices.splice(lead+(preferHome?1:0),0,
          ...target(preferHome?'sail':'canvas',pilot.canvas?'Recolher vela':'Içar vela'));
        return choices;
      }
      case 'ashore':return atLanding(p)?target('reboard','Embarcar'):quays?.targets(p)??[];
      case 'voyage':case 'return':{
        const list=target('manual',pilot.phase==='voyage'?'Assumir o leme':'Retomar remos');
        if(pilot.phase==='voyage'){
          if(preferHome)list.unshift(...target('home','Voltar a Cafarnaum'));
          else list.push(...target('turnback','Voltar a Cafarnaum'));
        }
        if(preferred&&preferred!==pilot.port)list.unshift(...bind(preferred,true));
        return list;
      }
      case 'moored':return target('land','Desembarcar');
      default:return [];
    }
  }
  function use(id:string,player:Player,cam:Camera,carrying:boolean,leading:boolean){
    if(id==='ride:deck'&&deckAvailable()){
      deck.toggle();
      return deck.returning?DECK_HINT.returning:DECK_HINT.walking;
    }
    if(deck.active)return 'Volte ao leme para manobrar.';
    if(pierHelm&&!pilot.active){
      const message=pierHelm.use(id,player,carrying,leading);
      if(message)return message;
    }
    if(others?.active||access?.active)return 'Saia do barco para usar o cais.';
    if(!pilot.active&&quays&&id.startsWith('ride:hoist-'))return quays.use(id,player,carrying,leading);
    if(id==='ride:reboard'&&atLanding(player.pos)){
      if(carrying)return 'Deixe a carga em terra antes de embarcar.';
      if(leading)return 'Solte o animal antes de embarcar.';
      const port=pilot.port!;
      entryWalk=deckHeight(player.pos.x,player.pos.z)===null?range(player.pos,port.site):0;
      if(pilot.reboard(entryWalk+range(entryWalk?port.site:player.pos,port.gate))){
        lastDeparture=port;
        Object.assign(from,player.pos,{heading:player.heading});cam.idle=1.5;
        return 'Embarcando. Ao soltar as amarras, escolha o próximo porto.';
      }
    }
    if(id==='ride:board'&&atPier(player.pos)&&pilot.phase==='tied'){
      if(carrying)return 'Deixe a carga em terra antes de embarcar.';
      if(leading)return 'Solte o animal antes de embarcar.';
      // The first portion stays inside the posts. No diagonal cut through
      // a spring line even from the last plank at the end of the jetty.
      threshold.x=THREE.MathUtils.clamp(player.pos.x,pier.x-.75,pier.x+.26);
      if(pilot.board(range(player.pos,threshold))){
        Object.assign(from,player.pos,{heading:player.heading});
        cam.idle=1.5;
        return 'Embarcando. Ao sair do cais, use o controle de movimento para remar.';
      }
    }
    if((id==='ride:home'||id==='ride:turnback')&&pilot.returnNow()){
      preferred=null;preferHome=false;
      return pilot.chart?'Voltando a Cafarnaum pelo canal livre.':'Voltando ao cais pelo canal livre.';
    }
    if((id==='ride:canvas'||id==='ride:sail')&&pilot.toggleSail())return pilot.canvas?'Vela içada. Use o leme para virar.':'Vela recolhida.';
    if(id.startsWith('ride:travel-')||id.startsWith('ride:bound-')){
      const dest=pilot.chart?.ports.find(p=>id==='ride:travel-'+p.site.id||id==='ride:bound-'+p.site.id);
      if(dest&&pilot.headTo(dest)){
        preferred=null;preferHome=false;
        return 'Rumo ao '+dest.site.label+'. O piloto conduz a travessia.';
      }
    }
    if(id==='ride:manual'&&pilot.resume())return 'Você está de volta aos remos.';
    if(id==='ride:land'&&pilot.land())return 'Atravessando para o cais.';
    return 'Aproxime-se do barco no segundo cais.';
  }

  function tick(player:Player,cam:Camera,input:PilotInput,follow:boolean,dt:number,t:number){
    if(!Number.isFinite(t)||!Number.isFinite(dt)||dt<=0)return;
    if(deck.active&&!deckAvailable())deck.reset();
    const drive=deck.tick(input,dt,others?.active?.plan.scale??BERTH.scale,!others?.active);
    if(pierHelm&&(access?.active||others?.active)){
      pierHelm.tick(player,cam,drive,follow&&!deck.active,dt,t);
      return;
    }
    if(!pilot.active)return;
    time=t;
    pilot.tick(drive,dt);
    if(lastDeparture&&range(pilot,lastDeparture.approach)>95)lastDeparture=null;
    updatePose(dt);
    if(pilot.onPier&&pilot.port){
      const port=pilot.port,back=pilot.phase!=='reboard';
      const entry=back?0:entryWalk,start=back||entry?port.site:from;
      const approach=range(start,port.gate),bridge=range(port.gate,seat);
      // Ease just the first and last steps. A full smoothstep on a 44 m
      // pier makes the actor skate at the middle and crawl at both ends.
      const k=pilot.progress,edge=.045;
      const raw=k<edge?k*k/(2*edge):k>1-edge?1-edge-(1-k)**2/(2*edge):k-edge/2;
      const travelled=(entry+approach+bridge)*raw/(1-edge)-entry;
      const enter=entry>0?Math.min(1,1+travelled/entry):1;
      const step=approach>1e-6?THREE.MathUtils.clamp(travelled/approach,0,1):1;
      const over=THREE.MathUtils.clamp((travelled-approach)/bridge,0,1);
      player.pos.x=mix(mix(mix(from.x,start.x,enter),port.gate.x,step),seat.x,over);
      player.pos.z=mix(mix(mix(from.z,start.z,enter),port.gate.z,step),seat.z,over);
      const walk=port.heading+(back?Math.PI:0);
      const turn=port.heading+(back?-1:1)*Math.PI/2;
      const facing=walk+angle(turn-walk)*blend((travelled-approach+.55)/1.1);
      const first=back?walk:from.heading;
      const toward=first+angle(facing-first)*blend(k/.06);
      player.heading=toward+angle(port.heading-toward)*blend((over-.61)/.39);
    }else if(pilot.crossing||!pilot.active){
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
      player.pos.x=seat.x;player.pos.z=seat.z;player.heading=Math.PI/2-pose.yaw+deck.facing;
    }
    lastFoot.x=player.pos.x;lastFoot.z=player.pos.z;
    if(follow&&!deck.active&&cam.idle>1.2){
      // No automatic orbit while stopped or looking around. The controls
      // are relative to the hull, so astern propulsion never spins the view.
      // Look past the weather edge of the cloth in open water. The
      // player can still override the trailing angle by looking around.
      const target=pilot.onPier?player.heading:pilot.phase==='land'||!pilot.active?0:pilot.heading+.245*blend(pilot.hoist);
      if(pilot.phase!=='free'||Math.abs(pilot.speed)+Math.abs(pilot.turn)>.05)
        cam.yaw+=angle(target-cam.yaw)*(1-Math.exp(-dt*2.28));
    }
  }

  const objective=()=>{
    if(pilot.alert==='fleet')return 'Passagem de barcos';
    if(pilot.alert==='edge'){
      if(!pilot.chart)return pilot.shallow?'Águas rasas':'Limite da região';
      return pilot.chart.atLimit(pilot.x,pilot.z)?'Limite da região':'Águas rasas';
    }
    switch(pilot.phase){
      case 'board':return 'Embarcando';
      case 'launch':return 'Saindo do cais';
      case 'brake':case 'return':case 'voyage':return pilot.port?.site.label??(pilot.chart?'Voltando a Cafarnaum':'De volta ao cais');
      case 'anchor':return 'Atracando';
      case 'reboard':case 'depart':return 'Embarcando';
      case 'quay':return 'Chegada ao '+pilot.port!.site.label;
      case 'dock':return 'Atracando';
      case 'moored':return 'Barco atracado';
      case 'land':return 'Desembarcando';
      default:return pilot.canvas?'Navegando à vela':'Remando no lago';
    }
  };
  function view(touch:boolean):RoamView{
    if(deck.active){
      const guide=touch?'Use o analógico para andar. Toque em Voltar ao leme para pilotar.':
        'A e D para andar de um bordo ao outro. Use E para voltar ao leme.';
      return {kind:'free',objective:deck.returning?'Voltando ao leme':'No convés',dist:null,line:null,
        narrative:guide,guidance:guide,routes:[]};
    }
    const passage=pierHelm?.view(touch);
    if(passage)return passage;
    if(others?.active)return others.view(touch);
    const distance=range(pilot.onPier?lastFoot:seat,goal());
    // Dots use the same corners the automatic pilot will follow, then
    // enter the channel stern first and cross the boarding plank.
    const p=pilot.port;
    const way=p?(pilot.phase==='depart'?[pilot,p.approach]:
      pilot.onPier?[lastFoot,...(pilot.phase==='quay'?[p.site]:[p.gate,p.berth])]:
      [pilot,...(pilot.phase==='voyage'?pilot.waypoints.slice().reverse():[]),p.berth,p.gate,p.site]):
      pilot.rolling?[pilot,...pilot.waypoints.slice().reverse(),BERTH,BOAT_SPOT]:[pilot,BERTH,BOAT_SPOT];
    const routes=pilot.secured||pilot.phase==='brake'&&p?[]:way.slice(1).map((point,i)=>({
      ax:way[i].x,az:way[i].z,bx:point.x,bz:point.z,r:1,
    }));
    const control=touch?'Mova o analógico para remar e vire para os lados.':'W e S para remar. A e D para virar. Shift dá mais força.';
    let message=control+' A distância indica o cais.';
    if(pilot.phase==='return'||pilot.phase==='brake')message='O barco refaz a rota segura. Retome os remos para mudar de rumo.';
    else if(pilot.phase==='dock')message='O barco está entrando de ré no canal de atracação.';
    else if(pilot.phase==='moored')message='Escolha Desembarcar para voltar à vila.';
    else if(pilot.alert)message=pilot.alert==='edge'?'Vire para o lago ou reme de ré.':'Dê passagem aos barcos. Vire ou reme de ré.';
    if(pilot.chart){
      const cycle=touch?'Toque em Trocar ação':'Use Q para trocar de ação e E';
      if(pilot.auto||pilot.phase==='brake')
        message=(pilot.pace>3.9?'Travessia acelerada 4×. ':'')+'O piloto conduz até o cais. Assuma o leme para mudar de rumo.';
      else if(pilot.onPier)message=pilot.phase==='quay'?'Explore a margem. Volte a este cais para embarcar.':'Caminhando até a embarcação.';
      else if(pilot.alert==='edge')message=pilot.chart.atLimit(pilot.x,pilot.z)?
        'Volte para o centro do lago ou escolha um porto.':'O fundo está raso. Vire para o lago ou reme de ré.';
      else if(pilot.phase==='free'&&!pilot.alert){
        message=pilot.canvas?(touch?'Vire com o analógico. Puxe para trás para frear.':'A e D viram o leme. S freia. Shift acelera o tempo em águas abertas.'):
          cycle+' para escolher outro porto ou voltar a Cafarnaum.';
      }
    }
    if(pilot.phase==='free'&&!pilot.alert&&pilot.canSwim)
      message=touch?'Pule no convés ou incline o analógico para o lado e toque em Nadar.':
        'Pule no convés com Espaço. Segure A ou D e aperte Espaço para saltar na água.';
    const remaining=pilot.chart&&pilot.auto?
      routes.reduce((sum,line)=>sum+Math.hypot(line.bx-line.ax,line.bz-line.az),0):distance;
    return {kind:'free',objective:objective(),dist:pilot.secured?null:remaining,
      line:null,narrative:message,guidance:message,routes};
  }
  function gesture(){
    if(boarding()||deck.active)return;
    if(others?.active)return secondaryRig?.gesture();
    if(!pilot.rowing&&!pilot.flying)return pilot.active?undefined:quays?.gesture();
    // Fade from the oar grips into the sheets as the yard fills. The
    // same targets in reverse return the wrists before the next stroke.
    const k=pilot.effort,trim=THREE.MathUtils.smoothstep(pilot.hoist,.025,.32);
    const tug=.032*Math.sin(time*1.61);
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
        mix(mix(-.24,sign*(.187+.021*motion*pull),reach),sign<0?-.27:.251,trim),
        mix(mix(1.055,1.094+.227*motion*pull,reach),sign<0?1.16+tug:1.03-tug,trim),
        mix(mix(-.184,-.335+.115*Math.cos(pilot.stroke)*k*drive,reach),sign<0?-.311+tug:-.25-tug,trim),
      ];
    };
    return {reach:mix(.52,.45,trim),lift:mix(.25,.26,trim),oars:{left:hand(-1),right:hand(1)}};
  }
  function hands(hero:THREE.Group){
    if(boarding()||deck.active)return;
    if(others?.active){if(secondaryRig?.hands(hero))sound?.();return;}
    if(!rig)return;
    const splashes=rig.hands(hero,pilot,pose,time);
    if(pilot.flying&&hero.visible){
      const palms=rig.palms();
      if(palms)sails?.hands(palms);
    }
    if(splashes>splashCount&&time-lastSplash>.32){
      lastSplash=time;sound?.();
    }
    splashCount=splashes;
  }
  return {
    mooring:others?.mooring,access,loan:others?.loan,handoff:others?.handoff,
    pierTasks:()=>pierHelm?.tasks()??[],
    setPierOccupancy:(busy:(x:number,z:number)=>boolean)=>pierHelm?.setOccupied(busy),
    get piers():readonly Port[]{return pilot.chart?.ports??[];},
    quayBlocked:(x:number,z:number)=>!!quays?.blocked(x,z),
    prepareFleet:(t:number,dt:number,story?:FloatPose)=>others?.prepare(t,dt,story,pose),
    moved:(id:number)=>others?.read(id),
    markers:()=>{
      const points=others?.markers()??[];
      if(pilot.phase==='floating')points.push({x:pose.x,z:pose.z,label:'Barco de pesca fundeado'});
      return points;
    },
    get helm(){return others?.active?.id??(pilot.active?SKIFF:null);},
    get released(){return others?.latest??SKIFF;},
    get helmPose(){return others?.pose??pose;},
    get anchored(){return others?others.anchored:pilot.phase==='floating';},
    get anchorPoint(){return others?.anchor??seat;},
    get sailTrim(){return others?.active?.trim??pilot.hoist;},
    get manual(){return others?.active?!others.mooring.channel:pilot.phase==='free';},
    get canHop(){return others?.active?!others.mooring.channel:pilot.canHop;},
    get canSwim(){return others?.active?!others.mooring.channel&&!!others.active.landing(others.seat):pilot.canSwim;},
    get velocity(){return others?.active?.velocity??pilot.velocity;},
    clearSide:(side:number)=>(!deck.active||deck.z*side>=-.12)&&(others?others.clearSide(side):pilot.clearSide(side)),
    secure:(portId?:string|null)=>{
      deck.reset();pierHelm?.reset();others?.secure();pilot.secure(portId);preferred=lastDeparture=null;preferHome=false;updatePose();
    },
    get seat(){return others?.active?others.seat:seat;},
    get walkSpeed(){return deck.speed;},
    get walking(){return deck.active;},
    dropAnchor:(side=1)=>{
      if(deck.active&&deck.z*side<-.12)return false;
      const ok=others?others.release(side):pilot.dropAnchor(side);
      if(ok)deck.reset();
      return ok;
    },
    berth:(id:number)=>{
      if(pilot.active||others?.active)return null;
      if(id===SKIFF)return seat;
      return others?.mooring.swimmable(id)?others.point(id):null;
    },
    takeHelm:(id=SKIFF)=>{
      if(pilot.active||others?.active)return false;
      if(isPilotBoat(id))return !!others?.take(id);
      if(id!==SKIFF)return false;
      if(pilot.phase==='ashore')lastDeparture=pilot.port;
      return pilot.climbAboard();
    },
    get spot(){return spot();},
    get goal(){return goal();},
    get voyage(){return voyage();},
    useLake,ports,setDestination,restorePort,deckHeight,blocked,quayRay,quaySolid,floor,targets,use,tick,view,
    get pose(){return pilot.active||pilot.phase==='ashore'||pilot.phase==='floating'?pose:undefined;},
    get secured(){return pilot.secured;},
    get landedPier(){return pilot.onPier?pilot.port:null;},
    get active(){return isAboard();},
    get crossing(){return pilot.crossing||boarding();},
    get gesture(){return gesture();},
    get zoom(){return boarding()?.12:others?.active?1:blend(pilot.progress);},
    hands,onImpact:others?.onImpact,onSplash:(notify:()=>void)=>{sound=notify;},
    update:(t:number,p:Vec2,light:number)=>{
      if(others?.active&&!secondaryRig)secondaryRig=createFreeBoatRig(group,mats,mobile,sample,
        terrain?(x,z)=>renderedGroundHeight(terrain,x,z):undefined);
      secondaryRig?.update(boarding()||deck.active?null:others?.active??null,others?.pose??null,t,light,others?.mooring.channel);
      if(!pilot.active&&(pilot.phase==='ashore'||rig||range(p,BERTH)<(mobile?185:286))){
        const dt=Math.max(0,t-time);time=t;
        if(pilot.phase==='floating')pilot.drift(dt);
        if(pilot.phase!=='ashore'||dt>0)updatePose(dt);
      }
      quays?.update(t,p,others?.mooring);
      sails?.update(p,pilot,pose,time);
      if(!rig){
        if(!pilot.active&&range(p,BERTH)>(mobile?38:64))return;
        rig=rowingRig(group,mats,mobile,sample);
      }
      rig.update(p,light,pilot,pose,time,deck.active);
    },
    snapshot:()=>({
      deck:deck.snapshot(),sway:others?.active?.sway??pilot.sway,
      phase:boarding()?'gangway':others?.mooring.channel?others.mooring.state(others.mooring.channel.id):others?.active?'free':pilot.phase,
      walk:access?.diagnostics(),assisted:pierHelm?.automatic()??false,active:isAboard(),spot:spot(),goal:goal(),voyage:voyage(),
      pose:{...others?.pose??pose},speed:others?.active?.speed??pilot.speed,heading:others?.active?.heading??pilot.heading,
      helm:others?.active?.id??(pilot.active?SKIFF:null),fleet:others?.snapshot(),auxiliary:secondaryRig?.snapshot(),
      quays:quays?.snapshot(),rampFold:pilot.rampFold,turn:others?.active?.turn??pilot.turn,
      effort:pilot.effort,alert:pilot.alert,travelled:pilot.distance,trips:pilot.excursions,
      path:pilot.waypoints.map(v=>({...v})),support:(others?.active?others.seat:seat).toArray(),...rig?.snapshot()??{splashes:0,oars:[]},
    }),
  };
}
