import type {Vec2} from './missions.ts';
import type {Obstacle,Segment} from './world-layout.ts';
import {buildingPoint} from './world-layout.ts';
import {districtStreets} from './districts.ts';
import {animalYards} from './animal-care.ts';
import {renderedGroundHeight} from './village-house-placement.ts';
import type {StreetPlan} from './residents.ts';

export const PEDESTRIAN_RADIUS=.335;
export const squared=(a:Vec2,b:Vec2)=>(a.x-b.x)**2+(a.z-b.z)**2;
export function segmentDistance2(p:Vec2,a:Vec2,b:Vec2){
  const x=b.x-a.x,z=b.z-a.z,n=x*x+z*z;
  const u=n?Math.max(0,Math.min(1,((p.x-a.x)*x+(p.z-a.z)*z)/n)):0;
  return (p.x-a.x-x*u)**2+(p.z-a.z-z*u)**2;
}

type Bound={x:number;z:number;hx:number;hz:number;c:number;s:number;radius2:number;seen:number;reserved:boolean};
const cell=(n:number)=>Math.floor(n/6);
const key=(x:number,z:number)=>x+8192*z;

// Intersect the entire movement in box coordinates, including the corners.
// Lean broad phase: no sets, strings or repeated sin/cos in the render loop.
function hit(p:Vec2,q:Vec2,b:Bound){
  if(b.radius2)return segmentDistance2(b,p,q)<=b.radius2;
  const ox=p.x-b.x,oz=p.z-b.z;
  const x=ox*b.c-oz*b.s,z=ox*b.s+oz*b.c;
  if(Math.abs(x)<=b.hx&&Math.abs(z)<=b.hz)return true;
  if(p===q)return false;
  const vx=q.x-p.x,vz=q.z-p.z;
  const dx=vx*b.c-vz*b.s,dz=vx*b.s+vz*b.c;
  let enter=0,leave=1;
  if(Math.abs(dx)<1e-10){
    if(Math.abs(x)>b.hx)return false;
  }else{
    const a=(-b.hx-x)/dx,d=(b.hx-x)/dx;
    enter=Math.max(enter,Math.min(a,d));leave=Math.min(leave,Math.max(a,d));
    if(enter>leave)return false;
  }
  if(Math.abs(dz)<1e-10)return Math.abs(z)<=b.hz;
  const a=(-b.hz-z)/dz,d=(b.hz-z)/dz;
  return Math.max(enter,Math.min(a,d))<=Math.min(leave,Math.max(a,d));
}

export class StreetSpace {
  private grid=new Map<number,Bound[]>();
  private query=0;
  private terrain:StreetPlan['terrain'];
  constructor({terrain,obstacles,market,work,routes,story,homes}:StreetPlan){
    this.terrain=terrain;
    const store=(b:Bound,extent:number)=>{
      for(let z=cell(b.z-extent);z<=cell(b.z+extent);z++)
        for(let x=cell(b.x-extent);x<=cell(b.x+extent);x++){
          const i=key(x,z),at=this.grid.get(i);
          if(!at)this.grid.set(i,[b]);else at.push(b);
        }
    };
    const box=({x,z,hx,hz,rot}:Obstacle,pad:number,reserved:boolean)=>{
      hx+=pad;hz+=pad;
      store({x,z,hx,hz,c:Math.cos(rot),s:Math.sin(rot),radius2:0,seen:0,reserved},Math.hypot(hx,hz));
    };
    const disk=({x,z}:Vec2,r:number)=>store({x,z,hx:r,hz:r,c:1,s:0,radius2:r*r,seen:0,reserved:true},r);
    const clearLane=({ax,az,bx,bz,r}:Segment)=>{
      const d=Math.hypot(bx-ax,bz-az);
      if(d<.02){disk({x:ax,z:az},Math.max(.85,r));return;}
      // Keep the walking line open for a running hero and a trailing companion.
      box({x:(ax+bx)*.5,z:(az+bz)*.5,hx:d*.5+.66,hz:.795,rot:Math.atan2(az-bz,bx-ax)},0,true);
    };
    for(const b of obstacles)box(b,PEDESTRIAN_RADIUS,false);
    // Also leave room to stand in front of the door after the final step.
    for(const h of homes)disk(buildingPoint(h.plan,h.gate.x,h.plan.d/2+1.06),.83);
    for(const s of market){
      disk(s.approach,s.merchant?1.66:1.06);
      if(!s.merchant)continue;
      // Leave the exchange point, actor's hands and shot reverse angle clear.
      const first=s.id===0,front=first?9.35:2.8;
      box({...buildingPoint(s,0,front*.5),hx:first?.95:.84,hz:front*.5,rot:s.rot},0,true);
      if(!first)box({...buildingPoint(s,0,4.3),hx:.54,hz:1.5,rot:s.rot},0,true);
      disk(s.merchant,.94);
    }
    for(const w of work??[])disk(w.approach,1.08);
    for(const s of routes)clearLane(s);
    if(story)for(const s of story)clearLane(s);
    for(const s of districtStreets)if(s.ax!==s.bx||s.az!==s.bz)clearLane(s);
    const {start,simao,beach}=terrain.meta.points;
    disk({x:start[0],z:start[1]},3.2);
    // The first story shot starts south-facing with the eye behind the hero.
    box({x:start[0],z:start[1]-3.88,hx:.94,hz:1.16,rot:0},0,true);
    disk({x:simao[0],z:simao[1]},2.8);
    disk({x:beach[0],z:beach[1]},2.5);
    for(const yard of animalYards(start))disk(yard,yard.radius+.52);
  }
  height(p:Vec2){return renderedGroundHeight(this.terrain,p.x,p.z);}
  blocked(a:Vec2,b:Vec2,vendor=false){
    const stamp=++this.query;
    const x0=cell(Math.min(a.x,b.x)),x1=cell(Math.max(a.x,b.x));
    const z0=cell(Math.min(a.z,b.z)),z1=cell(Math.max(a.z,b.z));
    for(let z=z0;z<=z1;z++)for(let x=x0;x<=x1;x++){
      const bins=this.grid.get(key(x,z));if(!bins)continue;
      for(const body of bins){
        if(body.seen===stamp||vendor&&body.reserved)continue;
        body.seen=stamp;
        if(hit(a,b,body))return true;
      }
    }
    return false;
  }
  // A trail can cross a steep hillside on a gentle contour. Test the
  // longitudinal grade, water and the full swept body. Use the same rule
  // when yielding to a pedestrian and when planning the initial route.
  roadClear(a:Vec2,b:Vec2){
    if(this.blocked(a,b))return false;
    const d=Math.sqrt(squared(a,b)),n=Math.max(1,Math.ceil(d/8));
    let y=this.height(a);
    if(!(y>.22))return false;
    for(let i=1;i<=n;i++){
      const v=this.height(i===n?b:{x:a.x+(b.x-a.x)*i/n,z:a.z+(b.z-a.z)*i/n});
      if(!(v>.22)||Math.abs(v-y)>.32*d/n+.025)return false;
      y=v;
    }
    return true;
  }
  // The rendering terrain interpolates two triangles per height cell, so
  // a walk should follow their actual surface instead of a bilinear sample.
  clear(a:Vec2,b:Vec2,vendor=false){
    const t=this.terrain;
    if(this.blocked(a,b,vendor)||!t.inside(b.x,b.z,60)||t.slopeAt(b.x,b.z)>=.165)return false;
    let y=this.height(a);
    if(!Number.isFinite(y)||y<=.06)return false;
    const n=Math.ceil(Math.sqrt(squared(a,b))/.56);
    for(let i=1;i<=n;i++){
      const p=i===n?b:{x:a.x+(b.x-a.x)*i/n,z:a.z+(b.z-a.z)*i/n};
      const h=this.height(p);
      if(!Number.isFinite(h)||h<=.06||Math.abs(h-y)>.145)return false;
      y=h;
    }
    return true;
  }
}
