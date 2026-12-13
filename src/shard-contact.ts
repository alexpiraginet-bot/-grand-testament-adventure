import type {Shard} from './handwork-fracture.ts';
import type {ShardShape} from './handwork-clay.ts';

const metrics=new WeakMap<ShardShape,{radius:number;mass:number}>();
/** Compare pieces from the same pot. Approximate their relative masses by
 * external area at constant wall thickness. The narrow contact cores avoid
 * exploding the intact rim while the pieces are separating. */
export function core(shape:ShardShape){
  let existing=metrics.get(shape);
  if(existing)return existing;
  let area=0;
  for(const [a,b,c,side] of shape.triangles){
    if(side!=='outside')continue;
    const u=b[0]-a[0],v=b[1]-a[1],w=b[2]-a[2];
    const x=c[0]-a[0],y=c[1]-a[1],z=c[2]-a[2];
    area+=.5*Math.hypot(v*z-w*y,w*x-u*z,u*y-v*x);
  }
  const mass=Math.max(.0004,area);
  existing={radius:Math.min(shape.radius*.54,Math.sqrt(mass/Math.PI)*.85),mass};
  metrics.set(shape,existing);
  return existing;
}

/** A soft, dissipative contact. Exchange normal momentum, use bounded
 * Coulomb friction along the tangent. No position teleport or energy bias.
 * Fragments that are settled may receive a hit but do not wake up mid-sweep. */
export function collideFragments(a:Shard,b:Shard){
  if(a.sleep&&b.sleep)return false;
  const dx=b.x-a.x,dy=b.y-a.y,dz=b.z-a.z;
  const upper=(a.shape.radius+b.shape.radius)*.54;
  if(Math.abs(dx)>=upper||Math.abs(dz)>=upper||Math.abs(dy)>=upper)return false;
  const d2=dx*dx+dy*dy+dz*dz;
  if(d2<1e-10||d2>=upper*upper)return false;
  const A=core(a.shape),B=core(b.shape);
  if(d2>=(A.radius+B.radius)**2)return false;
  const inv=1/Math.sqrt(d2),nx=dx*inv,ny=dy*inv,nz=dz*inv;
  const vx=b.vx-a.vx,vy=b.vy-a.vy,vz=b.vz-a.vz;
  const normal=vx*nx+vy*ny+vz*nz;
  if(normal>=-.055)return false;
  const tx=vx-normal*nx,ty=vy-normal*ny,tz=vz-normal*nz;
  const impulse=-(1+.22)*normal;
  const friction=Math.min(.24,.32*impulse/Math.max(1e-8,Math.hypot(tx,ty,tz)));
  const ix=impulse*nx-friction*tx,iy=impulse*ny-friction*ty,iz=impulse*nz-friction*tz;
  const f=a.sleep?0:b.sleep?1:B.mass/(A.mass+B.mass);
  a.vx-=f*ix;a.vy-=f*iy;a.vz-=f*iz;
  b.vx+=(1-f)*ix;b.vy+=(1-f)*iy;b.vz+=(1-f)*iz;
  return true;
}
