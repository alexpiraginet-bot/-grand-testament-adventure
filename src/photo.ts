import {icon} from './journal.ts';
import type {SunPeriod} from './household.ts';
import './photo.css';

type View={yaw:number;pitch:number;dist:number};
type Hooks={cam:View;period:()=>SunPeriod;paused:(open:boolean)=>void;refresh:()=>void;frame:()=>HTMLCanvasElement};
export function setupPhoto(h:Hooks){
  const box=document.getElementById('photo-mode')!;
  const hud=document.getElementById('hud')!;
  box.innerHTML='<div class="pano" aria-label="Arraste para girar a câmera"></div>'+
    '<div class="photo-top"><button type="button" data-photo="back" aria-label="Sair do modo foto">'+icon('back')+'</button><span>Modo foto</span>'+
    '<button type="button" class="period" aria-label="Alternar luz">'+icon('sun')+'<span></span></button></div>'+
    '<div class="photo-ui"><label>Distância<input type="range" min="10" max="140" value="44" aria-label="Distância da câmera"></label>'+
    '<button type="button" class="shutter" title="Salvar foto" aria-label="Salvar foto">'+icon('photo')+'</button>'+
    '<button type="button" class="hide-player" aria-pressed="false">'+icon('people')+'<span>Ocultar personagem</span></button></div>'+
    '<div class="photo-status" role="status"></div>';
  const back=box.querySelector<HTMLButtonElement>('[data-photo]')!;
  const pane=box.querySelector<HTMLElement>('.pano')!;
  const distance=box.querySelector<HTMLInputElement>('input')!;
  const light=box.querySelector<HTMLButtonElement>('.period')!;
  const subject=box.querySelector<HTMLButtonElement>('.hide-player')!;
  const shutter=box.querySelector<HTMLButtonElement>('.shutter')!;
  const status=box.querySelector<HTMLElement>('.photo-status')!;
  const periods:SunPeriod[]=['morning','sunset','night'];
  const label={morning:'Manhã',sunset:'Entardecer',night:'Noite'};
  let prev:View={...h.cam},period:SunPeriod='morning',without=false,save=false;
  let drag:{id:number;x:number;y:number}|null=null;
  let timeout:ReturnType<typeof setTimeout>|undefined;
  const say=(text:string)=>{status.textContent=text;clearTimeout(timeout);timeout=setTimeout(()=>status.textContent='',2600);};
  function open(){
    if(!box.hidden)return;
    prev={...h.cam};period=h.period();without=false;save=false;
    h.paused(true);
    if(document.pointerLockElement)document.exitPointerLock();
    distance.value=String(Math.round(h.cam.dist*10));light.querySelector('span')!.textContent=label[period];
    subject.setAttribute('aria-pressed','false');subject.querySelector('span')!.textContent='Ocultar personagem';
    box.hidden=false;hud.inert=true;document.body.classList.add('photographing');back.focus();
    say('Arraste a cena para enquadrar a foto.');
    h.refresh();
  }
  function close(){
    if(box.hidden)return;
    save=false;drag=null;Object.assign(h.cam,prev);
    box.hidden=true;hud.inert=false;document.body.classList.remove('photographing');h.paused(false);h.refresh();
    back.blur();
  }
  const angle=(dx:number,dy:number)=>{
    h.cam.yaw+=dx*.004;h.cam.pitch=Math.max(-.44,Math.min(1.21,h.cam.pitch+dy*.003));
  };
  pane.onpointerdown=e=>{pane.setPointerCapture(e.pointerId);drag={id:e.pointerId,x:e.clientX,y:e.clientY};};
  pane.onpointermove=e=>{
    if(drag?.id!==e.pointerId)return;
    const gain=e.pointerType==='mouse'?.5:1;
    angle((e.clientX-drag.x)*gain,(e.clientY-drag.y)*gain);drag.x=e.clientX;drag.y=e.clientY;
  };
  pane.onlostpointercapture=e=>{if(drag?.id===e.pointerId)drag=null;};
  pane.onwheel=e=>{e.preventDefault();distance.value=String(+distance.value+Math.sign(e.deltaY)*4);h.cam.dist=+distance.value/10;};
  distance.oninput=()=>{h.cam.dist=+distance.value/10;};
  light.onclick=()=>{
    period=periods[(periods.indexOf(period)+1)%periods.length];
    light.querySelector('span')!.textContent=label[period];h.refresh();
  };
  subject.onclick=()=>{
    without=!without;subject.setAttribute('aria-pressed',String(without));
    subject.querySelector('span')!.textContent=without?'Exibir personagem':'Ocultar personagem';h.refresh();
  };
  back.onclick=close;
  shutter.onclick=()=>{save=true;say('Preparando a foto…');};
  window.addEventListener('keydown',e=>{
    if(box.hidden||e.ctrlKey||e.metaKey||e.altKey)return;
    if(e.code==='KeyP'||e.key==='Escape'){e.preventDefault();e.stopImmediatePropagation();close();return;}
    if(e.target===distance)return;
    if(e.key.startsWith('Arrow')){e.preventDefault();angle(e.key==='ArrowRight'?20:e.key==='ArrowLeft'?-20:0,e.key==='ArrowDown'?20:e.key==='ArrowUp'?-20:0);}
  },true);
  function afterRender(){
    if(!save||box.hidden)return;
    save=false;
    const image=h.frame();
    image.toBlob(b=>{
      if(!b){say('Foto indisponível neste aparelho.');return;}
      const a=document.createElement('a');a.href=URL.createObjectURL(b);
      a.download='Cafarnaum-'+Date.now()+'.png';a.click();say('Foto pronta · '+image.width+' × '+image.height);
      setTimeout(()=>URL.revokeObjectURL(a.href),20000);
    },'image/png');
  }
  return {open,afterRender,get active(){return !box.hidden;},get noHero(){return !box.hidden&&without;},get light(){return box.hidden?h.period():period;}};
}
