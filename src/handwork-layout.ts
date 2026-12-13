// Workshop tables share the town's local metric frame. Sites are design choices,
// never coordinates of archaeological finds. A free standing spot is part of a site.
import type {Vec2} from './missions.ts';
import type {VillagePhysics} from './village-physics.ts';
import type {Terrain} from './terrain.ts';
import type {Dwelling} from './dwelling-plan.ts';
import {buildingPoint,pathIntersects,rng,type Obstacle,type Segment} from './world-layout.ts';
import {collide,type Station} from './market-layout.ts';
import {districtStreets,yards} from './districts.ts';
import {footprintHeightRange} from './village-house-placement.ts';

export type Worktop=Vec2&{id:number;rot:number;y:number;approach:Vec2;box:Obstacle};
export const BOARD={width:1.78,depth:.79,height:.753};
export function shelf(t:Worktop,slot:number){
  return {...buildingPoint(t,(slot-1)*.556,slot===1?-.069:.051),y:t.y+BOARD.height,rot:t.rot};
}
export function worktop(id:number,x:number,z:number,y:number,rot:number):Worktop{
  const frame={x,z,rot};
  return {id,...frame,y,approach:buildingPoint(frame,0,1.13),box:{
    ...frame,hx:BOARD.width/2,hz:BOARD.depth/2,bottom:y-.25,top:y+BOARD.height,
  }};
}

type Site={terrain:Terrain;physics:VillagePhysics;homes:readonly Dwelling[];stations:readonly Station[];
  keep:readonly Segment[];obstacles:readonly Obstacle[]};
export function workSites({terrain,physics,homes,stations,keep,obstacles}:Site):Worktop[] {
  const tables:Worktop[]=[],rand=rng(6101);
  // Keep routes, thresholds, vendor/movement points and stall overhangs clear.
  const occupied:Obstacle[]=[...obstacles];
  for(const station of stations){
    for(const p of [station.approach,station.merchant]){
      if(p)occupied.push({...p,hx:.58,hz:.58,rot:station.rot});
    }
    if(station.merchant)occupied.push({x:station.x,z:station.z,hx:1.36,hz:1.1,rot:station.rot});
  }
  // Every placement query fits in a circle of radius 2.7 m. A small grid
  // keeps hundreds of lots out of each exact rectangle overlap test.
  const cells=new Map<number,Obstacle[]>();
  for(const o of occupied){
    const reach=Math.hypot(o.hx,o.hz)+2.7;
    for(let j=Math.floor((o.z-reach)/12);j<=Math.floor((o.z+reach)/12);j++)
      for(let i=Math.floor((o.x-reach)/12);i<=Math.floor((o.x+reach)/12);i++){
        const id=i+j*65536;
        const list=cells.get(id);if(list)list.push(o);else cells.set(id,[o]);
      }
  }
  const [sx,sz]=terrain.meta.points.start;
  function place(x:number,z:number,rot:number){
    if(!terrain.inside(x,z,66)||tables.length>=72||Math.hypot(x-sx,z-sz)<3.2)return false;
    if(tables.some(t=>(x-t.x)**2+(z-t.z)**2<10**2))return false;
    const probe=worktop(tables.length,x,z,0,rot);
    if(keep.some(s=>pathIntersects(s,probe.box)))return false;
    const footprint={...probe.box,hx:1.21,hz:.67};
    const point={...probe.approach,rot,hx:.84,hz:.47};
    if(cells.get(Math.floor(x/12)+Math.floor(z/12)*65536)?.some(o=>collide(footprint,o,.19)||collide(point,o,.08)))return false;
    const {min,max}=footprintHeightRange(terrain,{x,z,rot,w:BOARD.width,d:BOARD.depth},physics.segments,'rendered');
    if(min<.34||max-min>.112||Math.abs(physics.ground(point.x,point.z)-max)>.18)return false;
    const t=worktop(tables.length,x,z,max+.017,rot);
    if(physics.blocked(point.x,point.z,.48)||!physics.clearLine(point,t))return false;
    tables.push(t);
    return true;
  }
  // A first worktop near the beginning of the walk, but never on the path.
  for(const radius of [4.2,5.2,6.8,8.3,10.4]){
    for(let i=0;i<12&&!tables.length;i++){
      const a=(.5+i)*Math.PI/6;
      const x=sx+radius*Math.cos(a),z=sz+radius*Math.sin(a);
      for(const turn of [0,Math.PI,Math.PI/6,-Math.PI/6,5*Math.PI/6,-5*Math.PI/6])if(place(x,z,turn-a-Math.PI/2))break;
    }
    if(tables.length)break;
  }
  for(const yard of yards)for(let i=0;i<8;i++){
    const a=(.5+i)*Math.PI/4;
    if(place(yard.x+Math.sin(a)*8.05,yard.z+Math.cos(a)*8.05,a+Math.PI))break;
  }
  for(const s of [...keep,...districtStreets]){
    const dx=s.bx-s.ax,dz=s.bz-s.az,d=Math.hypot(dx,dz);
    for(let p=11;p<d-8;p+=22+rand()*7){
      const sign=rand()>.5?-1:1;
      for(const side of [sign,-sign]){
        const distance=s.r+1.64;
        if(place(s.ax+(p*dx+side*distance*dz)/d,s.az+(p*dz-side*distance*dx)/d,
          Math.atan2(-side*dz,side*dx)))break;
      }
    }
  }
  for(const h of homes){
    if(tables.length>=72)break;
    const b=h.plan;
    for(const sign of [1,-1]){
      const p=buildingPoint(b,sign*(b.w/2-1.32),b.d/2+1.55);
      if(place(p.x,p.z,b.rot))break;
    }
  }
  return tables;
}
