import type {Vec2} from './missions.ts';
import type {Target} from './interactions.ts';
import type {MapPin} from './cartography.ts';
import {DIVE_PIN,diveAt} from './worldmap-dive.ts';
import {recordStage,savedStage,type WorldState} from './world-state.ts';
import type {StableStage} from './encounters.ts';

// A local, fictional favour. The person, the fixed stone and the marker
// are three different things. A chart position never grants an action.
export const ANCHOR_ID='cafarnaum-pedra-do-cedro';
export const FLOAT_ID='cafarnaum-anil-na-agua';
export const CEDRO=8;
export const CEDRO_LABEL='Pescador · Cedro';
export type AnchorStage=StableStage|'marked'|null;
export type AnchorStep='ask'|'look'|'tell'|'tie';
export type AnchorAt={pos:Vec2;owner?:Target|null;bed?:Vec2&{y:number};rootY?:number;
  diving?:boolean;rising?:boolean;offset?:number;remaining?:number};
type Spoken={speaker:string;line:string;seconds:number};
type Result=Spoken&{next:Exclude<AnchorStage,null>};
type Offer=Target&{step:AnchorStep};
const dist=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);

export function anchorStage(s:WorldState):AnchorStage{
  const first=savedStage(s,ANCHOR_ID);
  return first==='completed'&&savedStage(s,FLOAT_ID)==='completed'?'marked':first;
}
export function saveAnchor(s:WorldState,next:Result['next'],now:number){
  return next==='marked'?(anchorStage(s)==='completed'?recordStage(s,FLOAT_ID,'completed',now):s):
    recordStage(s,ANCHOR_ID,next,now);
}

export function anchorOffer(stage:AnchorStage,c:AnchorAt|null,contact=false):Offer|null{
  if(!c)return null;
  if(c.diving){
    const {pos,bed,rootY,offset,remaining}=c;
    if(!bed||rootY===undefined||offset===undefined||remaining===undefined||c.rising)return null;
    const above=rootY-bed.y,d=dist(pos,bed);
    if(!(d<=3.65&&above>.58&&above<2.05&&offset>=.93&&remaining>(contact?0:.94)))return null;
    const tie=stage==='completed';
    if(tie&&!contact&&remaining<6)return null;
    const step=tie?'tie':'look';
    return {step,id:'anchor:'+step,kind:'act',label:tie?'Prender a boia':'Examinar âncora',
      anchor:{x:bed.x,z:bed.z},height:bed.y,available:true};
  }
  const owner=c.owner;
  if(stage!==null&&stage!=='returned'||!owner?.available||owner.kind!=='talk'||owner.id!=='crew:'+CEDRO||
    !Number.isFinite(owner.height)||!(dist(c.pos,owner.anchor)<=6.5))return null;
  const telling=stage==='returned',step=telling?'tell':'ask';
  return {...owner,step,id:'anchor:'+step,label:telling?'Contar da âncora':'Perguntar da corda'};
}

export function useAnchor(stage:AnchorStage,id:string,c:AnchorAt|null,contact=false):Result|null{
  const offered=anchorOffer(stage,c,contact);
  if(!offered||offered.id!==id)return null;
  switch(offered.step){
    case 'ask':return {next:'accepted',speaker:'Pescador do Cedro',seconds:5.1,
      line:'Perdi uma âncora no fundo de pedra. A corda tem duas voltas de anil, como esta aqui.'};
    case 'tell':return {next:'completed',speaker:'Pescador do Cedro',seconds:5,
      line:'Duas voltas de anil? É a minha! Leve esta boia e prenda na pedra. Depois eu puxo.'};
    case 'tie':return {next:'marked',speaker:'Dois fios de anil',seconds:3.65,
      line:'A boia vai mostrar ao pescador onde está a pedra.'};
    case 'look':return {next:stage==='marked'?stage:'returned',speaker:'Âncora de pedra',
      seconds:4.15,line:stage==='marked'?'O cabo da boia está firme nas duas voltas de anil.':
        'Duas voltas de fio azul. A mesma marca do barco Cedro.'};
  }
}

export function anchorGoal(stage:AnchorStage,owner:()=>Vec2|null):MapPin|null{
  if(stage==='accepted'||stage==='completed')return DIVE_PIN;
  if(stage!=='returned')return null;
  const pos=owner();
  return pos&&Number.isFinite(pos.x+pos.z)?{x:pos.x,z:pos.z,label:CEDRO_LABEL}:null;
}
export function anilPin(p:MapPin|null){return !!diveAt(p)||p?.label===CEDRO_LABEL;}

/** Never overwrite a waypoint for somebody else or start auto-travel.
 * If the crew portrait hasn't loaded, keep the previous marker. */
export function afterAnchor(pin:MapPin|null,busy:boolean,next:AnchorStage,goal:MapPin|null){
  if(busy||pin&&!anilPin(pin))return pin;
  if(next==='marked')return null;
  return goal??pin;
}

export function anilObjective(s:AnchorStage){
  return s==='accepted'?'Procure a âncora':s==='returned'?'Avise o pescador do Cedro':
    s==='completed'?'Prenda a boia na âncora':null;
}

export function anchorHint(o:Offer|null,selected:string|null,touch:boolean){
  if(!o)return null;
  if(o.id===selected)return (touch?'Toque em “'+o.label+'”':'Use E')+' para confirmar.';
  return (touch?'Toque em Trocar ação':'Use Q')+' para escolher “'+o.label+'”.';
}

/** The chart doubles as a reminder when reloading in the middle of the
 * favour. It never invents a location for an unavailable character. */
export function anchorGuide(stage:AnchorStage){
  if(stage==='accepted')return 'O pescador perdeu uma âncora. Mergulhe aqui e procure a corda com duas voltas de anil.';
  if(stage==='returned')return 'Você encontrou a âncora. Busque “Cedro” em Barcos e avise o pescador na popa.';
  if(stage==='completed')return 'Você tem a boia. Volte à pedra e escolha Prender a boia no início do mergulho.';
  if(stage==='marked')return 'A boia de anil ficou presa à âncora. Procure o cabo entre a boia e a pedra.';
  return null;
}
