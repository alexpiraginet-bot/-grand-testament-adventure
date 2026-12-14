import type {Contact} from './free-boat-water.ts';
import {CREW_KG} from './hull-response.ts';

/** Relative lateral launch speed. Use the same value for the swimmer
 * and the vessel, which now carries one fewer occupant. */
export const OVERBOARD_SPEED=4.25;
export const recoil=(side:number,loadedKg:number)=>
  -side*OVERBOARD_SPEED*CREW_KG/Math.max(1,loadedKg-CREW_KG);

type Body={heading:number;speed:number;sway:number};
type Partner=Body&{response:{massKg:number};anchored:boolean;heel?:(impulse:number)=>void};
export type HullImpact={kind:'fleet'|'pier';speed:number;impulse:number;id?:number};
const axis=(angle:number,nx:number,nz:number)=>{
  const s=Math.sin(angle),c=Math.cos(angle);
  return {f:s*nx-c*nz,r:c*nx+s*nz};
};

/** Resolve only inward relative velocity along the swept contact normal.
 * The mooring takes the reaction for fixed boats and piers. Drift is
 * integrated by the other pilot, without translating either vessel here. */
export class BoatContacts {
  private last=-Infinity;
  time=0;
  boats?:ReadonlyMap<number,Partner>;
  notify?:(impact:HullImpact)=>void;
  count=0;
  latest?:HullImpact;
  resolve(p:Body,kg:number,h:Contact,angle=p.heading){
    if(h.kind!=='fleet'&&h.kind!=='pier')return false;
    const {nx,nz}=h;
    const other=h.kind==='fleet'&&h.id!==undefined?this.boats?.get(h.id):undefined;
    // An anchor that has finished biting keeps its bed position. The
    // tension checks translation, but the hull can still roll on its line.
    const q=other?.anchored&&Math.hypot(other.speed,other.sway)>.015?other:undefined;
    const a=axis(angle,nx,nz),b=q?axis(q.heading,nx,nz):undefined;
    const closing=(q&&b?q.speed*b.f+q.sway*b.r:0)-p.speed*a.f-p.sway*a.r;
    if(closing<=0)return true;
    // Soften only the restitution at docking speed. A boat can still
    // slide along a post or immediately reverse with either helm.
    const elastic=(h.kind==='pier'?.19:.24)*Math.min(1,Math.max(0,(closing-.18)/.5));
    const impulse=(1+elastic)*closing/(1/kg+(q?1/q.response.massKg:0));
    p.speed+=impulse*a.f/kg;p.sway+=impulse*a.r/kg;
    if(q&&b){
      q.speed-=impulse*b.f/q.response.massKg;
      q.sway-=impulse*b.r/q.response.massKg;
    }
    if(other?.anchored&&closing>.18){
      const across=nx*Math.cos(other.heading)+nz*Math.sin(other.heading);
      other.heel?.(-impulse*across);
    }
    if(closing>.38&&this.time-this.last>.375){
      this.last=this.time;this.count++;
      this.latest={kind:h.kind,id:h.id,speed:closing,impulse};
      this.notify?.(this.latest);
    }
    return true;
  }
}
