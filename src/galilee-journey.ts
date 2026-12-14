import {marketSquare} from './galilee-access.ts';
import {GALILEE_SITES} from './galilee-sites.ts';
import {LIMIT,type Household} from './household.ts';
import {headingTo,reach,type Target} from './interactions.ts';
import type {Service,Station} from './market-layout.ts';
import {MarketPlay} from './market-play.ts';
import type {Vec2} from './missions.ts';
import type {Pin} from './navigation.ts';

export type JourneyView={
  active:boolean;started:boolean;completed:number;leg:number;total:number;cycle:number;
  title:string;story:string;objective:string;detail:string;from:string;to:string;goods:string;
  reward:number;station:Station;pin:Pin;stage:'collect'|'exchange'|'pickup'|'deliver';
};

type Goods='bread'|'water'|'figs'|'grain';
type ServiceKey=Exclude<Service,'seat'>;
type Market={name:string;stalls:Record<ServiceKey,Station>};
type Supply={goods:Goods;name:string;origin:ServiceKey;recipient:ServiceKey;price:number;received:string};
const supplies:Supply[]=[
  {goods:'bread',name:'pão',origin:'bakery',recipient:'grains',price:1,received:'Pão entregue'},
  {goods:'water',name:'água',origin:'well',recipient:'potter',price:0,received:'Água entregue'},
  {goods:'figs',name:'figos',origin:'fruit',recipient:'fish',price:1,received:'Figos entregues'},
  {goods:'grain',name:'grãos',origin:'grains',recipient:'bakery',price:0,received:'Grãos entregues'},
];

// Editorial fiction for free exploration. No verse, encounter flag or
// scripture progression is read or modified by this circuit.
const first=[
  {town:'chorazin',supply:0,title:'A primeira fornada',
    story:'Quem debulha o trigo em Corazim vai trabalhar até tarde. Na Rua do lago, o pão acaba de sair do forno.'},
  {town:'bethsaida',supply:1,title:'Água para o barro',
    story:'Na oficina de Betsaida, a argila secou ao sol. A água do poço de Corazim vai amolecer o barro para a próxima leva de jarros.'},
  {town:'gennesaret',supply:2,title:'A volta dos barcos',
    story:'Na margem de Genesaré, uma tripulação vai dividir os figos de Betsaida depois de puxar as redes.'},
  {town:'magdala',supply:3,title:'O trigo do vale',
    story:'Em Magdala, já há lenha junto ao forno. Só falta chegar o trigo de Genesaré para começar a moagem.'},
  {town:'tiberias',supply:0,title:'Do forno ao lago',
    story:'A feira de Tibérias espera o pão de Magdala. Siga pela margem ou embarque no porto para levar a fornada.'},
  {town:'capernaum',supply:2,title:'De volta à mesa',
    story:'Na mesa de Cafarnaum onde a viagem começou, a próxima fornada vai levar figos de Tibérias.'},
] as const;

// Smaller market stories for later rounds. The displayed place names always
// come from the current order, even after loading it on a later visit.
const later:Record<Goods,[string,string][]>={
  bread:[
    ['Pausa na debulha','O trabalho em {to} vai até tarde. Quem debulha o trigo espera o pão de {from} para a pausa.'],
    ['À sombra da banca','Os carregadores de {to} já empilharam os sacos de grãos. Vão dividir à sombra o pão de {from}.'],
    ['A mesa comprida','A feira de {to} termina com uma ceia. A banca de grãos ficou de levar o pão de {from}.'],
  ],
  water:[
    ['A alça da ânfora','Em {to}, a alça de uma ânfora rachou antes da queima. A oficina pediu água de {from} para amassar mais argila.'],
    ['A marca no barro','A oficina de {to} vai marcar os jarros da feira. Falta água do poço de {from} para umedecer o barro.'],
    ['Jarros novos','Os jarros de {to} estão quase prontos. Uma porção de água de {from} basta para alisar as bordas.'],
  ],
  figs:[
    ['Depois da salga','Quem salga o pescado em {to} espera uma encomenda doce. Há figos frescos na feira de {from}.'],
    ['O cesto emprestado','A banca de pescados de {to} emprestou um cesto à feira de {from}. Ele volta cheio de figos.'],
    ['Para a estrada','Os viajantes vão buscar peixe em {to}. Pediram também figos de {from} para comer na volta.'],
  ],
  grain:[
    ['Peneira nova','Na mesa do pão de {to}, vão experimentar uma peneira nova com o trigo de {from}.'],
    ['O forno da rua','Em {to}, várias casas dividem um forno. A banca do pão recebe os grãos de {from} para a próxima fornada.'],
    ['A pedra do moinho','Em {to}, a pedra do moinho foi trocada. A primeira farinha vai sair do trigo de {from}.'],
  ],
};

const distance=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
const services:ServiceKey[]=['bakery','well','grains','fruit','fish','potter'];
function counter(market:MarketPlay,s:Station,p:Vec2){
  return market.targets(p).find(t=>t.id==='station:'+s.id);
}
function accessible(life:Household,t:Target|undefined,p:Vec2){
  if(!t)return false;
  const {physics}=life,height=physics.heightAt(p.x,p.z);
  return Number.isFinite(height)&&!physics.blocked(p.x,p.z)&&reach(t,
    {pos:p,height,heading:headingTo(p,t.anchor)},
    {clearLine:(a,b)=>physics.clearLine(a,b),deepWater:()=>height<0}).ok;
}
function markets(stations:readonly Station[],life:Household,market:MarketPlay):Market[]|null{
  const result:Market[]=[];
  const core={name:'Cafarnaum',square:marketSquare};
  for(const order of first){
    const site=order.town==='capernaum'?core:GALILEE_SITES.find(s=>s.id===order.town);
    if(!site)return null;
    // The street fishmonger in Tiberias has a two-way departure. A stall
    // between the grain counter and the bench traps the walking guide.
    const nearby=stations.filter(s=>distance(s.approach,site.square)<80&&
      (site===core||s.district===(order.town==='tiberias'&&s.kind==='fish'?site.name:'Praça de '+site.name)));
    nearby.sort((a,b)=>distance(a.approach,site.square)-distance(b.approach,site.square)||a.id-b.id);
    const stalls={} as Record<ServiceKey,Station>;
    for(const kind of services){
      // Keep existing route destinations when more counters become usable
      // on foot. The guide still requires clear sight to the physical edge.
      const match=nearby.find(s=>{
        if(s.kind!==kind)return false;
        const target=counter(market,s,s.approach);
        return target&&accessible(life,{...target,sight:undefined},s.approach);
      });
      if(!match)return null;
      stalls[kind]=match;
    }
    result.push({name:site.name,stalls});
  }
  return result;
}

type Order={title:string;story:string;from:Market;to:Market;item:Supply;recipient:Station;reward:number};
function orderAt(towns:Market[],completed:number):Order{
  const n=first.length,leg=completed%n,round=Math.floor(completed/n);
  // Unrank a permutation of the five other towns. A stride coprime to 5!
  // visits every ordering before repeating. The last stop is always home,
  // so the next round begins at the market where the player actually is.
  const rest=towns.slice(0,-1),home=towns[n-1],path=[home];
  let rank=round%120*31%120;
  while(rest.length){
    const k=rank%rest.length;
    rank=Math.floor(rank/rest.length);
    path.push(rest.splice(k,1)[0]);
  }
  path.push(home);
  const from=path[leg],to=path[leg+1],story=first[leg];
  const item=supplies[(story.supply+round)%supplies.length];
  const recipient=to.stalls[round===0&&leg===n-1?'bakery':item.recipient];
  const metres=distance(from.stalls[item.origin].approach,recipient.approach);
  // Use straight-line distance for the fee. No penalty for taking the boat,
  // stopping to explore or choosing the long way around the lake.
  const reward=2+item.price+Math.floor(metres/5000);
  if(!round)return {title:story.title,story:story.story,from,to,item,recipient,reward};
  const options=later[item.goods];
  const [title,text]=options[(leg+Math.floor(round/supplies.length))%options.length];
  return {title,story:text.replace('{from}',from.name).replace('{to}',to.name),from,to,item,recipient,reward};
}

type Slot=Pick<Storage,'getItem'|'setItem'>;
type Progress={v:1;active:boolean;completed:number;packed:boolean};
const initial=():Progress=>({v:1,active:false,completed:0,packed:false});
const advance=(state:Progress):Progress=>({...state,packed:!state.packed,completed:state.completed+Number(state.packed)});
const cap=9_999_999; // Household.decode accepts trade counters strictly below 10^7.
type Field=Goods|'coins';
type Change={field:Field;before:number;after:number};
function amount(life:Household,k:Field){return k==='coins'||k==='figs'?life.trade[k]:life.bag[k];}
function assign(life:Household,k:Field,value:number){
  if(k==='coins'||k==='figs')life.trade[k]=value;
  else life.bag[k]=value;
}
function balanceAfter(order:Order,packed:boolean,field:Field,before:number){
  if(packed)return field==='coins'?Math.min(cap,before+order.reward):null;
  if(field==='coins')return order.item.price?before-order.item.price:null;
  if(field!==order.item.goods)return null;
  if(before)return before-1;
  // Fill one canteen or take two handfuls from the grain stall. One
  // portion travels in the sealed parcel and the rest goes into the bag.
  if(field==='water')return LIMIT-1;
  if(field==='grain')return 1;
  return null;
}

// The village and this optional journey have independent storage keys. A
// short intent records the one balance that must change on pickup/delivery.
// If the page closes between the writes, check the balance to know which
// side committed. Never restore money or objects from the journey record.
function restore(raw:string,life:Household,towns:Market[]){
  if(raw.length>512)return null;
  const value=JSON.parse(raw);
  if(value?.v!==1||!Number.isSafeInteger(value.completed)||value.completed<0||
    !Number.isSafeInteger(value.completed+1)||
    typeof value.active!=='boolean'||typeof value.packed!=='boolean')return null;
  const state:Progress={v:1,active:value.active,completed:value.completed,packed:value.packed};
  if(value.pending===undefined)return {state,recovered:false};
  if(!state.active||!value.pending)return null;
  const {field,before,after}=value.pending;
  if(!['bread','water','figs','grain','coins'].includes(field)||before===after||
    ![before,after].every(x=>Number.isInteger(x)&&x>=0&&x<=(field==='coins'||field==='figs'?cap:LIMIT)))return null;
  if(balanceAfter(orderAt(towns,state.completed),state.packed,field,before)!==after)return null;
  const balance=amount(life,field);
  if(balance!==before&&balance!==after)return null;
  return {state:balance===before?state:advance(state),recovered:true};
}

type Task={stage:JourneyView['stage'];station:Station;label:string;objective:string;detail:string};
function task(order:Order,packed:boolean,life:Household):Task{
  const {item,from,to,recipient}=order;
  if(packed)return {stage:'deliver',station:recipient,label:'Entregar '+item.name,
    objective:'Leve '+item.name+' a '+to.name,
    detail:recipient.name+' em '+to.name+'. A encomenda viaja separada das suas provisões.'};
  const have=amount(life,item.goods)>0;
  if(item.price&&!have&&!life.trade.coins){
    if(life.bag.grain<2)return {stage:'collect',station:from.stalls.grains,label:'Grãos para a troca',
      objective:'Pegue grãos em '+from.name,detail:'Na banca de grãos, pegue dois punhados para trocar por uma moeda.'};
    return {stage:'exchange',station:from.stalls.fish,label:'Trocar grãos por moeda',
      objective:'Troque grãos em '+from.name,detail:'Na mesa de pescados, troque dois punhados de grãos por uma moeda para a compra.'};
  }
  const station=from.stalls[item.origin],where=station.name+' em '+from.name+'. ';
  if(have)return {stage:'pickup',station,label:'Separar '+item.name,
    objective:'Separe '+item.name+' em '+from.name,detail:where+'Use uma porção da sua bolsa para a encomenda.'};
  if(item.price)return {stage:'pickup',station,label:'Levar '+item.name+' · '+item.price+' moeda',
    objective:'Compre '+item.name+' em '+from.name,detail:where+'Compre para a viagem ou leve da sua bolsa.'};
  return {stage:'pickup',station,label:'Levar '+item.name,
    objective:(item.goods==='water'?'Tire água':'Pegue grãos')+' em '+from.name,
    detail:where+'Separe uma porção para a viagem e guarde o restante na bolsa.'};
}

export class GalileeJourney {
  private readonly towns:Market[]|null;
  private readonly life:Household;
  private readonly market:MarketPlay;
  private progress:Progress|null=null;
  private slot:Slot|null=null;
  private key='';
  private bound='';
  private invalid=false;
  private current:Order|null=null;
  local=false;

  constructor(stations:Station[],life:Household,market=new MarketPlay(stations,life)){
    this.towns=markets(stations,life,market);this.life=life;this.market=market;
  }
  bind(saveId:string,slot:Slot|null){
    this.progress=null;this.current=null;this.bound=saveId;this.key='gta.journey.r17.'+saveId;
    this.slot=this.life.local&&this.towns&&this.life.saveId===saveId?slot:null;
    this.local=!!this.slot;this.invalid=false;
    if(!this.slot||!this.towns)return;
    try{
      const raw=this.slot.getItem(this.key);
      if(raw===null)return;
      const result=restore(raw,this.life,this.towns);
      if(!result){this.invalid=true;this.local=false;return;}
      this.progress=result.state;
      if(result.recovered)this.write(result.state);
    }catch{this.invalid=true;this.local=false;}
  }
  private write(data:Progress&{pending?:Change}){
    if(!this.slot)return true;
    try{
      this.slot.setItem(this.key,JSON.stringify(data));this.local=true;return true;
    }catch{
      this.local=false;this.life.say('Não foi possível salvar a rota. Verifique o espaço do aparelho.');return false;
    }
  }
  private get order(){
    if(!this.towns||this.invalid||this.life.saveId!==this.bound)return null;
    return this.current??=orderAt(this.towns,this.progress?.completed??0);
  }
  view():JourneyView|null{
    const order=this.order;
    if(!order)return null;
    const {active,completed,packed}=this.progress??initial();
    const {from,to,item,title,story,reward}=order;
    const {station,stage,objective,detail}=task(order,packed,this.life);
    const pin={...station.approach,label:station.name+' · '+(packed?to:from).name};
    return {active,started:!!this.progress,completed,leg:completed%first.length+1,total:first.length,
      cycle:Math.floor(completed/first.length)+1,title,story,objective,detail,from:from.name,to:to.name,
      goods:item.name,reward:Math.min(reward,cap-this.life.trade.coins),station,pin,stage};
  }
  start():Pin|null{
    if(!this.order)return null;
    if(!this.progress?.active){
      const next={...(this.progress??initial()),active:true};
      if(!this.write(next))return null;
      this.progress=next;
    }
    return this.view()!.pin;
  }
  pause(){
    if(!this.order||!this.progress?.active)return false;
    const next={...this.progress,active:false};
    if(!this.write(next))return false;
    this.progress=next;return true;
  }
  targets(p:Vec2):Target[]{
    if(!this.progress?.active||!this.order||!Number.isFinite(p.x)||!Number.isFinite(p.z))return [];
    const {stage,station,label}=task(this.order,this.progress.packed,this.life);
    if(distance(p,station)>3.1)return [];
    // Reuse the precise physical counter anchor of the ordinary market
    // action. Cycling focus still offers that action next to the order.
    const t=counter(this.market,station,p);
    if(!t?.available)return [];
    const stock=stage==='pickup'&&amount(this.life,this.order.item.goods)>0?':stock':'';
    return [{...t,id:'journey:'+station.id+':'+this.progress.completed+':'+stage+stock,label}];
  }
  private transfer(order:Order,field:Field){
    const state=this.progress!,next=advance(state);
    const before=amount(this.life,field),after=balanceAfter(order,state.packed,field,before);
    if(after===null||after<0)return false;
    if(before!==after&&!this.write({...state,pending:{field,before,after}}))return false;
    assign(this.life,field,after);
    this.life.persist();
    if(this.slot&&!this.life.local){
      assign(this.life,field,before);this.write(state);
      this.life.say('A bolsa não pôde ser salva. Tente a entrega outra vez.');return false;
    }
    if(!this.write(next)&&before===after)return false;
    this.progress=next;this.current=null;
    return true;
  }
  use(id:string,p:Vec2){
    const [target]=this.targets(p),order=this.order;
    if(!target||target.id!==id||!order||!this.progress)return false;
    const life=this.life,{trade,bag}=life;
    if(!accessible(life,target,p))return false;
    const view=this.view()!;
    // The same two ordinary market trades always recover a missing fare.
    // The grain and coins stay in the regular bag until actually spent.
    if(view.stage==='collect'||view.stage==='exchange'){
      // A potter's jar can also be due at this stall. MarketPlay.use would
      // silently deliver it, although the button promises a grain trade.
      const {grain}=bag,{coins}=trade;
      if(view.stage==='collect')bag.grain+=2;
      else{bag.grain-=2;trade.coins++;}
      life.persist();
      if(this.slot&&!life.local){
        bag.grain=grain;trade.coins=coins;
        life.say('Não foi possível salvar a troca. Tente outra vez.');return false;
      }
      life.say(this.view()!.objective+'.');return true;
    }
    if(view.stage==='pickup'){
      const {goods,price}=order.item,have=amount(life,goods)>0;
      if(!this.transfer(order,!have&&price?'coins':goods))return false;
      life.say(this.view()!.objective+'. A encomenda está guardada.');return true;
    }
    if(!this.transfer(order,'coins'))return false;
    const paid=view.reward?' · +'+view.reward+(view.reward===1?' moeda':' moedas'):'';
    const end=view.leg===view.total?' Volta concluída!':'';
    life.say(order.item.received+' em '+view.to+paid+'.'+end+' '+this.view()!.objective+'.',5.6);
    return true;
  }
}
