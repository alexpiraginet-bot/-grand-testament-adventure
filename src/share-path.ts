import {headingTo} from './interactions.ts';
import type {Drive} from './traversal.ts';
import {segmentDistance2,squared} from './street-space.ts';
import type {Vec2} from './missions.ts';

type Free=(a:Vec2,b:Vec2)=>boolean;
type Yield={to:Vec2;dir:Vec2;time:number};

/** Step out of a neighbour's way only during assisted walking. Start by
 * yielding diagonally backwards, where the guide can still pass in front.
 * No root translation. The same drive/collision solver as a walk does it. */
export function yieldPlan(p:Vec2,r:Vec2,free:Free):Yield|null{
  const yaw=headingTo(p,r);
  for(const d of [1,.82])for(const degrees of [120,-120,108,-108,132,-132,96,-96]){
    const a=yaw+degrees*Math.PI/180;
    const dir={x:Math.sin(a),z:-Math.cos(a)},to={x:p.x+dir.x*d,z:p.z+dir.z*d};
    if(segmentDistance2(r,p,to)<.80**2||!free(p,to))continue;
    return {to,dir,time:0};
  }
  return null;
}

export function yieldStep(plan:Yield,p:Vec2,r:Vec2,free:Free,dt:number):Drive|null{
  const {to,dir}=plan;
  if(!(dt>0)||!Number.isFinite(dt)||plan.time>=1.6||squared(p,to)<.018**2||
    segmentDistance2(r,p,to)<.77**2||!free(p,to))return null;
  const remaining=(to.x-p.x)*dir.x+(to.z-p.z)*dir.z;
  const speed=Math.min(1.35,Math.sqrt(7*Math.max(0,remaining-.01)),Math.max(0,remaining/dt));
  plan.time+=dt;
  return speed>.04?{...dir,walkSpeed:speed,run:false,jump:false}:null;
}
