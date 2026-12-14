import {icon} from './journal.ts';

export const spokes=[
  ['bag','Bolsa','bag'],['map','Mapa local','map'],['compass','Pescar','pier'],
  ['water','Achar água','well'],['jar','Olaria','potter'],['photo','Modo foto','photo'],
  ['book','Bíblia','bible'],['settings','Ajustes','settings']
] as const;
export type QuickAction=typeof spokes[number][2];
export function spokeAt(dx:number,dy:number,radius:number){
  if(Math.hypot(dx,dy)<.25*radius)return -1;
  return (Math.round(Math.atan2(dx,-dy)*spokes.length/(Math.PI*2))+spokes.length)%spokes.length;
}
export function quickWheel(ready:()=>boolean,pause:(p:boolean)=>void,doIt:(action:QuickAction)=>void){
  const panel=document.createElement('dialog');panel.id='quick-wheel';
  panel.setAttribute('aria-label','Atalhos da vila');
  const trigger=document.createElement('button');trigger.type='button';trigger.id='quick';
  trigger.title='Atalhos (R)';trigger.setAttribute('aria-label','Atalhos da vila');trigger.setAttribute('aria-haspopup','dialog');
  trigger.innerHTML='<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="9.5"/><circle cx="12" cy="12" r="4"/><path d="M12 2.5V8m0 8v5.5M8 12H2.5M16 12h5.5"/></svg><kbd>R</kbd>';
  document.getElementById('hud')!.append(trigger);
  panel.innerHTML='<div class="wheel-body">'+spokes.map(([i,t],j)=>{
    const a=Math.PI*2*j/spokes.length;
    return '<button type="button" aria-label="'+t+'" data-spoke="'+j+'" style="left:'+(50+Math.sin(a)*38)+'%;top:'+(50-Math.cos(a)*38)+'%">'+icon(i)+'<span>'+t+'</span></button>';
  }).join('')+'<button type="button" id="wheel-close" autofocus aria-label="Fechar atalhos">'+icon('x')+'<span>Voltar</span></button></div>';
  document.body.append(panel);
  const cancel=panel.querySelector<HTMLButtonElement>('#wheel-close')!;
  const buttons=[...panel.querySelectorAll<HTMLButtonElement>('[data-spoke]')];
  let current=-1,drag:number|null=null;
  const focus=(j:number)=>{
    if(current===j)return;
    current=j;
    buttons.forEach((v,i)=>v.classList.toggle('selected',i===j));
    panel.style.setProperty('--turn',(j*360/spokes.length-22.5)+'deg');
    panel.classList.toggle('aimed',j>=0);
  };
  const choose=(j:number)=>{
    if(!panel.open)return;
    drag=null;panel.close();
    // Hidden buttons may retain focus until the next frame. Return Space
    // to gameplay immediately when the wheel closes.
    const active=document.activeElement;
    if(active instanceof HTMLElement&&(active===trigger||panel.contains(active)))active.blur();
    pause(false);
    if(spokes[j])doIt(spokes[j][2]);
  };
  const open=()=>{
    if(panel.open||!ready())return;
    if(document.pointerLockElement)document.exitPointerLock();
    pause(true);focus(-1);panel.showModal();cancel.focus({preventScroll:true});
  };
  trigger.addEventListener('click',open);
  cancel.onclick=()=>choose(-1);
  cancel.onfocus=()=>focus(-1);
  buttons.forEach((b,j)=>{b.onfocus=()=>focus(j);b.onclick=()=>choose(j);});
  const select=(e:PointerEvent)=>{
    const r=panel.getBoundingClientRect();
    const dx=e.clientX-r.left-r.width*.5,dy=e.clientY-r.top-r.height*.5;
    focus(Math.hypot(dx,dy)>r.width*.64?-1:spokeAt(dx,dy,r.width*.5));
  };
  panel.onpointerdown=e=>{
    if(e.button!==0||!e.isPrimary)return;
    e.preventDefault();
    panel.setPointerCapture(e.pointerId);drag=e.pointerId;select(e);
  };
  panel.onpointermove=e=>{if(e.pointerType==='mouse'||e.pointerId===drag)select(e);};
  panel.onpointerup=e=>{
    if(e.pointerId!==drag)return;
    e.preventDefault();select(e);choose(current);
  };
  panel.onpointercancel=()=>{drag=null;focus(-1);};
  panel.oncancel=e=>{e.preventDefault();choose(-1);};
  window.addEventListener('keydown',e=>{
    if(e.altKey||e.metaKey||e.ctrlKey||e.repeat||e.defaultPrevented)return;
    if(!panel.open){
      if(e.code==='KeyR'&&ready()&&!(e.target instanceof Element&&e.target.closest('input,textarea,select,[contenteditable]'))){
        e.preventDefault();open();
      }
      return;
    }
    const delta=['ArrowDown','ArrowRight'].includes(e.key)?1:['ArrowUp','ArrowLeft'].includes(e.key)?-1:0;
    if(delta){
      e.preventDefault();focus(current===-1?delta>0?0:spokes.length-1:(current+delta+spokes.length)%spokes.length);
      buttons[current].focus();
    }else if(e.code==='KeyR'){e.preventDefault();choose(-1);}
    else if(e.key==='Enter'||e.code==='Space'){e.preventDefault();choose(current);}
  });
  return {open,focus,choose,spokeAt};
}
