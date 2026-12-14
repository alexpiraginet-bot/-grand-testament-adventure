// Local metres, +Z towards the street. The same cuts drive the mesh, plan view,
// interaction points and collision. See docs/CAFARNAUM-VIVA-R16.md for sources.
import type { Terrain } from './terrain.ts';
import { buildingPoint, type Building, type Obstacle } from './world-layout.ts';
import { footprintHeightRange, renderedGroundHeight } from './village-house-placement.ts';

export const WALL = .34;
export const GATE_WIDTH = 1.54;
export const GATE_HEIGHT = 2.18;
export const LEAF_DEPTH = .085;
export const LEAF_WIDTH = GATE_WIDTH - .045;
export const MAX_SWING = Math.PI / 2;
export const STEP_RUN = .29;
export const STEP_WIDTH = 1.85;
export type Block = { x:number; z:number; w:number; d:number; bottom:number; top:number };
export type Opening = {
  x:number; z:number; width:number; bottom:number; top:number;
  kind:'window'|'gate'|'passage';
};
export type FixtureKind = 'grain'|'water'|'oven'|'mill'|'lamp'|'mat';
export type Fixture = { kind:FixtureKind; x:number; z:number; radius:number; h:number };
export type Dwelling = {
  id:number;
  plan:Building;
  style:'court'|'portico'|'twin';
  walls:Block[];
  roofs:Block[];
  posts:Block[];
  openings:Opening[];
  fixtures:Fixture[];
  gate:Opening;
  partition:number;
  steps:Block[];
};

export const localPoint = (frame:Pick<Building,'x'|'z'|'rot'>,x:number,z:number) => {
  const c=Math.cos(frame.rot),s=Math.sin(frame.rot),dx=x-frame.x,dz=z-frame.z;
  return {x:dx*c-dz*s,z:dx*s+dz*c};
};

export function solid(b:Building,p:Block):Obstacle {
  return {...buildingPoint(b,p.x,p.z),rot:b.rot,hx:p.w/2,hz:p.d/2,bottom:b.y+p.bottom,top:b.y+p.top};
}

// Hinges sit at the inner edge of the reveal. Leaving a few cm of play
// keeps the rotating outside corner clear of the jamb.
export function doorPose(h:Dwelling,fraction:number):Obstacle {
  const {plan:b,gate}=h;
  const hinge=buildingPoint(b,gate.x-GATE_WIDTH/2+.041,gate.z-WALL/2+.02);
  const rot=b.rot+fraction*MAX_SWING;
  return {...buildingPoint({...hinge,rot},LEAF_WIDTH/2,0),rot,hx:LEAF_WIDTH/2,hz:LEAF_DEPTH/2,
    bottom:b.y+.018,top:b.y+GATE_HEIGHT-.016};
}

function frontage(t:Terrain,lot:Building,floor:number,segments:number) {
  // Keep the original frontage unless reaching it would require an excessive
  // stair flight. On steep ground prefer a higher street, on the SAME lot.
  let best={rot:lot.rot,x:0,rise:Infinity,score:Infinity};
  for(const reverse of [false,true]){
    const rot=lot.rot+(reverse?Math.PI:0);
    for(const x of [0,-.32,.32]){
      if(Math.abs(x)>lot.w/2-2.18)continue;
      const p=buildingPoint({...lot,rot},x,lot.d/2+.22);
      const rise=floor-renderedGroundHeight(t,p.x,p.z,segments);
      const score=Math.max(.025,rise)+Math.abs(x)*.15+(reverse ? .25 : 0);
      if(score<best.score)best={rot,x,rise,score};
      if(x===0&&!reverse&&rise<.72)return best;
    }
  }
  return best;
}

export function planDwelling(t:Terrain,lot:Building,id:number,segments=t.n-1):Dwelling {
  const {min,max}=footprintHeightRange(t,lot,segments,'rendered');
  const y=max+.045,front=frontage(t,lot,y,segments);
  const b={...lot,rot:front.rot,y,foundation:y-min+.12,h:Math.max(2.68,lot.h)};
  const w=b.w/2,d=b.d/2,edge=w-WALL,back=-d+WALL/2,street=d-WALL/2;
  const style=b.w>=7.22&&id%3===0?'twin':b.w>=6.6&&id%3!==1?'portico':'court';
  const walls:Block[]=[],roofs:Block[]=[],posts:Block[]=[],openings:Opening[]=[],fixtures:Fixture[]=[],steps:Block[]=[];
  const partition=-d+Math.min(3.22,Math.max(2.34,b.d*.47));
  const outerH=Math.min(b.h-.07,2.43+(id%4)*.102);
  const gate:Opening={kind:'gate',x:front.x,z:street,width:GATE_WIDTH,bottom:0,top:GATE_HEIGHT};
  const passage=(x:number):Opening=>({kind:'passage',x,z:partition,width:1.44,bottom:0,top:2.16});
  const vent=(x:number,z:number):Opening=>({kind:'window',x,z,width:.66+(id%3)*.065,bottom:1.34,top:1.99});
  function row(z:number,height:number,cuts:Opening[],span=edge){
    let from=-span;
    const add=(a:number,c:number,bottom:number,top:number)=>{
      if(c-a>.001&&top-bottom>.001)walls.push({x:(a+c)/2,z,w:c-a,d:WALL,bottom,top});
    };
    for(const cut of cuts.sort((a,b)=>a.x-b.x)){
      const left=cut.x-cut.width/2,right=cut.x+cut.width/2;
      add(from,left,0,height);add(left,right,0,cut.bottom);add(left,right,cut.top,height);
      openings.push(cut);from=right;
    }
    add(from,span,0,height);
  }
  const sign=id%2?1:-1;
  const windows:Opening[]=[];
  if(id%5!==1)windows.push(vent(-sign*(w-.99),street));
  if(id%4===0)windows.push(vent(sign*(w-1.16),street));
  row(street,outerH,[gate,...windows],w);
  row(back,b.h,[vent(sign*b.w*.245,back),...(style==='twin'?[vent(-sign*b.w*.245,back)]:[])],w);
  const split=style==='twin';
  row(partition,b.h,split?[passage(-w*.5),passage(w*.5)]:[passage(front.x)]);
  const rearDepth=partition+d,porchDepth=b.d-rearDepth;
  for(const side of [-1,1]){
    const x=side*(w-WALL/2);
    walls.push({x,z:(back+partition)/2+WALL/2,w:WALL,d:rearDepth-WALL/2,bottom:0,top:b.h});
    walls.push({x,z:(partition+street)/2,w:WALL,d:porchDepth-1.5*WALL,bottom:0,top:outerH});
  }
  if(split)walls.push({x:0,z:(partition+back)/2,w:.27,d:rearDepth-1.5*WALL,bottom:0,top:b.h});
  roofs.push({x:0,z:(partition-d)/2+.07,w:b.w+.13,d:rearDepth+.32,bottom:b.h,top:b.h+.21});
  // A lightweight gallery along the court leaves a central opening to the sky.
  if(style!=='court'){
    const side=split?-sign:sign,depth=porchDepth-.16,span=Math.min(2.05,b.w*.237);
    const x=side*(w-span/2),z=(partition+d)/2+.14;
    roofs.push({x,z,w:span+.04,d:depth,bottom:outerH,top:outerH+.16});
    posts.push({x:side*(w-span+.12),z:street-.27,w:.135,d:.135,bottom:0,top:outerH});
  }
  // Per-house specialisations give a reason to visit the neighbours. Keep
  // the approach to every room, the full leaf arc and the central aisle free.
  const rearZ=-d+.77,frontZ=d-.89;
  const workX=w-.88;
  const job=(['mill','oven','water','grain'] as const)[id%4];
  const second=(['grain','water','mill','oven'] as const)[id%4];
  const addWork=(kind:FixtureKind,x:number,z:number)=>{
    const [radius,h]=kind==='oven'?[.46,1.04]:kind==='mill'?[.36,.47]:[.296,.76];
    fixtures.push({kind,x,z,radius,h});
  };
  addWork(job,sign*workX,frontZ);
  addWork(second,-sign*workX,frontZ);
  fixtures.push({kind:'lamp',x:sign*(w-.78),z:rearZ,radius:.225,h:.86});
  fixtures.push({kind:'mat',x:-sign*(w-1.33),z:-d+rearDepth*.52,radius:0,h:.04});
  // The front step meets the finished floor. Bury each tread in the DEM
  // so that no light leaks under the foundation on a cross-slope.
  let n=1,rise=0;
  for(;n<9;n++){
    const edge=buildingPoint(b,front.x,d+STEP_RUN*n);
    rise=Math.max(0,y-renderedGroundHeight(t,edge.x,edge.z,segments));
    if(rise/n<=.182)break;
  }
  for(let i=0;i<n;i++){
    const z=d+STEP_RUN*(i+.5);
    steps.push({x:front.x,z,w:STEP_WIDTH,d:STEP_RUN,bottom:-b.foundation-.6,
      top:-rise*i/n});
  }
  return {id,plan:b,style,walls,roofs,posts,gate,openings,fixtures,partition,steps};
}
