import type {FishingMapTask,MapOptions,MapView,PierMapTask} from './worldmap.ts';
import type {Vec2} from './missions.ts';
import {journeyRoute} from './journey.ts';
import {districtStreets,yards} from './districts.ts';
import {PIER_SITES} from './harbor-pier.ts';
import {BOATS,hull} from './harbor-fleet.ts';
import {mooring,pierPoint,PIER_END,PIER_WIDTH,type Port} from './lake-voyage-ports.ts';
import {buildingPoint} from './world-layout.ts';
import {animalPin,distance,drawVillage,fixturePin,stationPin,type MapPin,type Screen,type ScreenPoint} from './cartography.ts';
import type {relief} from './cartography-terrain.ts';

export type MapTarget={point:ScreenPoint;pin:MapPin;radius:number};
/** The same silhouette identifies a boat in the list, key and map. */
export const hullGlyph='M-7 .5H7L4 4H-4Z M-1 .5V-7L5 -2H-1 M-6 6Q-4 7.2 -2 6Q0 7.2 2 6Q4 7.2 6 6';
export const basketGlyph='M-7 -1H7L5 6H-5Z M-4 -1C-4 -9 4 -9 4 -1 M-2 1L-1.5 4 M2 1L1.5 4 M-6 2.5H6';
export const fisherGlyph='M-4 -4A2.5 2.5 0 1 1 1 -4A2.5 2.5 0 1 1 -4 -4 M-6 3Q-5 -2 -1 0L3 2 M2 5L7 -6 M-7 6Q-5 4 -3 6T1 6T6 6';
export const boardGlyph='M-7 3H7 M-5 3V7 M5 3V7 M-5 -2H5 M1 -6L5 -2L1 2';
export const dockGlyph='M-2 -5A2 2 0 1 1 2 -5A2 2 0 1 1 -2 -5 M0 -3V7 M-3 -1H3 M-7 1Q-6 6 0 7Q6 6 7 1 M-7 1L-4 2 M7 1L4 2';
export function pierAt(pin:(Vec2&{label?:string})|null,piers:readonly PierMapTask[]){
  // The compass persists a plain point and a label. Never turn another
  // mark with the same name elsewhere on the lake into a channel.
  return pin?.label?piers.find(p=>p.label===pin.label&&distance(pin,p)<.1)??null:null;
}
export function pierPlanAt(stop:PierMapTask,plans:readonly Port[]){
  return stop.port?plans.find(p=>p.site.label==='Porto de '+stop.port):undefined;
}
export function fishingAt(pin:(Vec2&{label?:string})|null,task:FishingMapTask|null){
  if(!task||task.label!==pin?.label)return null;
  // The basket can travel between opposite ends of its 11 m mooring.
  // A different pin called Pescador elsewhere must stay a normal waypoint.
  return distance(pin,task)<=(task.stage==='accepted'?22.1:.5)?task:null;
}
export function vesselAt(pin:(Vec2&{label?:string})|null,boats:readonly MapPin[]){
  // Boat names are unique game identifiers. The position saved with a
  // mark can be stale after drift or when reloading a local visit.
  return pin?.label?boats.find(v=>v.label===pin.label)??null:null;
}
type Rect={x:number;y:number;w:number;h:number};
type Ink=CanvasRenderingContext2D;
const tau=2*Math.PI;
const sand='#fff0cb',dark='#122e2c',vermillion='#92371f';
const circle=(ctx:Ink,x:number,y:number,r:number,fill:string,stroke='',weight=1)=>{
  ctx.beginPath();ctx.arc(x,y,r,0,tau);ctx.fillStyle=fill;ctx.fill();
  if(stroke){ctx.strokeStyle=stroke;ctx.lineWidth=weight;ctx.stroke();}
};

/** The terrain ends at the beach. Draw the actual decks under the paths
 * and only show a tied hull if its boarding point is still available. */
function landings(ctx:Ink,screen:Screen,ppm:number,piers:readonly PierMapTask[],plans:readonly Port[]){
  ctx.save();
  function deck(at:Vec2,width:number,height:number,stone:number,rotation=0){
    const start=screen(at),x=-width/2,y=0;
    ctx.save();ctx.translate(start.x,start.y);ctx.rotate(rotation);
    ctx.fillStyle='#af794c';ctx.fillRect(x,y,width,height);
    ctx.fillStyle='#d1af80';ctx.fillRect(x,y,width,stone);
    if(ppm>=4){
      ctx.beginPath();
      for(let j=stone;j<height;j+=Math.max(4,ppm*.42)){
        ctx.moveTo(x,y+j);ctx.lineTo(x+width,y+j);
      }
      ctx.strokeStyle='#5135277c';ctx.lineWidth=.9;ctx.stroke();
    }
    ctx.strokeStyle='#543526';ctx.lineWidth=1.6;ctx.strokeRect(x,y,width,height);
    ctx.strokeStyle='#f8dda3';ctx.lineWidth=.75;ctx.strokeRect(x,y,width,height);
    ctx.restore();
  }
  for(const site of PIER_SITES)deck(site,2*site.half*ppm,site.length*ppm,site.masonry*ppm);
  for(const port of plans)deck(port.site,PIER_WIDTH*ppm,(port.length+PIER_END)*ppm,0,
    Math.atan2(port.forward.z,port.forward.x)-Math.PI/2);
  for(const stop of piers){
    const port=pierPlanAt(stop,plans);
    if(!port&&ppm<3)continue;
    const boat=port?mooring(port):BOATS[stop.id];
    if(stop.kind!=='board'||!boat)continue;
    const at=screen(boat);
    ctx.save();ctx.translate(at.x,at.y);ctx.rotate(-boat.rot);
    ctx.beginPath();
    for(const side of [-1,1])for(let j=0;j<=12;j++){
      const [x,,z]=hull((j/6-1)*side,1,side);
      ctx.lineTo(x*boat.scale*ppm,z*boat.scale*ppm);
    }
    ctx.closePath();ctx.fillStyle='#604233';ctx.fill();
    ctx.strokeStyle='#f5d99b';ctx.lineWidth=1;ctx.stroke();ctx.restore();
  }
  ctx.restore();
}

function compass(ctx:Ink,x:number,y:number){
  ctx.save();ctx.translate(x,y);
  circle(ctx,0,0,22.5,'#0d2524cc','#f8e2baad',1);
  circle(ctx,0,0,19,'#0a191800','#e5bb7d7a',.6);
  ctx.strokeStyle='#f7d497';ctx.lineWidth=.8;
  for(let i=0;i<16;i++){
    ctx.beginPath();ctx.moveTo(0,i%4===0?14:17);ctx.lineTo(0,19);ctx.stroke();ctx.rotate(tau/16);
  }
  ctx.beginPath();ctx.moveTo(0,-4);ctx.lineTo(5,10);ctx.lineTo(0,7);ctx.lineTo(-5,10);ctx.closePath();
  ctx.fillStyle=sand;ctx.fill();
  ctx.fillStyle='#dfb478';ctx.beginPath();ctx.moveTo(0,-4);ctx.lineTo(0,7);ctx.lineTo(5,10);ctx.closePath();ctx.fill();
  ctx.fillStyle=sand;ctx.font='600 11px "Space Grotesk",sans-serif';ctx.textAlign='center';ctx.fillText('N',0,-7);
  ctx.restore();
}

function locator(ctx:Ink,p:ScreenPoint,angle:number){
  ctx.save();ctx.translate(p.x,p.y);ctx.rotate(angle);
  const shine=ctx.createRadialGradient(0,0,10,0,0,37);
  shine.addColorStop(0,'#fff4cea3');shine.addColorStop(1,'#fff7ce00');
  ctx.fillStyle=shine;ctx.beginPath();ctx.moveTo(0,0);ctx.arc(0,0,37,-2.1,-1.04);ctx.closePath();ctx.fill();
  circle(ctx,0,0,12,'#123b3c',sand,1.65);
  ctx.beginPath();ctx.moveTo(0,-9);ctx.lineTo(6.2,6.3);ctx.lineTo(0,3.7);ctx.lineTo(-6.2,6.3);ctx.closePath();
  ctx.fillStyle=sand;ctx.fill();ctx.restore();
}

// Original monoline marks, sized in screen pixels so text and icons remain
// legible while the scale changes by two orders of magnitude.
const badges:Record<string,string>={
  vessel:hullGlyph,
  basket:basketGlyph,
  fisher:fisherGlyph,
  board:boardGlyph,
  dock:dockGlyph,
  well:'M0 -7 C-2 -4 -5 -1 -5 2 A5 5 0 0 0 5 2 Q5 0 0 -7Z M-2 2 Q-2 4 0 4',
  grains:'M-4 7 L2 -3 M2 -3 Q0 -6 4 -7 Q5 -4 2 -3 M-2 4 Q-7 3 -6 -1 Q-2 0 -2 4 M0 0 Q-4 -1 -3 -5 Q1 -3 0 0 M1 1 Q1 -2 6 -2 Q5 2 1 1 M-1 5 Q1 1 5 3 Q3 7 -1 5',
  potter:'M-3 -6 L3 -6 L2 -3 Q8 -1 3 6 H-3 Q-8 -1 -2 -3 Z M-4 0 H4 M-4 2 H4',
  bakery:'M-7 2 Q-6 -5 0 -5 Q6 -5 7 2 Q7 5 4 5 H-4 Q-7 5 -7 2Z M-4 -3 L-2 0 M-1 -4 L1 -1 M2 -4 L4 -1',
  fruit:'M0 -4 Q-9 1 -5 5 Q-1 8 0 6 Q1 8 5 5 Q9 1 0 -4Z M0 -3 Q-1 -8 6 -6 Q5 -3 0 -3Z',
  fish:'M-7 -4 L-7 4 Q2 -5 7 0 Q2 6 -7 -4Z M3 -1 V0',
  seat:'M-6 0 H6 V3 H-6Z M-4 3 V6 M4 3 V6 M-5 0 V-5 H5 V0',
  animal:'M-4 4 Q-4 2 0 -1 Q4 2 4 4 Q4 7 0 6 Q-4 7 -4 4Z M-6 -2 A1 1 0 1 0 -6 -1.9 M6 -2 A1 1 0 1 0 6 -1.9 M-2 -5 A1 1 0 1 0 -2 -4.9 M2 -5 A1 1 0 1 0 2 -4.9',
  activity:'M0 -7 L2 -2 L7 0 L2 2 L0 7 L-2 2 L-7 0 L-2 -2Z',
  delivery:'M-6 -3 L0 -6 L6 -3 V4 L0 7 L-6 4Z M-6 -3 L0 0 L6 -3 M0 0 V7',
};
const paths=new Map<string,Path2D>();
const lakeColors={
  fisher:['#22451e','#c9f9a3'],
  board:['#47316a','#e4ccff'],dock:['#47316a','#e4ccff'],
  basket:['#693911','#ffdb82'],vessel:['#0b3549','#8cf8e9'],
};
function badge(ctx:Ink,p:ScreenPoint,k:string,selected=false){
  ctx.save();ctx.translate(p.x,p.y);
  const fill=k==='well'?'#15656c':k==='animal'?'#456443':k==='activity'?'#4f3e6c':k==='delivery'?vermillion:'#773d28';
  if(k==='vessel'||k==='basket'||k==='board'||k==='dock'||k==='fisher'){
    if(selected)circle(ctx,0,0,14,vermillion,sand,1.5);
    const [base,edge]=lakeColors[k];
    circle(ctx,0,0,selected?10.5:12.4,base,selected?sand:edge,1.7);
  }else circle(ctx,0,0,11,fill,sand,1.3);
  if(!paths.has(k))paths.set(k,new Path2D(badges[k]));
  ctx.lineWidth=1.32;ctx.strokeStyle=sand;ctx.lineCap='round';ctx.lineJoin='round';ctx.stroke(paths.get(k)!);ctx.restore();
}

/** North-up measured map. No projection is stored on the player or on any
 * mission. Return the exact marker positions drawn for direct hit testing. */
export function drawMap(ctx:Ink,o:MapOptions,view:MapView,screen:Screen,ppm:number,
  paint:ReturnType<typeof relief>,bar:{metres:number;pixels:number},pinned:MapPin|null,keyboard:boolean,route:Vec2[]){
  const {width,height}=view,meta=o.terrain.meta,size=view.size,player=o.player(),state=o.state();
  const local=!!view.village&&view.zoom>8,homes=o.homes??[],stations=o.stations??[],free=!!o.visiting?.();
  const vessels=free?o.vessels?.()??[]:[];
  const fishermen=free?o.fishermen?.()??[]:[];
  const owner=fishermen.find(f=>f.role!=='ask'),selectedFisher=fishermen.find(f=>f.label===pinned?.label);
  const piers=free?o.pierTasks?.()??[]:[];
  const selectedPier=pierAt(pinned,piers),selectedBoat=selectedPier?null:vesselAt(pinned,vessels);
  const task=free?o.fishingTask?.()??null:null;
  const selectedTask=fishingAt(pinned,task),water=selectedPier?.kind==='dock'?selectedPier:selectedBoat??selectedTask??selectedFisher;
  const nw=screen({x:-size/2,z:-size/2}),side=ppm*size;
  const targets:MapTarget[]=[];
  const format=new Intl.NumberFormat('pt-BR',{maximumFractionDigits:1});
  const reserve:Rect[]=[{x:0,y:0,w:91,h:51},{x:width-73,y:0,w:73,h:77},{x:0,y:height-171,w:65,h:171},{x:width-144,y:height-61,w:144,h:61}];
  const visible=(p:ScreenPoint,margin=0)=>p.x>=margin&&p.y>=margin&&p.x<=width-margin&&p.y<=height-margin;
  const plans=free&&ppm>=1?o.pierPlans?.().filter(p=>visible(screen(p.site),-(p.length+14)*ppm))??[]:[];
  const available=(r:Rect)=>r.x>5&&r.y>5&&r.x+r.w<width-5&&r.y+r.h<height-5&&
    !reserve.some(q=>r.x<q.x+q.w+2&&r.x+r.w+2>q.x&&r.y<q.y+q.h+2&&r.y+r.h+2>q.y);
  const near=(p:ScreenPoint,r:number)=>({x:p.x-r,y:p.y-r,w:2*r,h:2*r});
  function caption(text:string,p:ScreenPoint,style:'name'|'pin'|'note'='note',gap=16){
    ctx.save();ctx.textAlign='center';ctx.textBaseline='middle';
    ctx.font=style==='name'?'400 18px Marcellus,serif':'600 12px "Space Grotesk",sans-serif';
    const w=ctx.measureText(text).width+16,h=style==='name'?27:22;
    for(const [x,y] of [[p.x-w/2,p.y-gap-h],[p.x+gap,p.y-h/2],[p.x-gap-w,p.y-h/2],[p.x-w/2,p.y+gap]]){
      const box={x,y,w,h};
      if(!available(box))continue;
      reserve.push(box);
      ctx.beginPath();ctx.roundRect(x,y,w,h,4);ctx.fillStyle=style==='pin'?vermillion:style==='name'?'#11312eec':'#fff1cfeb';ctx.fill();
      ctx.fillStyle=style==='note'?dark:sand;ctx.fillText(text,x+w/2,y+h/2+.4);break;
    }
    ctx.restore();
  }
  const path=(a:Vec2[],color:string,weight:number)=>{
    if(a.length<2)return;
    ctx.beginPath();
    for(const [i,v] of a.entries()){const q=screen(v);if(i)ctx.lineTo(q.x,q.y);else ctx.moveTo(q.x,q.y);}
    ctx.strokeStyle=color;ctx.lineWidth=weight;ctx.lineJoin='round';ctx.lineCap='round';ctx.stroke();
  };
  ctx.save();
  ctx.clearRect(0,0,width,height);ctx.fillStyle='#101f20a0';ctx.fillRect(0,0,width,height);
  ctx.lineWidth=.6;ctx.strokeStyle='#ddc7911e';ctx.beginPath();
  const grid=36;
  for(let x=(width*.5)%grid;x<width;x+=grid){ctx.moveTo(x,0);ctx.lineTo(x,height);}
  for(let y=(height*.5)%grid;y<height;y+=grid){ctx.moveTo(0,y);ctx.lineTo(width,y);}
  ctx.stroke();
  ctx.strokeStyle='#e2c792b3';ctx.lineWidth=1;ctx.strokeRect(nw.x-4,nw.y-4,side+8,side+8);
  ctx.save();ctx.beginPath();ctx.rect(nw.x,nw.y,side,side);ctx.clip();
  const region=o.atlas;
  const core=(Math.abs(view.center.x)+width*.5/ppm<meta.size/2&&Math.abs(view.center.z)+height*.5/ppm<meta.size/2);
  if(region&&!core)region.relief(ctx,screen,ppm,width,height);
  else paint(ctx,screen,ppm,width,height);
  region?.paths(ctx,screen,ppm,width,height);
  const margin=o.movementMargin*ppm;
  ctx.fillStyle='rgba(30,31,20,.17)';
  ctx.fillRect(nw.x,nw.y,side,margin);ctx.fillRect(nw.x,nw.y+side-margin,side,margin);
  ctx.fillRect(nw.x,nw.y+margin,margin,side-margin*2);ctx.fillRect(nw.x+side-margin,nw.y+margin,margin,side-margin*2);
  ctx.strokeStyle='#402a1bbd';ctx.lineWidth=1.1;ctx.setLineDash([7,5]);ctx.strokeRect(nw.x+margin,nw.y+margin,side-margin*2,side-margin*2);ctx.setLineDash([]);
  if(ppm>.54){
    for(const s of [...districtStreets,...o.routes]){
      const line=[{x:s.ax,z:s.az},{x:s.bx,z:s.bz}];
      if(s.r>5){const p=screen(line[0]);circle(ctx,p.x,p.y,s.r*ppm,'#fce7be85');continue;}
      path(line,'#795a352e',2*s.r*ppm+1);path(line,'#f7dfb7b8',2*s.r*ppm);
    }
    for(const yard of yards){const q=screen(yard);circle(ctx,q.x,q.y,yard.radius*ppm,'#fce7be58');}
  }
  if(homes.length)drawVillage(ctx,screen,ppm,width,height,homes,stations,false);
  else if(view.zoom>=2){
    ctx.fillStyle='#775233ac';
    for(const b of o.buildings){
      ctx.beginPath();
      for(const [x,z] of [[-b.hx,-b.hz],[b.hx,-b.hz],[b.hx,b.hz],[-b.hx,b.hz]]){
        const v=screen(buildingPoint(b,x,z));ctx.lineTo(v.x,v.y);
      }
      ctx.closePath();ctx.fill();
    }
  }
  if(!free&&(!region||ppm>.13)){
    for(const s of o.routes){
      const line=[{x:s.ax,z:s.az},{x:s.bx,z:s.bz}];
      path(line,'#f7e2af',3.6);path(line,'#815a33',1.7);
    }
    const goal=state.phase==='done'?null:o.goals[state.mission];
    if(goal){
      const active=journeyRoute(o.routes,player.pos,goal.at);
      path(active,'#fff2cb',5.4);ctx.setLineDash([5,4]);path(active,vermillion,2.9);ctx.setLineDash([]);
    }
  }
  if(free&&o.pierTasks&&ppm>=1)landings(ctx,screen,ppm,piers,plans);
  if(water){
    // A compass bearing, never a walkable path or an autopilot itinerary.
    const bearing=[player.pos,water];
    ctx.setLineDash([5,6]);path(bearing,selectedTask?'#572c0dda':'#043c4bda',4.6);
    path(bearing,selectedTask?'#ffdf8c':'#a6ffed',2.2);ctx.setLineDash([]);
  }else if(route.length>1){
    path(route,'#ffffdfd0',6.1);path(route,'#105b58',3.6);
  }
  ctx.restore();

  const pos=screen(player.pos);
  if(visible(pos,-12))reserve.push(near(pos,14));
  if(ppm>=9){
    for(const h of homes){
      if(!visible(screen(h.plan),-ppm*Math.hypot(h.plan.w,h.plan.d)/2))continue;
      for(const f of h.fixtures){
        const pin=fixturePin(h,f),point=screen(pin);
        if(!visible(point))continue;
        const radius=Math.max(9,(f.radius||.52)*ppm+1);
        targets.push({point,pin,radius});
        reserve.push(near(point,Math.min(radius,14)));
      }
    }
  }
  if(!free&&(!region||ppm>.13))o.goals.forEach(({at},i)=>{
    const q=screen(at);if(!visible(q,-10))return;
    const r=Math.min(11,Math.max(7,ppm*91));
    reserve.push(near(q,r+2));
    const active=i===state.mission&&state.phase!=='done',complete=i<state.completedAt.length;
    circle(ctx,q.x,q.y,r,active?vermillion:complete?'#304d3a':sand,active||complete?sand:dark,1.5);
    ctx.textAlign='center';ctx.textBaseline='middle';ctx.font='700 '+Math.max(10,r+1)+'px "Space Grotesk",sans-serif';
    ctx.fillStyle=active||complete?sand:dark;ctx.fillText(String(i+1),q.x,q.y+.8);
    targets.push({point:q,pin:{...at,label:o.episode.missoes[i]?.objetivo??'Missão'},radius:r+3});
  });
  if(pinned&&!water&&!selectedPier){
    const v=screen(pinned);
    if(visible(v,-10)){
      const p={x:v.x,y:v.y-18};
      reserve.push(near(p,14));ctx.fillStyle=vermillion;
      ctx.beginPath();ctx.moveTo(v.x,v.y);ctx.lineTo(p.x-8,p.y+3);ctx.lineTo(p.x+8,p.y+3);ctx.closePath();ctx.fill();
      circle(ctx,p.x,p.y,10,vermillion,sand,1.7);circle(ctx,p.x,p.y,4.2,sand);
      caption(pinned.label,p,'pin',18);
      targets.push({point:p,pin:pinned,radius:15});
    }
  }
  const notes:{point:ScreenPoint;text:string}[]=[];
  function mark(p:Vec2,pin:MapPin,k:string,label=false){
    const q=screen(p),box=near(q,11);
    if(!available(box))return;
    reserve.push(box);badge(ctx,q,k);targets.push({point:q,pin,radius:15});
    if(label)notes.push({point:q,text:pin.label});
  }
  const delivery=o.delivery?.();
  if(delivery)mark(delivery,stationPin(delivery,true),'delivery',true);
  if(region&&ppm<.55){
    for(const s of region.squares){
      const p=screen(s);
      if(!visible(p,2))continue;
      const same=pinned&&distance(pinned,s)<2;
      if(!same){
        if(!visible(pos)||Math.hypot(pos.x-p.x,pos.y-p.y)>14){
          circle(ctx,p.x,p.y,6.5,dark,sand,1.6);
          circle(ctx,p.x,p.y,2.7,'#f2bb79');
        }
        reserve.push(near(p,8));
        caption(s.label,p,ppm<.014?'note':'name',16);
      }
      targets.push({point:p,pin:s,radius:13});
    }
  }
  if(free&&ppm>.045)for(const port of o.ports?.()??[])mark(port,port,'activity',ppm>.12);
  if((local||view.zoom>=3)&&(!region||ppm>.28)){
    for(const p of o.activities?.()??[])mark(p,p,'activity',ppm>6);
    for(const a of o.animals?.()??[])if(a.kind!=='fish')mark(a,animalPin(a),'animal',ppm>6);
    if(ppm>=1.5){
      const visibleStalls=stations.filter(s=>visible(screen(s)));
      const named=new Set<string>();
      for(const s of visibleStalls.sort((a,b)=>distance(a,view.center)-distance(b,view.center))){
        if(s.kind==='seat'&&ppm<5.5)continue;
        const count=notes.length;
        mark(s,stationPin(s),s.kind,ppm>=9||ppm>4.6&&!named.has(s.kind));
        if(notes.length>count)named.add(s.kind);
      }
    }
    for(const y of yards){
      const p=screen(y);if(!visible(p))continue;
      if(ppm<1.5)circle(ctx,p.x,p.y,3.5,vermillion,sand,1);
      if(ppm>=.43)caption(y.name,p,'note',16);
    }
  }
  // A long jetty and a player at the channel can occupy 55 m together.
  // The 568 × 320 landscape map fits that span below street scale.
  const detailed=(stop:PierMapTask)=>ppm>=(stop.port?1:1.5);
  const localPier=piers.some(stop=>detailed(stop)&&visible(screen(stop),-100));
  if(!localPier)for(const n of notes)caption(n.text,n.point);
  // Ports, their labels and fixed tools own their space first. At street
  // scale nearby hulls get a short leader when their true points coincide.
  const names:{text:string;point:ScreenPoint;selected:boolean}[]=[];
  function waterMark(pin:MapPin,selected:boolean,kind:keyof typeof lakeColors='vessel',plan?:Port){
    const at=screen(pin);
    if(!visible(at))return;
    const radius=kind==='board'?21:14;
    let point=at;
    if((kind==='board'&&ppm<17)||!available(near(at,radius))){
      if(ppm<.55&&!selected||ppm<.1)return;
      const dx=pin.x<PIER_SITES[0].x?-44:44;
      // The three boarding points are only metres apart. Fan their
      // marks out on the appropriate side, keeping the real route ends.
      const offsets=kind==='board'?
        [[dx,0],[dx,30],[dx,-30],[dx*1.5,0],[dx,-52],[dx,52],[0,0],[-dx,0],[-dx,-44],[-dx,44]]:
        [[0,36],[36,0],[-36,0],[0,-36],[32,32],[-32,32],[32,-32],[-32,-32]];
      if(plan){
        // Keep the badge beyond the gunwale at close zoom.
        const arm=kind==='board'?Math.max(44,3.3*ppm+18):44;
        offsets.unshift([-arm*plan.right.x,-arm*plan.right.z]);
      }
      // Never shift a hull onto a house, beach or field to fit a small phone.
      const offset=offsets.find(([dx,dy])=>{
        if(!available(near({x:at.x+dx,y:at.y+dy},radius)))return false;
        if(kind==='board')return true;
        const x=pin.x+dx/ppm,z=pin.z+dy/ppm;
        return o.terrain.inside(x,z)&&o.terrain.heightAt(x,z)<=0;
      });
      if(!offset)return;
      point={x:at.x+offset[0],y:at.y+offset[1]};
      let begin=point;
      for(let step=1;step<=12;step++){
        const next={x:point.x-offset[0]*step/12,y:point.y-offset[1]*step/12};
        if(!available(near(next,1)))break;
        begin=next;
      }
      ctx.beginPath();ctx.moveTo(begin.x,begin.y);ctx.lineTo(point.x,point.y);
      ctx.strokeStyle=lakeColors[kind][0];ctx.lineWidth=3;ctx.stroke();
      ctx.strokeStyle=lakeColors[kind][1];ctx.lineWidth=1.3;ctx.stroke();
    }
    reserve.push(near(point,radius));
    badge(ctx,point,kind,selected);
    targets.push({point,pin,radius:22});
    if(selected||plan||ppm>=3.5){
      const text=kind==='board'||kind==='fisher'?pin.label.split(' · ').at(-1)!:pin.label;
      names.push({text,point,selected});
    }
  }
  if(selectedPier)waterMark(selectedPier,true,selectedPier.kind,pierPlanAt(selectedPier,plans));
  if(selectedBoat)waterMark(selectedBoat,true);
  if(selectedFisher)waterMark(selectedFisher,true,'fisher');
  if(task&&(selectedTask||ppm>=.55))waterMark(task,!!selectedTask,'basket');
  for(const pier of piers)if(pier!==selectedPier&&detailed(pier))waterMark(pier,false,pier.kind,pierPlanAt(pier,plans));
  if(ppm>=.55)for(const boat of vessels)if(boat!==selectedBoat&&boat.label!==owner?.vessel)waterMark(boat,false);
  // The owner and the borrowed boat occupy the same hull. A single
  // marker remains useful both before asking and after jumping off.
  if(ppm>=.85)for(const f of fishermen)if(f!==selectedFisher&&f.vessel!==selectedBoat?.label)waterMark(f,false,'fisher');
  // A caption must not consume another boat's only touch target.
  if(localPier){
    // Leave the actual walkway visible, including diagonal decks.
    for(const plan of plans)for(let u=0;u<=plan.length+PIER_END;u+=PIER_WIDTH){
      const at=screen(pierPoint(plan,u)),radius=PIER_WIDTH*ppm*.8;
      if(visible(at,-radius))reserve.push(near(at,radius));
    }
    for(const site of PIER_SITES){
      const {x,y}=screen({x:site.x-site.half,z:site.z});
      reserve.push({x,y,w:site.half*2*ppm,h:site.length*ppm});
    }
    for(const n of notes)caption(n.text,n.point);
  }
  for(const n of names)caption(n.text,n.point,n.selected?'pin':'note',24);
  if(!region&&view.zoom<4.8){
    for(const place of meta.places){
      const q=screen(place);if(!visible(q))continue;
      caption(place.nome,q,'name',21);
    }
    const l=screen({x:meta.size*.201,z:meta.size*.267});
    const w=Math.min(side*.31,162),r={x:l.x-w*.5,y:l.y-16,w,h:32};
    if(available(r)){
      ctx.save();ctx.translate(l.x,l.y);ctx.rotate(-.16);
      ctx.font='400 '+Math.min(22,Math.round(w*.139))+'px Marcellus,serif';
      const name=o.episode.lugar;
      ctx.fillStyle='#f8e5bdde';ctx.textAlign='center';ctx.textBaseline='middle';ctx.fillText(name.charAt(0).toUpperCase()+name.slice(1),0,0,w);ctx.restore();
    }
  }
  if(ppm>12){
    for(const h of homes){
      const q=screen(h.plan);if(!visible(q))continue;
      const n=String(h.id+1),w=7*n.length+6;
      const r={x:q.x-w/2,y:q.y-8,w,h:16};
      if(!available(r))continue;
      ctx.textBaseline='middle';ctx.textAlign='center';ctx.font='700 11px "Space Grotesk",sans-serif';
      ctx.fillStyle='#ffedc9de';ctx.fillRect(r.x,r.y,r.w,r.h);ctx.fillStyle='#5c3b25';ctx.fillText(n,q.x,q.y+.5);
    }
  }
  if(visible(pos,-15))locator(ctx,pos,player.heading);
  if(keyboard){
    ctx.save();ctx.translate(width*.5,height*.5);
    ctx.beginPath();
    for(let i=0;i<4;i++){ctx.moveTo(6,0);ctx.lineTo(13,0);ctx.rotate(Math.PI/2);}
    ctx.strokeStyle=sand;ctx.lineWidth=3.4;ctx.stroke();ctx.strokeStyle=vermillion;ctx.lineWidth=1.8;ctx.stroke();ctx.restore();
  }
  compass(ctx,width-35,35);
  const bx=width-23-bar.pixels,by=height-24;
  ctx.fillStyle='#092320df';ctx.beginPath();ctx.roundRect(bx-10,by-17,bar.pixels+21,30,15);ctx.fill();
  ctx.fillStyle=sand;ctx.textBaseline='middle';ctx.textAlign='center';ctx.font='600 11px "Space Grotesk",sans-serif';
  ctx.fillText(bar.metres>=1000?format.format(bar.metres/1000)+' km':format.format(bar.metres)+' m',bx+bar.pixels/2,by-6);
  ctx.strokeStyle=sand;ctx.lineWidth=1.25;ctx.beginPath();
  ctx.moveTo(bx,by+1);ctx.lineTo(bx,by+5);ctx.lineTo(bx+bar.pixels,by+5);ctx.lineTo(bx+bar.pixels,by+1);
  ctx.moveTo(bx+bar.pixels/2,by+2);ctx.lineTo(bx+bar.pixels/2,by+5);ctx.stroke();
  ctx.restore();
  return targets;
}
