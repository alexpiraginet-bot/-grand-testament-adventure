import {WALL,localPoint,type Dwelling} from './dwelling-plan.ts';
import type {Vec2} from './missions.ts';
import {rng} from './world-layout.ts';

export const EARTH_HEIGHT=.003;
export const stock=['potter','grains','bakery','fruit'] as const;
export const fabrics=['flax','madder','sage'] as const;
export type Dressing=typeof stock[number]|typeof fabrics[number]|'herbs'|'tray'|'floor'|'wash'|'bedding';
export type IndoorPart={kind:Dressing;x:number;y:number;z:number;rot:number;width:number;height:number};
export const isStock=(kind:Dressing):kind is typeof stock[number]=>stock.some(k=>k===kind);
export const isCloth=(kind:Dressing):kind is typeof fabrics[number]=>fabrics.some(k=>k===kind);

/** House-local mount frames. +Z faces the room. Wall details are thinner
 * than the 30 cm clearance already reserved by the navigation capsule.
 * The sill, movable door, jambs and openings retain their original bounds. */
export function interiorPlan(h:Dwelling){
  const {plan:b,id,partition}=h;
  const w=b.w/2,d=b.d/2,side=w-WALL,back=-d+WALL,inner=partition-WALL/2;
  const length=inner-back,center=(back+inner)/2,lamp=id%2?1:-1;
  const pieces:IndoorPart[]=[],r=rng(8831+id*1727);
  const push=(kind:Dressing,x:number,y:number,z:number,rot=0,width=1,height=1)=>
    pieces.push({kind,x,y,z,rot,width,height});
  const cloth=(offset:number)=>fabrics[(id+offset)%fabrics.length];
  for(const sign of [-1,1]){
    const x=sign*side,rot=-sign*Math.PI/2;
    // Cut the living surface around the wall shared by twin rooms.
    if(h.style==='twin')push('floor',sign*(side+.135)/2,EARTH_HEIGHT,center,0,side-.135,length);
    push('wash',x,0,center,rot,length-.012,b.h-.174);
    if(sign===lamp)push(id%4===2?'tray':'herbs',x,1.89+.13*r(),center,rot,.93+.19*r(),.93+.16*r());
    else push(cloth(1),x,2.01+.18*r(),center,rot,1.04+.18*r(),1.07+.23*r());
  }
  if(h.style==='twin'){
    // One of the two independent rooms backs onto the central divider.
    push(cloth(0),lamp*.135,2.02,center,lamp*Math.PI/2,1.02,1.2);
  }else{
    push('floor',0,EARTH_HEIGHT,center,0,2*side,length);
    // A textile visible from the threshold. Single rooms have a single
    // offset rear window. Keep the entire cloth beyond the stone surround.
    const window=h.openings.find(o=>o.kind==='window'&&o.z<partition);
    const limit=window?Math.abs(window.x)-window.width/2-.24:1;
    const x=-lamp*(.1+.17*r());
    push(cloth(0),x,2.01+.14*r(),back,0,Math.min(1.16,limit*1.42),1.13+.13*r());
  }
  const mat=h.fixtures.find(f=>f.kind==='mat');
  if(mat)push('bedding',mat.x,0,mat.z);
  // Shallow back shelf below the sill. The lamp stands in the adjacent
  // corner with breathing room either side of its flame.
  const rearX=lamp*(w-1.847);
  push(id%3===1?'grains':'potter',rearX,.918,back,0,.95);
  const job=h.fixtures[0].kind;
  const trade=job==='oven'?'bakery':job==='mill'?'grains':job==='water'?'potter':'fruit';
  for(const wall of h.walls){
    if(wall.z!==partition||wall.bottom>0||wall.top<2)continue;
    const width=Math.min(1.21,wall.w-.44);
    if(width<.77)continue;
    const x=wall.x,z=partition+WALL/2;
    const display=h.style==='twin'?Math.abs(x)<.4:x*lamp>0;
    if(display){
      push(trade,x,.87+r()*.14,z,0,width);
      push(id%5===3?'tray':'herbs',x,2.075+.096*r(),z,0,width,.91);
    }else push(cloth(2),x,2.05+.15*r(),z,0,width,1.05+.23*r());
  }
  // Hang the winnowing tray above the front work area. The lowest part of
  // the fibre clears the oven mouth, lamp, door rails and the mill handle.
  const fore=d-WALL,available=fore-(partition+WALL/2);
  const sideZ=fore-Math.min(1.31,available*.54);
  const hook=lamp*(id%4===2?-1:1);
  push(id%3===0?'herbs':'tray',hook*side,2.025+.09*r(),sideZ,-hook*Math.PI/2,1.11,1.12);
  return pieces;
}

/** For a walk down the street, dress only visible entrances and nearby
 * windows. Crossing a threshold keeps the current interior in range. */
export function nearbyRooms(homes:Dwelling[],p:Vec2,open:(id:number)=>boolean,mobile:boolean){
  const max=mobile?6.2:9.4;
  const chosen:{h:Dwelling;d:number}[]=[];
  for(const h of homes){
    const b=h.plan;
    if(Math.abs(p.x-b.x)>b.w/2+b.d/2+max||Math.abs(p.z-b.z)>b.w/2+b.d/2+max)continue;
    const q=localPoint(b,p.x,p.z);
    const d=Math.max(0,Math.abs(q.x)-b.w/2)**2+Math.max(0,Math.abs(q.z)-b.d/2)**2;
    if(d>max*max)continue;
    const gate=q.z>b.d/2-.3&&Math.abs(q.x-h.gate.x)<2.15&&open(h.id);
    if(d>(mobile?2:3.4)**2&&!gate)continue;
    chosen.push({h,d:gate?d*.32:d});
  }
  chosen.sort((a,b)=>a.d-b.d||a.h.id-b.h.id);
  return chosen.slice(0,mobile?2:4).map(a=>a.h);
}
