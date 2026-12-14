import {Vector3} from 'three/webgpu';

type Ray=(a:Vector3,b:Vector3,radius:number)=>number;
const PAD=.16, MARGIN=.055, SIDE=.58, START=2.57;
const CLOSE_SIDE=1.15,CLOSE_AIM=.26;
const liftAt=(t:number)=>t*(2-t);

/**
 * Correct a collapsed exterior boom after the usual collision and spring.
 * The input yaw remains the movement frame. Only eye and aim are outputs.
 * Keep a persistent solver per camera and reset it for cuts and interiors.
 */
export function laneCamera(ray:Ray,floor:(x:number,z:number)=>number,inside:(x:number,z:number)=>boolean){
  const anchor=new Vector3(),via=new Vector3(),last=new Vector3(),prior=new Vector3();
  const pivot=new Vector3(),probe=new Vector3(),best=new Vector3(),goal=new Vector3();
  const eye0=new Vector3(),aim0=new Vector3();
  const shoulderPoint=new Vector3(),closeTarget=new Vector3();
  let ready=false,active=false,turn=0,side=0,closeSide=0,closeYaw=0,releasing=false;

  function reset(){live=settling=tracking=ready=false;side=closeSide=0;releasing=false;active=false;}
  function save(eye:Vector3,aim:Vector3,head:Vector3,yaw:number){
    eye0.subVectors(eye,head);aim0.subVectors(aim,head);
    last.copy(head);prior.copy(eye);turn=yaw;ready=true;
  }
  function free(eye:Vector3,aim:Vector3,head:Vector3,yaw:number){
    anchor.copy(head);save(eye,aim,head,yaw);active=false;side=closeSide=0;releasing=false;
    return 'free';
  }
  function entersRoom(p:Vector3){
    // A camera already looking through an open door can slide back out.
    return inside(p.x,p.z)&&!(ready&&inside(prior.x,prior.z));
  }
  function clip(origin:Vector3,point:Vector3,length:number){
    const f=ray(origin,point,PAD);
    if(f<1)point.lerp(origin,Math.min(1,1-f+MARGIN/Math.max(.001,length)));
  }

  // Clear center rays can leave the far shoulder hidden behind a corner.
  // Use a short raised boom only when it actually opens that sight line.
  function closeView(head:Vector3,rx:number,rz:number,sign:number,hold:boolean){
    shoulderPoint.set(head.x-rx*sign*.21,head.y-.23,head.z-rz*sign*.21);
    if(!hold&&ray(shoulderPoint,best,.015)===1)return false;
    pivot.set(head.x+rx*sign*CLOSE_SIDE,head.y,head.z+rz*sign*CLOSE_SIDE);
    probe.set(pivot.x-rz*1.55,head.y+1.12,pivot.z+rx*1.55);
    if(entersRoom(probe)||probe.y<floor(probe.x,probe.z)||ray(head,pivot,.016)<1||
       ray(pivot,probe,PAD)<1||ray(head,probe,.01)<1||ray(shoulderPoint,probe,.015)<1)return false;
    best.copy(probe);via.copy(pivot);
    goal.set(head.x+rx*sign*CLOSE_AIM,head.y-.35,head.z+rz*sign*CLOSE_AIM);
    return true;
  }

  function solve(head:Vector3,wish:Vector3,eye:Vector3,aim:Vector3,yaw:number,dt:number,enabled=true){
    if(!enabled){reset();return 'off';}
    if(last.distanceToSquared(head)>9)reset();
    const available=head.distanceTo(eye);
    // Far from a wall this adds no collision query unless the eye just moved
    // far enough to have passed a post between otherwise clear camera rays.
    const cut=ready&&!active&&available>START&&prior.distanceTo(eye)>.31&&ray(prior,eye,.03)<1;
    if(!active&&available>START&&!cut)return free(eye,aim,head,yaw);
    const full=head.distanceTo(wish),start=Math.min(START,full*.85);
    if(full<.91||!active&&available>start&&!cut)return free(eye,aim,head,yaw);
    const rx=Math.cos(yaw),rz=Math.sin(yaw),fx=rz,fz=-rx;
    let mode='free',found=available,selected=0,close=0;
    best.copy(eye);goal.copy(aim);via.copy(head);
    if(available<start){
      // Grazing a corner: try the last open shoulder first. Sweep a padded
      // boom there and check visibility separately from the actual head.
      const current=(wish.x-head.x)*rx+(wish.z-head.z)*rz;
      const preferred=side||SIDE;
      // Hysteresis prevents a single step or small aim change switching
      // shoulders. Release as the alley opens or the user turns the view.
      if(closeSide&&available<1.62&&Math.cos(yaw-closeYaw)>.991&&closeView(head,rx,rz,closeSide,true)){
        selected=closeSide*SIDE;close=closeSide;mode='shoulder';
      }
      for(let i=0;i<2&&!close;i++){
        const shift=i===0?preferred:-preferred;
        pivot.set(head.x+rx*shift,head.y,head.z+rz*shift);
        if(ray(head,pivot,.016)<1)continue;
        probe.set(wish.x+rx*(shift-current),wish.y,wish.z+rz*(shift-current));
        clip(pivot,probe,pivot.distanceTo(probe));
        const d=pivot.distanceTo(probe);
        if(d<Math.max(1.65,found+.36)||entersRoom(probe)||probe.y<floor(probe.x,probe.z)||ray(head,probe,.01)<1)continue;
        const back=Math.max(.01,(pivot.x-probe.x)*fx+(pivot.z-probe.z)*fz);
        const lift=2.15*liftAt(Math.max(0,1-back/3.45));
        if(lift>probe.y-head.y+.001){
          probe.y=head.y+lift;
          if(ray(pivot,probe,PAD)<1||ray(head,probe,.01)<1)continue;
        }
        best.copy(probe);via.copy(pivot);
        const aimSide=Math.min(.35,.108*d)*Math.sign(shift);
        goal.set(head.x+rx*aimSide,head.y+Math.min(.15,d*.056),head.z+rz*aimSide);
        selected=shift;found=d;mode='shoulder';
        if(d>=start||side===shift)break;
      }
      if(selected&&!close&&available<.65&&(!ready||last.distanceToSquared(head)>.000001&&Math.cos(yaw-turn)>Math.cos(.54*dt))){
        const sign=Math.sign(selected);
        if(closeView(head,rx,rz,sign,false)){
          close=sign;closeYaw=yaw;
        }
      }
      if(mode==='free'){
        // A flat wall has no lateral escape. Rise on the same azimuth,
        // checking overhangs before committing even a short vertical boom.
        const h=Math.max(.008,(head.x-eye.x)*fx+(head.z-eye.z)*fz);
        const t=Math.max(0,1-h/start);
        const lift=Math.max(eye.y-head.y,Math.min(2.15,full*.85)*liftAt(t));
        for(let i=0;i<2;i++){
          const back=i===0?h:Math.min(.02,h);
          probe.set(head.x-fx*back,head.y+lift,head.z-fz*back);
          clip(head,probe,head.distanceTo(probe));
          const len=head.distanceTo(probe);
          if(len<=Math.max(.8,available+.01)||probe.y<floor(probe.x,probe.z))continue;
          const depth=Math.max(.001,(head.x-probe.x)*fx+(head.z-probe.z)*fz);
          const look=Math.atan2(probe.y-head.y,depth)-.06-.23*t;
          const ahead=len*Math.cos(look);
          best.copy(probe);
          goal.set(probe.x+fx*ahead,probe.y-len*Math.sin(look),probe.z+fz*ahead);
          mode='rise';break;
        }
        // A restored position may start inside the padding of every boom.
        if(mode==='free'&&available<.11){
          for(let i=0;i<4;i++){
            const sx=i===0?rx:i===1?-rx:i===2?-fx:fx;
            const sz=i===0?rz:i===1?-rz:i===2?-fz:fz;
            pivot.set(head.x+sx*.249,head.y,head.z+sz*.249);
            probe.set(pivot.x,pivot.y+lift,pivot.z);
            if(ray(pivot,probe,PAD)<1||ray(head,probe,.01)<1||ray(head,pivot,.01)<1)continue;
            best.copy(probe);via.copy(pivot);
            goal.set(pivot.x+fx*.49,head.y,pivot.z+fz*.49);
            mode='rise';break;
          }
        }
      }
    }
    if(!active&&mode==='free'&&!cut)return free(eye,aim,head,yaw);
    const stable=ready&&Math.abs(eye0.x-best.x+head.x)+Math.abs(eye0.y-best.y+head.y)+Math.abs(eye0.z-best.z+head.z)<.0001;
    if(ready&&!stable){
      // Ease the boom's length and pitch in the user's new yaw frame. Every
      // intermediate choice is collision-tested, including the old shoulder.
      const wanted=(best.x-head.x)*rx+(best.z-head.z)*rz;
      const c=Math.cos(turn),s=Math.sin(turn),previous=eye0.x*c+eye0.z*s;
      const oldBack=Math.max(.01,-eye0.x*s+eye0.z*c);
      const newBack=Math.max(.01,(head.x-best.x)*fx+(head.z-best.z)*fz);
      const before=Math.atan2(eye0.y,oldBack),after=Math.atan2(best.y-head.y,newBack);
      const d0=Math.hypot(oldBack,eye0.y),d1=Math.hypot(newBack,best.y-head.y);
      const short=close||closeSide||releasing;
      const rate=1-Math.exp(-(short?3.3:7.3)*dt),d=d0+(d1-d0)*rate;
      const step=dt*(short?1.5:3.1);
      const pitch=before+Math.max(-step,Math.min(step,(after-before)*rate*1.65));
      const shoulder=previous+(wanted-previous)*rate;
      for(let i=0;i<8;i++){
        let h=shoulder;
        if(i===1)h=previous;
        if(i===2)h=wanted;
        if(i===3||i===4)h=Math.sign(previous)*(i===3?.51:.61);
        const a=i<5?pitch:pitch+(after-pitch)*(i-4)/3;
        const horizontal=d*Math.cos(a);
        pivot.set(head.x+rx*h,head.y,head.z+rz*h);
        if(Math.abs(h)>.02&&ray(head,pivot,.01)<1)continue;
        probe.set(pivot.x-fx*horizontal,head.y+d*Math.sin(a),pivot.z-fz*horizontal);
        clip(pivot,probe,d);
        const actual=pivot.distanceTo(probe);
        if(actual<.89||mode!=='free'&&entersRoom(probe)||actual<Math.abs(h)*(a>1.15?3.26:short?1.59:1.87)||
           probe.y<floor(probe.x,probe.z)||ray(head,probe,.01)<1||ray(prior,probe,.03)<1)continue;
        // Keep the face and torso on screen even in narrow portrait crops.
        const back=Math.max(.01,(pivot.x-probe.x)*fx+(pivot.z-probe.z)*fz);
        const t=Math.max(0,1-back/start),ratio=Math.min(.056,.15/actual);
        const bias=Math.atan2(Math.cos(a)*ratio,1-Math.sin(a)*ratio)+.23*t*Math.max(0,Math.sin(a))
          -Math.min(.19,Math.max(0,1.68/actual-1)*.24);
        const look=Math.min(1.29,a-bias),ahead=actual*Math.cos(look);
        const aimSide=Math.sign(h)*Math.min(.222*actual,Math.max(Math.abs(h)*.35/SIDE,Math.abs(h)-ahead*.16));
        goal.set(probe.x+fx*ahead+rx*(aimSide-h),probe.y-actual*Math.sin(look),probe.z+fz*ahead+rz*(aimSide-h));
        if(short){
          const blend=Math.min(1,Math.max(0,(Math.abs(h)-SIDE)/(CLOSE_SIDE-SIDE)));
          closeTarget.set(head.x+rx*Math.sign(h)*CLOSE_AIM,head.y-.35,head.z+rz*Math.sign(h)*CLOSE_AIM);
          goal.lerp(closeTarget,blend);
        }
        best.copy(probe);via.copy(pivot);break;
      }
    }
    if(ready&&prior.distanceTo(best)>.30&&ray(prior,best,.025)<1){
      // Two open booms can straddle a post. Retract along the last open ray.
      for(let i=0;i<3;i++){
        const mid=i===0?anchor:head;
        probe.lerpVectors(prior,mid,i===2?.22:.39);
        if(i<2)probe.y=Math.max(probe.y,Math.min(prior.y+Math.min(.4,12*dt),head.y+1.27));
        if(ray(prior,probe,PAD)<1||ray(head,probe,.01)<1||probe.y<floor(probe.x,probe.z)||head.distanceTo(probe)<.84)continue;
        best.copy(probe);via.copy(mid);
        const shifted=(probe.x-head.x)*rx+(probe.z-head.z)*rz;
        const aimSide=Math.sign(shifted)*Math.min(probe.distanceTo(head)*.193,Math.abs(shifted)*.7);
        goal.set(head.x+rx*aimSide,head.y-.065,head.z+rz*aimSide);
        mode='slide';break;
      }
    }
    if(ready){
      // Cap an unexpected pitch change as far as the view of the body allows.
      const oldPitch=Math.atan2(eye0.y-aim0.y,Math.hypot(eye0.x-aim0.x,eye0.z-aim0.z));
      const span=Math.max(.001,Math.hypot(best.x-goal.x,best.z-goal.z));
      const angle=Math.atan2(best.y-goal.y,span),limit=dt*(close||closeSide||releasing?1.6:2.9);
      if(Math.abs(angle-oldPitch)>limit){
        const wanted=oldPitch+Math.sign(angle-oldPitch)*limit;
        const depth=Math.max(.01,((head.x-best.x)*(goal.x-best.x)+(head.z-best.z)*(goal.z-best.z))/span);
        const low=Math.atan2(best.y-head.y+.41,depth)-.42;
        const high=Math.atan2(best.y-head.y-.23,depth)+.42;
        goal.y=best.y-span*Math.tan(Math.min(1.30,Math.max(low,Math.min(high,wanted))));
      }
    }
    if(mode==='free'&&best.distanceTo(eye)<.01&&Math.abs(goal.y-aim.y)<.04)return free(eye,aim,head,yaw);
    eye.copy(best);aim.copy(goal);
    if(selected)side=selected;
    releasing=!close&&!!(releasing||closeSide)&&Math.abs((eye.x-head.x)*rx+(eye.z-head.z)*rz)>SIDE+.025;
    closeSide=close;
    anchor.copy(via);active=true;save(eye,aim,head,yaw);
    return mode==='free'?'return':mode;
  }
  // Let the collision solver finish its arm before handling a switch of
  // shoulder. Keep this eye separate so easing cannot feed back into
  // selection of the next unobstructed camera.
  const lens=new Vector3(),watch=new Vector3(),point=new Vector3(),root=new Vector3();
  let live=false,settling=false,tracking=false,heading=0;
  const wrap=(a:number)=>Math.atan2(Math.sin(a),Math.cos(a));
  const bound=(x:number,k:number)=>Math.min(k,Math.max(-k,x));
  function update(head:Vector3,wish:Vector3,eye:Vector3,aim:Vector3,yaw:number,dt:number,enabled=true){
    const track=active||tracking;
    const mode=solve(head,wish,eye,aim,yaw,dt,enabled);
    if(!enabled)return mode;
    tracking=false;
    if(live&&root.distanceToSquared(head)<9&&(track||mode!=='free')&&dt>0){
      const pan=wrap(yaw-heading);
      const desired=Math.atan2(aim.x-eye.x,eye.z-aim.z);
      const tilt=Math.atan2(eye.y-aim.y,Math.hypot(aim.x-eye.x,aim.z-eye.z));
      const lastYaw=Math.atan2(watch.x-lens.x,lens.z-watch.z)+pan;
      const lastPitch=Math.atan2(lens.y-watch.y,Math.hypot(watch.x-lens.x,watch.z-lens.z));
      const gap=lens.distanceTo(eye);
      const step=6.3*dt+root.distanceTo(head)+Math.abs(pan)*Math.hypot(lens.x-root.x,lens.z-root.z);
      const diff=wrap(desired-lastYaw),limit=1.55*dt;
      if((settling||Math.abs(tilt-lastPitch)>Math.max(.09,3.4*dt))&&gap>step+.01&&mode!=='free'){
        settling=false;
        for(let i=0;i<5;i++){
          if(i===0)point.lerpVectors(lens,eye,step/gap);
          else{
            const c=Math.cos(yaw),s=Math.sin(yaw);
            const shift=i===1?Math.sign((eye.x-lens.x)*c+(eye.z-lens.z)*s):i===2?0:i===3?-1:1;
            point.set(head.x+c*shift*.63,Math.max(head.y+1.21,lens.y),head.z+s*shift*.63);
            const length=point.distanceTo(lens);
            if(length<.015)continue;
            point.lerp(lens,Math.max(0,1-step/length));
          }
          if(point.distanceToSquared(head)<.67||point.y<floor(point.x,point.z)||entersRoom(point)||
            ray(point,point,PAD)<1||ray(head,point,.013)<1||ray(lens,point,.023)<1)continue;
          eye.copy(point);settling=tracking=true;break;
        }
      }else settling=false;
      if(tracking||Math.abs(diff)>limit||Math.abs(tilt-lastPitch)>dt*2.9){
        // Carry user yaw immediately. Only the correction from the wall
        // eases; constrain the result by the head and torso in portrait.
        let look=lastYaw+bound(diff,limit);
        const x=head.x-eye.x,z=head.z-eye.z,y=eye.y-head.y;
        const r=Math.hypot(x,z),facing=Math.atan2(x,-z);
        const slack=Math.asin(Math.min(1,.242*Math.hypot(r,y)/Math.max(.01,r)));
        look=facing+bound(wrap(look-facing),slack);
        const depth=Math.max(.005,x*Math.sin(look)-z*Math.cos(look));
        const low=Math.atan2(y+.41,depth)-.409,high=Math.atan2(y,depth)+.395;
        const angle=Math.min(1.33,Math.max(low,Math.min(high,lastPitch+bound(tilt-lastPitch,dt*2.9))));
        const length=Math.max(.25,eye.distanceTo(aim)),span=length*Math.cos(angle);
        aim.set(eye.x+Math.sin(look)*span,eye.y-length*Math.sin(angle),eye.z-Math.cos(look)*span);
        tracking=true;
      }
    }
    lens.copy(eye);watch.copy(aim);root.copy(head);heading=yaw;live=true;
    return mode;
  }
  return {update,reset};
}
