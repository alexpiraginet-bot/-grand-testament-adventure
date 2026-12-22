import type {Terrain} from './terrain.ts';
import {buildingPoint,pathIntersects,rng,type Obstacle,type Segment} from './world-layout.ts';
import {footprintHeightRange} from './village-house-placement.ts';
import {districtStreets,yards} from './districts.ts';
import type {Dwelling} from './dwelling-plan.ts';
import type {Vec2} from './missions.ts';
import type {GalileeTown,TownRoad} from './galilee-towns.ts';

export const SERVICES=['bakery','grains','potter','fruit','fish'] as const;
export type Service=typeof SERVICES[number]|'well'|'seat';
export type Station={
  tipped?:boolean;
  id:number;kind:Service;name:string;rot:number;x:number;y:number;z:number;
  merchant:Vec2|null;approach:Vec2;colliders:Obstacle[];canopy:boolean;district:string;
};
export const SERVICE_NAMES:Record<Service,string>={
  bakery:'Mesa do pão',grains:'Banca de grãos',potter:'Oficina de cerâmica',
  fruit:'Banca de frutas',fish:'Mesa de pescados',well:'Poço',seat:'Banco',
};
export function collide(a:Obstacle,b:Obstacle,pad=0){
  const c=Math.cos(a.rot),s=Math.sin(a.rot),d=Math.cos(b.rot),t=Math.sin(b.rot);
  const dx=a.x-b.x,dz=a.z-b.z;
  if(Math.abs(dx)>a.hx+a.hz+b.hx+b.hz+pad||Math.abs(dz)>a.hx+a.hz+b.hx+b.hz+pad)return false;
  const p=Math.abs(c*d+s*t),q=Math.abs(c*t-s*d);
  return Math.abs(dx*c-dz*s)<a.hx+p*b.hx+q*b.hz+pad&&Math.abs(dx*s+dz*c)<a.hz+p*b.hz+q*b.hx+pad&&
    Math.abs(dx*d-dz*t)<b.hx+p*a.hx+q*a.hz+pad&&Math.abs(dx*t+dz*d)<b.hz+p*a.hz+q*a.hx+pad;
}

export function marketLayout(t:Terrain,homes:Dwelling[],routes:Segment[],staticBoxes:Obstacle[],
  districts:readonly GalileeTown[]=[],roads:readonly TownRoad[]=[]){
  const random=rng(3507);
  const stations:Station[]=[],clear=[...staticBoxes];
  const inside=(x:number,z:number,d:number)=>Math.hypot(x-t.meta.points.start[0],z-t.meta.points.start[1])<d;
  const reserved=[...routes,...districtStreets.slice(0,3)];
  function place(kind:Service,x:number,z:number,rot:number,district:string,cover=true){
    const well=kind==='well',seat=kind==='seat';
    const frame={x,z,rot};
    const width=well?1.86:seat?1.8:2.78,depth=well?1.86:seat ? .55:2.34;
    const env={...frame,hx:width/2,hz:depth/2};
    if(inside(x,z,3.8)||reserved.some(s=>pathIntersects(s,env))||clear.some(b=>collide(env,b,.36)))return false;
    const {min,max}=footprintHeightRange(t,{...frame,w:width,d:depth});
    if(min<.16||max-min>(seat ? .185:.33))return false;
    const y=max+.014,approach=buildingPoint(frame,0,well?1.54:seat ? .97:1.22);
    if(clear.some(b=>collide({...approach,hx:.39,hz:.39,rot},b,.02)))return false;
    const merchant=well||seat?null:buildingPoint(frame,0,-.951);
    const colliders:Obstacle[]=[{...frame,hx:well ? .832:seat ? .858:1.107,hz:well ? .832:seat ? .24:.464,
      bottom:min-.09,top:y+(well ? .94:seat ? .474:.879)}];
    const canopy=!well&&!seat&&cover;
    if(canopy)for(const i of [-1,1])for(const j of [-1,1])
      colliders.push({...buildingPoint(frame,i*1.236,j*.94),hx:.069,hz:.069,rot,bottom:min,top:y+2.44});
    if(well)for(const side of [-1,1])colliders.push({...buildingPoint(frame,.823*side,0),
      hx:.094,hz:.094,rot,bottom:min,top:y+2.29});
    stations.push({id:stations.length,name:SERVICE_NAMES[kind],...frame,y,kind,approach,merchant,colliders,canopy,district});
    clear.push(env,{...approach,hx:.52,hz:.43,rot});
    return true;
  }
  // The first block has a fully usable bread stall within a short walk.
  for(const x of [-4.78,-4.52,-4.13]){
    if(place('bakery',x,40.16,-1.45,'Rua do lago'))break;
  }
  for(const y of yards){
    place('well',y.x,y.z,.12,y.name);
    for(let i=0;i<8;i++){
      const angle=i*Math.PI/4+.035;
      const x=y.x+Math.sin(angle)*6.18,z=y.z+Math.cos(angle)*6.18;
      const kind=i%4===3?'seat':SERVICES[(i+stations.length)%SERVICES.length];
      place(kind,x,z,angle+Math.PI,y.name,i%3!==2);
    }
  }
  // Fill pockets beside the lane rather than standing a vendor on the mission line.
  let step=0;
  for(const s of routes){
    const dx=s.bx-s.ax,dz=s.bz-s.az,length=Math.hypot(dx,dz);
    for(let d=9;d<length-4;d+=9+random()*7){
      const x=s.ax+dx*d/length,z=s.az+dz*d/length,side=step++%2?1:-1;
      for(const sign of [side,-side]){
        const kind=step%6===5?'seat':SERVICES[step%5];
        const off=sign*(kind==='seat'?3.17:3.98);
        const yaw=Math.atan2(-sign*dz,sign*dx);
        if(place(kind,x+off*dz/length,z-off*dx/length,yaw,'Rua do lago',step%4!==2))break;
      }
    }
  }
  for(const h of homes){
    if(h.id%2===1)continue;
    const b=h.plan;
    const kind=h.id%14===0?'well':h.id%4===0?'seat':SERVICES[(h.id+1)%5];
    const point=buildingPoint(b,(h.id%3===0?-1:1)*(b.w/2+1.83),b.d*.1);
    place(kind,point.x,point.z,b.rot,'Viela de Cafarnaum',h.id%10!==0);
  }
  // Append one trading district at a time, after the original IDs. The
  // separate clearances keep long inter-town roads out of the hot loop.
  for(const town of districts){
    const {x,z}=town.center;
    clear.length=0;clear.push(...town.boxes,...town.thresholds);
    reserved.length=0;
    const keep=(p:Vec2)=>reserved.push({ax:p.x,az:p.z,bx:p.x,bz:p.z,r:3.42});
    keep(town.center);
    for(const road of roads){
      for(let i=1;i<road.points.length;i++){
        const a=road.points[i-1],b=road.points[i];
        if(Math.min(a.x,b.x)>x+340||Math.max(a.x,b.x)<x-340||
          Math.min(a.z,b.z)>z+340||Math.max(a.z,b.z)<z-340)continue;
        reserved.push({ax:a.x,az:a.z,bx:b.x,bz:b.z,r:(road.width??4)/2+.48});
      }
    }
    const market='Praça de '+town.name;
    const seed=stations.length;
    const ensure=(kind:Service,index:number)=>{
      for(const d of [7.32,8.24,6.29,10.2,12.64,15.12,19.2,23.6]){
        for(let a=0;a<32;a++){
          const v=.16+Math.PI*2*((a*5+index*9)%32)/32;
          if(place(kind,x+d*Math.sin(v),z+d*Math.cos(v),v+Math.PI,market,index%3!==1))return;
        }
      }
    };
    ensure('well',0);
    SERVICES.forEach((k,i)=>ensure(k,i+1));
    ensure('seat',8);
    // Small clusters at the sides of roads also furnish outlying wards.
    const count=7+Math.ceil(town.homes.length*.084);
    for(const house of town.homes){
      const rank=stations.length-seed;
      if(rank>=count)break;
      const b=house.plan,kind=rank%9===7?'well':rank%3===0?'seat':SERVICES[rank%SERVICES.length];
      for(const side of [-1,1]){
        const p=buildingPoint(b,side*(b.w/2+1.98),b.d*.24);
        if(place(kind,p.x,p.z,b.rot,town.name,rank%4!==2))break;
      }
    }
  }
  return stations;
}
