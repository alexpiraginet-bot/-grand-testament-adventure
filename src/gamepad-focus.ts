import {PAD} from './gamepad-input.ts';

const visible=(el:HTMLElement)=>!el.matches(':disabled')&&!el.closest('[hidden],[inert]')&&
  el.getClientRects().length>0&&getComputedStyle(el).visibility!=='hidden';
const candidates=(root:HTMLElement)=>[...root.querySelectorAll<HTMLElement>(
  'button,a[data-pad-link],input[type=range],input[type=checkbox],select,summary'
)].filter(visible);

export function focusControl(el:HTMLElement){
  clearFocus();el.classList.add('pad-focus');
  el.focus({preventScroll:true});
  el.scrollIntoView({block:'nearest',inline:'nearest'});
}
export function clearFocus(){
  for(const el of document.querySelectorAll('.pad-focus'))el.classList.remove('pad-focus');
}

type Centre={x:number;y:number};
/** Adjacent visual rows always win. A narrow checkbox off to one side must
 * not be skipped in favour of a slider in a more distant row. */
export function nextFocus(points:readonly Centre[],from:number,dir:number){
  if(!points.length)return -1;
  if(!points[from])return 0;
  const horizontal=!!(dir&(PAD.left|PAD.right));
  const sign=horizontal?(dir&PAD.left?-1:1):(dir&PAD.up?-1:dir&PAD.down?1:0);
  const slop=12;
  let row=Infinity,best=Infinity,pick=from;
  for(let i=0;i<points.length;i++){
    const dx=points[i].x-points[from].x,dy=points[i].y-points[from].y;
    if(horizontal){
      if(Math.abs(dy)<=slop&&sign*dx>1&&sign*dx<best){best=sign*dx;pick=i;}
    }else if(sign*dy>slop){
      const distance=sign*dy;
      if(distance<row-slop||distance<=row+slop&&Math.abs(dx)<best){
        row=distance;best=Math.abs(dx);pick=i;
      }
    }
  }
  return pick;
}

/** Compare the expanded content, not the pixels behind the fixed toolbar or
 * footer. Otherwise scrolling makes earlier rows look above the toolbar. */
function centres(root:HTMLElement,list:HTMLElement[]){
  const scroll=root.querySelector<HTMLElement>('.folio,.worldmap-scroll');
  const bottom=scroll?.getBoundingClientRect().bottom;
  return list.map(el=>{
    const b=el.getBoundingClientRect();
    let offset=0;
    if(scroll&&bottom!==undefined){
      if(scroll.contains(el))offset=scroll.scrollTop;
      else if(b.y>=bottom)offset=scroll.scrollHeight-scroll.clientHeight;
    }
    return {x:b.x+.5*b.width,y:b.y+.5*b.height+offset};
  });
}

export function focusJournal(root:HTMLElement){
  const page=root.querySelector<HTMLElement>('.folio');
  const entry=(page&&candidates(page).find(el=>!el.hasAttribute('data-usage')))||
    root.querySelector<HTMLElement>('[data-page][aria-pressed="true"]');
  if(entry&&visible(entry))focusControl(entry);
}

function adjust(el:HTMLElement,delta:number,cycle=false){
  if(!(el instanceof HTMLInputElement||el instanceof HTMLSelectElement))return false;
  const before=el.value;
  if(el instanceof HTMLInputElement&&el.type==='range'){
    if(delta>0)el.stepUp();else el.stepDown();
  }else if(el instanceof HTMLSelectElement){
    const options=[...el.options].filter(option=>!option.disabled);
    if(!options.length)return true;
    const next=options.findIndex(option=>option.selected)+delta;
    const target=cycle?options[(next+options.length)%options.length]:options[next];
    if(target)el.selectedIndex=target.index;
  }else return false;
  if(before!==el.value)el.dispatchEvent(new Event('input',{bubbles:true}));
  return true;
}

export function controls(root:HTMLElement,dir:number,confirm:boolean,initial:string){
  const el=document.activeElement;
  const active=el instanceof HTMLElement&&root.contains(el)&&visible(el)?el:null;
  const list=candidates(root);
  const preferred=root.querySelector<HTMLElement>(initial);
  const from=active?list.indexOf(active):-1;
  if(from<0){
    const first=preferred&&list.includes(preferred)?preferred:list[0];
    if(!first)return;
    focusControl(first);
    if(confirm&&first===preferred)first.click();
    return;
  }
  if(confirm){
    const selected=list[from],scroll=selected.closest('.folio,.worldmap-scroll')?.getBoundingClientRect();
    const rect=selected.getBoundingClientRect();
    if(scroll&&(rect.bottom<=scroll.top||rect.top>=scroll.bottom)){focusControl(selected);return;}
    if(!adjust(selected,1,true))selected.click();
    if(root.id==='journal'&&root.hasAttribute('open')&&!selected.isConnected)focusJournal(root);
    return;
  }
  if((dir&(PAD.left|PAD.right))&&adjust(list[from],dir&PAD.left?-1:1))return;
  const to=nextFocus(centres(root,list),from,dir);
  if(to!==from&&list[to])focusControl(list[to]);
}

export function nextTab(root:HTMLElement,selector:string,change:number){
  const tabs=[...root.querySelectorAll<HTMLButtonElement>(selector)].filter(visible);
  if(!tabs.length)return;
  const at=tabs.findIndex(t=>t.getAttribute('aria-pressed')==='true');
  const el=tabs[(at+change+tabs.length)%tabs.length];
  el.click();
  // Some menus replace the selected tab's node as they render the page.
  if(root.id==='journal')focusJournal(root);
  else if(el.isConnected)focusControl(el);
  else if(document.activeElement instanceof HTMLElement&&root.contains(document.activeElement))focusControl(document.activeElement);
}
