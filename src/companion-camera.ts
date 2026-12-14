import {Vector3} from 'three/webgpu';
import type {Resident} from './residents.ts';

type Guide=Pick<Resident,'x'|'y'|'z'|'height'>;
type Ray=(a:Vector3,b:Vector3,pad:number)=>number;
type Trees=(x:number,z:number,pad:number)=>boolean;

// The sign is relative to the current shoulder. First try two smaller
// offsets there, then the other side, then the narrowest lane options.
const widths=[1.90,1.39,.94,.56,.28,0];
const shoulders=[1,2,3,-1,-2,-3,4,-4,5,-5,6];

/** A second, voluntary framing after the normal lane and grove cameras.
 * Inputs are the unmodified follow shot each frame. Only eye and aim change. */
export function companionCamera(ray:Ray,floor:(x:number,z:number)=>number,
    inside:(x:number,z:number)=>boolean,trees?:Trees){
  const prior=new Vector3(),pivot=new Vector3(),look=new Vector3();
  const face=new Vector3(),right=new Vector3(),axis=new Vector3();
  const target=new Vector3(),step=new Vector3(),goal=new Vector3(),trial=new Vector3();
  const velocity=new Vector3();
  let active=false,side=0,offset=0,close=false,limited=false;
  function reset(){velocity.setScalar(0);active=false;side=offset=0;close=limited=false;}

  // A cheap broad phase followed, only near trees, by overlapping discs.
  function clear(a:Vector3,b:Vector3,pad:number){
    if(ray(a,b,pad)<1)return false;
    if(!trees)return true;
    const x=b.x-a.x,z=b.z-a.z,d=Math.hypot(x,z);
    if(d<9&&!trees(a.x+x*.5,a.z+z*.5,d*.5+pad))return true;
    const n=Math.max(1,Math.ceil(d/.28)),radius=Math.hypot(pad,d/(2*n));
    for(let i=0;i<=n;i++){
      const t=i/n;
      if(trees(a.x+t*x,a.z+t*z,radius))return false;
    }
    return true;
  }
  function safe(head:Vector3,p:Vector3,passing=false){
    if(head.distanceToSquared(p)<(passing?.61:.96)||inside(p.x,p.z)||p.y<floor(p.x,p.z))return false;
    if(!clear(head,p,.19)&&(!passing||!clear(head,p,.018)||!clear(p,p,.16)))return false;
    for(let i=1;i<4;i++){
      const t=i*.25,x=head.x+(p.x-head.x)*t,z=head.z+(p.z-head.z)*t;
      if(head.y+(p.y-head.y)*t<floor(x,z)-.2)return false;
    }
    return true;
  }

  function approach(head:Vector3,start:Vector3){
    if(!clear(start,target,.12))return false;
    // A post between the booms can miss the sweep of the eye itself.
    for(let i=1;i<4;i++){
      trial.lerpVectors(start,target,i*.25);
      if(!clear(head,trial,.19))return false;
    }
    return true;
  }
  function compose(head:Vector3,start:Vector3,gap:number,aspect:number,fov:number){
    const natural=(start.x-head.x)*right.x+(start.z-head.z)*right.z;
    const preferred=side||(natural>.23?1:-1);
    const direct=!active&&head.distanceToSquared(start)>2.57**2&&safe(head,start);
    // Limit the angle subtended by the two faces in portrait. Solve
    // tan(angle) = side*gap / (back*(back+gap)+side²) for the boom.
    const aperture=Math.max(.1,aspect*Math.tan(fov*Math.PI/360));
    const tan=Math.min(.58,aperture*Math.min(.51,.27+.78*aperture));
    const width=gap*(1-tan*tan)/(2*tan);
    const near=Math.min(1,Math.max(0,(1.54-gap)/.73));
    for(const candidate of shoulders){
      const k=Math.abs(candidate)-1,sign=preferred*Math.sign(candidate);
      const lateral=close&&!k?2.08:widths[k];
      const fit=Math.sqrt(Math.max(0,gap*gap*.25+lateral*(width-lateral)))-gap*.5;
      const back=Math.max(fit,close?1.46+Math.min(k,2)*.31:2.68-Math.max(near*.67,(k-1)*.18));
      target.copy(head).addScaledVector(axis,-back).addScaledVector(right,sign*lateral);
      target.y+=Math.min(1.74,(close?.54:1.02+.23*near)+k*(close?.29:.19));
      if(!safe(head,target)||!clear(face,target,.11))continue;
      if(direct&&!approach(head,start))continue;
      if(lateral)side=sign;
      return true;
    }
    return false;
  }

  function update(head:Vector3,eye:Vector3,aim:Vector3,dt:number,yaw:number,aspect:number,
      phase:string,guide:Guide|null,fov=aspect<1?62:52){
    const want=guide&&(phase==='greet'||phase==='there'||phase==='out'||phase==='wait');
    if(!active&&!want)return false;
    if(active&&pivot.distanceToSquared(head)>9)reset();
    if(dt<=0){
      if(active){eye.copy(prior);aim.copy(look);}
      return active;
    }
    const gap=want?Math.hypot(guide.x-head.x,guide.z-head.z):0;
    let paired=false;
    if(want&&gap>.48&&gap<5.6){
      face.set(guide.x,guide.y+guide.height-.13,guide.z);
      axis.subVectors(face,head).setY(0).multiplyScalar(1/gap);
      right.set(-axis.z,0,axis.x);
      close=(phase==='greet'||phase==='there')&&gap<3.35;
      paired=compose(head,active?prior:eye,gap,aspect,fov);
    }
    if(!paired){
      if(!active){reset();return false;}
      close=false;
      target.copy(eye);
      if(gap<=.48||gap>=5.6)right.set(Math.cos(yaw),0,Math.sin(yaw));
    }
    if(!active){prior.copy(eye);look.copy(aim);pivot.copy(head);}
    // Follow the moving pivot without adding a second spring to the walk.
    // Ease only the change of framing, and sweep the actual path in space.
    const rate=(1-Math.exp(-7*dt))/dt;
    step.subVectors(prior,pivot).add(head);
    const radius=prior.distanceTo(pivot);
    const speed=paired?Math.min(7.3,Math.max(2.8,radius*1.65)):Math.min(5.2,Math.max(3.2,radius*1.29));
    trial.subVectors(target,step).multiplyScalar(rate).clampLength(0,speed);
    velocity.lerp(trial,1-Math.exp(-21*dt));
    step.addScaledVector(velocity,dt);
    // The regular lane camera may use a narrower line from the player
    // to see past a lintel. Preserve its near-plane margin on the way out.
    const passing=!paired&&(eye.distanceToSquared(head)<.96||ray(head,eye,.19)<1);
    limited=!safe(head,step,passing)||!clear(prior,step,.12);
    if(limited){
      // Two valid booms can straddle a post. First slide inward along the
      // last visible boom. Never interpolate through the wall to the next.
      let found=false;
      velocity.setScalar(0);
      const retract=Math.min(.8,dt*4.8/Math.max(.01,prior.distanceTo(head)));
      for(let i=0;i<5;i++){
        trial.lerpVectors(prior,head,retract);
        if(i===0)trial.y=prior.y;
        if(i===2)trial.lerp(step,.5);
        if(i===3)trial.x=prior.x;
        if(i===4)trial.z=prior.z;
        if(!safe(head,trial,passing)||!clear(prior,trial,.04))continue;
        step.copy(trial);found=true;break;
      }
      if(!found){
        if(!active){reset();return false;}
        if(clear(prior,eye,.04)&&safe(head,eye,true))step.copy(eye);
        else step.copy(prior);
      }
    }
    // At a corner keep the two faces balanced while the boom retracts
    // to the regular lane shot. The bisector compensates for perspective.
    const track=paired||gap>.48&&gap<2.6&&clear(face,step,.06);
    if(track){
      const d=head.distanceTo(step);
      goal.lerpVectors(head,face,d/(d+face.distanceTo(step)));
      goal.y-=close?.32:.26;
    }else goal.copy(aim);
    look.sub(pivot).add(head);
    trial.subVectors(goal,look).multiplyScalar(1-Math.exp(-7*dt)).clampLength(0,dt*3.5);
    look.add(trial);
    if(!track&&step.distanceToSquared(eye)<.0004&&look.distanceToSquared(aim)<.0001&&clear(prior,eye,.03)){
      reset();return false;
    }
    active=true;
    eye.copy(step);aim.copy(look);
    prior.copy(eye);pivot.copy(head);
    offset=(eye.x-head.x)*right.x+(eye.z-head.z)*right.z;
    return true;
  }
  function diagnostics(){return {active,side,offset,close,limited};}
  return {update,reset,diagnostics};
}
