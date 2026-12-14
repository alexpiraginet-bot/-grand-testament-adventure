import * as THREE from 'three/webgpu';

/** Simulation seconds since the exchange began. Positive turn is to the
 * actor's right. Strength is a normalized visibility/effort multiplier. */
export type Courtesy={kind:'excuse'|'sorry'|'ask'|'thanks';t:number;turn:number;strength:number};
type Kind=Courtesy['kind'];
const duration={excuse:.90,sorry:1.10,ask:1.65,thanks:1.90} as const;
export function courtesyDuration(kind:Kind){return duration[kind];}

const {clamp,smoothstep}=THREE.MathUtils;
const v=(x=0,y=0,z=0)=>new THREE.Vector3(x,y,z),q=()=>new THREE.Quaternion();
type V=THREE.Vector3;
type Q=THREE.Quaternion;
const up=v(0,1),front=v(0,0,-1),right=v(1),back=v(0,0,1);
const pulse=(t:number,a:number,b:number,c:number,d:number)=>smoothstep(t,a,b)*(1-smoothstep(t,c,d));
// Leave the thumb in its natural, slightly opposed pose.
const fingers=['Index','Middle','Ring','Pinky'];

// Targets in the neutral ribcage frame. Hold the hand near the breast
// for an apology or thanks. An open palm turns up to ask for directions.
function shape(kind:Kind,wrist:V,direction:V,palm:V,side:number,beat:number){
  switch(kind){
    case 'excuse':
      wrist.set(.193,-.165,-.220);
      direction.set(-.30,.78,-.59);
      palm.set(-.84,-.34,-.45);
      break;
    case 'sorry':
      wrist.set(.175,-.087,-.187);
      direction.set(-.71,.69,.09);
      palm.set(-.21,-.12,.98);
      break;
    case 'ask':
      wrist.set(.149+.046*side,-.135+.032*beat,-.262-.017*beat);
      direction.set(-.33+.24*side,.18+.09*beat,-1);
      palm.set(-.23,.93,.19);
      break;
    case 'thanks':
      wrist.set(.114,-.044,-.216);
      direction.set(-.84,.52,.14);
      palm.set(-.11,-.08,.98);
      break;
  }
}

type Joint={bone:THREE.Bone;rest:Q;point:V};
type Target={joint:Joint;open:Q};
function openFingers(hand:Joint,rows:Joint[][],forward:V,palm:V,lateral:V){
  const targets:Target[]=[];
  for(const [digit,row] of rows.entries()){
    const change=q();
    let parent=hand.rest.clone();
    for(let i=0;i<3;i++){
      const joint=row[i];
      const axis=v().subVectors(row[i+1].point,joint.point).normalize().applyQuaternion(change);
      const goal=forward.clone().addScaledVector(palm,[.08,.23,.42][i]).addScaledVector(lateral,(digit-1.5)*.072).normalize();
      change.premultiply(q().setFromUnitVectors(axis,goal));
      const end=change.clone().multiply(joint.rest);
      const open=parent.invert().multiply(end);
      targets.push({joint,open:open.normalize()});
      parent=end;
    }
  }
  return targets;
}

/** Calibrate before the first mixer update. Restore in reverse layer order
 * and apply after traversal. No root, torso, shoulder or leg edits. */
export function createPolitePose(root:THREE.Object3D){
  let available=false,active=false,kind:Kind|null=null,look=0,nod=0,arm=0,weight=0;
  const diagnostics=()=>({available,active,kind,weight,look,nod,arm});
  const missing={available,restore(){},apply(_dt:number,_event?:Courtesy|null,_loaded=false){return false;},diagnostics};
  const mesh=root.getObjectByProperty('isSkinnedMesh',true) as THREE.SkinnedMesh|undefined;
  if(!mesh||mesh.geometry.attributes.position?.count!==13003||mesh.geometry.index?.count!==17481*3||
    mesh.skeleton?.bones.length!==65||root.userData.character&&root.userData.character.role!=='hero')return missing;
  root.updateWorldMatrix(true,true);
  const inverse=root.matrixWorld.clone().invert(),invQ=root.getWorldQuaternion(q()).invert();
  const rig=new Map<string,Joint>();
  for(const bone of mesh.skeleton.bones){
    rig.set(bone.name.replace(/^mixamorig:?/,''),{bone,rest:bone.getWorldQuaternion(q()).premultiply(invQ),
      point:bone.getWorldPosition(v()).applyMatrix4(inverse)});
  }
  const neck=rig.get('Neck'),head=rig.get('Head'),chest=rig.get('Spine2'),shoulder=rig.get('RightShoulder'),
    upper=rig.get('RightArm'),lower=rig.get('RightForeArm'),hand=rig.get('RightHand');
  if(!neck||!head||!chest||!shoulder||!upper||!lower||!hand||neck.bone.parent!==chest.bone||
    head.bone.parent!==neck.bone||shoulder.bone.parent!==chest.bone||upper.bone.parent!==shoulder.bone||
    lower.bone.parent!==upper.bone||hand.bone.parent!==lower.bone)return missing;
  // animatedActor turns the asset to face -Z. Reject a bare +Z asset
  // because its hand and the chest-local pole would be on opposite sides.
  if(upper.point.x-chest.point.x<.1)return missing;
  const rows=fingers.map(f=>[1,2,3,4].map(i=>rig.get('RightHand'+f+i)));
  if(rows.some(r=>r.some((j,i)=>!j||j.bone.parent!==(i?r[i-1]?.bone:hand.bone))))return missing;
  const digits=rows as Joint[][];
  const [index,middle,ring,pinky]=digits.map(r=>r[0].point);
  const along=index.clone().add(middle).add(ring).add(pinky).multiplyScalar(.25).sub(hand.point).normalize();
  const span=pinky.clone().sub(index).add(ring).sub(middle).normalize();
  const normal=v().crossVectors(along,span).normalize();
  span.crossVectors(normal,along);
  const handBasis=q().setFromRotationMatrix(new THREE.Matrix4().makeBasis(span,along,normal.clone().negate())).invert();
  const opened=openFingers(hand,digits,along,normal,span);
  const axisA=lower.point.clone().sub(upper.point),axisB=hand.point.clone().sub(lower.point);
  const lengthA=axisA.length(),lengthB=axisB.length();
  if(Math.abs(lengthA-.275)>.02||Math.abs(lengthB-.239)>.02)return missing;
  axisA.normalize();axisB.normalize();
  const controls=[neck,head,upper,lower,hand,...opened.map(f=>f.joint)].map(j=>({bone:j.bone,saved:q()}));
  const gaze=controls.slice(0,2),chestInv=chest.rest.clone().invert();
  const origin=v(),start=v(),end=v(),dir=v(),pole=v(),bend=v(),a=v(),b=v(),forward=v(),palm=v(),across=v();
  const matrix=new THREE.Matrix4();
  const space=q(),local=q(),tmp=q(),parent=q(),swing=q(),grip=q(),targetA=q(),targetB=q(),targetW=q();
  function offset(j:Joint,amount:number,tilt:number){
    parent.copy(j.bone.parent!.getWorldQuaternion(tmp)).premultiply(invQ);
    swing.setFromAxisAngle(up,-look*amount).multiply(tmp.setFromAxisAngle(right,-nod*amount));
    swing.multiply(tmp.setFromAxisAngle(back,tilt));
    local.copy(parent).invert().multiply(swing).multiply(parent);
    j.bone.quaternion.premultiply(local).normalize();
  }
  const probe=v(),leftKnee=rig.get('LeftLeg'),rightKnee=rig.get('RightLeg');
  if(!leftKnee||!rightKnee)return missing;
  function gesture(action:Kind,side:number,beat:number){
    origin.setFromMatrixPosition(chest!.bone.matrixWorld).applyMatrix4(inverse);
    space.copy(chest!.bone.getWorldQuaternion(tmp)).premultiply(invQ).multiply(chestInv);
    start.setFromMatrixPosition(upper!.bone.matrixWorld).applyMatrix4(inverse).sub(origin).applyQuaternion(tmp.copy(space).invert());
    shape(action,end,forward,palm,side,beat);
    // The elbow moves out before the wrist crosses the front of the robe.
    end.x+=.062*(1-arm);end.z-=.021*(1-arm);
    dir.subVectors(end,start);
    const distance=clamp(dir.length(),Math.abs(lengthA-lengthB)+.002,lengthA+lengthB-.001);
    dir.normalize();
    pole.set(1,-.74,.22).addScaledVector(dir,-pole.dot(dir)).normalize();
    const reach=(lengthA*lengthA-lengthB*lengthB+distance*distance)/(2*distance);
    bend.copy(start).addScaledVector(dir,reach).addScaledVector(pole,Math.sqrt(Math.max(0,lengthA*lengthA-reach*reach)));
    a.subVectors(bend,start).normalize();b.subVectors(end,bend).normalize();
    forward.normalize();across.crossVectors(palm,forward).normalize();palm.crossVectors(across,forward);
    grip.setFromRotationMatrix(matrix.makeBasis(across,forward,palm)).multiply(handBasis);
    targetA.setFromUnitVectors(axisA,a).multiply(upper!.rest);
    // Rotate part of the palm's twist back into the forearm instead of
    // concentrating the full turn in the narrow wrist of this skin.
    swing.setFromUnitVectors(front,b).multiply(tmp.setFromUnitVectors(axisB,front));
    local.setFromUnitVectors(a.copy(axisB).applyQuaternion(grip),b).multiply(grip);
    targetB.copy(swing).slerp(local,.63).multiply(lower!.rest);
    targetW.copy(grip).multiply(hand!.rest);
    parent.copy(shoulder!.bone.getWorldQuaternion(tmp)).premultiply(invQ);
    local.copy(parent).invert().multiply(space).multiply(targetA);
    upper!.bone.quaternion.slerp(local,arm*(1+.44*(1-arm)));
    local.copy(targetA).invert().multiply(targetB);
    lower!.bone.quaternion.slerp(local,arm);
    local.copy(targetB).invert().multiply(targetW);
    hand!.bone.quaternion.slerp(local,arm*(1-.22*(1-arm)));
    for(const f of opened)f.joint.bone.quaternion.slerp(f.open,arm);
    // The midpoint of the knees tracks how far the robe projects
    // ahead of the ribcage without chasing each alternating foot.
    // Swing wide of its fitted envelope only while raising or lowering.
    if(arm<.82){
      probe.setFromMatrixPosition(leftKnee!.bone.matrixWorld).add(a.setFromMatrixPosition(rightKnee!.bone.matrixWorld));
      probe.multiplyScalar(.5).applyMatrix4(inverse).sub(origin).applyQuaternion(tmp.copy(space).invert());
      const stride=smoothstep(-probe.z,.04,.105),sprint=smoothstep(-probe.z,.22,.31);
      const arc=(action==='excuse' ? .084 : .139)+.155*stride+.156*sprint;
      const angle=arc*(1-Math.max(0,1-arm/.20)**2)*(1-smoothstep(arm,.40,.82));
      parent.invert();
      const elbowAxis=probe.copy(back).applyQuaternion(space).applyQuaternion(parent);
      upper!.bone.quaternion.premultiply(tmp.setFromAxisAngle(elbowAxis,angle)).normalize();
      // Pull the sweeping fingertip in close when a forward stride would
      // send it into the neighbour's space. Keep the wrist angle intact.
      upper!.bone.updateWorldMatrix(false,true);
      probe.setFromMatrixPosition(digits[1][3].bone.matrixWorld).applyMatrix4(inverse);
      const radial=Math.hypot(probe.x,probe.z);
      if(radial>.47){
        const drop=.205*smoothstep(radial,.47,.675)*pulse(arm,0,.12,.61,.82);
        const axis=probe.set(probe.z,0,-probe.x).normalize().applyQuaternion(parent);
        upper!.bone.quaternion.premultiply(tmp.setFromAxisAngle(axis,drop)).normalize();
      }
    }
  }
  function restore(){
    if(!active)return;
    for(const c of arm ? controls : gaze)c.bone.quaternion.copy(c.saved);
    root.updateMatrixWorld(true);
    active=false;kind=null;weight=look=nod=arm=0;
  }
  // The caller owns the gesture clock. Reapplying t at a pause or
  // after a mixer restore reproduces the same pose without integration.
  function apply(dt:number,event?:Courtesy|null,loaded=false){
    restore();
    if(!event||!Object.hasOwn(duration,event.kind)||!Number.isFinite(dt+event.strength+event.turn+event.t)||
      dt<0||event.t<0||event.t>=duration[event.kind]||event.strength<=0)return false;
    const {t}=event,amount=clamp(event.strength,0,1),turn=clamp(event.turn,-Math.PI,Math.PI);
    // Release the glance before the neighbour crosses the +/- pi seam.
    const side=clamp(turn,-1,1)*(1-smoothstep(Math.abs(turn),2.14,Math.PI));
    const beat=pulse(t,.31,.68,.86,1.32);
    let focus,tilt;
    switch(event.kind){
      case 'excuse':
        focus=pulse(t,0,.17,.44,.89);
        arm=pulse(t,.015,.405,.44,.90);
        nod=.116*pulse(t,.06,.28,.31,.63);
        tilt=.024;
        break;
      case 'sorry':
        // Let traversal's shoulder recoil and first glance go through.
        focus=pulse(t,.12,.39,.61,1.10);
        arm=pulse(t,.12,.55,.63,1.10);
        nod=.158*pulse(t,.18,.49,.54,.87);
        tilt=.031;
        break;
      case 'ask':
        focus=pulse(t,0,.27,1.15,1.63);
        arm=pulse(t,.105,.59,1.02,1.65);
        nod=.058*pulse(t,.075,.30,.34,.59)-.042*beat;
        tilt=-.04;
        break;
      case 'thanks':
        focus=pulse(t,0,.28,1.41,1.89);
        arm=pulse(t,.065,.61,1.19,1.90);
        nod=.244*pulse(t,.43,.88,.98,1.51)-.022*pulse(t,1.39,1.56,1.60,1.86);
        tilt=.016;
        break;
    }
    if(loaded)arm=0;
    arm*=amount;nod*=amount;focus*=amount;
    weight=Math.max(focus,arm);
    if(weight<=0)return false;
    look=side*focus*(event.kind==='sorry' ? .44 : .65);
    active=true;kind=event.kind;
    for(const c of arm ? controls : gaze)c.saved.copy(c.bone.quaternion);
    root.updateWorldMatrix(true,true);inverse.copy(root.matrixWorld).invert();
    invQ.copy(root.getWorldQuaternion(tmp)).invert();
    offset(neck!,.38,tilt*side*focus*.35);
    offset(head!,.62,tilt*side*focus*.65);
    if(arm>0)gesture(kind,side,beat);
    root.updateMatrixWorld(true);
    return true;
  }
  available=true;
  return {available,restore,apply,diagnostics};
}
