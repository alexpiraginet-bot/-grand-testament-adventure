import {PAD,PadReader,Repeat,SliderSteps,direction,faces,gameAxes,hasInput,type PadSample,type PadStyle} from './gamepad-input.ts';
import type {DivePad} from './dive-controls.ts';
import {clearFocus,controls,focusControl,focusJournal,nextTab} from './gamepad-focus.ts';

type Hooks={
  input:{queueAction:()=>void;queueFocus:()=>void;queueJump:()=>void};
  map:{isOpen:()=>boolean;pan:(x:number,y:number)=>void;selectCentre:()=>void;openLocal:()=>void};
  wheel:{open:()=>void;focus:(n:number)=>void;choose:(n:number)=>void;spokeAt:(x:number,y:number,r:number)=>number};
  photo:{active:boolean;open:()=>void};
  cam:{yaw:number;pitch:number};
  neural?:{readonly verified:boolean;compare:()=>void}|null;
  signal:AbortSignal;
  playing:()=>boolean;paused:()=>boolean;
};

export function activeGamepadFaces(){
  const mode=typeof document!=='undefined'&&document.documentElement.dataset.pad;
  return mode==='playstation'||mode==='switch'||mode==='xbox'?faces[mode]:null;
}
export function gamepadHelp(regional=false){
  const f=activeGamepadFaces()??faces.xbox;
  const rows=[
    ['Andar e olhar','Analógicos esquerdo e direito'],['Correr','Segure '+f.rb+' ou L3'],
    ['Pular em terra ou no convés',f.b],
    ['Montar jumento e descer na visita',f.x+' para escolher e '+f.a+' para confirmar'],
    ['Trotar e frear',f.rb+' e '+f.b],
    ['Saltar pela lateral do barco','Analógico esquerdo para o lado + '+f.b],
    ['Ganhar impulso ou subir da água',f.b],
    ['Mergulhar ou voltar à superfície',f.a],
    ['Subir ou descer durante o mergulho',f.lt+' e '+f.rt],
    ['Fixar a profundidade ou voltar ao automático','L3 sem mover o analógico'],
    ['Subir ou descer pelo terraço',f.a],
    ['Escolher Cruzar o vão na laje',f.x+' e '+f.a],
    ['Ação e troca de alvo',f.a+' e '+f.x],
    ['Pedir passagem ou o leme na visita',f.x+' para escolher e '+f.a+' para confirmar'],
    ['Bolsa e mapa',f.y+' e '+f.view],
    ['Atalhos','Segure '+f.lb+' e aponte'],['Bíblia e modo foto','↑ e ↓'],
    ['Pausa e voltar',f.menu+' e '+f.b],['Percorrer abas',f.lb+' e '+f.rb],
    ['Marcar e remover no mapa',f.a+' e '+f.x],['Zoom do mapa',f.lt+' e '+f.rt],
    ['Ver a vila no mapa',f.y],['Centralizar marca ou jogador','L3 no mapa'],['Seguir rota disponível','R3 no mapa'],['Alterar valores em Ajustes','← e →'],
    ['Obter ou usar na bolsa',f.x],['Luz e personagem na foto',f.x+' e '+f.y],
  ];
  if(regional)rows.push(['Acelerar ou desacelerar a pé','L3 durante o percurso']);
  if(typeof document!=='undefined'&&document.getElementById('neural-split')){
    rows.push(['Comparar com NR ativo','R3'],['Mover a divisão',f.lt+' e '+f.rt]);
  }
  return '<section class="pad-guide"><h3>Controle</h3><p>Conecte um controle USB ou Bluetooth e aperte um botão para ativar. Use o direcional para escolher e '+f.a+' para confirmar.</p>'+
    '<div class="key-list">'+rows.map(([label,key])=>'<div><span>'+label+'</span><b>'+key+'</b></div>').join('')+'</div>'+
    '<p>Para os atalhos, solte '+f.lb+' na opção desejada ou toque em '+f.lb+', escolha com o direcional e confirme. Em Ajustes, '+f.a+' também alterna opções de listas.</p>'+
    '<p>No mapa, mova a mira com o analógico esquerdo e navegue pelos lugares com o direcional. Use o direito para rolar listas. Em modo foto, enquadre com o direito, aproxime com os gatilhos e use '+f.a+' para salvar.</p></section>';
}

const $=(id:string)=>document.getElementById(id);
const click=(selector:string)=>document.querySelector<HTMLElement>(selector)?.click();
const clamp=(x:number,min:number,max:number)=>Math.max(min,Math.min(max,x));

/** This adapter only drives existing high-level game actions. No fake key or
 * pointer events, no direct writes to saves, missions or the player's body. */
export function setupGamepad(h:Hooks){
  const reader=new PadReader(),arrows=new Repeat(),triggers=new Repeat(),steps=new SliderSteps();
  const root=document.documentElement,signal=h.signal;
  let capable=typeof navigator.getGamepads==='function';
  let current:PadSample|null=null,connected=false,active=false,focused=true;
  let last=0,mode='idle',style:PadStyle='xbox',nextPulse=0;
  let spoke=-1,choosing=false,stickReady=false,waitNeutral=false;
  const status=document.createElement('div');status.id='pad-notice';
  status.setAttribute('role','status');status.setAttribute('aria-live','polite');
  let vanish:ReturnType<typeof setTimeout>|undefined;
  const notify=(msg:string)=>{
    if(!status.isConnected)document.body.append(status);
    clearTimeout(vanish);
    status.innerHTML='<svg viewBox="0 0 24 24" aria-hidden="true"><use href="#i-pad"/></svg>';
    status.append(document.createTextNode(msg));status.classList.remove('quiet');
    vanish=setTimeout(()=>status.classList.add('quiet'),2400);
  };

  function labels(enabled:boolean,skin:PadStyle=style){
    if(active===enabled&&style===skin)return;
    active=enabled;style=skin;
    if(active)root.dataset.pad=style;
    else {delete root.dataset.pad;clearFocus();}
    const f=faces[style];
    const key=$('key'),swap=$('switch-action'),quick=$('quick')?.querySelector('kbd');
    const back=$('wheel-close')?.querySelector('span');
    if(back)back.textContent=active?f.b+' Voltar':'Voltar';
    if(key)key.textContent=active?f.a:'E';
    if(swap)swap.textContent=active?'Trocar ação · '+f.x:$('key')?.hidden?'Trocar ação':'Trocar ação · Q';
    if(quick)quick.textContent=active?f.lb:'R';
    const jump=$('jump')?.querySelector('kbd'),how=$('how-key');
    if(jump)jump.textContent=active?f.b:'Espaço';
    if(how)how.textContent=active?f.b:'Espaço';
    if(enabled){
      root.style.setProperty('--pad-map',JSON.stringify(f.a+' Marcar  ·  '+f.x+' Limpar  ·  '+f.lt+' / '+f.rt+' Zoom  ·  '+f.b+' Voltar'));
      root.style.setProperty('--pad-menu',JSON.stringify(f.lb+' / '+f.rb+' Abas  ·  '+f.a+' Confirmar  ·  '+f.b+' Voltar'));
      root.style.setProperty('--pad-bag',JSON.stringify(f.x+' Obter ou usar  ·  '+f.a+' Marcar  ·  '+f.b+' Voltar'));
    }else{
      choosing=false;
      for(const prop of ['--pad-map','--pad-menu','--pad-bag'])root.style.removeProperty(prop);
    }
  }

  function reset(){
    if(active&&mode==='quick-wheel')h.wheel.focus(-1);
    current=null;mode='idle';arrows.clear();triggers.clear();steps.clear();reader.clear();
    spoke=-1;choosing=false;waitNeutral=false;nextPulse=0;last=0;labels(false);
  }
  const auxiliary=()=>labels(false);
  window.addEventListener('blur',()=>{focused=false;reset();},{signal});
  window.addEventListener('focus',()=>{focused=true;},{signal});
  document.addEventListener('visibilitychange',()=>{if(document.hidden)reset();},{signal});
  window.addEventListener('keydown',auxiliary,{capture:true,signal});
  window.addEventListener('pointerdown',auxiliary,{capture:true,signal});
  window.addEventListener('mousemove',e=>{
    if(active&&document.pointerLockElement&&(e.movementX||e.movementY))auxiliary();
  },{signal});
  signal.addEventListener('abort',()=>{clearTimeout(vanish);reset();status.remove();},{once:true});

  function context(){
    if(document.querySelector('#episodes[open]'))return 'episodes';
    if(h.map.isOpen())return 'worldmap';
    if(h.photo.active)return 'photo-mode';
    if(h.paused()){
      const dialog=document.querySelector('dialog[open]');
      if(dialog)return dialog.id||'panel';
      for(const id of ['credits','nuvem','end']){
        const panel=$(id);if(panel&&!panel.hidden)return id;
      }
      return 'panel';
    }
    return h.playing()?'play':'start';
  }

  /** Rumble is optional at both browser and device level. Failures must
   * never interrupt play, including when the user unplugs during feedback. */
  function feedback(){
    if(!capable||!active||!current||signal.aborted||!focused||document.hidden||last<nextPulse)return;
    try{
      if(window.matchMedia('(prefers-reduced-motion: reduce)').matches)return;
      const pad=navigator.getGamepads()[current.index];
      const motor=pad?.vibrationActuator;
      if(!motor?.playEffect)return;
      nextPulse=last+125;
      void motor.playEffect('dual-rumble',{duration:68,strongMagnitude:.14,weakMagnitude:.32}).catch(()=>{});
    }catch{/* unsupported actuator or revoked access */}
  }

  function slider(el:HTMLInputElement|null,buttons:number,dt:number,reverse=false){
    const sign=Number(!!(buttons&PAD.rt))-Number(!!(buttons&PAD.lt));
    const amount=steps.tick(!el||el.hidden?0:reverse?-sign:sign,dt);
    if(!el||!amount)return;
    const value=el.value;
    el.value=String(+value+amount);
    if(el.value!==value)el.dispatchEvent(new Event('input',{bubbles:true}));
  }

  function play(p:PadSample,dt:number){
    const press=p.pressed;
    if(press&PAD.menu)click('#pausebtn');
    else if(press&PAD.view)h.map.openLocal();
    else if(press&PAD.lb){
      spoke=-1;stickReady=!p.x&&!p.y;choosing=true;h.wheel.open();
    }
    else if(press&PAD.north)click('#hud [data-tool="bag"]');
    else if(press&PAD.up)click('#obj');
    else if(press&PAD.down)h.photo.open();
    else if(press&(PAD.left|PAD.right|PAD.west))h.input.queueFocus();
    else if(press&PAD.south)h.input.queueAction();
    else if(press&PAD.east)h.input.queueJump();
    else if(press&PAD.l3&&!p.x&&!p.y)click('#waypoint:not([hidden]) #road-pace:not([hidden])');
    else if(press&PAD.r3&&h.neural){
      if(h.neural.verified)h.neural.compare();
      else notify('Comparação indisponível. Confira o estado do perfil experimental em Ajustes.');
    }
    if(h.neural?.verified&&((p.buttons|p.released)&(PAD.lt|PAD.rt))){
      slider(document.querySelector<HTMLInputElement>('#neural-split'),p.buttons,dt);
    }
  }

  function wheel(p:PadSample,dir:number){
    if(p.pressed&(PAD.east|PAD.menu)){choosing=false;h.wheel.choose(-1);return;}
    if(p.pressed&PAD.lb)choosing=true;
    if(!p.x&&!p.y)stickReady=true;
    const right=Math.hypot(p.rx,p.ry)>.28;
    const angle=right?h.wheel.spokeAt(p.rx,p.ry,1):stickReady?h.wheel.spokeAt(p.x,-p.y,1):-1;
    let target=angle;
    if(dir){
      const step=dir&(PAD.down|PAD.right)?1:-1;
      target=spoke<0?(step>0?0:7):(spoke+8+step)%8;
    }
    if(target>=0&&target!==spoke){spoke=target;h.wheel.focus(spoke);}
    if((p.pressed&PAD.south)||(choosing&&(p.released&PAD.lb))){
      choosing=false;
      if(spoke>=0||p.pressed&PAD.south)h.wheel.choose(spoke);
    }
  }

  function photo(p:PadSample,dt:number){
    const press=p.pressed;
    if(press&(PAD.east|PAD.menu|PAD.down)){click('#photo-mode [data-photo="back"]');return;}
    if(press&PAD.south)click('#photo-mode .shutter');
    if(press&PAD.west)click('#photo-mode .period');
    if(press&PAD.north)click('#photo-mode .hide-player');
    h.cam.yaw+=p.rx*dt*1.83;
    h.cam.pitch=clamp(h.cam.pitch+p.ry*dt*1.19,-.44,1.21);
    slider(document.querySelector<HTMLInputElement>('#photo-mode input[type="range"]'),p.buttons,dt,true);
  }

  function atlas(panel:HTMLElement,p:PadSample,dir:number,dt:number){
    const press=p.pressed;
    if(press&(PAD.east|PAD.menu|PAD.view)){click('#worldmap-close');return;}
    if(press&PAD.r3){click('#worldmap-walk:not([hidden]):not(:disabled)');return;}
    if(press&PAD.west){click('#worldmap-clear');h.map.pan(0,0);return;}
    if(press&PAD.north){click('#worldmap-village');h.map.pan(0,0);return;}
    if(press&PAD.l3){click($('worldmap-mark')?.hidden?'#worldmap-locate':'#worldmap-mark');h.map.pan(0,0);return;}
    if(press&(PAD.lb|PAD.rb)){
      nextTab(panel,'.worldmap-toolbar button',press&PAD.lb?-1:1);
      h.map.pan(0,0);
    }
    const zoom=triggers.tick(p.buttons&(PAD.lt|PAD.rt),last);
    if(zoom){click(zoom&PAD.rt?'#worldmap-zoom-in':'#worldmap-zoom-out');h.map.pan(0,0);}
    if(p.x||p.y){clearFocus();h.map.pan(p.x*dt*358,-p.y*dt*358);}
    const confirm=!!(press&PAD.south);
    const inList=panel.querySelector('.worldmap-sidebar')?.contains(document.activeElement);
    if(confirm&&!inList)h.map.selectCentre();
    else if(dir||confirm){
      const sidebar=panel.querySelector<HTMLElement>('.worldmap-sidebar');
      if(sidebar)controls(sidebar,dir,confirm,'button[aria-pressed="true"]');
    }
    // A point of interest or floor plan can recenter and hide the reticle.
    if(confirm&&document.activeElement===$('worldmap-canvas')){clearFocus();h.map.pan(0,0);}
  }

  function menu(panel:HTMLElement,p:PadSample,dir:number,dt:number){
    const press=p.pressed;
    if(mode==='episodes'){
      if(press&(PAD.east|PAD.menu)){click('#episodes-close');return;}
      if(dir||press&PAD.south)controls(panel,dir,!!(press&PAD.south),'#episode-galilee');
      return;
    }
    if(mode==='worldmap')atlas(panel,p,dir,dt);
    else if(mode==='quick-wheel'){wheel(p,dir);return;}
    else if(mode==='photo-mode'){photo(p,dt);return;}
    else if(mode==='feedback'||mode==='nuvem'){
      // Text entry, consent and account changes remain explicit browser actions.
      if(press&(PAD.east|PAD.menu))click(mode==='feedback'?'#feedback-close':'#nclose');
      return;
    }
    else if(mode==='credits'||mode==='biblia'){
      if(mode==='biblia' && !(press&(PAD.east|PAD.menu)) &&
          (dir || (press&PAD.south && document.activeElement?.matches('a[data-pad-link],summary')))) {
        controls(panel,dir,!!(press&PAD.south),'#bible-close');
      } else if(press&(PAD.east|PAD.menu|PAD.south))click(mode==='credits'?'#credclose':'#bible-close');
    }else if(mode==='start'||mode==='journal'||mode==='end'){
      if(mode==='journal'){
        if(press&(PAD.east|PAD.menu)||press&PAD.north&&panel.querySelector('[data-page="bag"][aria-pressed="true"]')){
          click('#journal [data-do="close"]');return;
        }
        if(press&(PAD.lb|PAD.rb)){nextTab(panel,'[data-page]',press&PAD.lb?-1:1);return;}
        if(press&PAD.west&&panel.dataset.section==='bag'){
          const selected=panel.querySelector<HTMLElement>('[data-origin]:focus');
          panel.querySelector<HTMLButtonElement>('[data-usage][aria-pressed="false"]')?.click();
          if(selected)focusControl(selected);else focusJournal(panel);
          return;
        }
      }
      if(dir||press&PAD.south){
        const initial=mode==='start'?'#go':mode==='end'?'#roam':'[data-page][aria-pressed="true"]';
        controls(panel,dir,!!(press&PAD.south),initial);
      }
    }
    if(p.ry){
      const scroll=panel.querySelector<HTMLElement>('.folio,.worldmap-scroll,.bible-body,#credbody')??panel;
      scroll.scrollTop+=p.ry*dt*520;
    }
  }

  function poll(now:number){
    if(!capable||signal.aborted||!focused||document.hidden)return;
    let sample:PadSample|null;
    try{sample=reader.sample(navigator.getGamepads());}
    catch{capable=false;connected=false;reset();return;}
    if(!sample){
      if(connected){reset();connected=false;notify('Controle desconectado');}
      return;
    }
    if(!connected){connected=true;notify('Controle conectado · '+faces[sample.style].a+' para confirmar');}
    const dt=last?clamp((now-last)/1000,0,.1):0;
    last=now;
    const previous=current;current=sample;
    const wasActive=active;
    if(sample.pressed||hasInput(sample)&&(!previous||!hasInput(previous)))labels(true,sample.style);
    const panel=context();
    const changed=panel!==mode||previous?.index!==current.index;
    if(changed){
      arrows.clear();triggers.clear();steps.clear();clearFocus();
      if(panel!=='quick-wheel'){choosing=false;spoke=-1;}
      waitNeutral=!!(sample.x||sample.y||sample.rx||sample.ry);
      mode=panel;
    }
    if(active&&(changed||!wasActive)){
      const focused=document.activeElement;
      if(!changed&&focused instanceof HTMLElement&&$(mode)?.contains(focused)&&focused.matches('button,a[data-pad-link],input,select,summary')){
        focusControl(focused);
      }else if(mode==='journal')focusJournal($('journal')!);
      else if(mode==='episodes')focusControl($('episode-galilee')!);
      else if(mode==='worldmap')h.map.pan(0,0);
      else if(mode==='start'||mode==='end'){
        const first=$(mode==='start'?'go':'roam');
        if(first&&!first.matches(':disabled'))focusControl(first);
      }
    }
    if(!sample.x&&!sample.y&&!sample.rx&&!sample.ry)waitNeutral=false;
    if(mode==='play'){
      if(active&&((sample.buttons|sample.released)&(PAD.lt|PAD.rt)||sample.pressed))play(sample,dt);
      return;
    }
    // Walking into pause or a route must not move focus or pan the new view.
    const pad=waitNeutral&&mode!=='quick-wheel'?{...sample,x:0,y:0,rx:0,ry:0}:sample;
    const dir=arrows.tick(direction(pad,mode!=='worldmap'&&mode!=='quick-wheel'),now);
    if(!active||!hasInput(sample)&&!sample.released)return;
    const el=$(mode);
    if(el)menu(el,pad,dir,dt);
  }
  return {
    poll,feedback,
    holding:()=>!!(active&&focused&&!waitNeutral&&mode==='play'&&current&&(current.buttons&PAD.south)),
    depth():DivePad|null{
      if(!current||!active||!focused||waitNeutral||mode!=='play')return null;
      // While comparing two pictures the triggers belong to the slider.
      const slider=h.neural?.verified&&document.getElementById('neural-split');
      if(slider&&!slider.hidden)return null;
      const f=faces[current.style];
      return {up:!!(current.buttons&PAD.lt),down:!!(current.buttons&PAD.rt),
        change:!!(current.pressed&PAD.l3)&&!current.x&&!current.y,labels:[f.lt,f.rt,'L3']};
    },
    axes:(dt:number)=>gameAxes(mode==='play'&&!waitNeutral?current:null,dt),
    state:()=>({supported:capable,connected,active,style:current?.style??null,index:current?.index??-1,mode}),
  };
}
