import type { Vec2 } from './missions.ts';
import {localPoint} from './dwelling-plan.ts';
import type {Dwelling} from './dwelling-plan.ts';

/** Do not teach a house action in a field, at a quay or behind a blank wall. */
export function entranceNearby(p:Vec2,homes:readonly Dwelling[]){
  return homes.some(h=>{
    const q=localPoint(h.plan,p.x,p.z);
    return q.z>=h.gate.z&&Math.hypot(q.x-h.gate.x,q.z-h.gate.z)<=5.5;
  });
}
import { PERIOD_LABEL,WORK_SECONDS,type Household } from './household.ts';

function text(el:HTMLElement,value:string){if(el.textContent!==value)el.textContent=value;}

export function villageHud(root:HTMLElement,life:Household,touch:boolean){
  const status=document.createElement('aside'),title=document.createElement('strong'),bag=document.createElement('span');
  status.className='home-status';status.hidden=true;status.append(title,bag);
  const message=document.createElement('div');message.className='home-message';
  const note=document.createElement('span');note.setAttribute('role','status');
  const progress=document.createElement('progress');progress.setAttribute('aria-label','Progresso do preparo');
  message.append(note,progress);message.hidden=true;
  root.append(status,message);root.classList.toggle('on-touch',touch);
  let time=0;
  return (p:Vec2,dt:number,active:boolean,context:boolean,allowDoorTip=false)=>{
    if(active)time+=dt;
    const h=life.physics.at(p.x,p.z);
    const occupied=!!h&&active;
    root.classList.toggle('in-home',occupied);
    root.classList.toggle('using-object',context&&active);
    const working=!!life.job,show=occupied||working||context||life.trade.destination>=0;
    status.hidden=!active||!show;
    if(!status.hidden){
      const held=life.bag;
      text(title,(h?'Casa '+(h.id+1):'Cafarnaum')+'  ·  '+PERIOD_LABEL[life.period]+'  ·  '+life.trade.coins+(life.trade.coins===1?' moeda':' moedas'));
      text(bag,'Grãos '+held.grain+'   Água '+held.water+'   Farinha '+held.flour+'   Pão '+held.bread+(life.trade.figs?'   Figos '+life.trade.figs:''));
    }
    const guidance=allowDoorTip&&time>=7&&time<=14&&!context&&!occupied&&!working&&entranceNearby(p,life.physics.homesNear(p))
      ?touch?'Chegue à porta e toque na mão.':'Chegue à porta e pressione E.':'';
    const feedback=life.notice||guidance;
    message.hidden=!active||!feedback&&!working;
    progress.hidden=!working;
    if(life.job){
      const {kind,remaining}=life.job;
      progress.max=WORK_SECONDS[kind];progress.value=progress.max-remaining;
      text(note,kind==='mill'?'Moendo os grãos':'Assando o pão');
    }else text(note,feedback);
  };
}
