import type {FreeDive} from './free-dive.ts';

type Dive=Pick<FreeDive,'active'|'rising'|'manual'|'setTrim'|'resumeBed'|'holdHere'>;
export type DivePad={up:boolean;down:boolean;change:boolean;labels:readonly [string,string,string]};
type Dir=-1|1;
const keys=['KeyZ','KeyX','KeyC'];
const keyboard=['Z','X','C'] as const;

/** Vertical thrust is independent of the steer/look fingers and of the
 * camera. A quick tap still moves one step between long render frames. */
export class DepthInput{
  private held=new Map<string,Dir>();
  private impulse=0;
  private nudge=0;
  private suppressed=false;
  private waitPad=true;
  private change=false;
  private live=false;
  get active(){return this.live;}
  enable(on:boolean){
    if(on===this.live)return;
    this.live=on;
    this.reset();
  }
  reset(){
    this.held.clear();this.impulse=this.nudge=0;
    this.change=this.suppressed=false;this.waitPad=true;
  }
  press(id:string,dir:Dir){
    if(!this.live||this.held.has(id))return;
    this.held.set(id,dir);
    if(this.suppressed)return;
    this.impulse=dir;this.nudge=.165;
    if(this.held.size>1&&this.axis()===0)this.impulse=this.nudge=0;
  }
  private axis(){
    let up=false,down=false;
    for(const d of this.held.values())if(d<0)up=true;else down=true;
    return Number(down)-Number(up);
  }
  release(id:string,cancel=false){
    if(!this.held.delete(id))return;
    if(cancel)this.impulse=this.nudge=0;
    if(!this.held.size)this.suppressed=false;
  }
  toggle(){
    if(!this.live)return;
    this.change=true;this.suppressed=!!this.held.size;
    this.impulse=this.nudge=0;
  }
  apply(dive:Dive,dt:number,pad:DivePad|null){
    if(!this.live||!dive.active||dive.rising){
      if(dive.manual)dive.setTrim(0);
      return 0;
    }
    if(!pad||!pad.down&&!pad.up)this.waitPad=false;
    if(pad?.change)this.toggle();
    if(this.change){
      this.change=false;
      if(pad?.up||pad?.down)this.waitPad=true;
      if(dive.manual)dive.resumeBed();else dive.holdHere();
      return 0;
    }
    let dir=this.suppressed?0:this.held.size?this.axis():this.nudge>0?this.impulse:0;
    if(!this.waitPad&&pad&&(pad.down||pad.up)){
      this.nudge=this.impulse=0;
      const thumb=Number(pad.down)-Number(pad.up);
      dir=this.held.size&&dir!==thumb?0:thumb;
    }
    this.nudge=Math.max(0,this.nudge-Math.max(0,dt));
    dive.setTrim(dir);
    return dir;
  }
}

/** Install once. The controls are absent from hit testing and tab order
 * on land, in panels, in inserts and throughout a safety ascent. */
export function depthControls(hud:HTMLElement,signal:AbortSignal){
  const input=new DepthInput();
  const bar=document.createElement('div');
  bar.id='depth-trim';bar.hidden=true;bar.role='group';
  bar.setAttribute('aria-label','Controle de profundidade');
  const button=(id:string,label:string,icon:string,n:number)=>{
    const b=document.createElement('button');
    b.type='button';b.id='depth-'+id;
    b.setAttribute('aria-label',label);b.title=label;
    b.setAttribute('aria-keyshortcuts',keyboard[n]);
    if(icon)b.innerHTML='<svg viewBox="0 0 24 24" aria-hidden="true"><path d="'+icon+'"/></svg>';
    else b.append(document.createElement('span'));
    const k=document.createElement('kbd');k.textContent=keyboard[n];k.setAttribute('aria-hidden','true');
    b.append(k);bar.append(b);return b;
  };
  const up=button('up','Subir um pouco. Segure para continuar.','M5 12L12 5L19 12M12 5V19',0);
  const down=button('down','Descer um pouco. Segure para continuar.','M5 12L12 19L19 12M12 5V19',1);
  const mode=button('mode','Manter esta profundidade','',2);
  const text=mode.querySelector('span')!;
  const buttons=[up,down,mode];
  hud.append(bar);
  const clear=()=>{input.reset();delete bar.dataset.direction;};
  for(const [i,b] of [up,down].entries()){
    const dir=i===0?-1:1;
    b.addEventListener('pointerdown',e=>{
      if(!input.active||e.button!==0)return;
      e.preventDefault();
      try{b.setPointerCapture(e.pointerId);}catch{/* pointer already released */}
      input.press('p'+e.pointerId,dir);
    },{signal});
    // Assistive click, Enter and Space still provide a precise nudge.
    b.addEventListener('click',e=>{
      if(!e.detail){input.press('tap',dir);input.release('tap');}
    },{signal});
    b.addEventListener('lostpointercapture',e=>input.release('p'+e.pointerId,true),{signal});
  }
  mode.addEventListener('click',e=>{input.toggle();if(e.detail)mode.blur();},{signal});
  window.addEventListener('pointerup',e=>input.release('p'+e.pointerId),{signal,capture:true});
  window.addEventListener('pointercancel',e=>input.release('p'+e.pointerId,true),{signal,capture:true});
  bar.addEventListener('contextmenu',e=>e.preventDefault(),{signal});
  window.addEventListener('keydown',e=>{
    if(!input.active||e.isComposing||e.altKey||e.ctrlKey||e.metaKey||e.defaultPrevented||
      e.target instanceof Element&&e.target.closest('input,textarea,select,[contenteditable],dialog,[role=dialog]'))return;
    const k=keys.indexOf(e.code);if(k<0)return;
    e.preventDefault();if(e.repeat)return;
    if(k===2)input.toggle();else input.press(e.code,k===0?-1:1);
  },{signal});
  window.addEventListener('keyup',e=>input.release(e.code),{signal});
  for(const name of ['blur','pagehide'])window.addEventListener(name,clear,{signal});
  document.addEventListener('visibilitychange',clear,{signal});
  signal.addEventListener('abort',()=>{bar.remove();clear()},{once:true});
  let lastLabels='',previous:boolean|null=null;
  function show(live:boolean){
    if(input.active===live)return;
    if(!live&&document.activeElement instanceof HTMLElement&&bar.contains(document.activeElement))
      document.activeElement.blur();
    input.enable(live);bar.hidden=!live;delete bar.dataset.direction;
  }
  function update(dive:Dive,live:boolean,dt:number,pad:DivePad|null){
    show(live&&dive.active&&!dive.rising&&!document.hidden);
    const axis=input.apply(dive,dt,pad);
    if(bar.hidden)return;
    const dir=axis===0?'hold':axis>0?'down':'up';
    if(bar.dataset.direction!==dir)bar.dataset.direction=dir;
    if(previous!==dive.manual){
      previous=dive.manual;
      text.textContent=previous?'Auto':'Fixar';
      mode.title=previous?'Voltar a acompanhar o fundo':'Manter esta profundidade';
      mode.setAttribute('aria-label',mode.title);
      bar.classList.toggle('manual',previous);
    }
    const labels=pad?.labels??keyboard;
    if(lastLabels!==labels[0]){
      lastLabels=labels[0];
      buttons.forEach((b,i)=>b.querySelector('kbd')!.textContent=labels[i]);
    }
  }
  return {update,hide:()=>show(false)};
}
