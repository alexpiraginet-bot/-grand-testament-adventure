import {collideFragments} from './shard-contact.ts';
import {rng} from './world-layout.ts';
import {fractureKit,type ClayKind,type ShardShape} from './handwork-clay.ts';
import type {Point3} from './handwork-physics.ts';

type Body=Point3&{id:number;vx:number;vz:number;yaw:number};
export type Shard=Point3&{
  shape:ShardShape;vx:number;vy:number;vz:number;yaw:number;spin:number;
  tilt:number;tumble:number;rest:number;floor:number;sleep:boolean;normalX:number;normalZ:number;
};
export type Breakage=Point3&{kind:ClayKind;id:number;time:number;parts:Shard[];rest:boolean};
export const WORKSHOP_HZ=100;
const substeps=(advanced:boolean)=>advanced?2:1;
export const debrisHz=(advanced:boolean)=>WORKSHOP_HZ*substeps(advanced);
export const MAX_BREAKS=2;
export const CLEANUP=14;
export const canSweep=(b:Breakage)=>b.rest&&b.time<CLEANUP-1;
const TAU=2*Math.PI;
function support(shape:ShardShape,tilt:number){
  const c=Math.cos(tilt),s=Math.sin(tilt);
  let dy=0;
  for(const vertex of shape.supports)dy=Math.max(dy,vertex[2]*s-vertex[1]*c);
  return dy;
}

type Floor=(x:number,z:number)=>number;
type Pass=(x:number,z:number,r:number,y:number)=>boolean;
/** Secondary bodies use a small conservative hull against scenery. Their
 * vertical support uses all corners of the actual curved fragment. They
 * never become obstacles for people, doors or other loose pottery. */
export class DebrisField{
  breaks:Breakage[]=[];
  advanced=false;
  contacts=0;
  get hz(){return debrisHz(this.advanced);}
  private floor:Floor;
  private pass:Pass;
  constructor(floor:Floor,pass:Pass){this.floor=floor;this.pass=pass;}
  sweep(id:number){
    const i=this.breaks.findIndex(b=>b.id===id);
    if(i>=0)this.breaks.splice(i,1);
  }
  split(kind:ClayKind,v:Body,speed:number){
    const rand=rng(v.id*1877+Math.round(310*speed)+45);
    const c=Math.cos(v.yaw),s=Math.sin(v.yaw);
    const parts:Shard[]=[];
    const b={kind,id:v.id,x:v.x,y:v.y,z:v.z,parts,time:0,rest:false};
    for(const shape of fractureKit(kind)){
      const dx=c*shape.x+s*shape.z,dz=c*shape.z-s*shape.x;
      let r=1;
      // Close to a wall, a tilted piece has a larger conservative sphere
      // than its original share of the jar. Start it just inside the rim.
      while(r>0&&!this.pass(v.x+dx*r,v.z+dz*r,shape.radius,v.y))r-=.25;
      const x=v.x+dx*r,z=v.z+dz*r,floor=this.floor(x,z);
      const dir=Math.atan2(dz,dx)+(rand()-.5)*.8;
      const eject=Math.min(speed,6)*(.095+.25*rand());
      const tumble=(rand()-.5)*22;
      const rest=rand()>.55?0:-Math.PI;
      parts.push({shape,x,z,floor,y:Math.max(v.y+shape.y,floor+support(shape,shape.tilt)),
        vx:v.vx*.29+Math.cos(dir)*eject,vz:v.vz*.29+Math.sin(dir)*eject,
        vy:.34+rand()*Math.min(speed*.27,1.64),tilt:shape.tilt,tumble,rest,
        yaw:shape.yaw+v.yaw,spin:(rand()-.5)*19,sleep:false,normalX:0,normalZ:0});
    }
    if(this.breaks.length===MAX_BREAKS)this.breaks.shift();
    this.breaks.push(b);
  }
  step(dt:number){
    if(!(dt>0)||!Number.isFinite(dt))return;
    const count=substeps(this.advanced);
    for(let i=0;i<count;i++)this.integrate(dt/count);
  }
  private integrate(dt:number){
    for(let i=this.breaks.length-1;i>=0;i--){
      const b=this.breaks[i];
      b.time+=dt;
      if(b.time>=CLEANUP){this.breaks.splice(i,1);continue;}
      if(b.rest)continue;
      b.rest=true;
      // Only couple fragments from the same fracture. The first 40 ms
      // let the radial impulse separate the originally interlocked edges.
      if(this.advanced&&b.time>=.04){
        for(let a=0;a<b.parts.length;a++)for(let k=a+1;k<b.parts.length;k++){
          if(collideFragments(b.parts[a],b.parts[k]))this.contacts++;
        }
      }
      for(const v of b.parts){
        if(v.sleep)continue;
        const r=v.shape.radius;
        const x=v.x+v.vx*dt,z=v.z+v.vz*dt;
        if(this.pass(x,z,r,v.y)){
          v.x=x;v.z=z;
          v.floor=this.floor(x,z);
        }else{v.vx*=-.24;v.vz*=-.24;}
        v.vy-=9.81*dt;
        v.y+=v.vy*dt;
        v.yaw+=v.spin*dt;
        v.tilt+=v.tumble*dt;
        const min=v.floor+support(v.shape,v.tilt);
        if(v.y<=min||b.time>1.2){
          const collision=Math.max(0,-v.vy);
          v.vy=collision>.55?.24*collision:0;
          // Impacts dissipate once. Sliding and angular damping act per
          // unit of time, independent of the selected number of substeps.
          const brake=collision>.55?.55:this.advanced?Math.sqrt(.78):.78;
          v.spin*=brake;v.tumble*=brake;
          v.vx*=brake;v.vz*=brake;
          // Angular spring into the nearest face. Do not take another
          // revolution if the shard has already tumbled in flight.
          const delta=((v.rest-v.tilt)%TAU+TAU*1.5)%TAU-Math.PI;
          v.tilt+=delta*(this.advanced?1-Math.sqrt(.68):.32);
          if((collision<=.55&&Math.abs(delta)<.02&&Math.hypot(v.vx,v.vz)<.025)||b.time>1.2){
            v.tilt=v.rest;
            v.vx=v.vy=v.vz=v.tumble=v.spin=0;
            v.normalZ=Math.atan2(this.floor(v.x+r,v.z)-this.floor(v.x-r,v.z),2*r);
            v.normalX=-Math.atan2(this.floor(v.x,v.z+r)-this.floor(v.x,v.z-r),2*r);
            v.sleep=true;
          }
          const normalY=Math.max(.7,Math.cos(v.normalX)*Math.cos(v.normalZ));
          v.y=v.floor+support(v.shape,v.tilt)/normalY;
        }
        if(!v.sleep)b.rest=false;
      }
    }
  }
}
