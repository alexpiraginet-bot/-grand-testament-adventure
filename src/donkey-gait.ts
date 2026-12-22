import * as THREE from 'three/webgpu';

/** Reused after each apply. Phase 0 is the left fore strike, one cycle per
 * stride. Bits 1,2,4,8 and hooves use left fore, right fore, left hind,
 * right hind order. A diagonal strike can set two bits at once. */
export interface DonkeyStride {
  phase:number;cadence:number;speed:number;turn:number;trot:number;
  contacts:number;strikes:number;hooves:THREE.Vector3[];
  /** In unscaled actor metres, relative to donkey-idle-r8 at t=0.
   * Transform a rest point on the blanket with body before root.localToWorld. */
  body:THREE.Matrix4;bob:number;sway:number;pitch:number;roll:number;
}
type Floor=(x:number,z:number)=>number;
const V=()=>new THREE.Vector3(),Q=()=>new THREE.Quaternion();
const {clamp,damp,lerp}=THREE.MathUtils;
const smooth=(u:number)=>{u=clamp(u,0,1);return u*u*(3-2*u);};
const tau=Math.PI*2,up=V().set(0,1,0),across=V().set(1,0,0);
const seat=V().set(.089,1.002,.08),origin=V().set(0,.08370691,-.00000029);

// R8's automatic names misclassify one foreleg as spine and a tail bone
// as a limb. Last two columns are the ankle and centre of low hoof vertices
// measured on both approved idle skins. Each ankle has a different height.
const anatomy=[
  ['tripoSpine_2','bone_8','bone_9',[-.046658,.134359,-.264947],[-.081308,0,-.326587]],
  ['tripo0_Right_Limb_0','tripo0_Right_Limb_1','tripo0_Right_Limb_2',[.199400,.127019,-.289553],[.201842,0,-.352799]],
  ['tripo0_Left_Limb_1','tripo0_Left_Limb_2','tripo0_Left_Limb_3',[-.022063,.146884,.477864],[-.055995,0,.423506]],
  ['tripo1_Right_Limb_1','tripo1_Right_Limb_2','tripo1_Right_Limb_3',[.230157,.131290,.453260],[.243286,0,.382158]],
] as const;

/** One solver per mounted R8 clone. Restore before the mixer, play its
 * original idle, then apply once after advancing the root. No skin changes. */
export function donkeyGait(root:THREE.Group,scene:THREE.Object3D){
  const find=(name:string)=>scene.getObjectByName(name)??scene.getObjectByName(name.replace('tripo','tripo::'));
  const nodes=['tripoRoot','tripoHead_0','tripoHead_1',...anatomy.flatMap(a=>[a[0],a[1],a[2]]),
    'tripo0_Left_Limb_0','tripo1_Right_Limb_0'].map(find);
  if(!nodes.every(b=>(b as THREE.Bone|undefined)?.isBone&&b?.parent))return null;
  const bones=nodes as THREE.Bone[],[trunk,neck,head]=bones;
  if(bones[9].parent!==bones[15]||bones[12].parent!==bones[16])return null;
  for(let i=3;i<15;i+=3)if(bones[i+1].parent!==bones[i]||bones[i+2].parent!==bones[i+1])return null;
  const saved=bones.map(b=>({p:b.position.clone(),q:b.quaternion.clone()}));
  let applied=false,initialized=false,walking=false;
  function restore(){
    if(!applied)return;
    for(let i=0;i<bones.length;i++){
      bones[i].position.copy(saved[i].p);bones[i].quaternion.copy(saved[i].q);
    }
    applied=false;
  }
  root.updateWorldMatrix(true,true);
  const inv=new THREE.Matrix4().copy(root.matrixWorld).invert();
  const parentSpace=new THREE.Matrix4().copy(trunk.parent!.matrixWorld).invert().multiply(root.matrixWorld);
  const rootQ=root.getWorldQuaternion(Q()),invQ=rootQ.clone().invert();
  const relative=(b:THREE.Object3D)=>b.getWorldQuaternion(Q()).premultiply(invQ);
  const local=(b:THREE.Object3D)=>V().setFromMatrixPosition(b.matrixWorld).applyMatrix4(inv);
  const base=local(trunk),trunkParent=relative(trunk.parent!),trunkRest=relative(trunk);
  const neckParent=relative(neck.parent!),headParent=relative(head.parent!);
  const state:DonkeyStride={phase:0,cadence:0,speed:0,turn:0,trot:0,contacts:15,strikes:0,hooves:[],
    body:new THREE.Matrix4(),bob:0,sway:0,pitch:0,roll:0};
  const legs=anatomy.map((a,i)=>{
    const [upper,lower,foot]=bones.slice(3+3*i,6+3*i);
    const parent=upper.parent!,parentQ=relative(parent),im=parentQ.clone().invert();
    const unit=root.getWorldScale(V()).x/parent.getWorldScale(V()).x;
    const hip=local(upper),knee=local(lower),ankle=local(foot);
    const u=knee.clone().sub(hip),v=ankle.clone().sub(knee);
    const l1=u.length(),l2=v.length(),home=V().fromArray(a[4]),sole=V();
    state.hooves.push(sole);
    return {upper,lower,foot,side:i%2?1:-1,rest:hip.sub(base).add(origin),home,sole,offset:V().fromArray(a[3]).sub(home),
      u:u.normalize(),v:v.normalize(),l1,l2,reach:l1+l2-.0005,upperQ:relative(upper),lowerQ:relative(lower),
      footQ:relative(foot),parent:parentQ.clone(),parentQ,pelvis:local(parent).sub(base).add(origin),
      slide:V().set(0,0,unit).applyQuaternion(im),drop:V().set(0,-unit,0).applyQuaternion(im),
      hip:V(),target:V(),orientation:rootQ.clone(),takeoff:V(),liftQ:Q(),park:V(),parkQ:Q(),grounded:true,early:false,launch:0,delay:0,duration:0,rejoin:0,lastPhase:0,extension:0};
  });
  if(legs.some(l=>!(l.l1>.3&&l.l1<.42&&l.l2>.2&&l.l2<.3)))return null;
  type Leg=typeof legs[number];
  const center=V(),last=V(),size=V(),forward=V(),end=V(),endQ=Q(),movement=V();
  const bodyQ=Q(),turnQ=Q(),q=Q(),qu=Q(),ql=Q(),euler=new THREE.Euler();
  const delta=V(),pole=V(),knee=V(),joint=V(),pivot=V(),shift=V();
  let heading=0,lag=.25,elapsed=0,motion=0,lean=0,tilt=0,settle=1,quiet=0;
  let speed=0,turn=0,scale=1,dy=0,phase=0,steer=0,angular=0,travel=0,heave=0;
  // Only adjust a flying hoof or its destination. At a pivot two opposite
  // feet can otherwise converge on the same patch of ground. Reserve the
  // middle of the track for clearance and ease into the inside boundary.
  function clearTrack(l:Leg,p:THREE.Vector3){
    const inward=(l.home.x-delta.copy(p).applyMatrix4(inv).x)*l.side;
    if(inward>.042){
      const correction=inward-.042-.022*Math.tanh((inward-.042)/.022);
      p.add(delta.set(l.side*scale*correction,0,0).applyQuaternion(rootQ));
    }
  }
  // Constant-curvature prediction at touchdown. Keep the planted sole
  // in world space throughout stance, including when turning in place.
  function landing(l:Leg,t:number,floor?:Floor,align=1,underfoot=false){
    const arc=t*steer,mid=heading+arc*.5;
    const distance=Math.abs(arc)<1e-5?travel*t:travel*2*Math.sin(arc*.5)/steer;
    endQ.setFromAxisAngle(up,-arc).multiply(rootQ);
    end.copy(l.home).multiplyScalar(scale).applyQuaternion(endQ).add(center);
    end.x+=Math.sin(mid)*distance;end.z-=Math.cos(mid)*distance;
    if(underfoot){
      end.copy(l.sole).applyMatrix4(inv);end.y=0;end.applyMatrix4(root.matrixWorld);
    }else clearTrack(l,end);
    const y=floor?.(end.x,end.z);
    if(y===undefined||!Number.isFinite(y)){end.y+=dy*t;return;}
    end.y=y;
    // Match the slope under the sole, not a plane through the body.
    // Blend in the tangent on approach and freeze it for the whole plant.
    if(floor&&align>0){
      const d=.04*scale,x=floor(end.x+d,end.z),z=floor(end.x,end.z+d);
      if(Number.isFinite(x+z)){
        pole.set(clamp((y-x)/d,-.45,.45),1,clamp((y-z)/d,-.45,.45)).normalize();
        delta.copy(up).applyQuaternion(endQ);
        q.setFromUnitVectors(delta,pole).multiply(endQ);
        endQ.slerp(q,align);
      }
    }
  }
  function start(l:Leg){
    l.takeoff.copy(l.sole);l.liftQ.copy(l.orientation);
  }
  function swing(l:Leg,u:number,lift:number,floor?:Floor){
    const w=smooth(u+.038*Math.sin(tau*u)),arc=Math.sin(Math.PI*clamp(u,0,1));
    l.sole.lerpVectors(l.takeoff,end,w);clearTrack(l,l.sole);
    const rise=scale*lift*arc**1.46;
    l.sole.y+=rise;
    const terrain=floor?.(l.sole.x,l.sole.z);
    if(terrain!==undefined&&Number.isFinite(terrain))l.sole.y=Math.max(l.sole.y,terrain+.65*rise);
    l.orientation.slerpQuaternions(l.liftQ,endQ,w);
    l.orientation.multiply(turnQ.setFromAxisAngle(across,-1.75*lift*arc*Math.sin(tau*u)));
    l.grounded=false;
  }
  function land(l:Leg,i:number){
    if(!l.grounded)state.strikes|=1<<i;
    l.sole.copy(end);l.orientation.copy(endQ);l.grounded=true;
  }

  function maxHeight(l:Leg){
    const span=(l.target.x-l.hip.x)**2+(l.target.z-l.hip.z)**2;
    return l.target.y+Math.sqrt(Math.max(0,l.reach*l.reach-span))-l.hip.y;
  }
  function solve(l:Leg,i:number){
    delta.subVectors(l.target,l.hip);
    const d=clamp(delta.length(),Math.abs(l.l1-l.l2)+.0001,l.reach);
    delta.normalize();
    const along=(l.l1*l.l1-l.l2*l.l2+d*d)/(2*d);
    // Fore knees fold forward, hocks backward.
    pole.set(0,0,i<2?-1:1);pole.addScaledVector(delta,-pole.dot(delta)).normalize();
    knee.copy(delta).multiplyScalar(along).addScaledVector(pole,Math.sqrt(Math.max(0,l.l1*l.l1-along*along)));
    joint.copy(delta).multiplyScalar(d).sub(knee).normalize();
    qu.setFromUnitVectors(l.u,knee.normalize()).multiply(l.upperQ);
    ql.setFromUnitVectors(l.v,joint).multiply(l.lowerQ);
    l.upper.quaternion.copy(q.multiplyQuaternions(bodyQ,l.parent).invert()).multiply(qu).normalize();
    l.lower.quaternion.copy(qu.invert()).multiply(ql).normalize();
    l.foot.quaternion.copy(ql.invert()).multiply(invQ).multiply(l.orientation).multiply(l.footQ).normalize();
  }

  function apply(dt:number,floor?:Floor){
    if(!Number.isFinite(dt)||dt<=0)return state;
    restore();
    root.updateWorldMatrix(true,false);root.matrixWorld.decompose(center,rootQ,size);
    scale=size.x;
    if(!(scale>0&&Number.isFinite(center.x+center.y+center.z+scale)))return state;
    inv.copy(root.matrixWorld).invert();invQ.copy(rootQ).invert();
    forward.set(0,0,-1).applyQuaternion(rootQ);
    const yaw=Math.atan2(forward.x,-forward.z);
    const angle=yaw-heading;
    movement.subVectors(center,last);
    const reset=!initialized||dt>.16||movement.length()>Math.max(.8,dt*6);
    if(reset){
      initialized=true;walking=false;motion=lean=tilt=steer=angular=travel=heave=0;phase=0;settle=1;lag=.25;
      state.trot=state.bob=state.sway=state.pitch=state.roll=0;
    }
    const previous=reset?0:speed;
    turn=reset?0:clamp(Math.atan2(Math.sin(angle),Math.cos(angle))/dt,-3,3);
    heading=yaw;
    speed=reset?0:clamp((movement.x*Math.sin(yaw)-movement.z*Math.cos(yaw))/dt,-2,4.5);
    dy=reset?0:movement.y/dt;
    last.copy(center);elapsed+=dt;
    for(let i=0;i<bones.length;i++){saved[i].p.copy(bones[i].position);saved[i].q.copy(bones[i].quaternion);}
    applied=true;
    travel=damp(travel,speed,22,dt);steer=damp(steer,turn,12,dt);angular=damp(angular,Math.abs(turn),17,dt);
    quiet=Math.hypot(speed/scale,.55*turn)>.015?0:quiet+dt;
    const pace=Math.hypot(speed/scale,.81*angular),moving=quiet===0||(walking&&Math.abs(previous)<.15&&quiet<.061);
    const trot=smooth((Math.abs(speed)/scale-1.3)/.7);
    const cadence=lerp(.78+.69*pace,1.35+.315*pace,trot);
    const duty=lerp(.69-.14*smooth(pace/1.4),clamp(.57-.069*pace,.275,.44),trot);
    const step=cadence*dt;
    const offset=(1-trot)*.25;
    if(moving&&!walking){
      phase=.5+.5*duty*trot;lag=offset;
    }
    if(moving){
      phase=(phase+step)%1;
      lag+=clamp(offset-lag,-.36*step,.36*step);
    }
    state.phase=phase;state.cadence=moving?cadence:0;
    state.speed=speed;state.turn=turn;
    const previousContacts=state.contacts,recovery=previousContacts===15?0:.15;
    state.contacts=state.strikes=0;
    const gain=smooth(pace/.65);
    if(walking&&!moving)settle=0;
    if(!moving)settle+=dt;
    for(let i=0;i<legs.length;i++){
      const l=legs[i];
      if(reset){
        landing(l,0,floor);l.grounded=true;land(l,i);
      }else if(moving){
        const f=(phase+(i===0?0:i===1?.5:i===2?.5-lag:1-lag))%1;
        const stride=Math.hypot(travel/scale-l.home.x*steer,l.home.z*steer);
        const lead=Math.min(.5*duty/cadence,(i<2?.207:.225)/Math.max(stride,.01));
        delta.copy(l.sole).applyMatrix4(inv).sub(l.home);
        const extension=Math.hypot(delta.x,delta.z);
        // A hind leg can otherwise stay planted for an extra quarter
        // cycle while the diagonal trot opens into a four-beat walk.
        const trailing=extension>(i<2?.207:.216)&&extension>l.extension&&f>.09;
        const closing=-delta.x*l.side>.060&&turn*l.home.z*l.side<0;
        const crossing=walking&&f<l.lastPhase;
        if(crossing||!walking)l.early=false;
        if(!walking){
          // A short stop can end halfway through bringing a leg home.
          // Complete its landing instead of starting another full swing.
          l.rejoin=!l.grounded&&f<.4?.082:0;
          if(l.rejoin)start(l);
        }
        if(l.rejoin>0){
          l.rejoin-=dt;
          landing(l,lead-f/cadence,floor);
          if(l.rejoin<=0)land(l,i);
          else swing(l,1-l.rejoin/.082,.009,floor);
        }else if(!l.grounded&&crossing){
          landing(l,lead-f/cadence,floor);land(l,i);
        }else if(!l.early&&(!l.grounded||f>=duty||trailing||closing)){
          if(l.grounded||!walking){
            start(l);
            l.launch=walking&&!crossing?Math.max(l.lastPhase,Math.min(duty,f-step*.3)):Math.max(0,f-step);
          }
          const u=clamp((f-l.launch)/Math.max(.0001,1-l.launch),0,1);
          landing(l,(1-f)/cadence+lead,floor,smooth((u-.6)/.4));
          swing(l,u,(.024+.042*gain+.052*trot)*(i<2?1:.94)*smooth(pace/.19),floor);
        }
        l.extension=extension;l.lastPhase=f;
      }else if(settle<.72){
        // Finish airborne steps first. Bring the two diagonals home in
        // succession, so a halt never launches all four feet together.
        if(walking){
          start(l);landing(l,0,floor);l.park.copy(end);l.parkQ.copy(endQ);
          l.delay=l.grounded?recovery+(i===0||i===3?0:.19):0;
          l.duration=l.grounded?.17:.14;
        }
        end.copy(l.park);endQ.copy(l.parkQ);
        const u=(settle-l.delay)/l.duration;
        const distance=l.takeoff.distanceTo(end)/scale;
        if(distance<.001||u>=1)land(l,i);
        else if(u>0)swing(l,u,Math.min(.052,distance*.3),floor);
      }
      if(l.grounded)state.contacts|=1<<i;
    }
    // Only a trot has a suspension interval. If a sharp reversal forces
    // the last support to lift early, transfer weight to the descending hoof.
    if(moving&&!state.contacts&&trot<.05&&state.trot<.2){
      let first=0,keep=-1;
      for(let i=0;i<legs.length;i++){
        const l=legs[i];
        if(l.lastPhase>legs[first].lastPhase)first=i;
        if(previousContacts&(1<<i)){
          delta.copy(l.takeoff).applyMatrix4(inv).sub(l.home);
          if(-delta.x*l.side<.083&&Math.hypot(delta.x,delta.z)<.235)keep=i;
        }
      }
      if(keep>=0){
        const l=legs[keep];
        l.sole.copy(l.takeoff);l.orientation.copy(l.liftQ);l.grounded=true;
        state.contacts=1<<keep;
      }else{
        const l=legs[first];
        landing(l,0,floor,1,true);land(l,first);l.early=true;
        state.contacts=1<<first;
      }
    }
    for(const l of legs)l.target.copy(l.offset).multiplyScalar(scale).applyQuaternion(l.orientation).add(l.sole).applyMatrix4(inv);
    walking=moving;
    motion=damp(motion,moving?gain:0,12,dt);
    state.trot=damp(state.trot,moving?trot:0,12,dt);
    lean=damp(lean,clamp(-turn*speed*.012,-.05,.05),7,dt);
    tilt=damp(tilt,clamp((speed-previous)/dt*.005,-.027,.02),8,dt);
    const cycle=phase*tau,walk=motion*(1-state.trot);
    state.pitch=.014*walk*Math.sin(cycle*2)+tilt;
    state.roll=.015*walk*Math.sin(cycle)+lean;
    state.sway=.012*walk*Math.cos(cycle)-.14*lean;
    // A damped vertical response prevents an abrupt collision or release
    // of the controls from snapping the rider between two gait heights.
    const frequency=2*tau*cadence,spring=40,k=frequency/spring;
    const wave=Math.min(.006*motion+.010*state.trot,9.4/(frequency*frequency));
    const rest=.0015*(Math.cos(elapsed*tau/2.4)-1)*(1-motion);
    const target=rest-.011*state.trot-wave*(1+k*k)*Math.cos(2*(cycle-Math.PI*duty+Math.atan(k)));
    const gap=state.bob-target,rate=heave+spring*gap,decay=Math.exp(-spring*dt);
    let bob=target+(gap+rate*dt)*decay;
    heave=(heave-spring*rate*dt)*decay;
    bodyQ.setFromEuler(euler.set(state.pitch,0,state.roll,'YXZ'));
    shift.copy(seat).sub(pivot.copy(seat).applyQuaternion(bodyQ));shift.x+=state.sway;
    // The shoulder blade can slide on the ribcage. Behind, rotate the
    // extra thigh segment around the hip, preserving its length.
    for(let i=0;i<legs.length;i++){
      const l=legs[i];
      const stride=(l.target.z-l.rest.z)*motion;
      if(i<2){
        const slide=clamp(stride*.135,-.038,.038);
        l.upper.position.addScaledVector(l.slide,slide);
        l.hip.copy(l.rest);l.hip.z+=slide;
      }else{
        turnQ.setFromAxisAngle(across,clamp(-stride*.48,-.15,.15));
        l.hip.copy(l.rest).sub(l.pelvis).applyQuaternion(turnQ).add(l.pelvis);
        l.parent.multiplyQuaternions(turnQ,l.parentQ);
        l.upper.parent!.quaternion.copy(trunkRest).invert().multiply(l.parent).normalize();
      }
      l.hip.applyQuaternion(bodyQ).add(shift);
      let limit=maxHeight(l);
      if(i<2&&bob>limit-.012){
        const drop=clamp((bob-limit+.012)*.78,0,.026);
        l.upper.position.addScaledVector(l.drop,drop);
        l.hip.add(delta.set(0,-drop,0).applyQuaternion(bodyQ));limit=maxHeight(l);
      }
      bob=Math.min(bob,limit);
    }
    state.bob=clamp(bob,-.11,.05);
    shift.y+=state.bob;
    state.body.makeRotationFromQuaternion(bodyQ).setPosition(shift);
    trunk.position.copy(origin).applyMatrix4(state.body).applyMatrix4(parentSpace);
    trunk.quaternion.copy(trunkParent).invert().multiply(bodyQ).multiply(trunkRest).normalize();
    for(let i=0;i<legs.length;i++){
      const leg=legs[i];leg.hip.y+=state.bob;solve(leg,i);
    }
    const nod=motion*(.041-.022*state.trot)*Math.sin(2*cycle-.55)-tilt*.65;
    neck.quaternion.premultiply(turnQ.setFromAxisAngle(delta.copy(across).applyQuaternion(q.copy(neckParent).invert()),nod));
    neck.quaternion.premultiply(turnQ.setFromAxisAngle(delta.copy(up).applyQuaternion(q.copy(neckParent).invert()),-.043*steer));
    head.quaternion.premultiply(turnQ.setFromAxisAngle(delta.copy(across).applyQuaternion(q.copy(headParent).invert()),-.52*nod));
    trunk.updateWorldMatrix(true,true);
    return state;
  }
  return {restore,apply,state};
}
