import * as THREE from 'three/webgpu';

// Positions are in the donkey agent's frame (−Z forward). One local unit
// is the agent's uniform scale in metres. The rider keeps human dimensions.
type V=THREE.Vector3;
export type RiderPoints={
  seat:V; leftHand:V; rightHand:V; leftKnee:V; rightKnee:V;
};
export type RiderFrame={
  pelvis:V; leftHand:V; rightHand:V; leftKnee:V; rightKnee:V; leftFoot:V; rightFoot:V;
  lean:number; roll:number; yaw:number; gripL:number; gripR:number;
  heelL:number; heelR:number; palmL?:number; palmR?:number; blend?:number;
};
export type RiderState={
  anchor:THREE.Object3D; points:RiderPoints; mount:number;
  phase:number; speed:number; turn:number; trot:number; transfer?:RiderFrame;
};
const {clamp,smoothstep}=THREE.MathUtils;
const v=()=>new THREE.Vector3(),q=()=>new THREE.Quaternion();
const axisX=new THREE.Vector3(1,0,0),axisY=new THREE.Vector3(0,1,0),axisZ=new THREE.Vector3(0,0,1),front=new THREE.Vector3(0,0,-1);
const tau=Math.PI*2,level=q().setFromAxisAngle(axisX,Math.atan2(.236,-.202));

// Pitch and bank come from the live blanket, independently of the slope
// already applied to the agent root. The knee line moves with the donkey's
// spine while the handle can be raised and lowered independently.
function saddle(points:RiderPoints){
  const x=v().subVectors(points.rightKnee,points.leftKnee).normalize();
  const lift=v().lerpVectors(points.leftKnee,points.rightKnee,.5).sub(points.seat);
  const back=v().crossVectors(x,lift).normalize(),up=v().crossVectors(back,x);
  return q().setFromRotationMatrix(new THREE.Matrix4().makeBasis(x,up,back)).multiply(level).normalize();
}

/** Resting frame for both mounting directions. All angles are radians.
 * Knees are poles, feet are ankle centres and hands mark the rope axis. */
export function riderFrame(points:RiderPoints,scale:number):RiderFrame{
  return seated(points,scale,saddle(points));
}
function seated(points:RiderPoints,scale:number,basis:THREE.Quaternion):RiderFrame{
  const seat=points.seat;
  const relative=(x:number,y:number,z:number)=>v().set(x,y,z).multiplyScalar(1/scale).applyQuaternion(basis).add(seat);
  const pelvis=relative(0,.108,-.012);
  const knee=.227*scale+.099,ankle=.224*scale+.135;
  const advance=.208;
  const drop=Math.sqrt(Math.max(.031,.414**2-(knee-.106)**2-(advance-.012)**2));
  const low=.108-drop-Math.sqrt(.420**2-(ankle-knee)**2-(advance-.036)**2);
  return {pelvis,leftHand:points.leftHand.clone(),rightHand:points.rightHand.clone(),
    leftKnee:relative(-knee,.108-drop,-advance),rightKnee:relative(knee,.108-drop,-advance),
    leftFoot:relative(-ankle,low,-.036),rightFoot:relative(ankle,low,-.036),
    lean:.21,roll:0,yaw:0,gripL:1,gripR:1,heelL:.075,heelR:.075,blend:1};
}

type Joint={bone:THREE.Bone;neutral:THREE.Quaternion;point:V;axis:V};
const fingerNames=['Index','Middle','Ring','Pinky','Thumb'];
// A 28 mm rope runs across X. Fit the knuckle line instead of trying to
// match the two asymmetric hand origins. Curl each phalanx in sequence,
// preserving the rig's roll about the finger and its measured lengths.
function grasp(sign:number,hand:Joint,get:(name:string)=>Joint|undefined){
  const rows=fingerNames.map(n=>[1,2,3,4].map(i=>get('Hand'+n+i)));
  if(rows.some(r=>r.some((f,i)=>!f||f.bone.parent!==(i?r[i-1]?.bone:hand.bone))))return;
  const chains=rows as Joint[][];
  const [index,middle,ring,pinky]=chains.map(r=>r[0].point);
  const across=v().subVectors(pinky,index).add(ring).sub(middle).multiplyScalar(sign).normalize();
  const centre=v().copy(index).add(middle).add(ring).add(pinky).multiplyScalar(.25).sub(hand.point);
  const back=centre.clone().negate();
  const up=v().crossVectors(back,across).normalize();
  back.crossVectors(across,up);
  const source=q().setFromRotationMatrix(new THREE.Matrix4().makeBasis(across,up,back)).invert();
  const change=q().setFromAxisAngle(axisX,-.32).multiply(source);
  const wrist=centre.clone().applyQuaternion(change).negate().add(v().set(0,.034,-.008));
  const grip=change.clone().multiply(hand.neutral);
  const fingers=chains.flatMap((chain,column)=>{
    let current=grip.clone(),swing=change.clone();
    const origin=v().subVectors(chain[0].point,hand.point).applyQuaternion(change).add(wrist);
    const lateral=origin.x;
    return chain.slice(0,3).map((joint,i)=>{
      const axis=v().subVectors(chain[i+1].point,joint.point).applyQuaternion(swing);
      const goal=column===4?v().set(-sign*[.028,.042,.049][i],[.022,-.010,-.029][i],[.048,.028,.007][i])
        :v().set(lateral,[.006,-.022,-.030][i],[-.033,-.022,.007][i]);
      const direction=goal.sub(origin).normalize();
      origin.addScaledVector(direction,axis.length());
      swing.premultiply(q().setFromUnitVectors(axis.normalize(),direction)).normalize();
      const end=q().copy(swing).multiply(joint.neutral);
      const close=current.invert().multiply(end);
      current=end;
      return {bone:joint.bone,rest:joint.bone.quaternion.clone(),close};
    });
  });
  return {wrist,grip,fingers};
}
const finite=(p:V)=>p?.isVector3&&Number.isFinite(p.x+p.y+p.z);
function validPoints(p:RiderPoints){
  return p&&finite(p.seat)&&finite(p.leftHand)&&finite(p.rightHand)&&finite(p.leftKnee)&&finite(p.rightKnee)&&
    p.seat.y>.78&&p.seat.y<1.22&&p.leftKnee.x<p.rightKnee.x&&Math.abs(p.rightKnee.distanceTo(p.leftKnee)-.616)<.01&&
    Math.abs(p.rightHand.distanceTo(p.leftHand)-.21)<.01&&p.leftKnee.y<p.seat.y&&p.rightKnee.y<p.seat.y;
}
function validMount(anchor:THREE.Object3D){
  if(!anchor?.isObject3D||anchor.name.startsWith('fauna:')&&!/(^|:)donkey[:-]/.test(anchor.name))return false;
  const mesh=anchor.getObjectByProperty('isSkinnedMesh',true) as THREE.SkinnedMesh|undefined;
  return mesh?.geometry.attributes.position?.count===11073&&mesh.skeleton?.bones[0]?.name.replace('::','')==='tripoRoot';
}
function validFrame(p:RiderFrame){
  return finite(p.pelvis)&&finite(p.leftHand)&&finite(p.rightHand)&&finite(p.leftKnee)&&finite(p.rightKnee)&&
    finite(p.leftFoot)&&finite(p.rightFoot)&&
    Number.isFinite(p.lean+p.roll+p.yaw+p.gripL+p.gripR+p.heelL+p.heelR+(p.blend??0)+(p.palmL??0)+(p.palmR??0));
}

// The hero is a single, closed tunic. The seam between the legs is weighted
// to both calves. Linear skinning alone stretches it through the saddle.
// Lift that panel onto a rounded seat and let it hang freely at each side.
// Solve the offset back through the original skin, keeping indices, UVs,
// cloth moisture and weights intact. Only the riding instance uses a copy.
function riderCloth(mesh:THREE.SkinnedMesh){
  const source=mesh.geometry;
  const {position,skinIndex,skinWeight}=source.attributes;
  const geometry=source.clone();
  const base=new Float32Array(position.count*3);
  const output=new THREE.BufferAttribute(base.slice(),3);
  geometry.setAttribute('position',output);
  output.setUsage(THREE.DynamicDrawUsage);
  const rig=mesh.skeleton;
  const maps=rig.bones.map(()=>new THREE.Matrix4()),used=new Set<number>();
  const match=rig.bones.map(b=>/(Hips|UpLeg|Leg)$/.test(b.name));
  // The interleaved GLB has 7,330 eligible vertices but only 3,153
  // distinct blends. Share a matrix and one inverse for equal weights.
  type Blend={bones:{w:number,m:number[]}[];panel:number[]};
  const keys=new Map<string,Blend>(),groups:Blend[]=[],joints:number[]=[];
  const last=new Float64Array(16*maps.length);
  let cursor=0;
  // Spread the one-off indexing cost over the approach, before the hem
  // reaches the flank. A direct switch to seated still fits in one call.
  function prepare(progress:number){
    const limit=Math.min(position.count,Math.ceil(position.count*progress/.15));
    while(cursor<limit){
      const i=cursor++;
      base[i*3]=position.getX(i);base[i*3+1]=position.getY(i);base[i*3+2]=position.getZ(i);
      if(!match[skinIndex.getX(i)])continue;
      const bones=[];
      let key='';
      for(let j=0;j<4;j++){
        const w=skinWeight.getComponent(i,j);
        if(!w)continue;
        const bone=skinIndex.getComponent(i,j);
        if(!used.has(bone)){used.add(bone);joints.push(bone);}
        bones.push({w,m:maps[bone].elements});key+=bone+':'+w+',';
      }
      const found=keys.get(key);
      if(found)found.panel.push(i);
      else{
        const group={bones,panel:[i]};
        keys.set(key,group);groups.push(group);
      }
    }
    if(cursor===position.count)keys.clear();
  }
  let lastGather=-1,lastMoved=0;
  const inverse=new THREE.Matrix4(),skin=new THREE.Matrix4(),unskin=new THREE.Matrix3();
  const unit=v().setScalar(1),delta=v();
  const m=skin.elements;
  function update(anchor:THREE.Object3D,points:RiderPoints,frame:THREE.Quaternion,progress:number){
    if(cursor<position.count)prepare(progress);
    if(progress<=.15)return 0;
    // While the far leg swings over the croup the hem gathers up on the
    // saddle. Steeper projection rays keep broad triangles from spanning
    // straight through the rounded back between their supported corners.
    const gather=smoothstep(progress,.46,.67)*(1-smoothstep(progress,.82,.97));
    inverse.compose(points.seat,frame,unit).premultiply(anchor.matrixWorld).invert();
    // A breathing animal can carry an unchanged fit in its local frame.
    // Keep the existing vertex buffer in that case, including GPU version.
    let unchanged=gather===lastGather;
    for(let j=0;j<joints.length;j++){
      const i=joints[j];
      const a=maps[i].multiplyMatrices(inverse,rig.bones[i].matrixWorld).multiply(rig.boneInverses[i]).multiply(mesh.bindMatrix);
      if(unchanged)for(let k=0;k<16;k++)if(Math.abs(last[j*16+k]-a.elements[k])>1e-6){unchanged=false;break;}
    }
    if(unchanged){
      if(lastMoved)mesh.geometry=geometry;
      return lastMoved;
    }
    lastGather=gather;
    for(let j=0;j<joints.length;j++)last.set(maps[joints[j]].elements,j*16);
    output.array.set(base);
    const radius=.252+.015*gather,height=.296;
    let moved=0;
    for(let j=0;j<groups.length;j++){
      const {bones,panel}=groups[j];
      m.fill(0);
      for(let b=0;b<bones.length;b++){
        const {w,m:a}=bones[b];
        for(let k=0;k<15;k++)m[k]+=a[k]*w;
      }
      let ready=false;
      for(let k=0;k<panel.length;k++){
        const i=panel[k],a=base[3*i],b=base[3*i+1],c=base[3*i+2];
        const x=m[0]*a+m[4]*b+m[8]*c+m[12];
        if(Math.abs(x)>.36)continue;
        const y=m[1]*a+m[5]*b+m[9]*c+m[13];
        if(y>.18)continue;
        const z=m[2]*a+m[6]*b+m[10]*c+m[14]+.08;
        if(z>.90||z<-.55)continue;
        const u=Math.abs(x)/radius;
        // Keep the centre of the hem behind the withers. Its layers still
        // need depth along Z to avoid overlapping coplanar triangles.
        const dz=.68*Math.max(0,-.105-z)*(1-smoothstep(u,.50,1.04))*(1-smoothstep(y,.012,.10));
        const top=.002+.029*gather+.047*smoothstep(z+dz,.126,.41)+.034*smoothstep(-z-dz,.008,.19);
        const h=1+(y-top)/height;
        const d=u*u+Math.max(0,h)**2;
        if(d>=1.8&&!dz)continue;
        // Continuous fan of rays. Vertical at centre, horizontal at the
        // flanks. A soft margin keeps the folds in their original order.
        const dx=u<1?u*(1-.78*gather*(1-u)):1,dy=1-dx,A=dx*dx+dy*dy;
        let t;
        if(d<1){
          const B=u*dx+h*dy;
          t=(Math.sqrt(Math.max(0,B*B+A*(1-u*u-h*h)))-B)/A;
          if(h+t*dy<0)t=(1-u)/dx;
        }else{
          t=(Math.sqrt(d)-d)/Math.max(.2,u*dx+Math.max(h,0)*dy);
        }
        t=.5*(t+Math.sqrt(t*t+.046/A))*smoothstep(t,-.34,-.08);
        delta.set(Math.sign(x)*radius*dx*t,height*dy*t,dz);
        if(z>.72||z<-.40)delta.multiplyScalar(smoothstep(z,-.55,-.40)*(1-smoothstep(z,.72,.90)));
        if(!ready){
          unskin.setFromMatrix4(skin);
          if(Math.abs(unskin.determinant())<.01)break;
          unskin.invert();ready=true;
        }
        delta.applyMatrix3(unskin);
        output.setXYZ(i,a+delta.x,b+delta.y,c+delta.z);
        moved++;
      }
    }
    if(moved){output.needsUpdate=true;mesh.geometry=geometry;}
    lastMoved=moved;
    return moved;
  }
  return {update,restore(){if(mesh.geometry===geometry)mesh.geometry=source;},dispose(){geometry.dispose();}};
}

/** Built in the initial standing pose. Restore before writing a new player
 * transform, then apply after the underlying actor, animal and tack layers.
 * All timing comes from the stride or the reversible transfer. */
export function createRiderPose(root:THREE.Object3D){
  let available=false,active=false,weight=0,lift=0,handError=0,footError=0,clothVertices=0;
  const diagnostics=()=>({available,active,weight,lift,handError,footError,clothVertices});
  const disabled={available,restore(){},apply(_dt:number,_state?:RiderState|null){return false;},diagnostics,dispose(){}};
  const mesh=root.getObjectByProperty('isSkinnedMesh',true) as THREE.SkinnedMesh|undefined;
  const visual=root.children[0];
  if(!mesh||!visual||mesh.geometry.index?.count!==17481*3||mesh.geometry.attributes.position?.count!==13003||
    mesh.geometry.attributes.skinIndex?.itemSize!==4||mesh.geometry.attributes.skinWeight?.itemSize!==4||
    mesh.bindMode!==THREE.AttachedBindMode||mesh.skeleton?.bones.length!==65||!visual.getObjectById(mesh.id)||
    root.userData.character&&root.userData.character.role!=='hero')return disabled;
  const original=mesh.geometry;
  root.updateWorldMatrix(true,false);
  root.updateMatrixWorld(true);
  const matrix=new THREE.Matrix4(),rot=new THREE.Matrix4(),inverse=root.matrixWorld.clone().invert();
  const neutralQ=root.getWorldQuaternion(q()).invert();
  const controls=[root,visual,...mesh.skeleton.bones].map(node=>({
    node,start:node.position.clone(),rest:node.quaternion.clone(),position:v(),rotation:q()}));
  const rig=new Map<string,Joint>();
  for(const bone of mesh.skeleton.bones){
    rig.set(bone.name.replace(/^mixamorig:?/,''),{bone,
      neutral:bone.getWorldQuaternion(q()).premultiply(neutralQ).normalize(),
      point:bone.getWorldPosition(v()).applyMatrix4(inverse),axis:v()});
  }
  const hips=rig.get('Hips'),spine=rig.get('Spine'),mid=rig.get('Spine1'),chest=rig.get('Spine2'),
    neck=rig.get('Neck'),head=rig.get('Head');
  if(!hips||!spine||!mid||!chest||!neck||!head||Math.abs(hips.point.y-.934)>.035||
     chest.bone.parent!==mid.bone||mid.bone.parent!==spine.bone||spine.bone.parent!==hips.bone)return disabled;
  const side=(sign:number)=>{
    const name=sign>0?'Right':'Left';
    const get=(id:string)=>rig.get(name+id);
    const shoulder=get('Shoulder'),arm=get('Arm'),fore=get('ForeArm'),hand=get('Hand');
    const thigh=get('UpLeg'),calf=get('Leg'),foot=get('Foot'),toe=get('ToeBase');
    if(!shoulder||!arm||!fore||!hand||!thigh||!calf||!foot||!toe)return;
    for(const [j,k] of [[arm,fore],[fore,hand],[thigh,calf],[calf,foot]]){
      if(k.bone.parent!==j.bone)return;
      j.axis.subVectors(k.point,j.point).normalize();
    }
    const hold=grasp(sign,hand,get);
    if(!hold)return;
    return {sign,shoulder,arm,fore,hand,thigh,calf,foot,toe,...hold,
      press:q().setFromRotationMatrix(rot.makeBasis(v().set(-sign,0,0),v().set(0,0,-1),v().set(0,-sign,0))),
      upper:arm.point.distanceTo(fore.point),lower:fore.point.distanceTo(hand.point),
      femur:thigh.point.distanceTo(calf.point),shin:calf.point.distanceTo(foot.point)};
  };
  const left=side(-1),right=side(1);
  if(!left||!right)return disabled;
  const sides=[left,right];
  let cloth:ReturnType<typeof riderCloth>|undefined;
  let previous:THREE.Object3D|undefined,steer=0;
  const target=v(),pivot=v(),pole=v(),bend=v(),dir=v(),start=v(),temp=v(),tip=v(),aimPoint=v();
  const rel=q(),base=q(),delta=q(),worldQ=q(),local=q(),basis=q(),jointQ=q();
  const relative=new THREE.Matrix4(),origin=v(),size=v(),toHero=new THREE.Matrix4();
  const position=(j:Joint,p:V)=>{j.bone.updateWorldMatrix(false,false);return p.setFromMatrixPosition(j.bone.matrixWorld).applyMatrix4(inverse);};
  function orient(j:Joint,orientation:THREE.Quaternion){
    rot.extractRotation(matrix.multiplyMatrices(inverse,j.bone.parent!.matrixWorld));
    local.setFromRotationMatrix(rot).invert().multiply(orientation).normalize();
    j.bone.quaternion.copy(local);
    j.bone.updateWorldMatrix(false,false);
  }
  function swivel(j:Joint,pitch:number,yaw:number,roll:number){
    jointQ.setFromAxisAngle(axisX,pitch).multiply(j.neutral);
    jointQ.premultiply(delta.setFromAxisAngle(axisY,yaw)).premultiply(delta.setFromAxisAngle(axisZ,roll));
    orient(j,jointQ);
  }
  function aim(j:Joint,p:V,forearm=false){
    aimPoint.subVectors(p,position(j,temp)).normalize();
    // Reaching up during the push-off can put the arm directly opposite
    // its bind axis. Pivot through forward to avoid flipping the sleeve.
    if(forearm)jointQ.setFromUnitVectors(front,aimPoint).multiply(delta.setFromUnitVectors(j.axis,front));
    else jointQ.setFromUnitVectors(j.axis,aimPoint);
    orient(j,jointQ.multiply(j.neutral));
  }
  function solve(a:Joint,b:Joint,end:V,l1:number,l2:number,arm=false){
    position(a,start);
    dir.subVectors(end,start);
    const d=clamp(dir.length(),Math.abs(l1-l2)+.001,l1+l2-.0003);
    dir.normalize();
    pole.addScaledVector(dir,-pole.dot(dir));
    if(pole.lengthSq()<1e-8)pole.set(0,0,-1).addScaledVector(dir,dir.z);
    if(pole.lengthSq()<1e-8)pole.set(1,0,0).addScaledVector(dir,-dir.x);
    pole.normalize();
    const along=(l1*l1-l2*l2+d*d)/(2*d);
    bend.copy(start).addScaledVector(dir,along).addScaledVector(pole,Math.sqrt(Math.max(0,l1*l1-along*along)));
    aim(a,bend);aim(b,end,arm);
  }
  function rideLeg(s:typeof sides[number],f:RiderFrame,beat:number){
    const {sign,thigh,calf,foot,toe}=s;
    target.copy(sign<0?f.leftFoot:f.rightFoot).applyMatrix4(toHero);
    // A loose heel trails each shift of weight. The rider has no stirrups.
    target.z+=sign*.010*beat;
    target.x+=.004*beat;
    pole.copy(sign<0?f.leftKnee:f.rightKnee).applyMatrix4(toHero).sub(position(thigh,pivot));
    solve(thigh,calf,target,s.femur,s.shin);
    const heel=(sign<0?f.heelL:f.heelR)+sign*.041*beat;
    swivel(foot,-heel,sign*-.025,sign*-.025);
    swivel(toe,-heel*.7,sign*-.025,sign*-.025);
    footError=Math.max(footError,position(foot,temp).distanceTo(target));
  }
  function rideArm(s:typeof sides[number],f:RiderFrame,brace:number){
    const {sign,shoulder,arm,fore,hand}=s;
    const grip=clamp(sign<0?f.gripL:f.gripR,0,1);
    const palm=clamp((sign<0?f.palmL:f.palmR)??0,0,1-grip);
    tip.copy(sign<0?f.leftHand:f.rightHand).applyMatrix4(toHero);
    swivel(shoulder,-f.lean,sign*.09,-sign*.09);
    target.copy(s.wrist).applyQuaternion(base).multiplyScalar(grip).add(temp.set(0,.052,.102).multiplyScalar(palm));
    target.add(tip);
    // Open the elbows as the hands bear weight. Keep the sleeves off
    // the gathered tunic without shifting the wrist or rope targets.
    pole.set(sign*(.81+.49*grip),-.70+.64*brace,.77-.265*grip-.91*brace);
    solve(arm,fore,target,s.upper,s.lower,true);
    basis.copy(base).multiply(s.grip);
    if(palm>0)basis.slerp(delta.setFromAxisAngle(axisX,.20).multiply(s.press),palm/(grip+palm));
    orient(hand,jointQ.copy(hand.neutral).slerp(basis,grip+palm));
    for(const d of s.fingers)d.bone.quaternion.copy(d.rest).slerp(d.close,grip);
    handError=Math.max(handError,position(hand,temp).distanceTo(target));
  }

  function restore(){
    if(!active)return;
    cloth?.restore();
    for(const c of controls){c.node.position.copy(c.position);c.node.quaternion.copy(c.rotation);}
    root.updateMatrixWorld(true);
    active=false;weight=lift=handError=footError=clothVertices=0;
  }
  function apply(dt:number,s?:RiderState|null){
    restore();
    if(!available||!s||mesh!.geometry!==original||dt<0||!Number.isFinite(dt+s.mount+s.phase+s.trot+s.speed+s.turn)||s.mount<=0||
      !validMount(s.anchor)||!validPoints(s.points)||s.transfer&&!validFrame(s.transfer)){
      previous=undefined;
      return false;
    }
    s.anchor.updateWorldMatrix(true,false);
    root.parent?.updateWorldMatrix(true,false);
    relative.copy(s.anchor.matrixWorld);
    if(root.parent)relative.premultiply(matrix.copy(root.parent.matrixWorld).invert());
    relative.decompose(origin,worldQ,size);
    const scale=size.x;
    if(!finite(origin)||!finite(size)||!finite(root.scale)||scale<.80||scale>1.20||
      Math.abs(root.scale.x-1)+Math.abs(root.scale.y-1)+Math.abs(root.scale.z-1)>.0001||
      Math.abs(scale-size.y)+Math.abs(scale-size.z)>.001)return false;
    const frame=saddle(s.points),f=s.transfer??seated(s.points,scale,frame);
    weight=clamp(s.transfer?.blend??smoothstep(s.mount,0,.18),0,1);
    if(!weight)return false;
    active=true;
    for(const c of controls){
      c.position.copy(c.node.position);c.rotation.copy(c.node.quaternion);
      if(c.node!==root){c.node.position.copy(c.start);c.node.quaternion.copy(c.rest);}
    }
    const phase=s.phase%1*tau,trot=clamp(s.trot,0,1);
    const riding=s.transfer?0:Math.max(trot,smoothstep(Math.abs(s.speed),.04,.95));
    const lean=f.lean+riding*(.045*trot+.018*Math.cos(2*phase-.65));
    const sway=riding*Math.sin(phase-.46);
    const command=clamp(s.turn,-1.7,1.7)*riding;
    steer=previous===s.anchor&&dt<.2&&!s.transfer?THREE.MathUtils.damp(steer,command,11,dt):command;
    previous=s.anchor;
    const turn=steer;
    const bank=f.roll+.021*sway-.041*turn*clamp(s.speed,-1,1);
    lift=riding*(.005+.020*trot)*(.5-.5*Math.cos(phase*2-.32));
    root.quaternion.copy(worldQ).multiply(rel.setFromAxisAngle(axisY,f.yaw));
    origin.copy(f.pelvis).applyMatrix4(relative);
    origin.add(temp.set(.006*sway,lift,.004*riding*Math.sin(2*phase)).applyQuaternion(root.quaternion));
    root.position.copy(origin).sub(temp.copy(hips!.point).applyQuaternion(root.quaternion));
    root.updateMatrixWorld(true);
    inverse.copy(root.matrixWorld).invert();toHero.multiplyMatrices(inverse,s.anchor.matrixWorld);
    // A smaller donkey brings the rope closer to the abdomen. Allow
    // the wrists to roll forward around it without releasing the grip.
    const angle=.06+.38*(1-smoothstep(scale,.85,.995));
    base.copy(rel).invert().multiply(frame).multiply(delta.setFromAxisAngle(axisX,-angle));
    swivel(hips!,-.30*lean,-.009*sway,.35*bank);
    swivel(spine!,-.77*lean,-.020*sway,.77*bank);
    swivel(mid!,-lean,-.022*sway,bank);
    swivel(chest!,-.92*lean,.015*sway,bank);
    swivel(neck!,-.28*lean,-.051*turn,-.19*bank);
    swivel(head!,.014-.09*lean+.011*riding*Math.sin(2*phase-.82),-.12*turn-.013*sway,-.35*bank);
    const brace=s.transfer?smoothstep(s.mount,.075,.23)*(1-smoothstep(s.mount,.70,.87)):0;
    for(const side of sides){
      rideLeg(side,f,sway);
      rideArm(side,f,brace);
    }
    if(weight<1)for(const c of controls){
      c.node.quaternion.slerp(c.rotation,1-weight);
      c.node.position.lerp(c.position,1-weight);
    }
    root.updateMatrixWorld(true);
    cloth??=riderCloth(mesh!);
    clothVertices=cloth.update(s.anchor,s.points,frame,s.mount);
    return true;
  }
  function dispose(){restore();cloth?.dispose();cloth=undefined;previous=undefined;available=false;}
  available=true;
  return {get available(){return available;},restore,apply,diagnostics,dispose};
}
