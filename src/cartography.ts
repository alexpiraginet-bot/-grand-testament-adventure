import {buildingPoint,insideObstacle,type Obstacle} from './world-layout.ts';
import type {Vec2} from './missions.ts';
import {localPoint,type Dwelling,type Fixture} from './dwelling-plan.ts';
import {fixturePoint,FIXTURE_NAMES} from './household.ts';
import type {Station} from './market-layout.ts';
import type {FaunaAgent,FaunaKind} from './fauna-simulation.ts';

export type MapPin=Vec2&{label:string};
export type MapAnimal=Pick<FaunaAgent,'id'|'kind'|'x'|'z'>;
export type ScreenPoint={x:number;y:number};
export type Screen=(p:Vec2)=>ScreenPoint;
export const animalName:Record<FaunaKind,string>={chicken:'Galinha',donkey:'Jumento',sheep:'Ovelha',goat:'Cabra',fish:'Peixe'};
export const distance=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);

export function nearestByKind<T extends Vec2&{kind:string}>(list:readonly T[],origin:Vec2){
  const nearest=new Map<T['kind'],T>();
  for(const p of list){
    const current=nearest.get(p.kind);
    if(!current||distance(p,origin)<distance(current,origin))nearest.set(p.kind,p);
  }
  return [...nearest.values()].sort((a,b)=>distance(a,origin)-distance(b,origin));
}

/** Pin the playable side of a counter and an exterior landing. A point on
 * the roof itself could put the compass behind a shut gate. */
export const stationPin=(s:Station,delivery=false):MapPin=>({...s.approach,label:(delivery?'Entrega · ':'')+s.name});
export const doorPin=(home:Dwelling):MapPin=>({
  ...buildingPoint(home.plan,home.gate.x,home.plan.d/2+.62),label:'Casa '+(home.id+1),
});
export const animalPin=(a:MapAnimal):MapPin=>({x:a.x,z:a.z,label:animalName[a.kind]});
export const fixturePin=(home:Dwelling,f:Fixture):MapPin=>({
  ...fixturePoint(home,f),label:FIXTURE_NAMES[f.kind]+' · Casa '+(home.id+1),
});

export function floorAt(p:Vec2,homes:readonly Dwelling[]){
  return homes.find(h=>{
    const b=h.plan;
    if(Math.abs(p.x-b.x)+Math.abs(p.z-b.z)>b.w+b.d)return false;
    const q=localPoint(b,p.x,p.z);
    return Math.abs(q.x)<=b.w/2&&Math.abs(q.z)<=b.d/2;
  });
}

export type MapPick={pin:MapPin}|{reason:string};
export function selectGround(p:Vec2,env:{
  inside:(x:number,z:number)=>boolean;
  blocked:(x:number,z:number)=>boolean;
  homes:readonly Dwelling[];
  buildings:readonly Obstacle[];
  stations:readonly Station[];
  ppm:number;
}):MapPick{
  if(!Number.isFinite(p.x)||!Number.isFinite(p.z)||!env.inside(p.x,p.z))return {reason:'Marque dentro da linha tracejada.'};
  // Click a footprint to seek its working entrance. At regional scales a
  // millimetre can cover several homes, so only snap to legible footprints.
  if(env.ppm>=1){
    const h=floorAt(p,env.homes);
    if(h)return {pin:doorPin(h)};
    const stall=env.stations.find(s=>s.colliders.some(c=>insideObstacle(p.x,p.z,c,.14)));
    if(stall)return {pin:stationPin(stall)};
  }
  if(env.blocked(p.x,p.z)||(!env.homes.length&&env.buildings.some(b=>insideObstacle(p.x,p.z,b)))){
    return {reason:'Sem acesso aqui. Toque em terra firme ou em uma entrada.'};
  }
  return {pin:{x:p.x,z:p.z,label:'Meu destino'}};
}

/** Small, scale-aware conventions on the floor plan. These stay anchored to
 * the household object being interacted with, including on rotated lots. */
function furnish(ctx:CanvasRenderingContext2D,f:Fixture,ppm:number){
  const {x,z,radius:r,kind}=f;
  ctx.strokeStyle='#684432';ctx.lineWidth=.85/ppm;
  if(kind==='mat'){
    ctx.fillStyle='#c0905e';ctx.fillRect(x-.91,z-.37,1.82,.74);
    ctx.strokeRect(x-.91,z-.37,1.82,.74);
    ctx.fillStyle='#7b392d';
    for(const d of [-.71,.71])ctx.fillRect(x+d-.064,z-.37,.128,.74);
    if(ppm>16){
      ctx.fillStyle='#fee5a980';
      for(let i=-2;i<=2;i++)ctx.fillRect(x-.59,z+i*.123,1.18,.04);
    }
    return;
  }
  const palette={water:'#31818b',mill:'#948671',grain:'#b47b32',lamp:'#885223',oven:'#ad4f32'};
  ctx.fillStyle=palette[kind];ctx.beginPath();ctx.arc(x,z,r,0,2*Math.PI);ctx.fill();ctx.stroke();
  if(ppm*r<3.1)return;
  ctx.fillStyle=kind==='oven'?'#522f21':kind==='mill'?'#554b3e':'#ffda83';
  if(kind==='grain'){
    for(let i=0;i<6;i++){
      const a=i*Math.PI/3;
      ctx.beginPath();ctx.arc(x+Math.cos(a)*r*.5,z+Math.sin(a)*r*.5,r*.145,0,2*Math.PI);ctx.fill();
    }
  }else if(kind==='water'){
    ctx.strokeStyle='#bcf2ef';ctx.beginPath();ctx.arc(x,z,r*.6,-Math.PI,-.64);ctx.stroke();
  }else{
    ctx.beginPath();ctx.arc(x,z,r*(kind==='oven'?.56:kind==='mill'?.25:.5),0,2*Math.PI);ctx.fill();
    if(kind==='mill'){
      ctx.strokeStyle='#efe4cb';ctx.beginPath();ctx.arc(x,z,r*.66,0,2*Math.PI);ctx.stroke();
    }
  }
}

/** Plan and radar share the actual footprints. Local +Z faces the street.
 * The rotation sign is reversed on a north-up canvas. Use a floor section
 * through the walls so the overhead lintels never seal an entrance. */
export function drawVillage(ctx:CanvasRenderingContext2D,screen:Screen,ppm:number,width:number,height:number,
  homes:readonly Dwelling[],stations:readonly Station[],radar=true){
  ctx.save();
  const detailed=!radar&&ppm>=3.6,interior=!radar&&ppm>=9;
  for(const home of homes){
    const b=home.plan,p=screen(b),r=ppm*((b.w+b.d)*.5+2);
    if(p.x< -r||p.y< -r||p.x>width+r||p.y>height+r)continue;
    ctx.save();ctx.translate(p.x,p.y);ctx.rotate(-b.rot);ctx.scale(ppm,ppm);
    const x=-b.w*.5,z=-b.d*.5;
    if(ppm<.84){
      ctx.fillStyle='#684b35';ctx.fillRect(x,z,b.w,b.d);
    }else{
      const weight=1/ppm;
      ctx.fillStyle='#50321f31';ctx.fillRect(x+.36,z+.41,b.w,b.d);
      ctx.fillStyle=detailed?'#f1d7a5':'#dcb981';ctx.fillRect(x,z,b.w,b.d);
      ctx.fillStyle=detailed?'#d1ac77':radar?'#705039':'#866345';
      ctx.fillRect(x,z,b.w,home.partition-z);
      if(!detailed){
        ctx.lineWidth=Math.max(weight,.32);ctx.strokeStyle=radar?'#604c39':'#795533';ctx.strokeRect(x,z,b.w,b.d);
        if(ppm>=2){
          ctx.fillStyle='#f5d9a8';ctx.fillRect(home.gate.x-home.gate.width/2,-z-weight,home.gate.width,weight*2);
        }
      }else{
        if(interior){
          ctx.fillStyle='#dac093';ctx.strokeStyle='#795533b0';ctx.lineWidth=weight*.85;
          for(const s of home.steps){ctx.fillRect(s.x-s.w/2,s.z-s.d/2,s.w,s.d);ctx.strokeRect(s.x-s.w/2,s.z-s.d/2,s.w,s.d);}
          for(const f of home.fixtures)furnish(ctx,f,ppm);
          const gate=home.gate,x0=gate.x-gate.width/2;
          ctx.strokeStyle='#936139';ctx.lineWidth=weight;
          ctx.beginPath();ctx.moveTo(x0,gate.z);ctx.lineTo(x0,gate.z-gate.width);
          ctx.arc(x0,gate.z,gate.width,-Math.PI/2,0);ctx.stroke();
        }
        ctx.fillStyle='#563a25';
        for(const part of home.walls)if(part.bottom<.02)ctx.fillRect(part.x-part.w/2,part.z-part.d/2,part.w,part.d);
        for(const post of home.posts)ctx.fillRect(post.x-post.w/2,post.z-post.d/2,post.w,post.d);
        if(interior){
          ctx.fillStyle='#d9b680';
          for(const o of home.openings)if(o.kind==='window')ctx.fillRect(o.x-o.width/2,o.z-.062,o.width,.124);
        }
      }
    }
    ctx.restore();
  }
  for(const s of stations){
    const p=screen(s),r=ppm*2;
    if(p.x< -r||p.y< -r||p.x>width+r||p.y>height+r)continue;
    if(detailed){
      ctx.save();ctx.translate(p.x,p.y);ctx.rotate(-s.rot);
      const b=s.colliders[0];
      ctx.fillStyle=s.kind==='well'?'#317479':s.kind==='seat'?'#8a6038':'#b3643e';
      ctx.strokeStyle='#563a25';ctx.lineWidth=.9;
      ctx.beginPath();
      if(s.kind==='well')ctx.arc(0,0,b.hx*ppm,0,Math.PI*2);else ctx.rect(-b.hx*ppm,-b.hz*ppm,2*b.hx*ppm,2*b.hz*ppm);
      ctx.fill();ctx.stroke();ctx.restore();
    }else if(ppm>=.8&&s.kind!=='seat'){
      ctx.fillStyle=s.kind==='well'?'#205f66':'#994429';
      ctx.beginPath();ctx.arc(p.x,p.y,Math.min(4.8,1.65*ppm),0,Math.PI*2);ctx.fill();
      ctx.strokeStyle='#f4e5be';ctx.lineWidth=.94;ctx.stroke();
    }
  }
  ctx.restore();
}
