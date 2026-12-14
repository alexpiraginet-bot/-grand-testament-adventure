import * as THREE from 'three/webgpu';
import type {Station} from './market-layout.ts';
import {WELL_DRAW,type WellFrame,type WellPoint,type WellSide} from './well-winch.ts';
import {separateSleeve} from './pat-pose.ts';

type V=THREE.Vector3;
type Q=THREE.Quaternion;
type Joint={bone:THREE.Bone;neutral:Q;point:V};
const {clamp,lerp,smoothstep:s}=THREE.MathUtils;
const v=(x=0,y=0,z=0)=>new THREE.Vector3(x,y,z),q=()=>new THREE.Quaternion();
const X=v(1),Y=v(0,1),Z=v(0,0,1);
const finite=(p:WellPoint)=>p&&Number.isFinite(p.x+p.y+p.z);

// The approved hands differ by ~2 cm at the wrist. Fit a cylinder to the
// knuckles and solve each phalanx about its own measured axis and length.
function prepareArm(rig:Map<string,Joint>,sign:WellSide){
  const get=(name:string)=>rig.get((sign===1?'Right':'Left')+name);
  const shoulder=get('Shoulder'),upper=get('Arm'),lower=get('ForeArm'),hand=get('Hand');
  if(!shoulder||!upper||!lower||!hand||upper.bone.parent!==shoulder.bone||lower.bone.parent!==upper.bone||
    hand.bone.parent!==lower.bone||upper.point.x*sign<.11)return;
  const rows=['Index','Middle','Ring','Pinky','Thumb'].map(n=>[1,2,3,4].map(i=>get('Hand'+n+i)));
  if(rows.some(r=>r.some((f,i)=>!f||f.bone.parent!==(i?r[i-1]?.bone:hand.bone))))return;
  const chains=rows as Joint[][];
  const [index,middle,ring,pinky]=chains.map(r=>r[0].point);
  const across=v().subVectors(pinky,index).add(ring).sub(middle).multiplyScalar(sign).normalize();
  const centre=v().copy(index).add(middle).add(ring).add(pinky).multiplyScalar(.25).sub(hand.point);
  const back=centre.clone().negate(),up=v().crossVectors(back,across).normalize();
  back.crossVectors(across,up);
  const source=q().setFromRotationMatrix(new THREE.Matrix4().makeBasis(across,up,back)).invert();
  const change=q().setFromAxisAngle(X,-.32).multiply(source);
  // Local offsets in millimetres fitted to the skinned triangles. The
  // jar loop, free rope and wooden handle have radii 14, 12 and 15 mm.
  // pad controls the first knuckle, wrap the last two, thumb opposes.
  const jar={y:32.2,z:-11.1,pad:[35.2,33.7,33.1,40.7],wrap:[2,-4.5,-.6,.3],thumb:[47.8,27.8,6.8,-28.4]};
  const line={y:34.7,z:-8,pad:[31.5,33.7,32.8,35.1],wrap:[-2.3,-6.8,-6.2,1.1],thumb:[47,26.2,5.2,-28.7]};
  const wood={y:32.6,z:-10.2,pad:[33.9,34,31.4,37.9],wrap:[1,-3.2,-2.6,4.2],thumb:[47.5,30.1,9.1,-29.7]};
  const grip=change.clone().multiply(hand.neutral);
  function fit(profile:typeof jar){
    const wrist=centre.clone().applyQuaternion(change).negate().add(v(0,profile.y*.001,profile.z*.001));
    const angles=chains.flatMap((chain,column)=>{
      let current=grip.clone();
      const swing=change.clone(),origin=v().subVectors(chain[0].point,hand!.point).applyQuaternion(change).add(wrist);
      const x=origin.x*1000,to=profile.pad[column],fold=profile.wrap[column],thumb=profile.thumb;
      return chain.slice(0,3).map((joint,i)=>{
        const axis=v().subVectors(chain[i+1].point,joint.point).applyQuaternion(swing);
        const goal=column===4?v(-sign*[28,42,49][i],[22,-10,thumb[3]][i],thumb[i])
          :v(x,[6,-22-fold,-30-fold][i],[-to,11-to,7][i]);
        const dir=goal.multiplyScalar(.001).sub(origin).normalize();
        origin.addScaledVector(dir,axis.length());
        swing.premultiply(q().setFromUnitVectors(axis.normalize(),dir)).normalize();
        const end=q().copy(swing).multiply(joint.neutral);
        const spread=column===4?[-.52,-.22,-.12][i]:[.36,.56,.61][i];
        const open=current.clone().invert().multiply(q().setFromAxisAngle(X,spread)).multiply(end);
        const close=current.invert().multiply(end);
        current=end;
        return {bone:joint.bone,open,close};
      });
    });
    return {wrist,angles};
  }
  const rope=fit(sign<0?jar:line),handle=sign<0?rope:fit(wood);
  const fingers=rope.angles.map((digit,i)=>({...digit,handle:handle.angles[i].close,loose:handle.angles[i].open}));
  const axisA=lower.point.clone().sub(upper.point),axisB=hand.point.clone().sub(lower.point);
  const a=axisA.length(),b=axisB.length();
  if(Math.abs(a-.275)>.02||Math.abs(b-.235)>.02)return;
  const along=centre.normalize().applyQuaternion(change);
  return {shoulder,upper,lower,hand,sign,rope,handle,grip,fingers,a,b,axisA:axisA.normalize(),axisB:axisB.normalize(),along,
    weight:0,error:0,wristBend:0,twist:0};
}
type Arm=NonNullable<ReturnType<typeof prepareArm>>;


// The regular walking stride can swing a sandal into the wall before
// the body finishes turning. Shorten just that step in the ground plane,
// retaining the ankle height, its orientation and the actual skeleton.
function fitSandals(mesh:THREE.SkinnedMesh){
  const shoes=['Left','Right'].flatMap(side=>{
    const joint=(part:string)=>mesh.skeleton.bones.find(b=>b.name.endsWith(side+part));
    const hip=joint('UpLeg'),knee=joint('Leg'),foot=joint('Foot'),toe=joint('ToeBase');
    const tip=toe?.children[0];
    if(!hip||!knee||!foot||!toe||!tip||foot.parent!==knee||knee.parent!==hip)return [];
    return [{hip,knee,foot,toe,tip,upper:q(),lower:q(),sole:q(),used:false}];
  });
  const start=v(),joint=v(),end=v(),tip=v(),goal=v(),reach=v(),pole=v(),a=v(),b=v();
  const parent=q(),turn=q(),shoe=q();
  function aim(bone:THREE.Bone,next:THREE.Bone,target:V){
    bone.parent!.getWorldQuaternion(parent).invert();
    a.copy(next.position).normalize().applyQuaternion(bone.quaternion);
    b.subVectors(target,bone.getWorldPosition(tip)).normalize().applyQuaternion(parent);
    bone.quaternion.premultiply(turn.setFromUnitVectors(a,b)).normalize();
    bone.updateWorldMatrix(false,false);next.updateWorldMatrix(false,false);
  }
  function update(station:Station){
    let moved=false;
    for(const leg of shoes){
      const {hip,knee,foot}=leg;
      tip.setFromMatrixPosition(leg.tip.matrixWorld);
      const x=tip.x-station.x,z=tip.z-station.z,r=Math.hypot(x,z);
      if(r>=.921||r<.05||tip.y>station.y+.92)continue;
      const pressure=(.921-r)**2/(.936-r);
      start.setFromMatrixPosition(hip.matrixWorld);
      joint.setFromMatrixPosition(knee.matrixWorld);
      end.setFromMatrixPosition(foot.matrixWorld);
      const upper=start.distanceTo(joint),lower=joint.distanceTo(end);
      reach.subVectors(end,start).normalize();
      pole.subVectors(joint,start).addScaledVector(reach,-pole.dot(reach));
      if(pole.lengthSq()<1e-6)continue;
      goal.copy(end);goal.x+=x/r*pressure;goal.z+=z/r*pressure;
      reach.subVectors(goal,start);
      const distance=reach.length();
      if(distance>upper+lower||distance<.25)continue;
      reach.normalize();
      pole.addScaledVector(reach,-pole.dot(reach)).normalize();
      const along=(upper*upper-lower*lower+distance*distance)/(2*distance);
      joint.copy(start).addScaledVector(reach,along).addScaledVector(pole,Math.sqrt(Math.max(0,upper*upper-along*along)));
      leg.used=moved=true;
      leg.upper.copy(hip.quaternion);leg.lower.copy(knee.quaternion);leg.sole.copy(foot.quaternion);
      foot.getWorldQuaternion(shoe);
      aim(hip,knee,joint);aim(knee,foot,goal);
      foot.quaternion.copy(knee.getWorldQuaternion(parent).invert()).multiply(shoe).normalize();
      foot.updateWorldMatrix(false,true);
    }
    return moved;
  }
  function restore(){
    for(const leg of shoes)if(leg.used){
      leg.hip.quaternion.copy(leg.upper);leg.knee.quaternion.copy(leg.lower);leg.foot.quaternion.copy(leg.sole);
      leg.hip.updateWorldMatrix(false,true);leg.used=false;
    }
  }
  return {update,restore};
}


// The generic jump bends the knee and lets the arms sweep down on
// landing. At a well on a slope the curb can stand 1.24 m above a sole.
// Correct the loose panel. Only a walking exit may shorten a stride.
function wellBrace(mesh:THREE.SkinnedMesh,source:THREE.BufferGeometry,arms:Arm[]){
  const skeleton=mesh.skeleton,sandals=fitSandals(mesh);
  const forearms=arms.map(arm=>({bone:arm.upper.bone,saved:q(),moved:false,
    tips:[arm.hand.bone,...arm.fingers.filter((_,i)=>i%3===2).map(f=>f.bone.children[0])]}));
  const {position,skinIndex}=source.attributes;
  const base=position.array;
  const panel=skeleton.bones.map(b=>/(Leg|Hips)$/.test(b.name));
  const ids:number[]=[];
  for(let i=0;i<position.count;i++)if(panel[skinIndex.getX(i)]&&position.getZ(i)>-.02)ids.push(i);
  const maps=skeleton.bones.map(()=>new THREE.Matrix4()),skin=new THREE.Matrix4(),m=skin.elements;
  const origin=new THREE.Matrix4(),normal=new THREE.Matrix3();
  const p=v(),a=v(),axis=v(),rot=q(),parent=q();
  let copy:THREE.BufferGeometry|undefined,used:THREE.BufferAttribute|undefined;
  function restore(){
    sandals.restore();
    if(used){
      if(mesh.geometry===copy)mesh.geometry=source;
      else{used.array.set(base);used.needsUpdate=true;}
      used=undefined;
    }
    for(const arm of forearms)if(arm.moved){
      arm.bone.quaternion.copy(arm.saved);
      arm.moved=false;arm.bone.updateWorldMatrix(false,true);
    }
  }
  function update(station:Station,landing:boolean,side:WellSide,walking:boolean,held:number){
    let moved=walking&&sandals.update(station);
    // A radial swing preserves wrist orientation relative to the forearm.
    for(const arm of forearms){
      a.setFromMatrixPosition(arm.bone.matrixWorld);
      let angle=0;
      if(landing||walking)for(const tip of arm.tips){
        p.setFromMatrixPosition(tip.matrixWorld);
        const x=p.x-station.x,z=p.z-station.z,d=Math.hypot(x,z);
        if(d>.934||d<.01||p.y>a.y-(walking?.04:.23))continue;
        const load=1-s(p.y-station.y,walking?1.005:.958,walking?1.195:1.065);
        const next=load*(.934-d)/Math.max(.34,a.y-p.y)*(walking?s(a.y-p.y,.04,.25):1);
        if(next>angle){angle=next;axis.set(-z/d,0,x/d);}
      }
      if(walking){
        axis.set(station.z-a.z,0,a.x-station.x).normalize();
        angle=Math.min(.33,angle)*(1-s(held,.48,.82));
      }else angle=Math.min(.32,angle);
      // A rightward jump turns the left sleeve across the hanging line.
      // Keep that arm close to the body as its shoulder passes the eye.
      if(!walking&&!angle&&arm===forearms[0]&&a.y>station.y+1.48){
        const u=side*Math.cos(station.rot),w=side*Math.sin(station.rot);
        const x=(a.x-station.x)*u-(a.z-station.z)*w-.24;
        const near=(a.x-station.x)*w+(a.z-station.z)*u;
        const reach=s(a.y-station.y,1.48,1.73)*(1-s(near,1.08,1.30));
        angle=.83*reach*s(x,-.36,-.018)*(1-s(x,.12,.56));
        axis.set(-u,0,w);
      }
      if(angle>0){
        arm.saved.copy(arm.bone.quaternion);arm.moved=moved=true;
        axis.applyQuaternion(arm.bone.parent!.getWorldQuaternion(parent).invert());
        arm.bone.quaternion.premultiply(rot.setFromAxisAngle(axis,angle));
        arm.bone.updateWorldMatrix(false,true);
      }
    }
    // A round obstacle is invariant to the access side. Translate into
    // that local frame and push through the inverse blended skin.
    origin.makeTranslation(-station.x,-station.y,-station.z).multiply(mesh.matrixWorld).multiply(mesh.bindMatrixInverse);
    for(let j=0;j<maps.length;j++)maps[j].multiplyMatrices(origin,skeleton.bones[j].matrixWorld)
      .multiply(skeleton.boneInverses[j]).multiply(mesh.bindMatrix);
    const weights=mesh.geometry.attributes.skinWeight;
    for(const i of ids){
      m.fill(0);
      for(let j=0;j<4;j++){
        const w=weights.getComponent(i,j);if(!w)continue;
        const e=maps[skinIndex.getComponent(i,j)].elements;
        for(let k=0;k<16;k++)m[k]+=w*e[k];
      }
      p.fromBufferAttribute(position,i).applyMatrix4(skin);
      // Leave clearance for the canteen while it rests on the rim.
      if(p.y>1.195||p.x*p.x+p.z*p.z>.89**2)continue;
      const radius=Math.hypot(p.x,p.z);if(radius<.01)continue;
      // A monotone compression keeps neighbouring folds in order.
      const inside=.89-radius;
      const pressure=Math.min(.13,.91*inside*inside/(inside+.012)*(1-s(p.y,1.114,1.195)));
      if(!pressure)continue;
      if(!used){
        // The separated sleeve already owns a private position stream.
        // During landing the normal skin needs one temporary copy.
        if(mesh.geometry===source)mesh.geometry=copy??=source.clone();
        used=mesh.geometry.attributes.position as THREE.BufferAttribute;
        used.array.set(base);used.needsUpdate=true;
      }
      normal.setFromMatrix4(skin).invert();
      axis.set(p.x,0,p.z).multiplyScalar(pressure/radius).applyMatrix3(normal);
      used.setXYZ(i,position.getX(i)+axis.x,position.getY(i)+axis.y,position.getZ(i)+axis.z);
    }
    return moved||!!used;
  }
  return {update,restore,dispose(){restore();copy?.dispose();}};
}


/** Calibrate once on the standing hero. Restore before the mixer, then
 * apply over the current foot placement when both hands are available. */
export function createWellPose(root:THREE.Group){
  let available=false,active=false,weight=0,lean=0;
  const mesh=root.getObjectByProperty('isSkinnedMesh',true) as THREE.SkinnedMesh|undefined;
  let left:Arm|undefined,right:Arm|undefined;
  const diagnostics=()=>({available,active,weight,lean,handError:Math.max(left?.error??0,right?.error??0),
    errorL:left?.error??0,errorR:right?.error??0,wristL:left?.wristBend??0,wristR:right?.wristBend??0,
    twistL:left?.twist??0,twistR:right?.twist??0});
  const missing={available,diagnostics,brace(_station:Station,_side:WellSide,_floor:number,_walking=false){return false;},apply(_station:Station,_side:WellSide,_frame:WellFrame,_scale=1,_walking=false){return false;},restore(){},dispose(){}};
  if(!mesh||mesh.geometry.index?.count!==17481*3||mesh.geometry.attributes.position?.count!==13003||
    mesh.geometry.attributes.skinIndex?.itemSize!==4||mesh.geometry.attributes.skinWeight?.itemSize!==4||
    mesh.skeleton?.bones.length!==65||root.userData.character&&root.userData.character.role!=='hero')return missing;
  root.updateWorldMatrix(true,true);
  const source=mesh.geometry,inverse=root.matrixWorld.clone().invert(),invQ=root.getWorldQuaternion(q()).invert();
  const rig=new Map<string,Joint>();
  for(const bone of mesh.skeleton.bones)rig.set(bone.name.replace(/^mixamorig:?/,''),{
    bone,neutral:bone.getWorldQuaternion(q()).premultiply(invQ),point:bone.getWorldPosition(v()).applyMatrix4(inverse)});
  const spine=rig.get('Spine'),mid=rig.get('Spine1'),chest=rig.get('Spine2'),neck=rig.get('Neck'),head=rig.get('Head');
  left=prepareArm(rig,-1);right=prepareArm(rig,1);
  if(!spine||!mid||!chest||!neck||!head||!left||!right||mid.bone.parent!==spine.bone||
    chest.bone.parent!==mid.bone||neck.bone.parent!==chest.bone||head.bone.parent!==neck.bone)return missing;
  const arms=[left,right];
  const controls=[spine.bone,mid.bone,chest.bone,neck.bone,head.bone,...arms.flatMap(a=>[
    a.shoulder.bone,a.upper.bone,a.lower.bone,a.hand.bone,...a.fingers.map(f=>f.bone)])].map(bone=>({bone,saved:q(),base:q(),held:q()}));
  let lining:ReturnType<typeof separateSleeve>,guard:ReturnType<typeof wellBrace>|undefined;
  // After traversal and any fading hand layer, for the first 1.25 s
  // of a jump including the landing, or for .5 s on leaving on foot.
  function brace(station:Station,side:WellSide,floor:number,walking=false){
    guard?.restore();
    if(!available||station?.kind!=='well'||(side!==1&&side!==-1)||!Number.isFinite(station.x+station.y+station.z+station.rot+floor)||
      ('data' in source.attributes.position)||(!active&&mesh!.geometry!==source))return false;
    root.updateWorldMatrix(true,true);
    probe.setFromMatrixPosition(root.matrixWorld);
    if(Math.hypot(probe.x-station.x,probe.z-station.z)>1.65||Math.abs(probe.y-station.y-floor)>1.3)return false;
    guard??=wellBrace(mesh!,source,arms);
    return guard.update(station,!active,side,walking,weight);
  }
  const holdBase=v(),fromWell=new THREE.Matrix4(),basis=q(),hold=q(),toBail=q(),parent=q(),tmp=q(),delta=q(),local=q(),swivel=q();
  const targetA=q(),targetB=q(),targetW=q(),swing=q(),rolled=q();
  const probe=v(),start=v(),end=v(),dir=v(),bend=v(),pole=v(),a=v(),b=v(),look=v(),tip=v();
  function offset(j:Joint,pitch:number,yaw:number,roll:number){
    parent.copy(j.bone.parent!.getWorldQuaternion(tmp)).premultiply(invQ).invert();
    delta.setFromAxisAngle(Y,yaw).multiply(tmp.setFromAxisAngle(X,pitch)).multiply(tmp.setFromAxisAngle(Z,roll));
    local.copy(parent).multiply(delta).multiply(parent.invert());
    j.bone.quaternion.premultiply(local).normalize();
  }
  function solve(r:Arm,point:WellPoint,arm:number,curl:number,bail:number,tilt:number,pitch=0){
    if(arm<=0)return;
    const sign=r.sign;
    tip.set(point.x,point.y,point.z).applyMatrix4(fromWell);
    const high=s(tip.y,1.04,1.46);
    const waist=s(-point.x,.16,.42);
    const side=sign<0?-.41+1.38*waist:.28;
    hold.setFromAxisAngle(X,tilt).multiply(tmp.setFromAxisAngle(Y,side)).multiply(tmp.setFromAxisAngle(Z,-sign*Math.PI*.5));
    if(bail>0)hold.slerp(toBail.setFromAxisAngle(X,.12+.82*high+pitch),bail);
    hold.premultiply(basis);
    end.copy(r.rope.wrist).lerp(r.handle.wrist,bail).applyQuaternion(hold).add(tip);
    start.copy(r.upper.bone.getWorldPosition(probe)).applyMatrix4(inverse);
    dir.subVectors(end,start);
    const d=dir.length(),length=clamp(d,Math.abs(r.a-r.b)+.002,r.a+r.b-.001);
    dir.normalize();
    if(sign<0)pole.set(-.8+.78*waist,-.74+.67*high,.31+1.40*waist);
    else pole.set(.80+.27*high-.19*bail,-.74+.67*high-.53*bail,.31+.05*bail);
    pole.addScaledVector(dir,-pole.dot(dir)).normalize();
    const u=(r.a*r.a-r.b*r.b+length*length)/(2*length);
    bend.copy(start).addScaledVector(dir,u).addScaledVector(pole,Math.sqrt(Math.max(0,r.a*r.a-u*u)));
    a.subVectors(bend,start).normalize();
    b.copy(start).addScaledVector(dir,length).sub(bend).normalize();
    r.weight=arm;r.error=arm>.999?Math.abs(d-length):0;
    r.wristBend=Math.acos(clamp(b.dot(probe.copy(r.along).applyQuaternion(hold)),-1,1));
    targetA.setFromUnitVectors(r.axisA,a);
    swing.setFromUnitVectors(probe.copy(r.axisB).applyQuaternion(targetA),b).multiply(targetA);
    swivel.copy(hold).multiply(r.grip).multiply(tmp.copy(r.hand.neutral).invert());
    rolled.setFromUnitVectors(probe.copy(r.axisB).applyQuaternion(swivel),b).multiply(swivel);
    delta.copy(rolled).multiply(tmp.copy(swing).invert());
    const half=Math.atan2(delta.x*b.x+delta.y*b.y+delta.z*b.z,delta.w);
    r.twist=Math.atan2(Math.sin(2*half),Math.cos(2*half));
    targetA.premultiply(tmp.setFromAxisAngle(a,r.twist*.46)).multiply(r.upper.neutral);
    targetB.copy(swing).slerp(rolled,.84).multiply(r.lower.neutral);
    targetW.copy(hold).multiply(r.grip);
    parent.copy(r.shoulder.bone.getWorldQuaternion(tmp)).premultiply(invQ).invert();
    local.copy(parent).multiply(targetA);
    r.upper.bone.quaternion.slerp(local,arm*(1+.15*(1-arm)));
    local.copy(targetA).invert().multiply(targetB);
    r.lower.bone.quaternion.slerp(local,arm);
    local.copy(targetB).invert().multiply(targetW);
    r.hand.bone.quaternion.slerp(local,arm);
    for(const f of r.fingers)f.bone.quaternion.slerp(local.copy(f.open).slerp(f.loose,bail).slerp(tmp.copy(f.close).slerp(f.handle,bail),curl),arm);
  }
  function restore(){
    guard?.restore();
    if(!active)return;
    lining?.restore();
    for(const c of controls)c.bone.quaternion.copy(c.saved);
    for(const r of arms)r.weight=r.error=r.wristBend=r.twist=0;
    active=false;weight=lean=0;
    root.updateMatrixWorld(true);
  }

  let lastLean=0,lastWeight=0,lastSleeve=0;
  let current:Station|undefined,lastSide=0;
  function apply(station:Station,side:WellSide,frame:WellFrame,scale=1,walking=false){
    restore();
    if(!available||mesh!.geometry!==source||station?.kind!=='well'||(side!==-1&&side!==1)||
      !frame||!finite(frame.jar)||!finite(frame.left)||!finite(frame.right)||!finite(frame.mouth)||!(scale>0&&frame.t>0&&frame.t<WELL_DRAW.duration)||
      !Number.isFinite(station.x+station.y+station.z+station.rot+frame.floor+frame.leftGrip+frame.rightGrip+frame.bailGrip+frame.jarTilt+scale)){
      current=undefined;return false;
    }
    root.updateWorldMatrix(true,true);inverse.copy(root.matrixWorld).invert();invQ.copy(root.getWorldQuaternion(tmp)).invert();
    if(scale<1&&current===station&&lastSide===side){
      // Blend through the neutral frame recorded at release. Re-solving
      // IK against an airborne shoulder can flip an elbow through 180°.
      active=true;lean=lastLean*scale;weight=lastWeight*scale;
      for(const c of controls){
        c.saved.copy(c.bone.quaternion);
        delta.copy(c.saved).multiply(tmp.copy(c.base).invert());
        c.bone.quaternion.copy(c.base).slerp(c.held,scale).premultiply(local.identity().slerp(delta,1-scale));
      }
      // Let the fingers open before the elbow follows the torso.
      const lift=root.matrixWorld.elements[13]-station.y-frame.floor;
      if(walking){
        // Invert the release smoothstep so the wrist arc has its own
        // timing. Raise both grips above the coping before turning out.
        const u=.5-Math.sin(Math.asin(2*scale-1)/3);
        const reach=s(frame.t,.06,.42)*(1-s(frame.t,5.61,6.26));
        const turn=s(u,0,.36)*(1-s(u,.39,1));
        const open=s(u,0,.175)*(1-s(u,.43,.95));
        const belt=s(frame.jar.z,.78,.98),wood=s(frame.t,2.62,2.88)*(1-s(frame.t,5.38,5.68));
        const over=(1-belt)*turn*lastSleeve,hip=belt*turn*lastSleeve;
        const bail=wood*turn,rope=(1-wood)*turn*reach;
        const retract=s(u,.14,.53)*(1-s(u,.53,.98));
        probe.copy(holdBase).applyMatrix4(inverse);
        const drift=clamp(-probe.x,-.12,.12)*retract;
        offset(left!.upper,.09*over,.49*over+.16*hip+1.6*lastSleeve*Math.max(0,drift),-.18*over-.23*hip);
        offset(left!.lower,.57*over,-.11*over-.04*hip,0);
        offset(right!.upper,.14*rope,-.42*rope-.33*bail-.64*wood*retract+1.65*reach*Math.min(0,drift),.05*rope+.06*bail);
        offset(right!.lower,.41*bail+.27*wood*retract,.80*bail-.12*rope-.12*wood*retract,0);
        offset(right!.hand,.28*wood*retract,.40*bail-.22*wood*retract,0);
        for(const digit of left!.fingers)digit.bone.quaternion.slerp(digit.open,.78*open*lastSleeve);
        for(const digit of right!.fingers)digit.bone.quaternion.slerp(local.copy(digit.open).slerp(digit.loose,wood),.78*open*reach);
      }else if(lift>0){
        // Let the hand trail a sidestep instead of turning it back through
        // the free strand. The legs still follow the player's full input.
        probe.copy(holdBase).applyMatrix4(inverse);
        const trace=clamp(-probe.x,-.095,.095)*s(scale,0,probe.x>0?.15:.23);
        if(trace<-.000001)offset(right!.upper,0,trace*2.5,0);
        else if(trace>.000001)offset(left!.upper,-.8*trace,trace*1.55,0);
        const rise=s(lift,0,.19)*scale;
        const line=s(frame.t,.36,.59)*(1-s(frame.t,2.54,2.69));
        const bow=s(frame.t,2.70,2.91)*(1-s(frame.t,5.33,5.65));
        const reach=(1-s(frame.jar.z,.78,.94))*s(lift,0,.143)*scale;
        const belt=s(frame.jar.z,.78,.94)*s(lift,0,.165+.025*s(frame.jar.z,.936,.985))*scale;
        // The hand on the belt follows the tucked flask. A hand over the
        // stone instead opens and turns palm out, leaving it on the ledge.
        offset(left!.shoulder,0,.04*reach,0);
        offset(left!.upper,.04*reach+.025*belt,.146*reach+.18*belt,-.03*reach+.036*belt);
        offset(left!.lower,-.05*reach,.09*reach,-.11*reach);
        // First lift the thumb over the wood. Then bring the shoulder
        // back so the forearm passes behind the slack line.
        const detach=s(lift,0,.13-.015*line)*scale;
        const curve=s(lift,0,.33)*scale*s(frame.t,2.72,2.92)*(1-s(frame.t,5.52,5.68));
        const trail=s(lift,.132,.305)*scale;
        offset(right!.shoulder,0,-.10*(line+bow)*detach-(.20*line+.09*bow)*trail,0);
        offset(right!.upper,(.01*line+.126*bow)*detach-(.08*line+.06*bow)*trail,
          (.01*bow-.10*line)*detach+(.12*line-.09*bow)*trail,(.006*line+.03*bow)*detach);
        offset(right!.lower,(.016*bow-.104*line)*detach+.84*curve,(.018*line+.053*bow)*detach+.19*curve,
          (.077*line+.035*bow)*detach+.14*(line+bow)*trail);
        for(const digit of left!.fingers)digit.bone.quaternion.slerp(digit.open,.32*reach+.62*belt);
        for(const digit of right!.fingers){
          const open=local.copy(digit.open).slerp(digit.loose,bow);
          digit.bone.quaternion.slerp(open,(.26*line+.46*bow)*rise);
        }
      }
      if(lastSleeve*scale>.06)lining?.update(s(lastSleeve*scale,.06,.82));
      root.updateMatrixWorld(true);
      return true;
    }
    delta.setFromAxisAngle(Y,station.rot+(side===1?0:Math.PI));
    fromWell.makeRotationFromQuaternion(delta).setPosition(station.x,station.y,station.z).premultiply(inverse);
    basis.copy(invQ).multiply(delta);
    probe.setFromMatrixPosition(fromWell);
    if(Math.abs(probe.x)>.24||Math.abs(probe.z+1.185)>.24||Math.abs(probe.y+frame.floor)>.19||Math.abs(basis.w)<.98)return false;
    for(const c of controls)c.saved.copy(c.bone.quaternion);
    active=true;
    const {t,floor}=frame,gain=Math.min(scale,1);
    weight=s(t,0,.61)*(1-s(t,5.24,6.21))*gain;
    const l=s(t,0,.30)*(1-s(t,6.09,6.4))*gain,r=s(t,0,.46)*(1-s(t,5.61,6.26))*gain;
    const bail=s(t,2.658,2.945)*(1-s(t,5.28,5.94));
    const first=s(t,.77,1.44)*(1-s(t,1.44,1.94));
    const second=s(t,1.96,2.48)*(1-s(t,2.48,2.94));
    const draw=first+second,pour=s(t,2.47,3.32)*(1-s(t,4.65,5.28));
    const low=s(-floor,0,.316);
    const carry=s(-frame.left.x,.16,.42);
    lean=weight*(.40+.14*draw-.067*pour-.07*low-.19*carry-.16*s(t,2.57,2.87)*(1-s(t,3.03,3.34)));
    const twist=weight*(.095+.07*draw+.048*pour);
    offset(spine!,-lean*.61,twist*.45,-.024*weight);
    offset(mid!,-lean*.28,twist*.35,-.008*weight);
    offset(chest!,-lean*.11,twist*.20,.035*draw*weight);
    offset(right!.shoulder,0,(.24+.12*pour)*r,(.04-.12*draw)*r);
    offset(left!.shoulder,0,(-.21+.39*carry)*l,(.13+.16*carry)*l);
    const gaze=s(t,0,.42)*(1-s(t,5.50,6.30))*gain;
    const water=s(t,2.32,3.49)*(1-s(t,4.83,5.58));
    look.set(lerp(.18,frame.mouth.x,water),lerp(1.06,frame.mouth.y,water),lerp(.31,frame.mouth.z,water)).applyMatrix4(fromWell);
    probe.copy(head!.bone.getWorldPosition(probe)).applyMatrix4(inverse).sub(look);
    const tilt=clamp(Math.atan2(probe.y,Math.hypot(probe.x,probe.z)),.15,.90)*gaze;
    const yaw=clamp(Math.atan2(probe.x,probe.z),-.70,.70)*.82*gaze-twist;
    offset(neck!,(lean-tilt)*.42,yaw*.42,0);
    offset(head!,(lean-tilt)*.58,yaw*.58,.026*weight);
    const gripL=lerp(.47,1,clamp(frame.leftGrip,0,1));
    const jar=look.set(frame.jar.x-WELL_DRAW.jarHandle,frame.jar.y+WELL_DRAW.jarHandleY,frame.jar.z);
    solve(left!,t<.30||t>6.08?jar:frame.left,l,gripL,0,frame.jarTilt);
    const lift=s(t,2.55,2.791)*(1-s(t,2.791,2.95));
    const gripR=lerp(.30,1,clamp(frame.rightGrip,0,1));
    const grab=s(t,.21,.42)*(1-s(t,.42,.55));
    const aim=look.set(frame.right.x+.084*grab,frame.right.y+.036*grab*low,frame.right.z);
    if(t<.55)aim.z=lerp(frame.right.z,.635-.235*(aim.x-.24),s(t,.33,.45));
    if(t>2.55&&t<2.95){
      const free=s(t,2.55,2.665),away=s(t,2.613,2.721),over=s(t,2.645,2.938);
      aim.x=lerp(.240+.074*free,.060,over);
      aim.y+=.086*lift;
      aim.z=lerp(.635-.01702*free+.166*away,.525,s(t,2.744,2.889));
    }else if(t>5.26){
      const clear=s(t,5.26,5.64),down=s(t,5.57,6.17);
      aim.x=lerp(lerp(.060,.158,clear),.34,down);
      aim.y=lerp(lerp(1.319,1.226+.17*floor,clear),1.025+.85*floor,down)+.102*Math.sin(clear*Math.PI);
      aim.z=lerp(lerp(.522,.918,clear),1.020,down);
    }
    solve(right!,aim,r,gripR,bail,0,.35*s(t,3.1,3.53)*(1-s(t,4.65,5.14)));
    if(gain===1){
      holdBase.setFromMatrixPosition(root.matrixWorld);
      current=station;lastSide=side;lastLean=lean;lastWeight=weight;lastSleeve=l;
      for(const c of controls){c.base.copy(c.saved);c.held.copy(c.bone.quaternion);}
    }
    if(l>.06){
      lining??=separateSleeve(mesh!);
      lining?.update(s(l,.06,.82));
    }
    root.updateMatrixWorld(true);
    return true;
  }
  function dispose(){restore();guard?.dispose();guard=undefined;lining?.dispose();lining=undefined;current=undefined;available=false;}
  available=true;
  return {get available(){return available;},restore,apply,brace,diagnostics,dispose};
}
