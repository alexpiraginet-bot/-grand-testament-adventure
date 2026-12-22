import {MathUtils,Vector3} from 'three/webgpu';
import type {Station} from './market-layout.ts';
import type {Resident} from './residents.ts';
import {WELL_DRAW,type WellFrame,type WellSide} from './well-winch.ts';

type Guide=Pick<Resident,'x'|'y'|'z'|'height'>;
type Ray=(a:Vector3,b:Vector3,pad:number)=>number;
type Trees=(x:number,z:number,pad:number)=>boolean;
const {clamp,smoothstep}=MathUtils;
const MAX_SPEED=5.35;
const wrap=(a:number)=>Math.atan2(Math.sin(a),Math.cos(a));
// First angle and distance for the pull, then for the pour. The left
// shoulder gives a clean silhouette of the stream beyond the loose strand.
const views=[
  [.09,2.12,-.243,1.33], [.07,1.77,-.22,1.31],
  [.36,2.06,-.08,1.31], [.25,1.73,-.29,1.26],
  [.38,1.85,.16,1.36], [-.11,1.67,-.19,1.25],
  [.52,1.81,.25,1.37], [.8,1.72,.45,1.41],
] as const;

/** Use the current street or companion shot as input, after lane and grove.
 * A station without a frame means approach. Null station eases back to the
 * live input. Only an explicit cut should call reset. */
export function wellCamera(ray:Ray,floor:(x:number,z:number)=>number,
    inside:(x:number,z:number)=>boolean,trees?:Trees){
  const prior=new Vector3(),pivot=new Vector3(),look=new Vector3(),goal=new Vector3();
  const focus=new Vector3(),target=new Vector3(),candidate=new Vector3();
  const anchor=new Vector3(),interim=new Vector3();
  const carried=new Vector3(),step=new Vector3(),move=new Vector3(),back=new Vector3(),delta=new Vector3();
  const axisX=new Vector3(),axisZ=new Vector3(),work=new Vector3(),face=new Vector3();
  let active=false,limited=false,framed=false,room=false,departed=false;
  let radial=0,angular=0,rise=0,relief=0;
  // Return via 1 the short boom, 2 its extension or 3 under a lintel.
  let elapsed=0,route=0,side=0,shot=-1,stationId=-1,edge=0,push=0,plannedAperture=0;

  function reset(){
    active=limited=framed=room=departed=false;
    radial=angular=rise=relief=side=edge=push=plannedAperture=route=elapsed=0;shot=-1;
    stationId=-1;
  }
  function clear(a:Vector3,b:Vector3,r:number){
    if(ray(a,b,r)<1)return false;
    if(!trees)return true;
    const x=b.x-a.x,z=b.z-a.z,d=Math.hypot(x,z);
    // Stay within the grove's local index on wide sweeps.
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
  function safe(head:Vector3,p:Vector3,returning=false,close=false){
    const reach=close?.19:returning?.65:.81;
    if(head.distanceToSquared(p)<reach||(!room||!returning)&&inside(p.x,p.z)||p.y<floor(p.x,p.z))return false;
    if(!clear(head,p,.18)&&(!returning||!clear(head,p,.016)||!clear(p,p,close?.085:.16)))return false;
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

  function person(a:Vector3,b:Vector3,g:Guide|null,pad:number){
    if(!g)return false;
    const x=b.x-a.x,z=b.z-a.z;
    const k=clamp(((g.x-a.x)*x+(g.z-a.z)*z)/Math.max(.0001,x*x+z*z),0,1);
    return a.y+(b.y-a.y)*k<g.y+g.height+.11&&
      (a.x+x*k-g.x)**2+(a.z+z*k-g.z)**2<pad*pad;
  }

  function azimuth(i:number,sign:number,q:number){
    const open=views[i][0],close=sign<0?views[i][2]:-.165;
    // From the right, look over the elbow and keep the rope off the jet.
    return open+(close-open)*q;
  }

  function pose(s:Station,h:number,aperture:number,q:number,i:number,sign:number){
    const [,wide,,near]=views[i];
    const angle=azimuth(i,sign,q);
    const a=Math.max(wide,Math.min(wide+(wide>1.93?.18:.045),.693/aperture));
    const b=Math.max(near,Math.min(near+.12,.418/aperture));
    const pitch=sign<0?.513-.276*q:.513,length=a+(b-a)*q,d=length*Math.cos(pitch);
    goal.set(s.x,s.y+1.178+.43*h+q*(.064-.19*h),s.z)
      .addScaledVector(axisX,.015-.011*q).addScaledVector(axisZ,.616+.132*q);
    work.set(s.x,s.y+1.047,s.z).addScaledVector(axisZ,.075+q*.65);
    face.copy(anchor).addScaledVector(axisZ,-.18-.1*q);
    candidate.copy(goal).addScaledVector(axisX,sign*d*Math.cos(angle)).addScaledVector(axisZ,d*Math.sin(angle));
    candidate.y+=length*Math.sin(pitch);
  }

  function usable(guide:Guide|null){
    return safe(anchor,candidate)&&!canopy(candidate)&&clear(work,candidate,.075)&&clear(face,candidate,.087)&&
      !person(work,candidate,guide,.30)&&!person(face,candidate,guide,.31);
  }

  // Check the whole push before committing. A wall on the far side or a
  // bystander at the near end should never trigger a cut mid-pour.
  function plan(s:Station,h:number,aperture:number,eye:Vector3,guide:Guide|null){
    const preferred=delta.subVectors(eye,anchor).dot(axisX)>.86*delta.length()?1:-1;
    // Try the first four setups on both flanks before the tighter alternatives.
    for(let k=0;k<views.length*2;k++){
      const i=Math.floor(k/8)*4+k%4,sign=k%8<4?preferred:-preferred;
      let ok=true;
      for(let j=0;j<=4;j++){
        pose(s,h,aperture,j*.25,i,sign);
        if(!usable(guide)||j>0&&!clear(interim,candidate,.15)){ok=false;break;}
        interim.copy(candidate);
      }
      if(ok){side=sign;shot=i;plannedAperture=aperture;return true;}
    }
    return false;
  }

  function compose(head:Vector3,eye:Vector3,s:Station,edgeSide:WellSide,
      f:WellFrame|null,guide:Guide|null,aperture:number){
    const x=edgeSide*Math.cos(s.rot),z=edgeSide*Math.sin(s.rot);
    axisX.set(x,0,-z);axisZ.set(z,0,x);
    const t=f?.t??0;
    anchor.set(s.x,s.y+1.55,s.z).addScaledVector(axisZ,1.185);
    const h=f?.floor??clamp(floor(anchor.x,anchor.z)-.4-s.y,-.32,0);
    anchor.y+=h;
    if(edge!==edgeSide||stationId!==s.id||shot<0||Math.abs(plannedAperture-aperture)>.07){
      if(!plan(s,h,aperture,eye,guide))return false;
      stationId=s.id;edge=edgeSide;
    }
    // Keep the frame stable over the two strokes, then let the viewer's
    // eye follow the rising bucket and settle just before the first drop.
    push=smoothstep(t,1.82,WELL_DRAW.startFlow-.18)*(1-smoothstep(t,WELL_DRAW.filled+.09,6.03));
    pose(s,h,aperture,push,shot,side);
    if(!safe(head,candidate)){
      // Starting around the back of a post, follow the walking side
      // until the planned view has a clear sightline.
      if(f)return false;
      candidate.set(head.x-s.x,0,head.z-s.z).setLength(1.60).add(head);
      candidate.y+=.68;
      if(!safe(head,candidate)){
        candidate.lerpVectors(head,eye,Math.min(1,1.08/Math.max(.01,head.distanceTo(eye))));
        if(!safe(head,candidate,true))return false;
      }
      goal.lerp(head,.72);
    }
    target.copy(candidate);
    if(!f)goal.lerp(head,.61*smoothstep(head.distanceToSquared(anchor),.05,2.86));
    else goal.addScaledVector(axisZ,.10*(smoothstep(t,5.39,6.32)+1-smoothstep(t,0,.64)));
    goal.addScaledVector(axisZ,.047*(1-smoothstep(aperture,.215,.32)));
    return true;
  }

  // A smooth eye can still flip the image if lookAt passes through its
  // vertical axis. Pull the focus back over the player during a retraction
  // and limit the actual yaw and pitch seen by a world-up camera.
  function aimFrom(head:Vector3,eye:Vector3,dt:number){
    const reach=Math.hypot(step.x-head.x,step.z-head.z);
    const close=(1-smoothstep(reach,.34,1.03))*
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

  // Street framing can end up on the far side of the lintel or a post.
  // Line up on its clear ray close to the head before extending again.
  function bridge(head:Vector3){
    const dx=target.x-head.x,dz=target.z-head.z;
    const h=Math.hypot(dx,dz),size=head.distanceTo(target);
    if(size<1.05||h<.21)return false;
    const scale=.92/size;
    for(let i=0;i<9;i++){
      const offset=(i%2?-1:1)*Math.ceil(i/2)*.14/h;
      candidate.lerpVectors(head,target,scale);
      candidate.x+=offset*dz;candidate.z-=offset*dx;
      if(!clear(candidate,target,.16)||!safe(head,candidate,true))continue;
      interim.lerpVectors(candidate,target,.5);
      if(!clear(head,interim,.025))continue;
      target.copy(candidate);return true;
    }
    return false;
  }

  function orbit(head:Vector3,eye:Vector3,aim:Vector3,dt:number,guide:Guide|null,travel:number,handoff:number){
    const dx=prior.x-pivot.x,dz=prior.z-pivot.z;
    if(framed||route===3&&travel>=.015)route=0;
    else if(route===0){
      interim.lerpVectors(prior,target,.5);
      if(limited||!clear(prior,target,.13)||!clear(head,interim,.055))route=1;
    }
    if(route===1){
      if(!bridge(head))route=0;
      else if(target.distanceToSquared(carried)<.0016+travel*travel*.35){target.copy(eye);route=2;}
    }
    const tx=target.x-head.x,tz=target.z-head.z;
    const radius=Math.hypot(dx,dz),yaw=Math.atan2(dx,dz);
    const desired=Math.hypot(tx,tz);
    // The lane solver sometimes sees through an opening from a sideways
    // shoulder aim. Keep that small offset while extending past the corner.
    const progress=desired>.2?clamp(radius/desired,0,1):1;
    const direct=!framed&&clear(prior,target,.115);
    const shoulder=framed||direct||progress===1||clear(head,target,.025)?0:((aim.x-head.x)*tz-(aim.z-head.z)*tx)/desired;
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
      branch=(!direct||sweep>.71)&&!!(canopy(candidate,1.02)||canopy(candidate.lerp(head,.24),.95));
      // Ignore a grazing prediction at the raised height if the last few
      // degrees already have a clear line to the real, lower endpoint.
      if(branch||blocked&&(sweep>.56||!clear(prior,target,.17)))relief=.36;
    }
    // An adjacent stall may have a low awning. Slide beneath its edge at
    // shoulder height instead of repeatedly trying to rise into the roof.
    candidate.copy(prior);candidate.y+=.31;
    const low=(relief>0||sweep>.21)&&ray(prior,candidate,.17)<1;
    candidate.copy(target);candidate.y+=.42;
    const awning=!framed&&ray(target,candidate,.16)<1;
    const under=low||awning&&(sweep>.24||!direct);
    const cap=route===1?desired:
      under?Math.min(1.16,desired):
      relief?Math.min(.64,desired):
      framed?desired:desired-Math.max(0,desired-2.82)*smoothstep(sweep,.34,1);
    const lift=Math.max(smoothstep(sweep,.26,1.35),smoothstep(relief,.02,.33));
    const inset=1-smoothstep(Math.min(radius,cap),.38,1.48);
    const top=route===1&&sweep<.4?target.y-head.y:
      under?Math.min(.19,prior.y-pivot.y):
      awning?(target.y-head.y)*progress:
      Math.max((target.y-head.y)*(room&&!framed?progress:1),
        Math.min(0,target.y-head.y)*(1-lift)+.54*lift+1.05*inset*(framed?1:smoothstep(sweep+relief,.04,.21)));
    const length=cap-radius,height=top-(prior.y-pivot.y);
    const rate=(1-Math.exp(-6*dt))/dt,follow=1-Math.exp(-18*dt);
    const spinLimit=branch?1.78-1.68*smoothstep(radius,1.31,2.4):framed?1.78:2.32;
    angular+=(clamp(turn*rate,-spinLimit,spinLimit)-angular)*follow;
    radial+=(clamp(length*rate,-4.3,4.3)-radial)*follow;
    rise+=(clamp(height*rate,-2.45,2.45)-rise)*follow;
    const spin=yaw+angular*dt,distance=Math.max(0,radius+radial*dt);
    step.set(head.x+Math.sin(spin)*distance,head.y+prior.y-pivot.y+rise*dt,head.z+Math.cos(spin)*distance);
    if(direct&&(sweep<.65+.37*handoff||route===2&&sweep<.99||radius<.79)){
      relief=0;
      step.lerpVectors(carried,target,1-(1-handoff)*Math.exp(-(route===1?11:8)*dt));
    }
    if(!framed&&guide&&person(prior,step,guide,.64)){
      step.y=Math.max(step.y,Math.min(prior.y+dt*3.8,guide.y+guide.height+.20));
    }
    if(!framed&&step.distanceToSquared(head)>2.2&&travel>.02&&elapsed<1.31&&canopy(step,1.08)&&step.distanceToSquared(eye)>.10){
      step.lerp(head,.29);
      step.y=Math.min(step.y,head.y+.31);
    }
    move.subVectors(step,carried).clampLength(0,MAX_SPEED*dt);
    step.copy(carried).add(move);
  }

  function resolve(head:Vector3,eye:Vector3,dt:number,travel:number,handoff:number){
    limited=!safe(head,step,!framed)||!clear(prior,step,.13);
    // A player can stop with one shoulder almost touching a jamb. Go
    // around its near side at head height before extending into the lane.
    if(departed&&limited&&travel<.015&&elapsed>.3){
      const dx=eye.x-head.x,dz=eye.z-head.z,h=Math.max(.01,Math.hypot(dx,dz));
      for(let i=0;i<5;i++){
        const sign=i%2?1:-1;
        const r=i<2?.66:i<4?.35:0,lift=i<4?.86:.84;
        candidate.set(head.x+sign*r*dz/h,head.y+lift,head.z-sign*r*dx/h);
        if(!safe(head,candidate,true)||!clear(prior,candidate,.085)||!clear(candidate,eye,.16))continue;
        move.subVectors(candidate,prior).clampLength(0,MAX_SPEED*dt);
        candidate.copy(prior).add(move);
        if(candidate.distanceToSquared(head)<.68){
          candidate.sub(head).setLength(.83).add(head);
        }
        if(!safe(head,candidate,true)||!clear(prior,candidate,.075))continue;
        step.copy(candidate);limited=false;route=2;break;
      }
    }
    // A lintel can separate two valid views. Bring the lens in near
    // the head for the turn under the lip, then follow the clear boom.
    if(departed&&(route===3||limited)&&travel<.015&&elapsed>.66){
      candidate.copy(eye);
      if(!clear(prior,candidate,.065)){
        if(head.distanceToSquared(eye)<1)candidate.set(head.x,head.y+.51,head.z);
        else candidate.sub(head).setLength(.54).add(head);
        if(!clear(prior,candidate,.07))candidate.subVectors(prior,head).setLength(.49).add(head);
      }
      move.subVectors(candidate,prior).clampLength(0,MAX_SPEED*dt);
      candidate.copy(prior).add(move);
      if(candidate.distanceToSquared(head)<.2)candidate.sub(head).setLength(.46).add(head);
      if(safe(head,candidate,true,true)&&clear(prior,candidate,.035)){
        step.copy(candidate);limited=false;route=3;
      }
    }
    if(limited&&!framed&&head.distanceToSquared(prior)<.84){
      candidate.copy(prior);
      candidate.y+=dt*4.40;
      if(clear(prior,candidate,.09)&&clear(head,candidate,.08)){
        step.copy(candidate);limited=false;
      }
    }
    if(limited&&!framed){
      // A runner can catch up with an eye pinned against a wall.
      // Slide tangentially toward the live input to preserve the radius.
      const size=prior.distanceToSquared(head);
      for(let i=0;i<4;i++){
        candidate.copy(i<2?prior:carried);
        if(i%2)candidate.y=Math.max(candidate.y,head.y+1.1);
        candidate.lerp(eye,1-(1-handoff)*Math.exp(-9*dt));
        move.subVectors(candidate,prior).clampLength(0,MAX_SPEED*dt+travel);
        candidate.copy(prior).add(move);
        if(!clear(prior,candidate,.08)||!safe(head,candidate,true)&&
          !(size<.65&&candidate.distanceToSquared(head)>size&&clear(head,candidate,.12)))continue;
        step.copy(candidate);limited=false;break;
      }
    }
    if(limited){
      const dx=prior.x-pivot.x,dz=prior.z-pivot.z;
      const radius=Math.hypot(dx,dz),yaw=Math.atan2(dx,dz);
      if(route===2)route=1;
      // Try progressively less rotation on the last clear boom. Translate
      // with the walker, including at a corner where sight of the previous
      // eye has already been lost. Check the actual eye path as well.
      relief=.4;radial=Math.min(0,radial);
      const reach=Math.max(.16,radius-dt*4.6);
      const top=Math.max(head.y+1.24,prior.y);
      let found=false;
      for(let i=0;i<12;i++){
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
        if(i>=10){
          candidate.copy(prior);
          if(i===10)candidate.lerp(head,Math.min(.4,dt*2.8/Math.max(.3,radius)));
          candidate.y-=dt*3.41;
        }
        if(i===7)candidate.copy(prior).setY(Math.min(head.y+2.15,prior.y+dt*2.45));
        move.subVectors(candidate,prior).clampLength(0,MAX_SPEED*dt+travel);
        candidate.copy(prior).add(move);
        if(move.lengthSq()<1e-10||!safe(head,candidate,i>=3)||!clear(prior,candidate,.05))continue;
        step.copy(candidate);found=true;break;
      }
      if(!found){
        if(!active){reset();return false;}
        step.copy(prior);
      }
    }
    return true;
  }

  function update(head:Vector3,eye:Vector3,aim:Vector3,dt:number,aspect:number,
      station:Station|null,side:WellSide,frame:WellFrame|null,
      fov=aspect<1?62:52,guide:Guide|null=null){
    const want=station?.kind==='well'&&(station.x-head.x)**2+(station.z-head.z)**2<3.25**2;
    if(!active&&!want)return false;
    if(active&&pivot.distanceToSquared(head)>9)reset();
    if(dt<=0){
      if(active){eye.copy(prior);aim.copy(look);}
      return active;
    }
    framed=!!want&&compose(head,active?prior:eye,station,side,frame,guide,
      Math.max(.165,aspect*Math.tan(fov*Math.PI/360)));
    if(!framed){
      if(!active&&!want){reset();return false;}
      target.copy(eye);goal.copy(aim);
    }
    if(!active){look.copy(aim);focus.copy(aim);prior.copy(eye);pivot.copy(head);}

    // Approach and release can start on opposite sides of the pair. Move
    // around the player, never through their body along a straight chord.
    carried.copy(prior);
    if(!want)carried.sub(pivot).add(head);
    const travel=carried.distanceTo(prior);
    // Reserve emergency shoulder clearance for a player who actually
    // ran away. A still return should keep the planned street orbit.
    departed=!want&&(departed||travel>.015);
    elapsed=want?0:elapsed+dt;
    const handoff=smoothstep(elapsed,.36,.96);
    orbit(head,eye,aim,dt,guide,travel,handoff);
    if(!resolve(head,eye,dt,travel,handoff))return false;
    focus.sub(pivot).add(head);
    move.subVectors(goal,focus).multiplyScalar(1-(1-handoff)*Math.exp(-(framed?6:10)*dt)).clampLength(0,2.65*dt);
    focus.add(move);
    aimFrom(head,eye,dt);
    // A returning lane can slide its aim along the same line of sight.
    // Match what lookAt renders, even if the focal distances still differ.
    if(!want&&step.distanceToSquared(eye)<.0004+travel*travel*.03&&clear(prior,eye,.03)){
      const aligned=look.distanceToSquared(aim)<.0001+.02*travel*travel||
        elapsed>1.32&&delta.subVectors(look,step).angleTo(back.subVectors(aim,eye))<.018;
      if(aligned&&(elapsed>1.32||prior.distanceTo(eye)<=MAX_SPEED*dt+travel)){reset();return false;}
    }
    active=true;prior.copy(step);pivot.copy(head);eye.copy(step);aim.copy(look);
    return true;
  }

  function diagnostics(){
    return {active,framed,stationId,edge,side,shot,angle:shot>=0?azimuth(shot,side,push):0,push:framed?push:0,limited,
      range:active?prior.distanceTo(look):0};
  }
  return {update,reset,diagnostics};
}
