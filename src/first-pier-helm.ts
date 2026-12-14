import {firstPierAccess,pierNames} from './first-pier-access.ts';
import {PIER_BOATS,isPierBoat,type FirstPierChannel} from './first-pier-channel.ts';
import {isRegionalBoat,regionalBoatId,regionalSite,type MooringBoat} from './regional-boat.ts';
import {boatName,type freeBoatPlay} from './free-boat-play.ts';
import type {PilotInput} from './harbor-ride-pilot.ts';
import type {RoamView} from './hud.ts';
import type {Vec2} from './missions.ts';
import type {Target} from './interactions.ts';

type Player={pos:Vec2;heading:number};
type Fleet=ReturnType<typeof freeBoatPlay>;
const describe=(activity:string,objective:string,guidance:string,dist:number|null=null):RoamView=>
  ({kind:'free',activity,objective,guidance,narrative:guidance,dist,line:null,routes:[]});

/** One reversible passage per berth. The rail occupies only the narrow
 * channel. An explicit assist can hold the oar on a phone or keyboard.
 * The first manual input takes over without switching boat or direction. */
export function firstPierHelm(fleet:Fleet){
  const m=fleet.mooring;
  let occupied=(x:number,z:number)=>false;
  const access=firstPierAccess(m,(x,z)=>occupied(x,z));
  let assist:FirstPierChannel|null=null;
  const automatic=()=>!!assist&&assist===m.channel;
  const landing=()=>m.channel?.stage==='tied';
  const active=()=>access.active||!!m.channel;
  const name=(id:MooringBoat)=>isPierBoat(id)?pierNames[id]:regionalSite(id).label.slice('Porto de '.length);
  const mapTags=(id:MooringBoat)=>isRegionalBoat(id)?{port:name(id),vessel:'Barca de carga'}:{vessel:boatName(id)};
  function tasks(){
    const p=fleet.active;
    if(access.active||m.channel)return [];
    if(p&&(isPierBoat(p.id)||isRegionalBoat(p.id))){
      const {x,z}=m.gate(p.id);
      return [{id:p.id,kind:'dock' as const,x,z,label:'Canal · '+name(p.id),...mapTags(p.id)}];
    }
    return [...PIER_BOATS,...m.ports.map(regionalBoatId)].filter(id=>m.canBoard(id)).flatMap(id=>{
      const pos=access.spot(id);
      return pos?[{id,kind:'board' as const,x:pos.x,z:pos.z,label:'Embarque · '+name(id),...mapTags(id)}]:[];
    });
  }
  function targets(pos:Vec2):Target[]{
    if(access.active||landing())return [];
    if(!fleet.active)return access.targets(pos);
    const action=(id:string,label:string):Target=>({id:'ride:'+id,kind:'act',label,anchor:{...pos},height:fleet.seat.y,available:true});
    const ch=m.channel;
    if(ch){
      const list:Target[]=[];
      if(ch.stage!=='blocked')list.push(automatic()?action('hold','Parar manobra'):
        action('assist',ch.fromLake?'Concluir atracação':'Concluir saída'));
      if(ch.atStart)list.push({...action('abort',ch.fromLake?'Manter no lago':'Descer no cais'),explicit:list.length>0});
      return list;
    }
    const list=fleet.targets();
    if(m.capture()?.ready)list.unshift(action('moor','Atracar no cais'));
    return list;
  }
  function use(id:string,player:Player,carrying:boolean,leading:boolean){
    if(access.active)return null;
    const ch=m.channel;
    if(ch&&!ch.finished){
      if(id==='ride:abort'&&ch.atStart&&m.cancel()){
        assist=null;
        return ch.fromLake?'Leme livre.':'Amarras presas. Voltando ao cais.';
      }
      if(id==='ride:hold'&&automatic()){assist=null;return 'Manobra em pausa. Use o movimento para continuar.';}
      if(id==='ride:assist'&&ch.stage!=='blocked'){
        assist=ch;return 'Remando pelo canal. Mova-se para assumir o leme.';
      }
      return null;
    }
    if(id==='ride:moor'){
      if(!m.dock())return 'Aproxime-se da entrada do canal e reduza a velocidade.';
      assist=null;
      return 'Canal de entrada. A manobra pode ser interrompida ou invertida.';
    }
    return access.use(id,player,carrying,leading);
  }
  function tick(body:Player,cam:Parameters<Fleet['tick']>[1],input:PilotInput,follow:boolean,dt:number,time:number){
    if(dt<=0)return;
    const ch=m.channel;
    if(assist!==ch||Math.hypot(input.move.x,input.move.y)>.1)assist=null;
    const drive=assist?{move:{x:0,y:assist.inputSign},run:false}:input;
    if(fleet.active)fleet.tick(body,cam,drive,follow&&!access.active&&!landing(),dt,time);
    if(m.channel!==ch||ch?.hit||ch?.finished)assist=null;
    if(landing()||access.active)access.tick(body,dt);
  }
  function view(touch:boolean):RoamView|null{
    const crossing=access.diagnostics();
    if(crossing||landing()){
      const id=crossing?.id??m.channel!.id,back=!crossing||crossing.back||crossing.returning;
      const help=!crossing||crossing.blocked?'Aguardando espaço livre na passarela.':
        back?'Aguarde o fim da travessia para seguir a pé.':'A prancha acompanha o movimento do barco.';
      return describe(boatName(id),back?'Voltando ao cais':'Embarcando',help);
    }
    const ch=m.channel;
    if(ch){
      const pct=Math.round(100*(ch.fromLake?1-ch.progressRatio:ch.progressRatio));
      const direction=touch?(ch.inputSign>0?'o analógico para cima':'o analógico para baixo'):(ch.inputSign>0?'W ou ↑':'S ou ↓');
      const help=ch.stage==='blocked'?(ch.atStart?'Aguarde ou cancele a manobra.':'Inverta o movimento para voltar pelo canal.'):
        automatic()?'Use o movimento para assumir ou pare a manobra.':
        'Segure '+direction+(ch.inputSign<0?' para dar ré.':' para avançar.')+' Solte para parar.';
      return describe(name(ch.id)+' · '+pct+'%',ch.stage==='blocked'?'Canal ocupado':
        ch.fromLake?'Atracando':'Saindo do cais',help);
    }
    const station=m.capture();
    if(!station||!fleet.active)return null;
    const label=boatName(fleet.active.id);
    if(station.range<=2){
      return describe(label,station.ready?'Entrada do canal':'Reduza para atracar',
        station.ready?'Escolha Atracar no cais para retornar à passarela.':'Solte o movimento até o casco perder o embalo.');
    }
    if(station.range<13&&!fleet.active.hit){
      return describe(label,'Leme livre','Aproxime-se devagar da marca do canal para atracar. Para nadar, salte para a lateral livre.',Math.round(station.range));
    }
    return null;
  }
  function reset(){assist=null;access.clearTrip();}
  return {access,targets,use,tick,view,tasks,reset,active,automatic,landing,
    setOccupied:(busy:typeof occupied)=>{occupied=busy;}};
}
