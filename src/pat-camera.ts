import {Euler,MathUtils,Quaternion,Vector3} from 'three/webgpu';
import type {FaunaAgent} from './fauna-simulation.ts';

type Animal=Pick<FaunaAgent,'x'|'y'|'z'|'heading'|'scale'|'incline'>;
type Ray=(a:Vector3,b:Vector3,pad:number)=>number;
type Trees=(x:number,z:number,pad:number)=>boolean;
const {clamp,smoothstep}=MathUtils;
const wrap=(a:number)=>Math.atan2(Math.sin(a),Math.cos(a));
// The R8 head leans left. Keep different clear angles for each hand.
const rightViews=[.08,.43,.7,-.28,1.14,-.72,2.86,-2.75,2.44];
const leftViews=[.93,.64,1.16,.4,.08,-.31,2.86,-2.75,2.44];

// Whistle shot priority. Stay on a good side rather than hunting across
// an alley whenever the animal passes a doorway.
const openShots=[0,1,2,3],wallShots=[1,0,2,3],laneShots=[3,1,2,0];
const shots=['shoulder','side','short','high'];

/** Optional framing for a hand on the R8 donkey's neck. Call after the lane
 * and grove solvers with the normal follow eye and aim. Time is -2 for a
 * whistle, -1 for a walk to the animal, then seconds of contact.
 * Pass null to release, reset for an explicit camera cut. */
export function patCamera(ray:Ray,floor:(x:number,z:number)=>number,
    inside:(x:number,z:number)=>boolean,trees?:Trees){
  const prior=new Vector3(),pivot=new Vector3(),look=new Vector3(),goal=new Vector3();
  const focus=new Vector3();
  const target=new Vector3(),candidate=new Vector3(),step=new Vector3(),move=new Vector3();
  const face=new Vector3(),nose=new Vector3(),touch=new Vector3(),person=new Vector3();
  const back=new Vector3(),right=new Vector3(),up=new Vector3(),delta=new Vector3();
  const tilt=new Euler(),basis=new Quaternion();
  let active=false,limited=false,framed=false,calling=false,side=0,angle=0,initial=0;
  let radial=0,angular=0,rise=0,preferredRange=0,hold=0;
  let aperture=.34,vertical=.6,relief=0,room=false;

  function reset(){
    active=limited=framed=calling=false;
    side=angle=initial=radial=angular=rise=preferredRange=hold=relief=0;
  }
  function clear(a:Vector3,b:Vector3,r:number){
    if(ray(a,b,r)<1)return false;
    if(!trees)return true;
    const x=b.x-a.x,z=b.z-a.z,d=Math.hypot(x,z);
    // Even across a long whistle, stay within the grove's local index.
    const parts=Math.max(1,Math.ceil(d/8));
    for(let j=0;j<parts;j++){
      const t=(j+.5)/parts;
      if(!trees(a.x+x*t,a.z+z*t,d*.5/parts+r))continue;
      const n=Math.max(1,Math.ceil(d/(.28*parts))),pad=Math.hypot(r,d/(2*n*parts));
      for(let i=0;i<=n;i++){
        const f=(j+i/n)/parts;
        if(trees(a.x+x*f,a.z+z*f,pad))return false;
      }
    }
    return true;
  }
  function safe(head:Vector3,p:Vector3,returning=false){
    if(head.distanceToSquared(p)<(returning?.65:.81)||(!room||!returning)&&inside(p.x,p.z)||p.y<floor(p.x,p.z))return false;
    if(!clear(head,p,.18)&&(!returning||!clear(head,p,.016)||!clear(p,p,.16)))return false;
    for(let i=1;i<4;i++){
      const f=i*.25;
      if(head.y+f*(p.y-head.y)<floor(head.x+f*(p.x-head.x),head.z+f*(p.z-head.z))-.2)return false;
    }
    return true;
  }
  // Grow the reserve outward from the trunk at the height of low branches.
  function canopy(p:Vector3,extra=0){
    return trees?.(p.x,p.z,.27+(.76+extra)*smoothstep(p.y-floor(p.x,p.z),.83,2.03));
  }

  // For a perspective camera at goal + range*back, depth at p equals
  // range - dot(p-goal,back). Include the hairline, ears and near muzzle.
  function fit(p:Vector3,w:number,h:number){
    delta.subVectors(p,goal);
    return delta.dot(back)+Math.max((Math.abs(delta.dot(right))+w)/(aperture*.83),
      (Math.abs(delta.dot(up))+h)/(vertical*.72));
  }
  function local(p:Vector3,a:Animal,x:number,y:number,z:number){
    p.set(x,y,z).multiplyScalar(a.scale).applyQuaternion(basis);
    p.x+=a.x;p.y+=a.y;p.z+=a.z;
  }
  function compose(head:Vector3,eye:Vector3,a:Animal,flank:number,approaching:boolean,
      point:Vector3|null,dt:number){
    const s=a.scale;
    basis.setFromEuler(tilt.set(a.incline?.pitch??0,-a.heading,a.incline?.roll??0,'YXZ'));
    local(face,a,flank<0?-.18:.015,1.085,-.655);
    local(nose,a,flank<0?-.25:-.07,.85,-.78);
    local(touch,a,flank<0?-.06:.12,1.01,-.455);
    person.copy(head);
    person.x-=flank*.045*Math.cos(a.heading);person.z-=flank*.045*Math.sin(a.heading);
    goal.lerpVectors(person,face,.52);
    goal.y-=.09;
    // Skin sampling may be one animation tick behind. Its small contribution
    // avoids chasing each stroke or retaining the animal after a cancellation.
    if(!approaching&&point&&point.distanceToSquared(touch)<.09){
      goal.addScaledVector(delta.subVectors(point,touch),.08);
      touch.copy(point);
    }
    const gap=Math.hypot(head.x-face.x,head.z-face.z);
    const alternatives=flank<0?leftViews:rightViews;
    const farGap=approaching?smoothstep(gap,.76,2.48):0;
    goal.lerp(head,.34*farGap);
    if(!framed||calling||side!==flank){
      side=flank;
      const start=flank*wrap(Math.atan2(eye.x-goal.x,goal.z-eye.z)-a.heading);
      const ideal=flank<0?.785:.20,limit=flank<0?.048:.17;
      initial=angle=ideal+clamp(wrap(start-ideal),-limit,limit);
      preferredRange=Math.abs(wrap(start-initial))<.25?Math.min(2.08,eye.distanceTo(goal)):0;
      hold=0;
    }
    hold=Math.max(0,hold-dt);
    for(let i=0;i<alternatives.length+2;i++){
      const az=i===0&&hold?angle:i<2?initial:alternatives[i-2];
      if(i===1&&(!hold||angle===initial))continue;
      const yaw=a.heading+flank*az;
      const pitch=Math.abs(az)>1?.42:flank<0?.076:.20;
      back.set(Math.sin(yaw)*Math.cos(pitch),Math.sin(pitch),-Math.cos(yaw)*Math.cos(pitch));
      right.set(-Math.cos(yaw),0,-Math.sin(yaw));
      up.crossVectors(back,right);
      const length=Math.max(preferredRange,aperture<.52?1.68:1.49,
        fit(person,.18,.205),fit(face,.135*s,.25*s),fit(nose,.075*s,.12*s),fit(touch,.12,.10));
      candidate.copy(goal).addScaledVector(back,Math.min(5.2,length+farGap*.66));
      if(!safe(head,candidate)||canopy(candidate)||!clear(face,candidate,.105)||!clear(touch,candidate,.05))continue;
      target.copy(candidate);
      if(az!==angle)hold=.46;
      angle=az;
      return true;
    }
    return false;
  }

  // On a whistle the camera faces the returning animal. In open country
  // keep the near shoulder. Beside a wall, slide down the open side instead.
  function recall(head:Vector3,eye:Vector3,a:Animal){
    const x=a.x-head.x,z=a.z-head.z,gap=Math.hypot(x,z);
    if(gap<.8)return false;
    back.set(x/gap,0,z/gap);
    right.set(back.z,0,-back.x);
    const span=gap-.34*a.scale;
    face.set(a.x,a.y+1.015*a.scale,a.z).addScaledVector(back,span-gap);
    person.copy(head);person.y-=.28;
    if(!calling){
      side=delta.subVectors(eye,head).dot(right)<-.25?-1:1;
      angle=initial=0;hold=0;
    }
    const close=1-smoothstep(span,1.24,4.1),distant=smoothstep(span,1.9,3.86);
    const order=angle===1?wallShots:angle===3&&span>3.1?laneShots:openShots;
    for(let i=0;i<8;i++){
      const sign=i%2?-side:side,k=order[i>>1];
      const shoulder=k===0||k===2;
      const deep=k===0?3.35-2.31*close:k===2?1.78:.094;
      const width=shoulder?Math.min(1.89,.94*aperture*deep*(1+deep/span))*(1-close)+2.31*close:
        k===1?clamp((span*.5+.09)/(aperture*.81),2.87,8.28):.51;
      if(k===1&&span>aperture*16.85)continue;
      const lift=shoulder?(k===0?1.04:1.73):k===1?.58+width*.093+0.82*distant:clamp(span*.64/vertical,2.37,9.65);
      candidate.copy(head).addScaledVector(right,width*sign).addScaledVector(back,k===1?span*(.47-0.15*distant):-deep);
      candidate.y+=lift;
      if(!safe(head,candidate)||canopy(candidate)||!clear(face,candidate,.085))continue;
      target.copy(candidate);side=sign;angle=k;
      return true;
    }
    return false;
  }

  // A smooth eye can still flip the image if lookAt passes through its
  // vertical axis. Pull the focus back over the player during a retraction
  // and limit the actual yaw and pitch seen by a world-up camera.
  function aimFrom(head:Vector3,eye:Vector3,dt:number){
    const reach=Math.hypot(step.x-head.x,step.z-head.z);
    const close=calling?0:(1-smoothstep(reach,.49,1.38))*
      (framed?1:smoothstep(step.distanceToSquared(eye),.02,.52));
    delta.lerpVectors(focus,head,close).sub(step);
    back.subVectors(look,prior);
    const depth=Math.hypot(delta.x,delta.z),old=Math.hypot(back.x,back.z);
    const yaw=Math.atan2(back.x,back.z),pitch=Math.atan2(back.y,old);
    const pan=depth<.0001?0:wrap(Math.atan2(delta.x,delta.z)-yaw);
    const tip=Math.atan2(delta.y,Math.max(depth,close*.34*Math.abs(delta.y)))-pitch;
    const k=Math.min(1,2.67*dt/Math.max(.0001,Math.hypot(pan,tip)));
    const next=pitch+tip*k,d=Math.cos(next);
    look.set(d*Math.sin(yaw+pan*k),Math.sin(next),d*Math.cos(yaw+pan*k));
    look.multiplyScalar(delta.length()).add(step);
  }

  function update(head:Vector3,eye:Vector3,aim:Vector3,dt:number,aspect:number,
      animal:Animal|null,flank:1|-1,t:number,fov=aspect<1?62:52,point:Vector3|null=null){
    const call=t===-2;
    const want=animal&&t<3.6&&(animal.x-head.x)**2+(animal.z-head.z)**2<(call?18:3.4)**2;
    if(!active&&!want)return false;
    if(active&&pivot.distanceToSquared(head)>9)reset();
    if(dt<=0){
      if(active){eye.copy(prior);aim.copy(look);}
      return active;
    }
    vertical=Math.tan(fov*Math.PI/360);
    aperture=Math.max(.13,vertical*aspect);
    framed=!!want&&(call?recall(head,active?prior:eye,animal):
      compose(head,active?prior:eye,animal,flank,t<0,point,dt));
    calling=framed&&call;
    if(!framed){
      if(!active){reset();return false;}
      target.copy(eye);goal.copy(aim);
    }
    if(!active){look.copy(aim);focus.copy(aim);prior.copy(eye);pivot.copy(head);}

    // Approach and release can start on opposite sides of the pair. Move
    // around the player, never through their body along a straight chord.
    const dx=prior.x-pivot.x,dz=prior.z-pivot.z;
    const tx=target.x-head.x,tz=target.z-head.z;
    const radius=Math.hypot(dx,dz),yaw=Math.atan2(dx,dz);
    const desired=Math.hypot(tx,tz);
    // The lane solver sometimes sees through an opening from a sideways
    // shoulder aim. Keep that small offset while extending past the corner.
    const progress=desired>.2?clamp(radius/desired,0,1):1;
    const shoulder=framed||progress===1?0:((aim.x-head.x)*tz-(aim.z-head.z)*tx)/desired;
    const lead=Math.atan2(clamp(shoulder*2,-.61,.61)*(1-progress),Math.max(.92,radius));
    const turn=wrap(Math.atan2(tx,tz)+lead-yaw),sweep=Math.abs(turn);
    room=inside(prior.x,prior.z)||!framed&&inside(target.x,target.z);
    // Check the arc ahead while there is still room to pull the boom in.
    // A short rising arc passes the shoulder rather than cutting through it.
    relief=Math.max(0,relief-dt);
    const span=Math.max(radius,Math.min(3.1,desired));
    let branch=false;
    if(sweep>.19&&span>1){
      const ahead=yaw+clamp(turn,-.39,.39);
      candidate.set(head.x+Math.sin(ahead)*span,Math.max(prior.y,head.y+.55),head.z+Math.cos(ahead)*span);
      const blocked=!clear(head,candidate,.23);
      branch=!!(canopy(candidate,1.02)||canopy(candidate.lerp(head,.24),.95));
      // Ignore a grazing prediction at the raised height if the last few
      // degrees already have a clear line to the real, lower endpoint.
      if(branch||blocked&&(sweep>.56||!clear(prior,target,.17)))relief=.36;
    }
    const cap=relief?Math.min(.64,desired):framed?desired:desired-Math.max(0,desired-2.82)*smoothstep(sweep,.34,1);
    const lift=Math.max(smoothstep(sweep,.26,1.35),smoothstep(relief,.02,.33));
    const inset=1-smoothstep(Math.min(radius,cap),.38,1.48);
    const top=Math.max((target.y-head.y)*(room&&!framed?progress:1),
      Math.min(0,target.y-head.y)*(1-lift)+.54*lift+1.05*inset*(framed?1:smoothstep(sweep+relief,.04,.21)));
    const length=cap-radius,height=top-(prior.y-pivot.y);
    const rate=(1-Math.exp(-6*dt))/dt,follow=1-Math.exp(-18*dt);
    const spinLimit=branch?1.92-1.82*smoothstep(radius,1.31,2.4):1.92;
    angular+=(clamp(turn*rate,-spinLimit,spinLimit)-angular)*follow;
    radial+=(clamp(length*rate,-4.3,calling&&angle===1?7.25:4.3)-radial)*follow;
    rise+=(clamp(height*rate,-2.45,2.45)-rise)*follow;
    const spin=yaw+angular*dt,distance=Math.max(0,radius+radial*dt);
    step.set(head.x+Math.sin(spin)*distance,head.y+prior.y-pivot.y+rise*dt,head.z+Math.cos(spin)*distance);
    move.subVectors(step,prior).clampLength(0,7.3*dt);
    step.copy(prior).add(move);
    limited=!safe(head,step,!framed)||!clear(prior,step,.13);
    if(limited){
      // Try progressively less rotation on the last clear boom. Translate
      // with the walker, including at a corner where sight of the previous
      // eye has already been lost. Check the actual eye path as well.
      relief=.4;radial=Math.min(0,radial);
      const reach=Math.max(.16,radius-dt*4.6);
      const top=Math.max(head.y+1.24,prior.y);
      let found=false;
      for(let i=0;i<10;i++){
        const rotation=i<3?angular*dt*(1-i*.5):0;
        candidate.set(head.x+Math.sin(yaw+rotation)*reach,
          Math.min(top,prior.y+dt*2.05),head.z+Math.cos(yaw+rotation)*reach);
        if(i===3)candidate.y=prior.y;
        if(i>=4)candidate.lerpVectors(prior,head,Math.min(.52,dt*4.6/Math.max(.3,radius)));
        if(i===5||i===6){
          const offset=(i===5?-1:1)*dt*5.4/Math.max(.7,radius);
          candidate.x+=dz*offset;candidate.z-=dx*offset;
        }
        if(i===8)candidate.x=prior.x;
        if(i===9)candidate.z=prior.z;
        if(i===7)candidate.copy(prior).setY(Math.min(head.y+2.15,prior.y+dt*2.45));
        move.subVectors(candidate,prior).clampLength(0,7.3*dt);
        candidate.copy(prior).add(move);
        if(move.lengthSq()<1e-10||!safe(head,candidate,i>=3)||!clear(prior,candidate,.05))continue;
        step.copy(candidate);found=true;break;
      }
      if(!found){
        if(!active){reset();return false;}
        step.copy(prior);
      }
    }
    if(calling){
      const d=step.distanceTo(person),pair=d/(d+step.distanceTo(face));
      // Reveal the other end of the alley as it enters the lens. Panning
      // to the midpoint too early could put both faces outside a phone.
      const span=person.distanceTo(face),lead=angle===1?smoothstep(span,2.4,4.32):0;
      const width=angle===1?(.73+.145*lead)*d*aperture/span:1;
      goal.lerpVectors(person,face,Math.min(pair+.042*lead,width));
      goal.y-=angle===3?.04:.11;
    }
    focus.sub(pivot).add(head);
    move.subVectors(goal,focus).multiplyScalar(1-Math.exp(-6*dt)).clampLength(0,2.65*dt);
    focus.add(move);
    aimFrom(head,eye,dt);
    if(!framed&&step.distanceToSquared(eye)<.0004&&look.distanceToSquared(aim)<.0001&&clear(prior,eye,.03)){
      reset();return false;
    }
    active=true;prior.copy(step);pivot.copy(head);eye.copy(step);aim.copy(look);
    return true;
  }
  function diagnostics(){
    return {active,framed,calling,side,angle:calling?0:angle,limited,
      shot:calling?shots[angle]:framed?'pat':active?'release':'off',range:active?prior.distanceTo(look):0};
  }
  return {update,reset,diagnostics};
}
