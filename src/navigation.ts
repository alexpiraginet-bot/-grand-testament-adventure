import type {RoadCruise} from './galilee-cruise.ts';
import {PORT_SITES} from './lake-voyage-ports.ts';
import {GALILEE_SITES} from './galilee-sites.ts';
import type {Dwelling} from './dwelling-plan.ts';
import type {Station} from './market-layout.ts';
import type {Vec2} from './missions.ts';
import {fixturePoint,FIXTURE_NAMES,PERIOD_LABEL,type Household} from './household.ts';
import {yards} from './districts.ts';
import {icon} from './journal.ts';

export type Pin=Vec2&{label:string};
export function nearestPoint<T extends Vec2>(p:Vec2,items:readonly T[]){
  let best:T|null=null,d=Infinity;
  for(const x of items){
    const d2=(p.x-x.x)**2+(p.z-x.z)**2;
    if(d2<d){best=x;d=d2;}
  }
  return best;
}
export const stationPin=(s:Station):Pin=>({...s.approach,label:s.name});
export function destinations(homes:readonly Dwelling[],stations:readonly Station[]){
  const groups=new Map<string,Pin[]>();
  const add=(k:string,p:Pin)=>{const a=groups.get(k)??[];a.push(p);groups.set(k,a);};
  for(const s of stations)add(s.kind,stationPin(s));
  for(const h of homes)for(const f of h.fixtures)add(f.kind,{...fixturePoint(h,f),label:FIXTURE_NAMES[f.kind]+' · Casa '+(h.id+1)});
  return (k:string,p:Vec2)=>nearestPoint(p,groups.get(k)??[]);
}
export function districtName(pos:Vec2){
  for(const site of PORT_SITES)if((pos.x-site.x)**2+(pos.z-site.z)**2<68**2)return site.label;
  for(const site of GALILEE_SITES)if((pos.x-site.square.x)**2+(pos.z-site.square.z)**2<330**2)return site.name;
  for(const p of yards)if(Math.hypot(p.x-pos.x,p.z-pos.z)<p.radius*1.5)return p.name;
  if(Math.abs(pos.x)>245||pos.z< -210)return 'Galileia';
  if(pos.z>311)return 'Mar da Galileia';
  if(pos.z>201)return 'Caminho da praia';
  return 'Cafarnaum';
}
const $=(id:string)=>document.getElementById(id)!;
/** Approximate travel time at the selected speed, excluding interruptions. */
export function travelTime(seconds:number){
  return seconds>60?'≈ '+Math.max(1,Math.round(seconds/60))+' min':'≈ '+Math.max(1,Math.ceil(seconds))+' s';
}
export function navigation(life:Household,homes:readonly Dwelling[],stations:readonly Station[],cruise:RoadCruise,changePace:()=>void){
  const locate=destinations(homes,stations);
  const waypoint=$('waypoint');
  waypoint.innerHTML=icon('next')+'<span></span><b></b><small hidden></small>'+
    '<button type="button" id="road-pace" hidden aria-pressed="false" aria-keyshortcuts="T" title="Acelerar viagem a pé (T)" aria-label="Acelerar viagem a pé em até quatro vezes">4×</button>'+
    '<button type="button" id="road-clear" title="Remover marca" aria-label="Remover marca">'+icon('x')+'</button>';
  const pace=$('road-pace'),eta=waypoint.querySelector('small')!;
  pace.onclick=changePace;
  let etaTimer=0;
  const arrow=waypoint.querySelector('svg')!,label=waypoint.querySelector('span')!,meters=waypoint.querySelector('b')!;
  let selected:Pin|null=null;
  let delivery:number|undefined;
  const pin=(p:Pin|null)=>{selected=p?{x:p.x,z:p.z,label:p.label}:null;};
  const waypointAt=()=>selected;
  $('road-clear').onclick=()=>{pin(null);waypoint.hidden=true;};
  let time=0;
  const update=(dt:number,pos:Vec2,yaw:number,path:readonly Vec2[],hint:string|null,holdUntilAction=false)=>{
    const remaining=cruise.active?cruise.remaining:null;
    const id=life.trade.destination;
    if(id!==delivery){
      if(stations[id]){
        // A restored route or an explicitly chosen port has priority over
        // an old pottery job. New jobs still set their own initial pin.
        if(delivery!==undefined||!selected)pin({...stationPin(stations[id]),label:'Entrega · '+stations[id].name});
      }
      else if(selected?.label.startsWith('Entrega · '))pin(null);
      delivery=id;
    }
    if((time-=dt)<=0){
      const title=life.physics.at(pos.x,pos.z);
      const name=title?'Casa '+(title.id+1):districtName(pos);
      if($('district').textContent!==name)$('district').textContent=name;
      time=.32;
    }
    const sky=PERIOD_LABEL[life.period];
    if($('district-period').textContent!==sky)$('district-period').textContent=sky;
    waypoint.hidden=!selected;
    waypoint.classList.toggle('auto-walk',remaining!==null);
    pace.hidden=!cruise.eligible;
    eta.hidden=remaining===null;
    if(!selected)return;
    if(remaining!==null){
      const changed=pace.getAttribute('aria-pressed')!==String(cruise.accelerated);
      if(changed){
        pace.setAttribute('aria-pressed',String(cruise.accelerated));
        pace.title=cruise.accelerated?'Retomar velocidade normal (T)':'Acelerar viagem a pé (T)';
      }
      if(changed||(etaTimer-=dt)<=0||!eta.textContent){
        const text=cruise.waiting?'Aguarde':travelTime(cruise.etaSeconds);
        if(eta.textContent!==text)eta.textContent=text;
        etaTimer=.3;
      }
    }else etaTimer=0;
    const aim=hint&&path.length?path[path.length-1]:selected;
    const d=Math.hypot(aim.x-pos.x,aim.z-pos.z);
    if(!holdUntilAction&&remaining===null&&d<1.7&&!hint&&life.physics.at(pos.x,pos.z)?.id===life.physics.at(selected.x,selected.z)?.id){
      pin(null);waypoint.hidden=true;return;
    }
    const turn=path.slice(1).find(p=>Math.hypot(p.x-pos.x,p.z-pos.z)>.55)??selected;
    const dx=turn.x-pos.x,dz=turn.z-pos.z;
    arrow.style.transform='rotate('+(Math.atan2(dx,-dz)-yaw-Math.PI/2)+'rad)';
    const name=remaining===null?hint??selected.label:selected.label.split(' · ').at(-1)!;
    if(label.textContent!==name)label.textContent=name;
    const shown=remaining??d;
    const dist=shown>=1000?(Math.round(shown/100)/10).toFixed(1).replace('.',',')+' km':Math.round(shown)+' m';if(meters.textContent!==dist)meters.textContent=dist;
  };
  return {pin,waypointAt,locate,update};
}
