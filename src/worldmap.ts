// The regional map and the street plans use the same metre projection.
// All consultations pause play. Only an explicit mark affects the compass.
import {chapterHref} from './episode-links.ts';
import type {EpisodeData,Goal,State,Vec2} from './missions.ts';
import type {Terrain} from './terrain.ts';
import type {Obstacle,Segment} from './world-layout.ts';
import type {Dwelling} from './dwelling-plan.ts';
import type {RoofLadder} from './roof-access.ts';
import {homeStop} from './worldmap-home.ts';
import {NEIGHBOUR} from './neighbour-map.ts';
import {terraceStops} from './worldmap-terraces.ts';
import {terraceBrowser} from './terrace-browser.ts';
import {DIVE_GLYPH,DIVE_HINT,DIVE_PIN,DIVE_TERMS,diveAt,diveStop} from './worldmap-dive.ts';
import type {Station} from './market-layout.ts';
import {yards} from './districts.ts';
import {FIXTURE_NAMES} from './household.ts';
import {
  animalPin,distance,doorPin,fixturePin,floorAt,nearestByKind,selectGround,stationPin,
  type MapAnimal,type MapPin,type ScreenPoint,
} from './cartography.ts';
import {basketGlyph,boardGlyph,dockGlyph,drawMap,fisherGlyph,fishingAt,hullGlyph,pierAt,pierPlanAt,vesselAt,type MapTarget} from './cartography-ink.ts';
import type {FisherMark} from './fisher-markers.ts';
import {VISIT_BOAT_LABEL} from './visit-boat.ts';
import {PIER_END,pierPoint,type Port} from './lake-voyage-ports.ts';
import {relief} from './cartography-terrain.ts';
import {RegionalGuide} from './galilee-roads-guide.ts';
import {regionMeasures,type GalileeAtlas} from './galilee-atlas.ts';

export type {MapPin};
export type MapView = { width:number; height:number; size:number; zoom:number; center:Vec2; village?:boolean };
const PADDING=24,MAX_ZOOM=8,STREET_SPAN=117,PIER_SPAN=50,PLAN_SPAN=26;
const maxZoom=(v:MapView)=>v.village?Math.max(MAX_ZOOM,v.size/12):MAX_ZOOM;
const clamp=(n:number,lo:number,hi:number)=>Math.max(lo,Math.min(hi,n));

/** Same north-up projection as radar.png: x east, z south, distances in metres. */
export function projectMap(view:MapView) {
  const pixelsPerMetre=Math.max(1,Math.min(view.width,view.height)-PADDING*2)/view.size*view.zoom;
  return {
    pixelsPerMetre,
    screen:(p:Vec2)=>({x:view.width/2+(p.x-view.center.x)*pixelsPerMetre,y:view.height/2+(p.z-view.center.z)*pixelsPerMetre}),
    world:(p:{x:number;y:number})=>({x:view.center.x+(p.x-view.width/2)/pixelsPerMetre,z:view.center.z+(p.y-view.height/2)/pixelsPerMetre}),
  };
}

/** At fit, show the complete terrain. At zoom, keep the viewport over that terrain. */
export function constrainMap(view:MapView):MapView {
  const zoom=clamp(view.zoom,1,maxZoom(view)),next={...view,zoom},ppm=projectMap(next).pixelsPerMetre;
  const rx=Math.max(0,view.size/2-(view.width-PADDING*2)/(2*ppm));
  const rz=Math.max(0,view.size/2-(view.height-PADDING*2)/(2*ppm));
  return {...next,center:{x:clamp(view.center.x,-rx,rx),z:clamp(view.center.z,-rz,rz)}};
}

/** Zoom around a screen point, so a wheel gesture does not drift away from its target. */
export function zoomMap(view:MapView,zoom:number,anchor={x:view.width/2,y:view.height/2}):MapView {
  const before=projectMap(view).world(anchor),next={...view,zoom:clamp(zoom,1,maxZoom(view))};
  const after=projectMap(next).world(anchor);
  return constrainMap({...next,center:{x:view.center.x+before.x-after.x,z:view.center.z+before.z-after.z}});
}

export function mapScaleBar(pixelsPerMetre:number,maxPixels=110) {
  if(!Number.isFinite(pixelsPerMetre)||pixelsPerMetre<=0||!Number.isFinite(maxPixels)||maxPixels<=0)throw Error('Invalid map scale');
  const maxMetres=maxPixels/pixelsPerMetre,base=10**Math.floor(Math.log10(maxMetres));
  const metres=base*(maxMetres>=base*5?5:maxMetres>=base*2?2:1);
  return {metres,pixels:metres*pixelsPerMetre};
}

/** Fit the full polyline, including bends hidden behind the straight line
 * between its endpoints. The aspect ratio matters on a horizontal phone.
 * Near points stay at street scale. Screen gestures remain authoritative. */
export function itineraryView(view:MapView,origin:Vec2,goal:Vec2,line:readonly Vec2[]):MapView{
  const x0=Math.min(origin.x,goal.x),z0=Math.min(origin.z,goal.z);
  let left=x0,right=Math.max(origin.x,goal.x),top=z0,bottom=Math.max(origin.z,goal.z);
  for(const p of line){
    left=Math.min(left,p.x);right=Math.max(right,p.x);top=Math.min(top,p.z);bottom=Math.max(bottom,p.z);
  }
  const w=Math.max(1,view.width-2*PADDING),h=Math.max(1,view.height-2*PADDING);
  const span=Math.min(w,h);
  const fraction=Math.min(.84,Math.max(.58,1-88/span));
  const zoom=Math.min(view.size/STREET_SPAN,
    fraction*view.size/span*Math.min(w/Math.max(right-left,1),h/Math.max(bottom-top,1)));
  return constrainMap({...view,zoom,center:{x:(left+right)/2,z:(top+bottom)/2}});
}

/** Keep the ends of a direct bearing clear of the zoom tools and compass. */
export function vesselView(view:MapView,origin:Vec2,goal:Vec2):MapView{
  const framed=itineraryView(view,origin,goal,[]),ppm=projectMap(framed).pixelsPerMetre;
  const x=Math.max(72,view.width-176)/Math.max(1,Math.abs(origin.x-goal.x)*ppm);
  const y=Math.max(72,view.height-144)/Math.max(1,Math.abs(origin.z-goal.z)*ppm);
  return constrainMap({...framed,zoom:framed.zoom*Math.min(1,x,y)});
}

export type FishingMapTask=MapPin&{stage:'offered'|'accepted'|'returned';objective:string;guidance:string};
export type PierMapTask=MapPin&{id:number;kind:'board'|'dock';port?:string;vessel?:string};

/** Keep both the dry entrance and the mooring visible, even on a short
 * landscape screen. At sea, longer bearings still use vesselView. */
export function pierView(view:MapView,stop:PierMapTask,port:Port,origin?:Vec2){
  const points=[port.site,pierPoint(port,port.length+PIER_END),stop];
  if(origin&&distance(origin,stop)<STREET_SPAN/3)points.push(origin);
  const xs=points.map(p=>p.x),zs=points.map(p=>p.z);
  const x0=Math.min(...xs),x1=Math.max(...xs),z0=Math.min(...zs),z1=Math.max(...zs);
  const span=Math.max(1,Math.min(view.width,view.height)-2*PADDING);
  const ppm=Math.min(span/PIER_SPAN,Math.max(86,view.width-182)/Math.max(1,x1-x0),
    Math.max(76,view.height-144)/Math.max(1,z1-z0));
  return constrainMap({...view,center:{x:(x0+x1)/2,z:(z0+z1)/2},zoom:view.size*ppm/span});
}

const words=(s:string)=>s.normalize('NFD').replace(/\p{M}/gu,'').toLowerCase().replace(/[^\p{L}\p{N}]+/gu,' ').trim();
export function matchesPlace(query:string,description:string){
  // "Alto" e "salto" são buscas distintas, assim como as casas 8 e 338.
  const tokens=words(description).split(' '),parts=words(query).split(' ');
  const keys=parts.filter(p=>!/^d[aeo]s?$/.test(p));
  return (keys.length?keys:parts).every(part=>/^\d+$/.test(part)?tokens.includes(part):tokens.some(t=>t.startsWith(part)));
}
export function matchesFleet(query:string,description:string){
  const source=words(description);
  return words(query).split(' ').every(part=>source.includes(part));
}

// The place named in the episode stays on the bank. Only the live fleet
// can offer a separate, moving hull. Searching must never grant access.
export function episodeShore(free:boolean,episode:string,bank:readonly [number,number]|undefined):MapPin|null{
  if(!free||episode!=='mc-pescadores'||!bank||!Number.isFinite(bank[0])||!Number.isFinite(bank[1]))return null;
  return {x:bank[0],z:bank[1],label:'Margem · Zebedeu'};
}

export function fisherBearing(from:Vec2,to:Vec2){
  if(distance(from,to)<2)return 'Ao lado';
  const octant=Math.round(Math.atan2(to.x-from.x,from.z-to.z)*4/Math.PI);
  return ['Norte','Nordeste','Leste','Sudeste','Sul','Sudoeste','Oeste','Noroeste'][(octant+8)%8];
}

export type MapOptions={
  atlas?:GalileeAtlas|null;
  ports?:()=>readonly MapPin[];
  vessels?:()=>readonly MapPin[];
  fishermen?:(label?:string)=>readonly FisherMark[];
  pierTasks?:()=>PierMapTask[];
  pierPlans?:()=>readonly Port[];
  fishingTask?:()=>FishingMapTask|null;
  diveNote?:()=>string|null;
  aboard?:()=>boolean;
  census?:()=>{locals:number;travellers:number;active:number;limit:number}|'pending'|'unavailable'|null;
  expedition?:()=>{pin:MapPin;title:string;objective:string}|null;
  walkBlock?:()=>string|null;
  walk?:(points:readonly Vec2[])=>boolean;
  activities?:()=>readonly MapPin[];
  clearLine?:(a:Vec2,b:Vec2)=>boolean;
  heightAt?:(x:number,z:number)=>number;gateOpen?:(id:number)=>boolean;
  blocked?:(x:number,z:number)=>boolean;
  homes?:readonly Dwelling[];stations?:readonly Station[];ladders?:readonly RoofLadder[];
  animals?:()=>readonly MapAnimal[];
  neighbour?:()=>MapPin&{note:string}|null;
  ridingPins?:()=>readonly (MapPin&{note:string})[];
  waypoint?:()=>MapPin|null;pin?:(target:MapPin|null)=>void;
  visiting?:()=>boolean;delivery?:()=>Station|null;
  terrain:Terrain; image:HTMLImageElement; episode:EpisodeData; routes:readonly Segment[];
  goals:readonly Goal[]; buildings:readonly Obstacle[]; movementMargin:number;
  player:()=>{pos:Vec2;heading:number}; state:()=>State; canOpen:()=>boolean;
  onOpenChange:(open:boolean)=>void; button:HTMLButtonElement;
};
const element=<K extends keyof HTMLElementTagNameMap>(tag:K,cls?:string,text?:string)=>{
  const el=document.createElement(tag);if(cls)el.className=cls;if(text!==undefined)el.textContent=text;return el;
};

const glyph=(name:string)=>{
  const ns='http://www.w3.org/2000/svg';
  const svg=document.createElementNS(ns,'svg'),symbol=document.createElementNS(ns,'use');
  svg.setAttribute('aria-hidden','true');
  if(name==='plan'||name==='vessel'||name==='basket'||name==='board'||name==='dock'||name==='search'||name==='fisher'||name==='ladder'||name==='dive'){
    svg.setAttribute('viewBox',name==='plan'?'0 0 24 24':'-10 -10 20 20');
    const path=document.createElementNS(ns,'path');
    path.setAttribute('d',name==='dive'?DIVE_GLYPH:name==='ladder'?'M-5 -8V8 M5 -8V8 M-5 -6H5 M-5 -2H5 M-5 2H5 M-5 6H5':
      name==='fisher'?fisherGlyph:name==='search'?'M4 -2A6 6 0 1 1 -8 -2A6 6 0 1 1 4 -2 M2.4 2.4L8 8':
      name==='board'?boardGlyph:name==='dock'?dockGlyph:name==='basket'?basketGlyph:name==='vessel'?hullGlyph:'M10 21H3V3H21V21H16 M3 12H7 M12 12H21 M14 12V3 M10 21V15Q16 15 16 21');
    svg.append(path);
  }else{symbol.setAttribute('href','#i-'+name);svg.append(symbol);}
  return svg;
};
const button=(text:string,id:string,label?:string,icon?:string)=>{
  const b=element('button');b.type='button';b.id='worldmap-'+id;
  if(icon)b.append(glyph(icon));
  if(text)b.append(element('span',undefined,text));
  if(label){b.setAttribute('aria-label',label);b.title=label;}
  return b;
};

/** Filtering the paused list never commits a destination. Enter moves
 * focus to a result so a second, explicit action sets the compass. */
function mapSearch(parent:HTMLElement,scroll:HTMLElement,land=false){
  const top=element('div','map-fleet-top'),box=element('div','map-search');
  const input=element('input'),reset=button('',land?'nearby-clear':'search-clear','Limpar busca','x');
  input.id=land?'worldmap-nearby-search':'worldmap-boat-search';input.type='search';input.placeholder='Buscar';
  input.setAttribute('aria-label',land?'Buscar lugar, serviço ou terraço':'Buscar barco, pescador, porto, canal ou margem');
  input.setAttribute('aria-keyshortcuts','/');
  input.autocomplete='off';input.spellcheck=false;input.enterKeyHint='search';
  const status=element('p','map-search-status');status.setAttribute('role','status');
  box.append(glyph('search'),input,reset);top.append(box);parent.append(top,status);
  type Terms=string|((query:string)=>number);
  const items:{row:()=>HTMLButtonElement|undefined;root:HTMLElement;terms:Terms;group:string}[]=[];
  const headings=new Map<string,HTMLElement[]>();
  function add(row:HTMLButtonElement,group:string,terms:Terms,root:HTMLElement=row){
    items.push({row:()=>row,root,terms,group});
  }
  function page(group:string,pane:ReturnType<typeof terraceBrowser>){
    items.push({row:pane.first,root:pane.root,terms:pane.filter,group});
    parent.appendChild(pane.root);
  }
  function track(name:string,...nodes:HTMLElement[]){headings.set(name,nodes);}
  function group(name:string,...nodes:HTMLElement[]){track(name,...nodes);parent.append(...nodes);}
  function filter(){
    const q=input.value.trim(),groups=new Set<string>();
    const matches=land?matchesPlace:matchesFleet;
    let count=0;
    for(const {root,group,terms} of items){
      const n=typeof terms==='function'?terms(q):Number(q?matches(q,terms):group!=='ports'&&group!=='shore'&&group!=='terraces');
      root.hidden=!n;
      if(n){groups.add(group);count+=n;}
    }
    for(const [group,nodes] of headings)for(const node of nodes)node.hidden=!groups.has(group);
    parent.classList.toggle('map-episode-pair',count===2&&groups.has('shore')&&groups.has('swim'));
    if(land)parent.classList.toggle('map-filtered',!!q);
    reset.hidden=!input.value;
    status.hidden=!q||groups.size===1&&groups.has('fishermen');
    status.textContent=!q?'':count?count+(count===1?' resultado':' resultados'):
      land?'Nenhum resultado. Tente “Casa 43”, “forno” ou “praia”.':
      'Nenhum resultado. Tente o nome do barco ou do porto. O canal de retorno aparece quando você pilota um barco do cais.';
    scroll.scrollTop=0;
  }
  function query(value:string){input.value=value;filter();}
  function clear(){query('');}
  reset.onclick=()=>{clear();input.focus({preventScroll:true});};
  input.oninput=filter;
  input.onkeydown=e=>{
    if(e.isComposing)return;
    if(e.key==='Escape'&&input.value){e.preventDefault();clear();return;}
    if(e.key!=='Enter'&&e.key!=='ArrowDown')return;
    e.preventDefault();
    const first=items.find(item=>!item.root.hidden)?.row();
    if(first){first.focus({preventScroll:true});first.scrollIntoView({block:'nearest'});}
  };
  return {top,input,add,page,group,track,clear,query};
}

const tally=new Intl.NumberFormat('pt-BR',{maximumFractionDigits:0});
const zoomFormat=new Intl.NumberFormat('pt-BR',{maximumFractionDigits:1});
const gap=(p:ScreenPoint,q:ScreenPoint)=>Math.hypot(q.x-p.x,q.y-p.y);
const centre=(a:ScreenPoint,b:ScreenPoint)=>({x:(a.x+b.x)*.5,y:(a.y+b.y)*.5});
type Section='journey'|'nearby'|'vessels'|'guide';

export function mapTargetAt(point:ScreenPoint,targets:readonly MapTarget[]){
  let best:MapTarget|null=null,dist=Infinity;
  for(const t of targets){
    const d=gap(point,t.point);
    if(d<=t.radius&&d<=dist){best=t;dist=d;}
  }
  return best;
}

function instructions(meta:Terrain['meta'],episode:EpisodeData){
  const guide=element('section','worldmap-guide');
  const intro=element('p','worldmap-intro',tally.format(meta.size)+' × '+tally.format(meta.size)+' m · '+episode.lugar);
  intro.id='worldmap-intro';
  const actions=element('p',undefined,'Toque para marcar um destino. Arraste para mover o mapa ou use dois dedos para ampliar.');
  const keyboard=element('p',undefined,'Com o mapa em foco, use as setas para mover, + ou − para ampliar e Enter para marcar no centro. Delete remove a marca, Home mostra a região e M ou Esc fecha.');
  keyboard.id='worldmap-instructions';
  const legend=element('ul','worldmap-legend');legend.setAttribute('aria-label','Legenda');
  for(const [kind,text] of [['player','Sua posição'],['route','Caminhos das missões'],['steps','Caminho a pé'],['water','Água · nado em trechos fundos'],
    ['board','Embarque a pé pelo cais'],['dock','Canal de retorno ao porto de origem'],
    ['fisher','Pescador a quem pedir ou devolver o leme'],
    ['vessel','Barco acessível a nado'],['basket','Pedido do pescador'],['bearing','Rumo em linha reta, sem viagem automática'],
    ['limit','Limite atual de movimentação'],['market','Bancas e oficinas'],['well','Poços'],['animals','Animais por perto'],['activity','Atividades']]){
    const li=element('li'),swatch=element('span','worldmap-swatch '+kind);
    if(kind==='vessel'||kind==='basket'||kind==='board'||kind==='dock'||kind==='fisher')swatch.append(glyph(kind));
    swatch.setAttribute('aria-hidden','true');li.append(swatch,document.createTextNode(text));legend.append(li);
  }
  const boundary=element('p','worldmap-note','O horizonte distante é cenário. Na vila, toque numa casa para marcar a entrada. Na planta, selecione um objeto para traçar o caminho até ele. Se houver uma porta fechada, a rota para na soleira e continua quando você a abre.');
  const sources=element('details','worldmap-sources');
  sources.append(element('summary',undefined,'Fontes do mapa'),
    element('p',undefined,'O relevo é moderno. As construções e as trilhas recriam o ambiente do século I para o jogo.'),
    element('p',undefined,'Relevo de '+String(meta.sources.relief)+'.'),
    element('p',undefined,'Lugares de '+String(meta.sources.places)+'. Texto da '+String(meta.sources.text)+'.'));
  const travel=element('a','map-temple','Viajar a Jerusalém');
  travel.href=chapterHref('templo');
  travel.dataset.padLink='';
  travel.setAttribute('aria-label','Viajar a Jerusalém para o episódio Casa de oração');
  const region=element('p','worldmap-note','Outra região · Casa de oração · Mateus 21:12–13');
  guide.append(element('h3',undefined,'Orientação'),intro,travel,region,actions,keyboard,legend,boundary,sources);
  return guide;
}

export function setupWorldMap(o:MapOptions){
  const homeMeta=o.terrain.meta,homes=o.homes??[],stations=o.stations??[];
  const meta=o.atlas?{...homeMeta,size:o.terrain.extent,center:{...homeMeta.center,nome:'Galileia'}}:homeMeta;
  const dialog=element('dialog','worldmap-dialog');dialog.id='worldmap';
  dialog.setAttribute('aria-labelledby','worldmap-heading');dialog.setAttribute('aria-describedby','worldmap-intro');
  const header=element('header','worldmap-header'),block=element('div','map-title');
  const h=element('h2',undefined,meta.center.nome);h.id='worldmap-heading';h.tabIndex=-1;
  const title=element('div');title.append(element('p',undefined,o.atlas?'Mapa da região':'Mapa · Galileia'),h);
  block.append(glyph('helm'),title);
  const toolbar=element('nav','worldmap-toolbar');
  toolbar.setAttribute('aria-label','Escala do mapa');
  const reset=button('Região','reset','Ver região','map');
  const village=button('Vila','village','Ver perto de mim','compass');
  const plan=button('Planta','plan','Ampliar para ver as plantas das casas','plan');
  toolbar.append(reset,village,plan);
  plan.hidden=village.hidden=!homes.length;
  const back=button('Voltar','close','Voltar ao jogo','x');
  header.append(block,toolbar,back);

  const layout=element('div','worldmap-layout'),column=element('div','map-column');
  const stage=element('div','worldmap-stage'),canvas=element('canvas');
  canvas.id='worldmap-canvas';canvas.tabIndex=0;canvas.setAttribute('role','img');
  canvas.setAttribute('aria-label','Mapa de '+meta.center.nome+' com relevo, água e sua posição.');
  canvas.setAttribute('aria-describedby','worldmap-instructions');
  canvas.textContent='A lista ao lado reúne os lugares disponíveis e os controles do mapa.';
  const zoomLabel=element('output','worldmap-zoom');zoomLabel.id='worldmap-zoom';zoomLabel.setAttribute('aria-label','Ampliação');
  const tools=element('div','map-tools');tools.setAttribute('role','group');tools.setAttribute('aria-label','Mover e ampliar');
  const more=button('+','zoom-in','Aumentar zoom'),less=button('−','zoom-out','Diminuir zoom');
  const locate=button('','locate','Minha posição','compass');
  const hover=element('div','map-tooltip');hover.hidden=true;hover.setAttribute('aria-hidden','true');
  tools.append(more,less,locate);stage.append(canvas,zoomLabel,tools,hover);
  const strip=element('div','map-pinbar');strip.setAttribute('aria-live','polite');
  const status=element('div','map-message');
  const highlight=button('','mark','Centralizar no destino','note');
  const description=element('span'),primary=element('b'),secondary=element('small');
  description.append(primary,secondary);highlight.append(description);
  const clear=button('Remover','clear','Remover marca','x');
  const walk=button('Seguir','walk','Seguir o percurso a pé','steps');
  walk.hidden=true;
  strip.append(status,highlight,walk,clear);
  column.append(stage,strip);

  const aside=element('aside','worldmap-sidebar');aside.setAttribute('aria-label','Lugares e missões no mapa');
  const sections=element('nav','map-sections');
  sections.setAttribute('aria-label','Explorar o mapa');
  const scroll=element('div','worldmap-scroll');
  const journey=element('section','map-journey'),nearby=element('section','map-nearby'),local=element('div');
  const fleet=element('section','map-fleet'),fleetRows=new Map<HTMLButtonElement,MapPin>();
  let search:ReturnType<typeof mapSearch>|undefined,nearbySearch:ReturnType<typeof mapSearch>|undefined;
  let terraces:ReturnType<typeof terraceStops>=[];
  const pierRows=new Map<HTMLButtonElement,PierMapTask>();
  const landRows=new Map<HTMLButtonElement,MapPin>();
  const atLand=(place:MapPin)=>!!pin&&pin.label===place.label&&distance(pin,place)<.01;
  const fishingRows=new Map<HTMLButtonElement,HTMLElement>();
  const diveRows=new Map<HTMLButtonElement,HTMLElement>();
  let dive:MapPin|null=null;
  let vessels:readonly MapPin[]=[],piers:PierMapTask[]=[],task:FishingMapTask|null=null;
  let fishermen:FisherMark[]=[],syncFisher:(()=>void)|undefined;
  let plans:readonly Port[]=[];
  const ink={...o,vessels:()=>vessels,pierTasks:()=>piers,pierPlans:()=>plans,fishingTask:()=>task,fishermen:()=>fishermen};
  const hasBoats=()=>!!(vessels.length||piers.length||fishermen.length);
  const building=element('div','map-building');
  let selectedHouse:Dwelling|undefined;
  const guide=instructions(meta,o.episode);
  const fleetHelp=element('p',undefined,'Em Barcos, busque o nome do casco ou do porto. A tecla / abre a busca. Toque no destino abaixo do mapa para ver o cais de perto. Ao pilotar, marque o canal de origem para voltar.');
  const terraceHelp=element('p',undefined,'Em Arredores, escolha Terraços ou busque o número de uma casa com escada. A rota termina na rua. Você controla a subida e a descida.');
  const diveHelp=element('p',undefined,'Em Arredores, busque “mergulho”. '+DIVE_HINT);
  const shoreHelp=element('p');
  guide.querySelector('.worldmap-legend')!.after(terraceHelp,diveHelp,fleetHelp,shoreHelp);
  if(o.atlas)guide.append(element('p',undefined,'Na exploração livre, escolha uma praça, banca ou porto. Quando a rota estiver pronta, use Seguir ou R3 no controle. Em trajetos longos, toque em 4× para acelerar ou use T no teclado e L3 no controle. Para parar, assuma a direção ou remova a marca.'));
  const metrics=element('section','map-figures');
  if(o.atlas){
    guide.querySelector('h3')!.textContent='Galileia no jogo';
    guide.querySelector('#worldmap-intro')!.after(metrics);
  }
  const numbers=o.atlas?regionMeasures(meta.size,o.atlas.network):null;
  function updateFigures(){
    if(!numbers||!o.atlas)return;
    const decimal=new Intl.NumberFormat('pt-BR',{minimumFractionDigits:2,maximumFractionDigits:2});
    const group=element('dl');
    const item=(title:string,value:string)=>{
      const row=element('div');
      row.append(element('dt',undefined,title),element('dd',undefined,value));group.append(row);
    };
    item('Com o lago',decimal.format(numbers.km2)+' km²');
    item('Caminhos',decimal.format(numbers.metres/1000)+' km');
    item('Cidades',tally.format(o.atlas.squares.length));
    item('Portos',tally.format(o.ports?.().length??0));
    item('Casas',tally.format(homes.length));
    const count=o.census?.();
    const data=count&&typeof count==='object'?count:null;
    if(data)item('Personagens',tally.format(data.locals+data.travellers));
    metrics.replaceChildren(group);
    if(count==='pending'||count==='unavailable'){
      const state=element('p','map-census-status',count==='pending'?
        'Carregando moradores e viajantes…':'Os personagens da região não carregaram.');
      state.setAttribute('role','status');metrics.append(state);
    }
    if(data)metrics.append(element('p','map-headcount',tally.format(data.locals)+' moradores e '+
      tally.format(data.travellers)+' viajantes. A simulação perto de você inclui '+
      tally.format(data.active)+' de até '+tally.format(data.limit)+' pessoas.'));
    metrics.append(element('h4',undefined,'Como usar o mapa'));
  }
  const sectionButtons={
    journey:button('Missões','journey'),
    nearby:button('Arredores','nearby'),
    vessels:button('Barcos','vessels'),
    guide:button('Guia','guide'),
  };
  const pages={journey,nearby,vessels:fleet,guide};
  function show(key:Section){
    if(key==='guide')updateFigures();
    for(const k of Object.keys(pages) as Section[]){
      pages[k].hidden=key!==k;
      sectionButtons[k].setAttribute('aria-pressed',String(key===k));
    }
    scroll.scrollTop=0;
  }
  for(const key of Object.keys(pages) as Section[]){
    const b=sectionButtons[key];
    b.onclick=()=>{
      show(key);
      if(key==='vessels')fleetView();
    };
    sections.append(b);scroll.append(pages[key]);
  }
  aside.append(sections,scroll);layout.append(column,aside);dialog.append(header,layout);document.body.append(dialog);

  const story=element('ol','worldmap-missions');
  const entries=o.goals.map((goal,i)=>{
    const title=o.episode.missoes[i]?.objetivo??'Ponto da missão';
    const item=element('li'),b=button(title,'mission-'+i),status=element('span','worldmap-mission-status');
    b.dataset.mapMission=String(i);b.onclick=()=>focus(goal.at,o.atlas?view.size/550:Math.max(4,Math.min(8,view.zoom)));
    b.append(status);item.append(b);story.append(item);
    return {b,status,item,goal};
  });
  const places=element('ul','worldmap-places');
  for(const p of meta.places){
    if(!o.terrain.inside(p.x,p.z))continue;
    const li=element('li'),b=button(p.nome,'place-'+p.id,undefined,'compass');
    b.onclick=()=>focus(p,o.atlas?view.size/730:4);li.append(b);places.append(li);
  }
  journey.append(element('h3',undefined,o.episode.titulo),element('p','worldmap-reference',o.episode.ref_pt),story,
    element('h4',undefined,'Lugares da passagem'),places);

  const ctx=canvas.getContext('2d');
  let base:ReturnType<typeof relief>|undefined;
  let view:MapView={width:1,height:1,size:meta.size,zoom:1,center:{x:0,z:0},village:homes.length>0};
  let opener:HTMLElement|null=null,paused=false,raf=0,keyboard=false;
  let targets:MapTarget[]=[],pin:MapPin|null=null,warningTimer:ReturnType<typeof setTimeout>|undefined;
  const navigation=o.blocked?new RegionalGuide({homes,blocked:o.blocked,heightAt:o.heightAt,gateOpen:o.gateOpen,clearLine:o.clearLine},o.atlas?.network??[]):null;
  const availableVessels=()=>o.visiting?.()?o.vessels?.()??[]:[];
  const availablePiers=()=>o.visiting?.()?o.pierTasks?.()??[]:[];
  const availableTask=()=>o.visiting?.()?o.fishingTask?.()??null:null;
  const fisherFor=(label?:string)=>label?.startsWith('Pescador · ')?
    (dialog.open?fishermen:o.visiting?.()?o.fishermen?.(label):undefined)?.find(f=>f.label===label):undefined;
  const pierFor=(p:(Vec2&{label?:string})|null)=>p&&!diveAt(p)?pierAt(p,dialog.open?piers:availablePiers()):null;
  const waterAt=(p:(Vec2&{label?:string})|null,pier=pierFor(p))=>!p?null:pier?pier.kind==='dock'?pier:null:
    diveAt(p)??fisherFor(p.label)??fishingAt(p,dialog.open?task:availableTask())??vesselAt(p,dialog.open?vessels:availableVessels());
  const isWaterPin=(p:(Vec2&{label?:string})|null)=>!!waterAt(p);
  const isFishingPin=(p:(Vec2&{label?:string})|null,goal=dialog.open?task:availableTask())=>!diveAt(p)&&!!fishingAt(p,goal);
  const isVesselPin=(p:(Vec2&{label?:string})|null)=>!!p&&!diveAt(p)&&!pierFor(p)&&!!vesselAt(p,dialog.open?vessels:availableVessels());
  let checked:MapPin|null=null,water:MapPin|null=null,pier:PierMapTask|null=null,nextDrift=0;
  const isPierPin=(p:(Vec2&{label?:string})|null)=>!!p&&(p===checked?!!pier:!!pierFor(p));
  const allowWalk=()=>!water&&!o.aboard?.()&&!!o.walk&&!o.walkBlock?.()&&!!navigation?.usable;
  function walkingButton(){
    const farEnough=!!pin&&!water&&!!o.atlas&&status.hidden&&distance(o.player().pos,pin)>(pin.label===NEIGHBOUR?.8:2);
    const block=farEnough&&o.walk?o.walkBlock?.():null;
    walk.hidden=!(farEnough&&allowWalk());
    if(pin&&status.hidden){
      const person=fisherFor(pin.label);
      secondary.classList.toggle('map-restriction',!!block);
      secondary.textContent=water===DIVE_PIN?toPlayer(pin)+' · A nado':person?toPlayer(pin)+(person.role==='anil'?' · Contar da âncora':person.role==='ask'?' · Pedir o leme':' · Devolver o leme'):
        pier?.kind==='dock'?toPlayer(pin)+' · Atracar no cais':
        task&&water===task?toPlayer(pin)+(task.stage==='accepted'?' · Recolher o cesto':task.stage==='offered'?' · Encontrar o pescador':' · Devolver o cesto'):
        water?.label===VISIT_BOAT_LABEL?toPlayer(pin)+' · Suba junto ao banco de trás':
        water?toPlayer(pin)+' · A nado · Subir pela lateral':block||routeText(pin);
      highlight.setAttribute('aria-label','Centralizar em '+pin.label+'. '+secondary.textContent);
    }
  }
  let routing=0,fitAwait:MapPin|null=null;
  function showJourney(end:MapPin){
    const frame={...view,width:stage.clientWidth,height:stage.clientHeight},pos=o.player().pos;
    view=water?vesselView(frame,pos,end):itineraryView(frame,pos,end,navigation?.points??[]);
    fitAwait=navigation?.pending?end:null;
    hover.hidden=true;
  }
  function syncRoute(refresh=false){
    let target=dialog.open?pin:o.waypoint?.()??null;
    const now=performance.now();
    // A waypoint keeps its identity until the compass changes. Do not
    // enumerate the fleet every frame for ordinary land destinations.
    const recheck=(pier||water&&water!==DIVE_PIN)&&!dialog.open&&now>=nextDrift;
    if(refresh||target!==checked||recheck){
      const nextPier=pierFor(target),current=waterAt(target,nextPier);
      // Only clear the exact old mark. A different choice, even a point
      // with the same label elsewhere, belongs to the player.
      if(!current&&!nextPier&&(water||pier)&&target&&checked&&target.label===checked.label&&distance(target,checked)<.01){
        o.pin?.(null);target=null;
        if(dialog.open)pin=null;
      }else if(recheck&&target===checked&&target&&current&&distance(target,current)>.25){
        // The basket may be picked up in this same frame. Remember the
        // new position before the quest switches to the return leg.
        target={x:current.x,z:current.z,label:current.label};o.pin?.(target);
      }
      checked=target;water=current;pier=nextPier;
      nextDrift=now+350;
    }
    navigation?.sync(o.player().pos,water||o.aboard?.()?null:target,now);
  }
  function routeFrame(){
    routing=0;
    if(!navigation)return;
    syncRoute();
    if(navigation.advance()&&dialog.open){
      if(pin&&fitAwait===pin)showJourney(pin);
      walkingButton();
      schedule();
    }
    if(navigation.pending)routing=requestAnimationFrame(routeFrame);
  }
  function getPath(refresh=false):Vec2[]{
    syncRoute(refresh);
    if(!routing&&navigation?.pending)routing=requestAnimationFrame(routeFrame);
    return navigation?.points??[];
  }
  const metres=(d:number)=>d>=1000?zoomFormat.format(d*.001)+' km':tally.format(d)+' m';
  const toPlayer=(p:Vec2)=>metres(distance(o.player().pos,p));
  function routeText(p:MapPin){
    if(navigation?.hint)return navigation.hint+' · '+toPlayer(navigation.points.at(-1)??p);
    if(!navigation||navigation.pending||distance(o.player().pos,p)<1.7)return toPlayer(p)+' em linha reta';
    const line=navigation.points;
    if(!line.length)return 'Sem rota local · '+toPlayer(p)+' em linha reta';
    const length=line.reduce((m,q,i)=>i?m+distance(line[i-1],q):m,0);
    return metres(length)+' '+(navigation.gate===null?'a pé':'até a porta');
  }
  const scaleFor=(span:number)=>{
    if(!view.village)return 4;
    const base=view.size/span;
    // In landscape on small phones the canvas may be only 210 px high.
    // Keep the Plan preset detailed enough to target furniture there too.
    if(span!==PLAN_SPAN)return base;
    const min=12.25/projectMap({...view,zoom:1}).pixelsPerMetre;
    return Math.min(maxZoom(view),Math.max(base,min));
  };
  const defaultTab=()=>o.visiting?.()?'nearby':'journey';
  function framePier(stop:PierMapTask|null,keepZoom=false){
    const plan=stop&&pierPlanAt(stop,plans);
    if(!plan)return false;
    const frame={...view,width:stage.clientWidth,height:stage.clientHeight};
    const next=pierView(frame,stop,plan,o.player().pos);
    if(keepZoom&&next.zoom<view.zoom)return false;
    keyboard=false;update(next);
    return true;
  }
  function fleetView(opening=false){
    const p=o.player().pos;
    const nearby=piers.find(stop=>distance(stop,p)<(stop.port?STREET_SPAN:PIER_SPAN)/3);
    const target=pier??water??nearby??vessels[0]??piers[0]??fishermen[0];
    if(!target)return;
    keyboard=false;
    if((water||pier)&&distance(p,target)>STREET_SPAN/3){
      showJourney(target);schedule();return;
    }
    if(framePier(pier??(water?null:nearby??null)))return;
    // On opening at sea keep the current vessel in view, even when every
    // other boat is far away. Tapping Barcos can then reveal the nearest.
    const center=!water&&!pier&&o.aboard?.()&&(opening||distance(p,target)<65)?p:target;
    const close=piers.some(stop=>stop===target)&&distance(p,target)<PIER_SPAN/3;
    update({...view,zoom:scaleFor(close?PIER_SPAN:155),center:{x:center.x,z:center.z}});
  }

  function schedule(){
    if(!dialog.open||raf)return;
    raf=requestAnimationFrame(()=>{raf=0;draw();});
  }
  function draw(){
    if(!ctx||!dialog.open)return;
    const width=stage.clientWidth,height=stage.clientHeight;
    if(width<1||height<1)return;
    const dpr=Math.min(devicePixelRatio||1,2);
    const cols=Math.round(width*dpr),rows=Math.round(height*dpr);
    if(canvas.width!==cols)canvas.width=cols;
    if(canvas.height!==rows)canvas.height=rows;
    view=constrainMap({...view,width,height});
    const {screen,pixelsPerMetre:ppm}=projectMap(view);
    updateBuilding(ppm>=9?floorAt(view.center,homes):undefined);
    ctx.setTransform(cols/width,0,0,rows/height,0,0);
    const bar=mapScaleBar(ppm,Math.min(110,width*.24));
    base??=relief(o.terrain,o.image);
    targets=drawMap(ctx,ink,view,screen,ppm,base,bar,pin,keyboard,getPath());
    const zoomText=zoomFormat.format(view.zoom)+'×';
    if(zoomLabel.value!==zoomText)zoomLabel.value=zoomText;
    less.disabled=view.zoom<=1;more.disabled=view.zoom>=maxZoom(view);
    const active=view.zoom<=MAX_ZOOM?reset:view.zoom<scaleFor(48)?village:plan;
    for(const b of [reset,village,plan])b.setAttribute('aria-pressed',String(active===b));
    canvas.dataset.zoom=String(view.zoom);canvas.dataset.centerX=String(view.center.x);canvas.dataset.centerZ=String(view.center.z);
  }
  function update(next:MapView){
    fitAwait=null;
    view=constrainMap(next);hover.hidden=true;schedule();
  }
  function focus(p:Vec2,zoom:number){
    keyboard=false;
    update({...view,zoom,center:{x:p.x,z:p.z}});
    canvas.focus({preventScroll:true});
  }
  function describeLand(row:HTMLButtonElement,place:MapPin){
    const active=atLand(place),action=active?'Soltar rumo':'Marcar rumo';
    row.setAttribute('aria-pressed',String(active));
    row.setAttribute('aria-label',place.label+'. '+action+'. '+toPlayer(place)+' em linha reta.');
    row.title=action+' · '+place.label;
  }
  function display(warning?:string){
    clearTimeout(warningTimer);
    highlight.hidden=clear.hidden=!pin||!!warning;
    status.hidden=!highlight.hidden;
    status.classList.toggle('map-warning',!!warning);
    const fishing=!!task&&water===task;
    const icon=pier?.kind??(water===DIVE_PIN?'dive':fishing?'basket':fisherFor(pin?.label)?'fisher':water?'vessel':
      terraces.some(t=>atLand(t.pin))?'ladder':'note');
    if(highlight.dataset.icon!==icon){
      highlight.dataset.icon=icon;
      highlight.classList.toggle('map-vessel',icon==='vessel');
      highlight.classList.toggle('map-dive',icon==='dive');
      highlight.classList.toggle('map-pier',!!pier);
      highlight.classList.toggle('map-terrace',icon==='ladder');
      highlight.classList.toggle('map-basket',fishing);
      highlight.classList.toggle('map-fisher',icon==='fisher');
      highlight.querySelector('svg')!.replaceWith(glyph(icon));
    }
    if(task)for(const [row,detail] of fishingRows){
      const action=fishing?'Soltar rumo':'Marcar rumo';
      detail.textContent=action+' · '+toPlayer(task);
      row.setAttribute('aria-pressed',String(fishing));
      row.setAttribute('aria-label',task.objective+'. '+action+'. '+toPlayer(task)+' em linha reta.');
    }
    for(const [row,hint] of diveRows){
      const active=water===DIVE_PIN,action=active?'Soltar rumo':'Marcar rumo';
      row.setAttribute('aria-pressed',String(active));
      hint.textContent=o.diveNote?.()??(active?DIVE_HINT:'Da ponta do primeiro cais, nade 40 m para o sul. Procure o fio de anil.');
      row.setAttribute('aria-label',DIVE_PIN.label+'. '+action+' a nado. '+toPlayer(DIVE_PIN)+' em linha reta.');
    }
    syncFisher?.();
    for(const [row,v] of fleetRows)row.setAttribute('aria-pressed',String(v===water));
    for(const [row,place] of landRows)describeLand(row,place);
    for(const [row,stop] of pierRows){
      const action=pier===stop?'Soltar rumo':'Marcar rumo';
      row.setAttribute('aria-pressed',String(pier===stop));
      const detail=stop.port?stop.vessel:'Primeiro cais de Cafarnaum';
      row.setAttribute('aria-label',stop.label+'. '+(detail?detail+'. ':'')+action+'. '+toPlayer(stop)+' em linha reta.');
      row.title=action+' · '+stop.label;
    }
    walkingButton();
    if(warning){
      status.textContent=warning;
      warningTimer=setTimeout(()=>display(),3000);
    }else if(pin){
      primary.textContent=pin.label;
    }else{
      status.replaceChildren(glyph('note'),element('span',undefined,
        matchMedia('(pointer:coarse)').matches?'Toque no mapa para marcar um destino.':'Clique no mapa para marcar um destino.'));
    }
  }
  function mark(value:MapPin|null,center=false){
    fitAwait=null;
    pin=value?{x:value.x,z:value.z,label:value.label}:null;
    o.pin?.(pin);getPath();display();schedule();
    if(value&&center){
      const p=o.player().pos,d=distance(value,p);
      if((o.atlas||water)&&d>STREET_SPAN/3&&pin){
        showJourney(pin);keyboard=false;canvas.focus({preventScroll:true});
      }else if(framePier(pier))canvas.focus({preventScroll:true});
      else focus(value,scaleFor(pier&&d<PIER_SPAN/3?PIER_SPAN:STREET_SPAN));
    }
    if(!value&&document.activeElement===clear)canvas.focus({preventScroll:true});
  }
  function pick(p:ScreenPoint){
    if(raf)draw();
    const projection=projectMap(view),world=projection.world(p);
    const chosen=mapTargetAt(p,targets);
    if(pin&&((chosen&&chosen.pin.label===pin.label&&distance(chosen.pin,pin)<.01)||(!chosen&&gap(projection.screen(pin),p)<9))){mark(null);return;}
    if(chosen){
      mark(chosen.pin);
      if(water===DIVE_PIN){nearbySearch?.query('mergulho');show('nearby');return;}
      if(water||pier){search?.clear();show(hasBoats()?'vessels':'nearby');return;}
      const house=floorAt(chosen.pin,homes);
      if(house&&projection.pixelsPerMetre>=9){
        nearbySearch?.clear();focus(house.plan,view.zoom);show('nearby');
      }
      return;
    }
    const item=selectGround(world,{
      inside:(x,z)=>o.terrain.inside(x,z,o.movementMargin),
      blocked:o.blocked??((x,z)=>o.terrain.heightAt(x,z)<-.55),
      buildings:o.buildings,homes,stations,ppm:projection.pixelsPerMetre,
    });
    if('reason' in item){
      const lake=vessels.length&&o.terrain.inside(world.x,world.z,o.movementMargin)&&o.terrain.heightAt(world.x,world.z)<-.55;
      display(lake?'Aqui você pode nadar. Para marcar um barco, toque no casco ou abra Barcos.':item.reason);
      return;
    }
    mark(item.pin);
    const home=floorAt(world,homes);
    if(home&&item.pin.label.startsWith('Casa ')){
      nearbySearch?.clear();focus(home.plan,Math.max(view.zoom,scaleFor(PLAN_SPAN)));show('nearby');
    }
  }
  clear.onclick=()=>mark(null);
  highlight.onclick=()=>{
    if(framePier(pier,true))canvas.focus({preventScroll:true});
    else if(pin)focus(pin,Math.max(scaleFor(pier?PIER_SPAN:STREET_SPAN),view.zoom));
  };

  function updateBuilding(home:Dwelling|undefined){
    if(selectedHouse===home)return;
    selectedHouse=home;
    building.replaceChildren();building.hidden=!home;
    if(!home)return;
    const entrance=doorPin(home),open=o.gateOpen?.(home.id);
    building.append(element('h4',undefined,entrance.label+' · Planta'));
    const add=(name:string,icon:string,value:MapPin)=>{
      const b=button('','fixture-'+building.childElementCount,undefined,icon);
      b.dataset.pinLabel=value.label;
      b.append(element('span',undefined,name),element('b',undefined,toPlayer(value)));
      b.onclick=()=>{mark(value);focus(home.plan,view.zoom);};
      building.append(b);
    };
    add(open===undefined?'Entrada':open?'Porta aberta':'Porta fechada','plan',entrance);
    const terrace=terraces.find(t=>t.home===home.id);
    if(terrace)add('Escada do terraço','ladder',terrace.pin);
    const symbols={grain:'grain',water:'jar',mill:'grain',lamp:'sun',mat:'steps',oven:'bread'};
    for(const f of home.fixtures)add(FIXTURE_NAMES[f.kind],symbols[f.kind],fixturePin(home,f));
  }
  // One chooser for all the moving crew. Cycling and searching only
  // preview a location. The middle button alone changes the compass.
  function fisherPanel(lookup:ReturnType<typeof mapSearch>,pos:Vec2,owner?:FisherMark){
    const shortcut=button('Pescadores','fishers','Encontrar pescadores que emprestam o leme');
    const box=element('div','map-lenders'),controls=element('div','map-lender-controls');
    const before=button('‹','fisher-prev','Pescador anterior'),after=button('›','fisher-next','Próximo pescador');
    const row=button('','fisher',undefined,'fisher'),text=element('span'),name=element('b'),action=element('small');
    const position=element('span','map-lender-position'),hint=element('p');
    box.id='worldmap-fishers-list';box.setAttribute('role','group');box.setAttribute('aria-label','Pescadores');
    shortcut.setAttribute('aria-controls',box.id);
    hint.id='worldmap-fisher-help';row.setAttribute('aria-describedby',hint.id);
    text.append(name,action);row.append(text);controls.append(before,row,after);
    box.append(controls,position,hint);lookup.top.append(shortcut);fleet.append(box);
    position.setAttribute('role','status');position.setAttribute('aria-atomic','true');
    let choices=fishermen,index=0;
    function render(){
      const f=choices[index];
      if(!f)return;
      const selected=f.label===pin?.label,verb=selected?'Soltar rumo':'Marcar rumo';
      const range=toPlayer(f),direction=fisherBearing(pos,f);
      const part=choices.length>1?(index+1)+' de '+choices.length+' · ':'';
      before.hidden=after.hidden=choices.length<2;
      name.textContent=f.vessel;action.textContent=verb+' · '+range;
      position.textContent=part+f.label+' · '+direction;
      hint.textContent=f.role==='anil'?'Aproxime-se da popa e escolha Contar da âncora.':
        f.role==='ask'?'Nade até a popa. Use Q ou Trocar ação e escolha Pedir o leme.':
        f.role==='aboard'?'Salte pela lateral. Na água, aproxime-se da popa e escolha Devolver o leme em Trocar ação.':
        'Na popa, escolha Devolver o leme com Q ou Trocar ação. Para Subir, vá à lateral do barco parado.';
      row.setAttribute('aria-pressed',String(selected));
      row.setAttribute('aria-label',part+verb+' até o pescador do '+f.vessel+'. '+range+' em linha reta. '+direction+'.');
      row.title=verb+' · '+f.label;
    }
    const current=()=>choices.findIndex(f=>f.label===pin?.label);
    lookup.add(row,'fishermen',q=>{
      choices=q?fishermen.filter(f=>matchesFleet(q,[f.label,f.vessel,'pescadores barco leme',
        f.role==='anil'?'anil ancora âncora avisar corda':f.role==='ask'?'pedir empréstimo':'devolver emprestado dono'].join(' '))):fishermen;
      const selected=current();index=Math.max(0,selected);
      const visible=!!q||!!owner||selected>=0;
      shortcut.hidden=visible;
      if(visible)render();
      return visible?choices.length:0;
    },box);
    function preview(step:number){
      if(!choices.length)return;
      index=(index+step+choices.length)%choices.length;render();
      const f=choices[index];
      keyboard=false;update({...view,zoom:scaleFor(STREET_SPAN),center:{x:f.x,z:f.z}});
    }
    before.onclick=()=>preview(-1);after.onclick=()=>preview(1);
    shortcut.onclick=()=>{
      lookup.query('leme');preview(0);row.focus({preventScroll:true});
    };
    row.onclick=e=>{
      const f=choices[index];if(!f)return;
      mark(pin?.label===f.label?null:f,true);
      if(!e.detail)(box.hidden?shortcut:row).focus({preventScroll:true});
    };
    return ()=>{
      const selected=current();
      if(!lookup.input.value.trim()){
        box.hidden=!owner&&selected<0;
        shortcut.hidden=!box.hidden;
      }
      if(selected>=0)index=selected;
      if(!box.hidden)render();
    };
  }

  function sidebar(){
    const p=o.player().pos,state=o.state(),free=!!o.visiting?.();
    sectionButtons.journey.hidden=free;
    // Play is paused for the entire consultation, including pinch and pan.
    vessels=[...availableVessels()].sort((a,b)=>distance(p,a)-distance(p,b));
    fishermen=free?[...o.fishermen?.()??[]].sort((a,b)=>distance(p,a)-distance(p,b)):[];
    syncFisher=undefined;
    const owner=fishermen.find(f=>f.role==='return'||f.role==='aboard')??fishermen.find(f=>f.role==='anil');
    const swimmers=owner?vessels.filter(v=>v.label!==owner.vessel):vessels;
    piers=availablePiers();pierRows.clear();
    plans=free?o.pierPlans?.()??[]:[];
    task=availableTask();fishingRows.clear();
    dive=diveStop(free,o.terrain,o.movementMargin);diveRows.clear();diveHelp.hidden=!dive;
    view.village=!!(homes.length||hasBoats()||task||dive);
    sectionButtons.vessels.hidden=!hasBoats();
    fleetHelp.hidden=!hasBoats();
    const shore=episodeShore(free,o.episode.id,meta.points.barco_margem);
    const afloat=swimmers.some(v=>v.label===VISIT_BOAT_LABEL);
    shoreHelp.hidden=!shore||!hasBoats();
    shoreHelp.textContent=shoreHelp.hidden?'':'Busque Zebedeu para marcar a margem do episódio.'+
      (afloat?' A marca do barco a remo acompanha o casco. Nade até a lateral junto ao banco de trás e use Subir.':'');
    const docking=piers.some(stop=>stop.kind==='dock');
    guide.querySelector('.board')!.parentElement!.hidden=!piers.some(stop=>stop.kind==='board');
    guide.querySelector('.dock')!.parentElement!.hidden=!docking;
    guide.querySelector('.vessel')!.parentElement!.hidden=!swimmers.length;
    guide.querySelector('.fisher')!.parentElement!.hidden=!fishermen.length;
    guide.querySelector('.basket')!.parentElement!.hidden=!task;
    guide.querySelector('.bearing')!.parentElement!.hidden=!vessels.length&&!task&&!docking&&!fishermen.length;
    for(const [i,{b,item,status,goal}] of entries.entries()){
      const completed=i<state.completedAt.length;
      const current=!free&&i===state.mission&&state.phase!=='done';
      item.classList.toggle('current',current);item.classList.toggle('completed',completed);
      if(current)b.setAttribute('aria-current','step');else b.removeAttribute('aria-current');
      const text=completed?'Concluída':current?'Missão atual':free?'Campanha':'Próxima etapa';
      status.textContent=text+' · '+toPlayer(goal.at)+' em linha reta';
    }
    selectedHouse=undefined;building.hidden=true;building.replaceChildren();local.replaceChildren(building);
    const fishingRow=(parent:HTMLElement,id:string)=>{
      const goal=task;
      if(!goal)return;
      const box=element('div','map-fishing'),row=button('',id,undefined,'basket');
      const title=element('span',undefined,goal.objective),detail=element('small');
      const hint=element('p',undefined,goal.guidance);
      hint.id=row.id+'-help';row.setAttribute('aria-describedby',hint.id);
      title.append(detail);row.append(title);box.append(row,hint);parent.append(box);
      fishingRows.set(row,detail);
      row.onclick=e=>{
        if(water===goal)mark(null);
        else mark(goal,true);
        if(!e.detail)row.focus({preventScroll:true});
      };
      return {box,row};
    };
    function diveRow(lookup:ReturnType<typeof mapSearch>,parent:HTMLElement){
      if(!dive)return;
      const lake=parent===fleet,id=lake?'dive-lake':'dive';
      const box=element('div','map-dive'),row=button('',id,undefined,'dive');
      const title=element('span',undefined,dive.label),detail=element('small',undefined,'Mergulho · A nado · '+toPlayer(dive));
      const hint=element('p');
      hint.id=row.id+'-help';row.setAttribute('aria-describedby',hint.id);
      title.append(detail);row.append(title);box.append(row,hint);parent.append(box);
      row.onclick=e=>{
        mark(water===DIVE_PIN?null:DIVE_PIN,true);
        if(!e.detail)row.focus({preventScroll:true});
      };
      diveRows.set(row,hint);
      // The regular list lives under Arredores. Barcos also finds the
      // landmark by name without mixing it into boarding instructions.
      lookup.add(row,'dive',lake?q=>Number(!!q&&matchesPlace(q,DIVE_TERMS)):
        DIVE_TERMS+' nado nadar Cafarnaum',box);
    }
    landRows.clear();
    function landRow(place:MapPin,id:string,icon:string,parent:HTMLElement=fleet,note?:string){
      const row=button('',id,undefined,icon),title=element('span',undefined,place.label);
      if(note){
        const detail=element('small',undefined,note);
        detail.id=row.id+'-detail';title.append(detail);row.setAttribute('aria-describedby',detail.id);
      }
      row.append(title,element('b',undefined,toPlayer(place)));
      row.onclick=e=>{
        mark(atLand(place)?null:place,true);
        if(!e.detail)row.focus({preventScroll:true});
      };
      landRows.set(row,place);parent.append(row);return row;
    }
    terraces=terraceStops(o.ladders,p,{inside:(x,z)=>o.terrain.inside(x,z,o.movementMargin),
      blocked:o.blocked,heightAt:o.heightAt});
    terraceHelp.hidden=!terraces.length;
    nearby.replaceChildren();nearby.classList.remove('map-filtered');
    nearbySearch=terraces.length||dive||homes.length?mapSearch(nearby,scroll,true):undefined;
    if(nearbySearch&&homes.length){
      const lookup=nearbySearch;
      lookup.input.setAttribute('aria-label','Buscar casa pelo número, objeto, lugar, serviço, terraço ou mergulho');
      lookup.input.placeholder='Casa, lugar…';
      // Reuse a single accessible result. Typing never moves the compass
      // or creates buttons for all the homes on the other side of the lake.
      const row=button('','home-result',undefined,'plan'),title=element('span'),direct=element('b');
      row.append(title,direct);nearby.append(row);
      let current:ReturnType<typeof homeStop>;
      lookup.add(row,'homes',q=>{
        current=homeStop(q,homes,p);
        if(!current)return 0;
        const {pin:place,nearest,kind}=current;
        const detail=(kind?'Ver na planta':'Entrada e planta')+(nearest?' · mais perto':'');
        title.replaceChildren(place.label,element('small',undefined,detail));
        direct.textContent=toPlayer(place);
        row.setAttribute('aria-label',place.label+'. '+detail+'. '+direct.textContent+' em linha reta.');
        return 1;
      });
      row.onclick=e=>{
        if(!current)return;
        const {home,pin:place}=current;
        mark(place);lookup.clear();focus(home.plan,scaleFor(PLAN_SPAN));
        updateBuilding(home);
        const selected=Array.from(building.querySelectorAll('button')).find(b=>b.dataset.pinLabel===place.label);
        if(!e.detail)selected?.focus({preventScroll:true});
        building.scrollIntoView({block:'start',behavior:'instant'});
      };
    }
    if(nearbySearch&&dive)diveRow(nearbySearch,nearby);
    if(nearbySearch&&terraces.length){
      const lookup=nearbySearch,shortcut=button('Terraços','terraces','Buscar terraços com escada');
      shortcut.onclick=()=>lookup.query('terraços');
      lookup.top.append(shortcut);
      const regional=terraces.length>16;
      const tip=!regional&&terraces.some(t=>t.pair)?' Busque “salto” para ver as duplas.':'';
      const hint=element('p','map-terrace-hint','A rota termina ao pé da escada.'+tip);
      lookup.group('terraces',hint);
      if(regional){
        const pane=terraceBrowser(terraces,{
          matches:matchesPlace,query:lookup.query,
          mount(stop,parent){
            const row=landRow(stop.pin,'terrace-'+(stop.home+1),'ladder',parent,stop.note);
            describeLand(row,stop.pin);
            return row;
          },
          drop:row=>landRows.delete(row),
        });
        lookup.page('terraces',{...pane,filter(q){
          const n=pane.filter(q);
          hint.textContent=(n===1?'1 acesso':n+' acessos')+' · Rota até a escada';
          return n;
        }});
      }else for(const stop of terraces){
        const row=landRow(stop.pin,'terrace-'+(stop.home+1),'ladder',nearby,stop.note);
        lookup.add(row,'terraces',stop.terms);
      }
    }
    nearby.append(local);
    let section='';
    function heading(name:string){
      section=name;
      const title=element('h4',undefined,name);
      local.append(title);nearbySearch?.track(name,title);
    }
    const here=fishingRow(local,'fishing');
    if(here&&task)nearbySearch?.add(here.row,'fishing',task.objective+' '+task.label,here.box);
    const add=(anchor:MapPin,icon:string,note?:string)=>{
      const b=button('','poi-'+local.childElementCount,undefined,icon);
      const pair=element('span',undefined,anchor.label);if(note)pair.append(element('small',undefined,note));
      const direct=element('b',undefined,toPlayer(anchor));
      if(distance(p,anchor)>100||note)direct.append(' ',element('small',undefined,'em linha reta'));
      b.append(pair,direct);b.onclick=()=>mark(anchor,true);
      nearbySearch?.add(b,section,[anchor.label,section,note,icon==='bread'?'padaria':''].join(' '));
      local.append(b);return b;
    };
    const trip=o.expedition?.();
    if(trip){
      heading(trip.title);
      add(trip.pin,'compass',trip.objective);
    }
    const delivery=o.delivery?.();
    if(delivery){
      heading('Jarro em trânsito');add(stationPin(delivery,true),'jar',delivery.district);
    }
    if(o.atlas){
      heading('Praças da Galileia');
      for(const square of o.atlas.squares)add(square,'map');
    }
    const ports=free?o.ports?.()??[]:[];
    let firstPort:HTMLButtonElement|undefined;
    if(ports.length){
      heading('Portos do lago');
      for(const port of ports){
        const row=add(port,'helm');
        firstPort??=row;
      }
    }
    const activityPins=o.activities?.()??[];
    fleetRows.clear();fleet.replaceChildren();search=undefined;
    if(hasBoats()){
      const lookup=mapSearch(fleet,scroll);search=lookup;
      if(dive){
        lookup.input.setAttribute('aria-label','Buscar barco, pescador, porto, canal, margem ou mergulho');
        diveRow(lookup,fleet);
      }
      if(fishermen.length)syncFisher=fisherPanel(lookup,p,owner);
      if(firstPort){
        const list=button('Portos','ports','Ver portos do lago','helm');
        list.onclick=()=>{
          nearbySearch?.clear();show('nearby');firstPort!.focus({preventScroll:true});
          firstPort!.scrollIntoView({block:'center'});
        };
        lookup.top.append(list);
      }
      if(piers.length){
        const hint=element('p',undefined,docking?
          'Na entrada do canal, solte o direcional e use Atracar no cais.':
          o.aboard?.()?'Desembarque e vá a pé até a marca.':'Vá a pé até a marca e use Embarcar.');
        hint.id='worldmap-pier-help';
        lookup.group('piers',element('h4',undefined,docking?'Porto de origem':'Embarque pelo cais'),hint);
        for(const stop of [...piers].sort((a,b)=>distance(p,a)-distance(p,b))){
          const row=button('','pier-'+stop.id,undefined,stop.kind);
          row.className='map-pier';row.setAttribute('aria-describedby',hint.id);
          const name=element('span',undefined,stop.label);
          const detail=stop.port?stop.vessel:'Cafarnaum · 1º cais';
          if(detail)name.append(element('small',undefined,detail));
          row.append(name,element('b',undefined,toPlayer(stop)));
          row.onclick=e=>{
            mark(pier===stop?null:stop,true);
            if(!e.detail)row.focus({preventScroll:true});
          };
          pierRows.set(row,stop);fleet.append(row);
          lookup.add(row,'piers',[stop.label,stop.vessel,'Porto de',stop.port??'Cafarnaum',
            stop.kind==='board'?'cais embarcar a pé':'origem atracar no cais'].join(' '));
        }
      }
      const fishing=fishingRow(fleet,'fishing-lake');
      if(fishing&&task)lookup.add(fishing.row,'fishing',task.objective+' '+task.label,fishing.box);
      if(swimmers.length)lookup.group('swim',element('h4',undefined,'Acesso a nado'),
        element('p',undefined,'Nade até a lateral e use Subir. O tracejado indica a direção. Sem viagem automática.'));
      swimmers.forEach((v,i)=>{
        const row=button('','vessel-'+i,undefined,'vessel');
        const name=element('span',undefined,v.label);
        if(v.label===VISIT_BOAT_LABEL)name.append(element('small','map-boarding-side','A nado · Suba pela lateral.'));
        row.append(name,element('b',undefined,toPlayer(v)));
        row.onclick=e=>{
          mark(v,true);
          if(!e.detail)row.focus({preventScroll:true});
        };
        row.title=v.label+' · '+toPlayer(v)+' em linha reta';
        fleetRows.set(row,v);fleet.append(row);
        lookup.add(row,'swim',v.label+' nadar a nado');
      });
      // Include the original fishing boat and the existing port entrances
      // in search without duplicating the normal list under Arredores.
      const skiff=activityPins.find(a=>a.label==='Barco de pesca');
      const places=skiff?[skiff,...ports]:ports;
      if(places.length)lookup.group('ports',element('h4',undefined,'Portos e acessos'));
      places.forEach((place,i)=>lookup.add(landRow(place,'port-result-'+i,'helm'),'ports',place.label));
      if(shore){
        lookup.group('shore',element('h4',undefined,'Local do episódio'));
        lookup.add(landRow(shore,'episode-shore','steps'),'shore',shore.label+' local do episódio a pé');
      }
      lookup.clear();
    }
    const activities=nearestByKind(activityPins.map(a=>({...a,kind:a.label})),p);
    if(activities.length){
      heading('Atividades');
      for(const a of activities)add(a,'steps');
    }
    const helper=o.neighbour?.();
    if(helper){
      heading('Guia do bairro');
      add(helper,'water',helper.note);
    }
    const mounts=o.ridingPins?.()??[];
    if(mounts.length){
      heading('Montaria');
      for(const pin of mounts)add(pin,'compass',pin.note);
    }
    const animals=nearestByKind((o.animals?.()??[]).filter(a=>a.kind!=='fish'&&
      !(a.kind==='donkey'&&mounts.some(m=>m.label==='Montar jumento'))),p);
    if(animals.length){
      heading('Animais por perto');
      for(const a of animals)add(animalPin(a),'compass');
    }
    if(stations.length){
      heading('Serviços mais próximos');
      const symbols={well:'water',seat:'sun',potter:'jar',fish:'helm',bakery:'bread',grains:'grain',fruit:'fruit'};
      for(const s of nearestByKind(stations,p))add(stationPin(s),symbols[s.kind],s.district);
      heading('Praças e feiras');
      for(const yard of yards){
        const stall=stations.find(s=>s.district===yard.name&&s.kind==='well')??stations.find(s=>s.district===yard.name);
        if(stall)add({...stall.approach,label:yard.name},'map');
      }
    }
    nearbySearch?.clear();
    local.append(element('p','map-hint',(nearbySearch&&homes.length?'Busque “Casa 43” para ver a planta ou “forno” para achar o mais próximo. ':'')+'Toque em um lugar para marcar no mapa. As distâncias são em linha reta. Os animais podem se mover ao retomar a partida.'));
  }

  const pointers=new Map<number,ScreenPoint>();
  let tapped:ScreenPoint|null=null;
  function stopGesture(){
    pointers.clear();tapped=null;canvas.classList.remove('dragging');hover.hidden=true;
  }
  const anotherOverlay=()=>Array.from(document.querySelectorAll<HTMLElement>('dialog[open], [role="dialog"]:not([hidden]), [role="menu"]:not([hidden])'))
    .some(el=>el!==dialog&&el.getClientRects().length>0);
  function open(local=false,at?:Vec2){
    if(dialog.open||!ctx||!o.canOpen()||anotherOverlay())return;
    opener=document.activeElement instanceof HTMLElement?document.activeElement:o.button;
    document.exitPointerLock?.();dialog.showModal();paused=true;o.onOpenChange(true);
    pin=o.waypoint?.()??null;keyboard=false;
    sidebar();getPath(true);
    if(water&&pin&&distance(water,pin)>.05)mark(water);
    else display();
    const lake=!!(water||pier||!pin&&!at&&(hasBoats()&&o.aboard?.()||fishermen.some(f=>f.role!=='ask')));
    show(lake&&water!==DIVE_PIN&&hasBoats()?'vessels':local||view.zoom>MAX_ZOOM?'nearby':defaultTab());
    fitAwait=null;
    if((o.atlas||water)&&pin&&(at||!local)&&distance(pin,o.player().pos)>STREET_SPAN/3){
      showJourney(pin);
    }else if(lake)fleetView(true);
    else if(local){
      const p=at??o.player().pos;
      view={...view,zoom:scaleFor(STREET_SPAN),center:{x:p.x,z:p.z}};
    }
    h.focus({preventScroll:true});draw();
  }
  function resume(){
    if(!paused||dialog.open)return;
    paused=false;fitAwait=null;stopGesture();clearTimeout(warningTimer);o.onOpenChange(false);
    if(opener?.isConnected)opener.focus({preventScroll:true});
  }
  const close=()=>{dialog.close();resume();};
  back.onclick=close;
  walk.onclick=()=>{
    const points=getPath();
    if(pin&&allowWalk()&&o.walk?.(points))close();
    else display('Não foi possível seguir esta rota a pé.');
  };
  dialog.addEventListener('cancel',e=>{e.preventDefault();close();});
  dialog.addEventListener('close',resume);
  o.button.addEventListener('click',()=>open());o.button.setAttribute('aria-haspopup','dialog');o.button.setAttribute('aria-controls',dialog.id);

  function zoom(factor:number,at?:ScreenPoint){update(zoomMap(view,view.zoom*factor,at));}
  function region(){focus({x:0,z:0},1);show(defaultTab());}
  reset.onclick=region;more.onclick=()=>zoom(1.5);less.onclick=()=>zoom(1/1.5);
  const onLake=()=>hasBoats()&&o.aboard?.();
  village.onclick=()=>{focus(o.player().pos,scaleFor(STREET_SPAN));show(onLake()?'vessels':'nearby');};
  plan.onclick=()=>{
    nearbySearch?.clear();
    focus(pin??(view.zoom>MAX_ZOOM?view.center:o.player().pos),scaleFor(PLAN_SPAN));show('nearby');
  };
  locate.onclick=()=>focus(o.player().pos,Math.max(onLake()?scaleFor(155):o.atlas?view.size/640:4,view.zoom));
  const point=(e:MouseEvent)=>{
    const r=canvas.getBoundingClientRect();return {x:e.clientX-r.left,y:e.clientY-r.top};
  };
  canvas.addEventListener('wheel',e=>{
    e.preventDefault();keyboard=false;zoom(e.deltaY<0?1.2:1/1.2,point(e));
  },{passive:false});
  canvas.addEventListener('pointerdown',e=>{
    if(e.button!==0||pointers.size>=2)return;
    fitAwait=null;
    canvas.focus({preventScroll:true});keyboard=false;hover.hidden=true;
    const start=point(e);
    tapped=pointers.size?null:start;
    pointers.set(e.pointerId,start);canvas.setPointerCapture(e.pointerId);canvas.classList.add('dragging');schedule();
  });
  canvas.addEventListener('pointermove',e=>{
    const position=point(e),last=pointers.get(e.pointerId);
    if(!last){
      if(e.pointerType!=='mouse'||pointers.size)return;
      const target=mapTargetAt(position,targets);
      hover.hidden=!target;
      if(target){
        hover.textContent=target.pin.label;
        hover.style.left=clamp(position.x+14,4,view.width-hover.offsetWidth-4)+'px';
        hover.style.top=clamp(position.y-24,4,view.height-hover.offsetHeight-4)+'px';
      }
      return;
    }
    if(tapped&&gap(position,tapped)<=6)return;
    tapped=null;
    pointers.set(e.pointerId,position);
    const second=[...pointers].find(([id])=>id!==e.pointerId)?.[1];
    const from=second?centre(last,second):last,to=second?centre(position,second):position;
    if(second&&gap(last,second)>1&&gap(position,second)>1){
      view=zoomMap(view,view.zoom*gap(position,second)/gap(last,second),from);
    }
    const ppm=projectMap(view).pixelsPerMetre;
    update({...view,center:{x:view.center.x+(from.x-to.x)/ppm,z:view.center.z+(from.y-to.y)/ppm}});
  });
  function finish(e:PointerEvent){
    if(!pointers.delete(e.pointerId))return;
    if(e.type==='pointerup'&&tapped&&gap(point(e),tapped)<=6)pick(point(e));
    tapped=null;
    if(!pointers.size)stopGesture();
  }
  canvas.addEventListener('pointerup',finish);
  canvas.addEventListener('pointercancel',finish);
  canvas.addEventListener('lostpointercapture',finish);
  canvas.addEventListener('pointerleave',()=>{hover.hidden=true;});
  canvas.addEventListener('keydown',e=>{
    if(e.ctrlKey||e.metaKey||e.altKey)return;
    const metres=(e.shiftKey?8:64)/projectMap(view).pixelsPerMetre;
    const directions:Record<string,Vec2>={ArrowLeft:{x:-metres,z:0},ArrowRight:{x:metres,z:0},ArrowUp:{x:0,z:-metres},ArrowDown:{x:0,z:metres}};
    const d=directions[e.key];
    if(d){e.preventDefault();keyboard=true;update({...view,center:{x:view.center.x+d.x,z:view.center.z+d.z}});}
    else if(e.key==='+'||e.key==='='){e.preventDefault();zoom(1.5);}
    else if(e.key==='-'){e.preventDefault();zoom(1/1.5);}
    else if(e.key==='Home'){e.preventDefault();region();}
    else if(e.key==='Enter'&&!e.repeat){e.preventDefault();pick({x:view.width/2,y:view.height/2});}
  });
  addEventListener('keydown',e=>{
    if(e.repeat||e.ctrlKey||e.metaKey||e.altKey||e.target instanceof Element&&e.target.closest('input,textarea,select,[contenteditable]'))return;
    if(dialog.open&&e.key==='/'){
      const lookup=(!nearby.hidden&&nearbySearch)||search||nearbySearch;
      if(!lookup)return;
      e.preventDefault();show(lookup===nearbySearch?'nearby':'vessels');lookup.input.focus();lookup.input.select();return;
    }
    if(dialog.open&&e.key==='Delete'){e.preventDefault();mark(null);}
    if(e.code!=='KeyM')return;
    if(dialog.open){e.preventDefault();close();}
    else if(o.canOpen()&&!anotherOverlay()){e.preventDefault();open();}
  });
  new ResizeObserver(schedule).observe(stage);
  const pan=(x:number,y:number)=>{
    if(!dialog.open)return;
    const scale=projectMap(view).pixelsPerMetre;
    keyboard=true;canvas.focus({preventScroll:true});
    if(!x&&!y){schedule();return;}
    update({...view,center:{x:view.center.x+x/scale,z:view.center.z+y/scale}});
  };
  const selectCentre=()=>{if(dialog.open)pick({x:view.width/2,y:view.height/2});};
  const refreshCensus=()=>{if(dialog.open&&!guide.hidden)updateFigures();};
  return {isOpen:()=>dialog.open,refreshCensus,getPath,routeGate:()=>navigation?.gate??null,isVesselPin,isWaterPin,isFishingPin,isPierPin,getHint:()=>{getPath();return navigation?.hint??null;},
    openLocal:(center?:Vec2)=>open(true,center),pan,selectCentre};
}
