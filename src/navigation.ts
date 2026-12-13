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
  for(const p of yards)if(Math.hypot(p.x-pos.x,p.z-pos.z)<p.radius*1.5)return p.name;
  if(Math.abs(pos.x)>245||pos.z< -210)return 'Galileia';
  if(pos.z>311)return 'Mar da Galileia';
  if(pos.z>201)return 'Caminho da praia';
  return 'Cafarnaum';
}
const $=(id:string)=>document.getElementById(id)!;
export function navigation(life:Household,homes:readonly Dwelling[],stations:readonly Station[]){
  const locate=destinations(homes,stations);
  const waypoint=$('waypoint');
  waypoint.innerHTML=icon('next')+'<span></span><b></b><button type="button" title="Remover marca" aria-label="Remover marca">'+icon('x')+'</button>';
  const arrow=waypoint.querySelector('svg')!,label=waypoint.querySelector('span')!,meters=waypoint.querySelector('b')!;
  let selected:Pin|null=null;
  let delivery=-1;
  const pin=(p:Pin|null)=>{selected=p?{x:p.x,z:p.z,label:p.label}:null;};
  const waypointAt=()=>selected;
  waypoint.querySelector('button')!.onclick=()=>{pin(null);waypoint.hidden=true;};
  let time=0;
  const update=(dt:number,pos:Vec2,yaw:number,path:readonly Vec2[],hint:string|null)=>{
    const id=life.trade.destination;
    if(id!==delivery){
      if(stations[id])pin({...stationPin(stations[id]),label:'Entrega · '+stations[id].name});
      else if(selected?.label.startsWith('Entrega · '))pin(null);
      delivery=id;
    }
    if((time-=dt)<=0){
      const title=life.physics.at(pos.x,pos.z);
      const name=title?'Casa '+(title.id+1):districtName(pos);
      const sky=PERIOD_LABEL[life.period];
      if($('district').textContent!==name)$('district').textContent=name;
      if($('district-period').textContent!==sky)$('district-period').textContent=sky;
      time=.32;
    }
    waypoint.hidden=!selected;
    if(!selected)return;
    const d=Math.hypot(selected.x-pos.x,selected.z-pos.z);
    if(d<1.7&&!hint&&life.physics.at(pos.x,pos.z)?.id===life.physics.at(selected.x,selected.z)?.id){
      pin(null);waypoint.hidden=true;return;
    }
    const turn=path.slice(1).find(p=>Math.hypot(p.x-pos.x,p.z-pos.z)>.55)??selected;
    const dx=turn.x-pos.x,dz=turn.z-pos.z;
    arrow.style.transform='rotate('+(Math.atan2(dx,-dz)-yaw-Math.PI/2)+'rad)';
    const name=hint??selected.label;
    if(label.textContent!==name)label.textContent=name;
    const dist=Math.round(d)+' m';if(meters.textContent!==dist)meters.textContent=dist;
  };
  return {pin,waypointAt,locate,update};
}
