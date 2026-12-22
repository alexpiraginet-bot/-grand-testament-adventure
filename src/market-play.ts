import {buildingPoint} from './world-layout.ts';
import {localPoint} from './dwelling-plan.ts';
import type {Vec2} from './missions.ts';
import type {Target} from './interactions.ts';
import type {Station,Service} from './market-layout.ts';
import type {Resident,StreetCrowd} from './residents.ts';
import {Household,PERIODS} from './household.ts';

const sq=(a:Vec2,b:Vec2)=>(a.x-b.x)**2+(a.z-b.z)**2;
const clamp=(x:number,extent:number)=>Math.max(-extent,Math.min(extent,x));
const names:Record<Service,string>={grains:'Pegar grãos',potter:'Levar jarro',fruit:'Trocar fruta',fish:'Trocar peixe',
  bakery:'Comprar pão',seat:'Descansar',well:'Tirar água'};
const gossip=[
  'O forno fica no pátio. Use farinha e água para fazer o pão.',
  'As galinhas se aproximam quando você traz grãos.',
  'Entre nas casas e procure os cestos. O moinho fica perto.',
  'Na olaria sempre há um jarro para levar a outra banca.',
  'Na rua do lago, os burros aceitam água do cantil.',
  'Ao cair da noite, procure uma lamparina nos quartos.',
  'Se seguir a trilha, você chega à margem do lago.',
  'Para ver a vila ao pôr do sol, descanse sobre uma esteira.',
];

export class MarketPlay {
  stations:Station[];
  life:Household;
  bucket:number|null=null;
  pull=0;
  private recent=new Map<number,number>();
  private time=0;
  constructor(stations:Station[],life:Household){
    this.stations=stations;this.life=life;
  }
  get destination(){return this.stations[this.life.trade.destination]??null;}
  tick(dt:number){
    this.time+=dt;
    if(this.bucket!==null){
      this.pull+=dt/1.65;
      if(this.pull>=1){this.bucket=null;this.pull=0;}
    }
  }
  label(s:Station){
    const {bag,trade}=this.life;
    if(s===this.destination)return 'Entregar jarro';
    if(s.kind==='potter'&&this.destination)return 'Ver entrega';
    if(s.kind==='bakery')return bag.bread>0?'Vender pão · 1 moeda':'Comprar pão · 1 moeda';
    if(s.kind==='fruit')return 'Comprar figos · 1 moeda';
    if(s.kind==='fish')return 'Vender grãos';
    return names[s.kind];
  }
  targets(p:Vec2):Target[]{
    const list:Target[]=[];
    for(const s of this.stations){
      if(s.tipped||sq(p,s)>9.5)continue;
      const q=localPoint(s,p.x,p.z),b=s.colliders[0];
      const anchor=buildingPoint(s,clamp(q.x,b.hx),clamp(q.z,b.hz));
      // Downhill the padded sight ray may hit the counter itself. Stop it
      // just before the surface. Reach and facing still use the exact edge.
      const dx=p.x-anchor.x,dz=p.z-anchor.z,d=Math.hypot(dx,dz);
      // The uprights extend past the stone. On the end axis, check
      // visibility to the outside of the corresponding upright. Walking
      // around it and the normal reach test still use the physical rim.
      const post=s.kind==='well'&&Math.abs(q.x)>b.hx?s.colliders[q.x<0?1:2]:undefined;
      const sight=post&&Math.abs(q.z)<post.hz+.036?
        buildingPoint(s,localPoint(s,post.x,post.z).x+Math.sign(q.x)*(post.hx+.023),q.z):
        d>.02?{x:anchor.x+.02*dx/d,z:anchor.z+.02*dz/d}:anchor;
      list.push({id:'station:'+s.id,kind:'act',label:this.label(s),anchor,sight,
        height:s.y,available:this.bucket!==s.id});
    }
    return list;
  }
  offer(r:Resident,crowd:StreetCrowd){
    if(!this.life.trade.figs)return false;
    this.life.trade.figs--;
    this.life.say(crowd.label(r)+' · Agradeço os figos. Que a paz esteja na sua casa.',4.1);
    this.life.persist();return true;
  }
  converse(r:Resident,crowd:StreetCrowd){
    const s=r.station;
    const phrases:Record<Service,string>={
      grains:'Leve os grãos ao moinho. Guarde um pouco para as galinhas.',
      potter:'Leve um jarro meu para outra banca e receba duas moedas.',
      fruit:'Com uma moeda você compra figos para a viagem.',
      fish:'Posso trocar dois punhados de grãos por uma moeda.',
      bakery:'Compro o pão do seu forno. Se precisar de um, eu vendo também.',
      well:'O poço tem água fresca.',seat:'Descanse à sombra.',
    };
    this.life.say(crowd.label(r)+' · '+(s?phrases[s.kind]:gossip[(r.occupation+r.id)%gossip.length]),5.2);
  }
  use(id:number,drawn=false){
    const s=this.stations[id];if(!s)return false;
    const life=this.life,{bag,trade}=life;
    const fail=(message:string)=>{life.say(message);return false;};
    if(this.destination===s){
      trade.destination=-1;trade.delivered++;trade.coins+=2;
      life.say('Jarro entregue. Você recebeu duas moedas.');life.persist();return true;
    }
    switch(s.kind){
      case 'well':
        if(this.bucket!==null)return false;
        if(!drawn){this.bucket=s.id;this.pull=0;}
        bag.water=6;
        life.say('O cantil está cheio.');break;
      case 'seat':
        // setPeriod writes the profile once. The bench animation is local.
        life.setPeriod(PERIODS[(PERIODS.indexOf(life.period)+1)%PERIODS.length]);return true;
      case 'grains':
        if(bag.grain>=6)return fail('O saco já está cheio.');
        bag.grain=Math.min(6,bag.grain+2);life.say('Grãos para levar ao moinho ou à banca de peixes.');break;
      case 'potter':{
        if(this.destination)return fail('Entregue o jarro na banca indicada no mapa.');
        const choices=this.stations.filter(p=>p.merchant&&p.kind!=='potter'&&sq(s,p)>4**2).sort((a,b)=>sq(s,a)-sq(s,b));
        if(!choices.length)return fail('Todas as encomendas foram entregues.');
        const target=choices[trade.delivered%Math.min(3,choices.length)];
        trade.destination=target.id;life.say('Leve o jarro até '+target.name.toLowerCase()+'. O mapa indica o destino.',5);
        break;
      }
      case 'bakery':
        if((this.recent.get(s.id)??-10)+1.5>this.time)return false;
        if(bag.bread){bag.bread--;trade.coins++;life.say('Pão vendido por uma moeda.');}
        else if(trade.coins){trade.coins--;bag.bread++;life.say('Pão comprado. Leve-o à esteira para a refeição.');}
        else return fail('Traga pão do forno ou faça uma entrega para ganhar moedas.');
        this.recent.set(s.id,this.time);
        break;
      case 'fruit':
        if(!trade.coins)return fail('Uma moeda pelos figos. Ganhe moedas com uma entrega.');
        trade.coins--;trade.figs++;life.say('Figos guardados. Você pode oferecê-los a um morador.');break;
      case 'fish':
        if(bag.grain<2)return fail('Traga dois punhados de grãos para a troca.');
        bag.grain-=2;trade.coins++;life.say('Troca concluída. Você recebeu uma moeda.');break;
    }
    life.persist();return true;
  }
}
