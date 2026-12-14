import {localPoint,STEP_RUN,STEP_WIDTH} from './dwelling-plan.ts';
import type {VillagePhysics} from './village-physics.ts';
import type {setupHarbor} from './harbor.ts';
import type {Walker} from './traversal.ts';
import {isRegionalBoat} from './regional-boat.ts';

type Harbor=ReturnType<typeof setupHarbor>;
const edge=.045;

/** Render-only contact. The body and the camera still follow the continuous
 * step profile, and no one can board before the physical gangway is ready. */
export function shoeFloor(physics:VillagePhysics,harbor:Harbor,deck:(x:number,z:number)=>number|null){
  const query={x:0,z:0};
  let bridge:ReturnType<NonNullable<Harbor['ride']['access']>['bridge']>=null;
  let fx=0,fz=0,small=true;
  function prepare(body:Walker){
    const access=harbor.ride.access;
    bridge=access?.active?access.bridge():null;
    if(bridge){fx=Math.sin(body.heading);fz=-Math.cos(body.heading);}
    // Each skinned sole already has many probes. On discrete boulders use
    // small contact patches, retaining the full footprint at the stone curb.
    const {x,z}=body.pos;
    small=true;
    for(const p of harbor.piers)if(z>p.z-1.2&&z<p.z+p.masonry+1.5&&Math.abs(x-p.x)<p.half+1.75){
      small=false;break;
    }
  }
  function onLand(x:number,z:number,y:number){
    // Stay within the IK solver's 41 cm reach while the heel trails a drop.
    const rock=Math.min(y+.408,harbor.footing(x,z,small));
    const base=Math.max(physics.supportAt(x,z,y,true),deck(x,z)??-Infinity,rock);
    query.x=x;query.z=z;
    for(const h of physics.homesNear(query)){
      const b=h.plan,p=localPoint(b,x,z),out=p.z-b.d/2;
      if(out<0||out>h.steps.length*STEP_RUN+edge||Math.abs(p.x-h.gate.x)>STEP_WIDTH/2)continue;
      // Hold the visible top to the nosing. Release it over a few cm as
      // the heel clears it so adjacent skin probes never snap a full riser.
      const i=Math.max(0,Math.floor((out-edge)/STEP_RUN)),step=h.steps[i];
      if(!step)continue;
      const k=Math.min(1,Math.max(0,(out-(i+1)*STEP_RUN)/edge));
      return base+Math.max(0,b.y+step.top-base)*(1-k*k*(3-2*k));
    }
    return base;
  }
  function aboard(x:number,z:number,base:number){
    if(!bridge||!bridge.extended)return base;
    const {steps,id,extended}=bridge,regional=isRegionalBoat(id);
    const spans=regional?4:steps.length-1;
    let y=base;
    for(let i=0;i<spans;i++){
      const amount=Math.min(1,extended*(regional?5:spans)-i);
      if(amount<=0)break;
      const a=steps[i],b=steps[i+1],dx=b.x-a.x,dy=b.y-a.y,dz=b.z-a.z;
      const sq=dx*dx+dz*dz;
      if(sq<1e-6)continue;
      const u=((x-a.x)*dx+(z-a.z)*dz)/sq;
      const side=(x-a.x)*dz-(z-a.z)*dx;
      const inset=.018/Math.sqrt(sq+dy*dy);
      if(u< -inset||side*side>.266**2*sq)continue;
      // Heading uphill on a span shorter than a sandal, start lifting
      // the toe about half a sole before the ankle meets the incline.
      if(!regional&&dy<-.18&&dy*dy>sq&&amount>.45&&dx*fx+dz*fz<0){
        const distance=Math.abs(u-1)*Math.sqrt(sq);
        const lift=.08*(1-distance/.16);
        if(lift>0)y=Math.max(y,base+(b.y+lift-base)*Math.min(1,(amount-.45)*2.2));
      }
      // The first span unfolds directly beneath a stationary toe.
      if(u>(i===0?1:amount)*(1+inset))continue;
      const floor=a.y+u*dy;
      if(floor-base<=.36)y=Math.max(y,floor);
    }
    return y;
  }
  return {onLand,prepare,aboard};
}
