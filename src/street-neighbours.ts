import type {Vec2} from './missions.ts';
import type {Resident} from './residents.ts';
import {squared,PEDESTRIAN_RADIUS} from './street-space.ts';

// Each resident occupies one cell. The index moves with pedestrians and is
// shared by social placement, steering, hero contact and animal avoidance.
const axis=(n:number)=>Math.floor(n/3);
const key=(x:number,z:number)=>x+z*32768;
const cell=(p:Vec2)=>key(axis(p.x),axis(p.z));

export class StreetNeighbours {
  private bins=new Map<number,Resident[]>();
  add(r:Resident){
    const id=cell(r),list=this.bins.get(id);
    if(list)list.push(r);else this.bins.set(id,[r]);
  }
  remove(r:Resident){
    const k=cell(r),list=this.bins.get(k);
    if(!list)return;
    const at=list.indexOf(r);
    if(at>=0)list.splice(at,1);
    if(!list.length)this.bins.delete(k);
  }
  move(r:Resident,to:Vec2){
    const k=cell(r),other=cell(to);
    if(k!==other)this.remove(r);
    r.x=to.x;r.z=to.z;
    if(k!==other)this.add(r);
  }
  collect(p:Vec2,range:number,result:Resident[]){
    result.length=0;
    const z1=axis(p.z+range),x1=axis(p.x+range);
    for(let j=axis(p.z-range);j<=z1;j++)for(let i=axis(p.x-range);i<=x1;i++){
      const bin=this.bins.get(key(i,j));if(!bin)continue;
      for(const r of bin)if(p!==r&&squared(p,r)<range*range)result.push(r);
    }
    return result;
  }
  blocked(x:number,z:number,radius:number,from?:Vec2){
    const d=radius+PEDESTRIAN_RADIUS,z1=axis(z+d),x1=axis(x+d);
    for(let j=axis(z-d);j<=z1;j++)for(let i=axis(x-d);i<=x1;i++){
      const bin=this.bins.get(key(i,j));if(!bin)continue;
      for(const r of bin){
        const dd=(r.x-x)**2+(r.z-z)**2;
        if(dd<d*d&&(!from||dd<squared(r,from)))return true;
      }
    }
    return false;
  }
}
