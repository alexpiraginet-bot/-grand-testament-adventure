import type {Vec2} from './missions.ts';
import type {Segment} from './world-layout.ts';

export type Trail = {readonly points:readonly Vec2[]; readonly width?:number};
const BIN=48,PAD=7;
const key=(x:number,z:number)=>x+z*65536;
const clamp=(x:number)=>Math.max(0,Math.min(x,1));
type Index=Map<number,Segment[]>;
const indices=new WeakMap<readonly Trail[],Index>();

/** Share the static road index between the distant groves and the close
 * ground cover. A four-metre ground-cover tile fits in a single bin. */
export function trailIndex(lines:readonly Trail[]){
  const found=indices.get(lines),bins:Index=found??new Map();
  if(!found){
    for(const line of lines){
      const r=(line.width??4.8)/2;
      if(!Number.isFinite(r)||r<0)continue;
      const margin=r+PAD;
      for(let k=1;k<line.points.length;k++){
        const a=line.points[k-1],b=line.points[k];
        if(!Number.isFinite(a.x+a.z+b.x+b.z))continue;
        // Limit the number of empty bins touched by long diagonal segments.
        const dx=b.x-a.x,dz=b.z-a.z,n=Math.max(1,Math.ceil(Math.hypot(dx,dz)/BIN));
        for(let i=0;i<n;i++){
          const ax=a.x+dx*i/n,az=a.z+dz*i/n,bx=a.x+dx*(i+1)/n,bz=a.z+dz*(i+1)/n;
          const x0=Math.floor((Math.min(ax,bx)-margin)/BIN),x1=Math.floor((Math.max(ax,bx)+margin)/BIN);
          const z0=Math.floor((Math.min(az,bz)-margin)/BIN),z1=Math.floor((Math.max(az,bz)+margin)/BIN);
          const body={ax,az,bx,bz,r};
          for(let j=z0;j<=z1;j++)for(let i=x0;i<=x1;i++){
            const id=key(i,j),bin=bins.get(id);
            if(bin)bin.push(body);else bins.set(id,[body]);
          }
        }
      }
    }
    indices.set(lines,bins);
  }
  const at=(x:number,z:number)=>bins.get(key(Math.floor(x/BIN),Math.floor(z/BIN)));
  function clear(x:number,z:number,margin:number){
    const paths=at(x,z);
    if(paths)for(const s of paths){
      const dx=s.bx-s.ax,dz=s.bz-s.az,l=dx*dx+dz*dz;
      const u=l?clamp(((x-s.ax)*dx+(z-s.az)*dz)/l):0;
      if((x-s.ax-u*dx)**2+(z-s.az-u*dz)**2<(s.r+margin)**2)return false;
    }
    return true;
  }
  return {size:bins.size,at,clear};
}
