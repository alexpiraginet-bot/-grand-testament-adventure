import {Vector3} from 'three/webgpu';
import type {VillagePhysics} from './village-physics.ts';

type Ray=Pick<VillagePhysics,'ray'>;
/** Inside a home the exterior boom cannot simply rise over an obstacle.
 * Try both sides of an open leaf at the user's pitch. This adjusts the
 * final eye only. Player heading, stick axes and camera yaw never change. */
export function roomCamera(world:Ray){
  const probe=new Vector3(),best=new Vector3(),last=new Vector3();
  let offset=0,ready=false;
  function reset(){ready=false;offset=0;}
  function update(head:Vector3,wish:Vector3,eye:Vector3,dt:number,enabled:boolean){
    if(!enabled){reset();return false;}
    const d=head.distanceTo(eye),full=head.distanceTo(wish);
    if(!Number.isFinite(d+full)||full<1.05){reset();return false;}
    if(ready&&last.distanceToSquared(head)>25)reset();
    const save=(angle:number)=>{ready=true;offset=angle;last.copy(eye);return !!angle;};
    // The ordinary unobstructed orbit costs no additional rays.
    if(d>=1.08&&!offset)return save(0);
    let selected=0,score=-Infinity;
    const dx=wish.x-head.x,dz=wish.z-head.z;
    const tryAngle=(a:number)=>{
      const c=Math.cos(a),s=Math.sin(a);
      probe.set(head.x+dx*c-dz*s,wish.y,head.z+dx*s+dz*c);
      const hit=world.ray(head,probe,.16);
      const reach=hit<1?hit*full-.055:full;
      if(reach<Math.max(.84,Math.min(1.08,d)))return false;
      const range=Math.min(reach,Math.max(d,1.82));
      probe.lerp(head,1-range/full);
      const gap=ready?last.distanceTo(probe):0;
      const crossing=ready&&gap>.25&&world.ray(last,probe,.035)<1;
      const merit=Math.min(range,1.55)-.85*Math.abs(a)-.55*Math.abs(a-offset)-.16*gap-(crossing?1.15:0);
      if(merit>score){best.copy(probe);selected=a;score=merit;}
      return !crossing&&range>1.29;
    };
    if(offset){
      const next=offset*Math.exp(-7*Math.min(.2,Math.max(0,dt)));
      if(d>=1.08&&Math.abs(next)<.009)return save(0);
      if(tryAngle(next)&&d>=1.08){eye.copy(best);return save(selected);}
      tryAngle(offset);
    }
    if(d<1.08){
      const sign=offset<0?-1:1;
      for(const angle of [.105,.18,.29,.44,.63]){
        const a=tryAngle(sign*angle),b=tryAngle(-sign*angle);
        if(a||b)break;
      }
    }
    // Never replace a clear default view with a jump through a divider.
    if(selected&&(d<.81||score>0)){eye.copy(best);return save(selected);}
    return save(0);
  }
  return {update,reset};
}
