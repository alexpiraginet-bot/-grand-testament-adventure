import * as THREE from 'three/webgpu';
import {rng,type Obstacle} from './world-layout.ts';
import {Faces,material,tint,type Frame} from './village-geometry.ts';
import {facadePoint} from './quarter-masonry.ts';
import {loom,hangingRug} from './quarter-cloth.ts';
import {renderedGroundHeight} from './village-house-placement.ts';
import type {Station} from './market-layout.ts';
import type {Terrain} from './terrain.ts';
import type {Dwelling} from './dwelling-plan.ts';
import type {HouseMaps} from './facade-materials.ts';
import type {QuarterKit} from './quarter-kit.ts';

const tau=2*Math.PI;
function pins(){
  const f=new Faces(.8),wood=tint(0xb8a07b,1.38),hemp=tint(0xdfbc88,1.67);
  f.pole([0,-1,0],[0,.11,0],.051,wood,7,.82);
  for(let j=0;j<5;j++){
    const z=(j-2)*.016;
    f.lathe(0,z,0,[[.044,0],[.06,.007],[.054,.017]],j===4?tint(0xb39161):hemp,7);
  }
  f.pole([.041,0,.021],[.053,-.224,.06],.013,hemp,4,.57);
  return f.geometry();
}
function rope(){
  const f=new Faces(.62);
  const color=tint(0xedcb8a);
  for(let i=0;i<7;i++)f.pole([-.503+1.006*i/7,0,0],[-.503+1.006*(i+1)/7,0,0],.012,color,5,1);
  return f.geometry();
}
function lashings(){
  const f=new Faces(.43);
  const twine=tint(0xc29d6b,1.46);
  for(let i=0;i<3;i++){
    f.lathe(0,.015*i,0,[[.068,.001],[.085,.009],[.076,.014]],twine,10);
  }
  for(let k=0;k<12;k++){
    const t=k*tau/12,t2=(k+1)*tau/12;
    f.pole([.081*Math.cos(t),-.11+.166*Math.sin(t),.081*Math.sin(t)],
      [.081*Math.cos(t2),-.11+.166*Math.sin(t2),.081*Math.sin(t2)],.009,twine,4,.99);
  }
  f.pole([.054,-.232,-.037],[.03,-.38,-.084],.008,twine,4,.91);
  return f.geometry();
}

type Point=Pick<Frame,'x'|'y'|'z'>;
const brow=(h:Dwelling)=>h.walls.find(p=>p.z===h.gate.z)!.top;
const support=(h:Dwelling,s:number)=>facadePoint(h.plan,s*(h.plan.w/2-.27),brow(h),h.plan.d/2-.162);
const line=(a:Point,b:Point)=>{
  const dx=b.x-a.x,dz=b.z-a.z,dy=b.y-a.y,d=Math.hypot(dx,dz);
  return {rot:Math.atan2(-dz,dx),len:Math.hypot(d,dy),angle:Math.atan2(dy,d),
    x:(a.x+b.x)/2,y:(a.y+b.y)/2,z:(a.z+b.z)/2};
};

/** Drying lines join opposing corners, never the middle of a gate.
 * At a change in direction the cloth itself is the load. The line is
 * straight across its selvage, with a catenary-like droop between loads. */
export function dryingLines(kit:QuarterKit,t:Terrain,homes:Dwelling[],stations:Station[],maps:HouseMaps,mobile:boolean,boxes:Obstacle[]=[]){
  const wood=material(maps.wood,.64),cloth=loom(mobile);
  const post=kit.register('Estacas das coberturas',pins(),wood,39,150);
  const cord=kit.register('Cordas estendidas',rope(),wood,39,390,false,undefined,'line');
  const ties=kit.register('Voltas de sisal',lashings(),wood,13,260);
  const colours=[0xe3d2b9,0xb4beb3,0xd3b08f,0xd6be98,0xdcd5c6,0xe8d9c6,0xf5e1bc];
  const rugs=Array.from({length:mobile?2:3},(_,i)=>{
    const {geometry,breeze}=hangingRug(i,mobile);
    return kit.register('Panos tingidos '+(i+1),geometry,cloth,32,112,true,breeze,'sheet');
  });
  const used=new Set<number>(),spans:{a:number;b:number;length:number;clearance:number}[]=[];
  const anchors=homes.flatMap(h=>[-1,1].map(sign=>({h,point:support(h,sign)})));
  const r=rng(313553);
  for(const a of anchors){
    const ah=a.h;
    if(used.has(ah.id))continue;
    const keyPair=ah.id===5?44:ah.id===7?46:null;
    if(!keyPair&&r()>.117)continue;
    const fwd=ah.plan.rot;
    let best:typeof a|undefined,score=Infinity;
    for(const b of anchors){
      if(ah.id===b.h.id||used.has(b.h.id)||(keyPair&&b.h.id!==keyPair))continue;
      const dx=b.point.x-a.point.x,dz=b.point.z-a.point.z;
      const d=Math.hypot(dx,dz);
      if(d<3||d>9.35||d>=score||Math.cos(fwd-b.h.plan.rot)>-.72)continue;
      if(dx*Math.sin(fwd)+dz*Math.cos(fwd)<d*.76)continue;
      if(Math.abs(a.point.y-b.point.y)>1.22)continue;
      best=b;score=d;
    }
    if(!best)continue;
    const b=best;
    let floor=-Infinity;
    for(let i=0;i<=9;i++)floor=Math.max(floor,renderedGroundHeight(t,(i*a.point.x+(9-i)*b.point.x)/9,(i*a.point.z+(9-i)*b.point.z)/9));
    const sag=.16+score*.028;
    const height=Math.max(a.point.y+.42,b.point.y+.42,floor+3.63+sag);
    if(height-Math.min(a.point.y,b.point.y)>2.1)continue;
    const sample=(u:number)=>({x:a.point.x+(b.point.x-a.point.x)*u,
      y:height-sag*Math.sin(u*Math.PI),z:a.point.z+(b.point.z-a.point.z)*u});
    const width=1/score;
    const spansLeft=ah.id===5?[[.11,.78],[.26,.505],[.72,.83]]:
      ah.id===7?[[.32,.71],[.55,.84]]:[[.12,.73],[.39,.89],[.7,.55]];
    let prev=sample(0);
    const tie=(p:Point)=>{
      const l=line(prev,p);if(l.len>.006)cord.at(l,undefined,l.len,1,1,0,l.angle);
      prev=p;
    };
    post.at({...a.point,y:height},undefined,1,height-a.point.y+.18,1);
    post.at({...b.point,y:height},undefined,1,height-b.point.y+.18,1);
    for(const [u,length] of spansLeft){
      if((u+length*width)>.964)continue;
      const l=sample(u),right=sample(u+length*width),m=line(l,right);
      tie(l);tie(right);
      const index=Math.floor(r()*rugs.length);
      rugs[index].at(m,tint(colours[Math.floor(r()*colours.length)],1.36),m.len,.42+r()*.342,.87,0,m.angle);
    }
    tie(sample(1));
    spans.push({a:ah.id,b:b.h.id,length:score,clearance:height-sag-floor-.92});
    used.add(ah.id);used.add(b.h.id);
  }

  // Bindings on the existing porch posts follow their true top and foot.
  for(const box of boxes){
    if(box.hx!==.09||box.hz!==.09||box.top===undefined||box.bottom===undefined)continue;
    const post={...box,y:box.top-.21};
    ties.at(post,undefined,.936,.732,.936);
    if(!mobile)ties.at({...post,y:box.bottom+1.453},undefined,.979,1.237,.979);
  }

  // Under the market shade, panels braced at the rear corners give the
  // stall depth while leaving the vendor and customer free to face each other.
  for(const s of stations){
    if(!s.canopy)continue;
    const y=2.363,z=-1.188;
    const a=facadePoint(s,-1.236,y,z),b=facadePoint(s,1.236,y,z);
    cord.at(facadePoint(s,0,y,z),undefined,2.48,1.4,1.4);
    for(const pin of [a,b])cord.at(facadePoint(pin,0,0,.112,Math.PI/2),undefined,.255,1.3,1.3);
    for(const side of [-1,1]){
      ties.at(facadePoint(s,side*1.236,1.715,.94),undefined,.77,.87,.77);
      const k=(s.id+(side>0?1:0))%rugs.length;
      const clothColor=s.kind==='bakery'?0xe4cba9:colours[s.id%colours.length];
      rugs[k].at(facadePoint(s,.881*side,y,z),tint(clothColor,1.04),.684,side===1?1.46:1.29,.73);
    }
    if(s.kind==='bakery'||s.id%4===1)rugs[2%rugs.length].at(facadePoint(s,0,y,z-.063),tint(0xdfd7c8,1.23),1.065,1.41,.96);
    if(s.kind==='bakery'||s.id%4===1){
      for(const side of [-1,1]){
        const bracket=facadePoint(s,side*.54,y,z-.029,Math.PI/2);
        cord.at(bracket,undefined,.082,1,1);
      }
    }
  }
  return {spans};
}
