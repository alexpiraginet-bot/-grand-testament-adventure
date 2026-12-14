import * as THREE from 'three/webgpu';

export type PatTarget={point:THREE.Vector3;normal:THREE.Vector3};
type Side=1|-1;
type V=THREE.Vector3;
type Q=THREE.Quaternion;
type Joint={bone:THREE.Bone;rest:Q;p:V};
const {clamp,smoothstep:s}=THREE.MathUtils;
const v=(x=0,y=0,z=0)=>new THREE.Vector3(x,y,z),q=()=>new THREE.Quaternion();
const right=v(1),up=v(0,1),back=v(0,0,1),front=v(0,0,-1);
const fingers=['Index','Middle','Ring','Pinky','Thumb'];

function armRig(rig:Map<string,Joint>,side:Side){
  const key=side===1?'Right':'Left';
  const shoulder=rig.get(key+'Shoulder'),upper=rig.get(key+'Arm'),lower=rig.get(key+'ForeArm'),hand=rig.get(key+'Hand');
  if(!shoulder||!upper||!lower||!hand||upper.bone.parent!==shoulder.bone||lower.bone.parent!==upper.bone||
    hand.bone.parent!==lower.bone||upper.p.x*side<.11)return;
  const rows=fingers.map(name=>[1,2,3,4].map(i=>rig.get(key+'Hand'+name+i)));
  if(rows.some(r=>r.some((j,i)=>!j||j.bone.parent!==(i?r[i-1]?.bone:hand.bone))))return;
  const digits=rows as Joint[][];
  const [index,middle,ring,pinky]=digits.map(r=>r[0].p);
  const along=index.clone().add(middle).add(ring).add(pinky).multiplyScalar(.25).sub(hand.p).normalize();
  const span=pinky.clone().sub(index).add(ring).sub(middle).normalize().multiplyScalar(side);
  const normal=v().crossVectors(along,span).normalize();
  span.crossVectors(normal,along);
  const basis=q().setFromRotationMatrix(new THREE.Matrix4().makeBasis(span,along,normal.clone().negate())).invert();
  const opened:{joint:Joint;open:Q}[]=[];
  for(const [digit,row] of digits.entries()){
    const change=q();
    let parent=hand.rest.clone();
    for(let i=0;i<3;i++){
      const joint=row[i],thumb=digit===4;
      const axis=v().subVectors(row[i+1].p,joint.p).normalize().applyQuaternion(change);
      const curl=thumb?[-.47,-.19,.07][i]:[.035,.135,.26][i];
      const wide=thumb?[-.58,-.23,.01][i]:(digit-1.5)*.070;
      const goal=along.clone().addScaledVector(normal,curl).addScaledVector(span,wide*side).normalize();
      change.premultiply(q().setFromUnitVectors(axis,goal));
      const end=change.clone().multiply(joint.rest);
      opened.push({joint,open:parent.invert().multiply(end).normalize()});
      parent=end;
    }
  }
  const axisA=lower.p.clone().sub(upper.p),axisB=hand.p.clone().sub(lower.p);
  const a=axisA.length(),b=axisB.length();
  if(Math.abs(a-.275)>.02||Math.abs(b-.235)>.02)return;
  axisA.normalize();axisB.normalize();
  return {shoulder,upper,lower,hand,basis,along,span,normal,opened,axisA,axisB,a,b};
}
type Arm=NonNullable<ReturnType<typeof armRig>>;

// In the reviewed hero skin a narrow bridge welds the left sleeve to
// the red mantle. Raising the elbow pulls the waist above the ribs.
// These 55 faces are the strip along that seam. Close the two hems
// separately, preserving vertex order, texture islands and wet probes.
const seam=[
  10299,10300,10302,10303,10304,15420,15421,15425,15426,15427,15428,15431,15436,15438,15441,
  15442,15453,15454,15457,15458,15460,15461,15462,15505,15509,15510,15511,15512,15513,15517,
  15518,15764,15768,15769,15901,15904,15905,15908,15910,15911,15912,15915,15916,16062,16064,
  16071,16072,16073,16263,16264,16265,16331,16332,16334,16335,
];
const mantle=[
  3175,2849,11130,2849,2734,11130,2734,2293,11130,11273,11130,2293,2293,1986,11273,
  1986,1706,11273,11331,11273,1706,10648,11331,1706,1706,1459,10648,10877,10648,1459,
  10426,10877,1459,10223,10426,1459,10442,10223,1459,10306,10442,1459,10009,10306,1459,
  10209,10009,1459,1459,1245,10209,10143,10209,1245,1245,738,10143,738,7093,10143,
  7093,7569,10143,7569,7859,10143,7859,8137,10143,8137,8306,10143,8306,8647,10143,
  9864,10143,8647,8647,9010,9864,3175,11130,10589,10589,2670,3175,
];
const sleeve=[
  2431,2670,10589,2358,2431,10589,2227,2358,10589,1808,2227,10589,10589,10646,1808,
  10646,10446,1808,1602,1808,10446,1006,1602,10446,572,1006,10446,10446,10592,572,
  10592,10313,572,10313,10138,572,10138,10195,572,10195,10206,572,10206,9917,572,
  9917,9433,572,9433,8778,572,8778,8483,572,928,572,8483,8483,8389,928,
  463,928,8389,8389,8250,463,8250,7746,463,239,463,7746,7746,7160,239,
  190,239,7160,
];

export function separateSleeve(mesh:THREE.SkinnedMesh){
  const source=mesh.geometry,index=source.index!.array;
  const {position:p,skinIndex:joints,skinWeight:weights}=source.attributes;
  if(!weights||!joints||source.groups.length||Array.isArray(mesh.material))return;
  const clothVertices=new Set([...mantle,...sleeve]);
  if(seam.some(i=>![0,1,2].some(j=>clothVertices.has(index[3*i+j]))))return;
  const geometry=source.clone(),result=geometry.index!.array;
  let k=0,cursor=0;
  for(let i=0;i<index.length;i+=3){
    if(i===seam[cursor]*3){cursor++;continue;}
    result[k++]=index[i];result[k++]=index[i+1];result[k++]=index[i+2];
  }
  result.set(mantle,k);result.set(sleeve,k+mantle.length);
  geometry.addGroup(0,k,0);
  // The first 15 faces on the moving side border the red wool
  // above the elbow. The linen lining starts below that fold.
  const woolCount=mantle.length+15*3;
  geometry.addGroup(k,woolCount,1);
  geometry.addGroup(k+woolCount,result.length-k-woolCount,2);

  // The two underside patches bridge UV islands. They use plain inner
  // lining instead of sampling unrelated parts of the hero atlas.
  const wool=new THREE.MeshStandardMaterial({color:0x724036,side:THREE.DoubleSide,roughness:.96});
  const flax=new THREE.MeshStandardMaterial({color:0x927d67,side:THREE.DoubleSide,roughness:.92});
  const materials=[mesh.material,wool,flax];
  const arm=mesh.skeleton.bones.map(b=>/Left(Arm|ForeArm|Hand)/.test(b.name));
  const data=Float32Array.from({length:4*p.count},(_,i)=>weights.getComponent(i>>2,i%4));
  const output=new THREE.BufferAttribute(data,4).setUsage(THREE.DynamicDrawUsage);
  geometry.setAttribute('skinWeight',output);
  const rows:{index:number;value:number;delta:number}[]=[];
  for(let i=0;i<p.count;i++){
    const amount=1-s(p.getY(i),.64,.751);
    if(!amount)continue;
    let limb=0;
    for(let j=0;j<4;j++)if(arm[joints.getComponent(i,j)])limb+=data[4*i+j];
    if(limb<.0001||limb>.9999)continue;
    const lifted=limb>=.61;
    for(let j=0;j<4;j++){
      const index=4*i+j,value=data[index];
      if(!value)continue;
      const to=lifted===arm[joints.getComponent(i,j)]?value/(lifted?limb:1-limb):0;
      rows.push({index,value,delta:(to-value)*amount});
    }
  }
  let current=0;
  function update(amount:number){
    if(mesh.geometry!==source||Array.isArray(mesh.material))return;
    if(current!==amount){
      for(const r of rows)data[r.index]=r.value+r.delta*amount;
      output.needsUpdate=true;current=amount;
    }
    materials[0]=mesh.material;
    mesh.geometry=geometry;mesh.material=materials;
  }
  function restore(){
    if(mesh.geometry===geometry)mesh.geometry=source;
    if(mesh.material===materials)mesh.material=materials[0];
  }
  return {update,restore,dispose(){restore();geometry.dispose();wool.dispose();flax.dispose();}};
}


export function createPatPose(root:THREE.Group){
  let available=false,active=false,twistAngle=0,weight=0,reach=0,wrist=0,error=0,lean=0;
  const diagnostics=()=>({available,active,twistAngle,weight,reach,wrist,error,lean});
  const missing={available,restore(){},apply(_side:Side,_t:number,_target:PatTarget,_scale=1){return false;},diagnostics,dispose(){}};
  const mesh=root.getObjectByProperty('isSkinnedMesh',true) as THREE.SkinnedMesh|undefined;
  if(!mesh||mesh.geometry.attributes.position?.count!==13003||mesh.geometry.index?.count!==17481*3||
    mesh.skeleton?.bones.length!==65||root.userData.character&&root.userData.character.role!=='hero')return missing;
  root.updateWorldMatrix(true,true);
  const inverse=root.matrixWorld.clone().invert(),invQ=root.getWorldQuaternion(q()).invert();
  const rig=new Map<string,Joint>();
  for(const bone of mesh.skeleton.bones)rig.set(bone.name.replace(/^mixamorig:?/,''),{
    bone,rest:bone.getWorldQuaternion(q()).premultiply(invQ),p:bone.getWorldPosition(v()).applyMatrix4(inverse)});
  const spine=rig.get('Spine'),mid=rig.get('Spine1'),chest=rig.get('Spine2'),neck=rig.get('Neck'),head=rig.get('Head');
  const left=armRig(rig,-1),rightArm=armRig(rig,1);
  if(!spine||!mid||!chest||!neck||!head||!left||!rightArm||neck.bone.parent!==chest.bone||head.bone.parent!==neck.bone)return missing;
  const source=mesh.geometry;
  let lining:ReturnType<typeof separateSleeve>;
  const controls=[spine,mid,chest,neck,head,...[left,rightArm].flatMap(r=>[r.shoulder,r.upper,r.lower,r.hand,...r.opened.map(f=>f.joint)])]
    .map(j=>({bone:j.bone,saved:q()}));
  const point=v(),outward=v(),forward=v(),across=v(),out=v(),start=v(),end=v(),dir=v(),pole=v(),bend=v(),a=v(),b=v(),probe=v();
  const invParent=q(),tmp=q(),local=q(),swing=q(),grip=q(),targetA=q(),targetB=q(),targetW=q(),matrix=new THREE.Matrix4();
  function offset(j:Joint,pitch:number,yaw:number,roll:number){
    invParent.copy(j.bone.parent!.getWorldQuaternion(tmp)).premultiply(invQ).invert();
    swing.setFromAxisAngle(up,yaw).multiply(tmp.setFromAxisAngle(right,pitch)).multiply(tmp.setFromAxisAngle(back,roll));
    local.copy(invParent).multiply(swing).multiply(invParent.invert());
    j.bone.quaternion.premultiply(local).normalize();
  }
  function contact(r:Arm,side:Side){
    // Lay the fingers diagonally down the coat. The thumb rests on the
    // muzzle side, clear of the eye, on both sides of the neck.
    forward.set(side===1?.743:-.050,-1,0).addScaledVector(outward,-forward.dot(outward)).normalize();
    const curl=side===1?.126:.061;
    forward.addScaledVector(outward,curl+(side===1?.067:.103)*s(-point.y,-.965,-.82)).normalize();
    across.crossVectors(forward,outward).normalize().addScaledVector(outward,-(side===1?.157:.104)*side).normalize();
    out.crossVectors(across,forward);
    grip.setFromRotationMatrix(matrix.makeBasis(across,forward,out)).multiply(r.basis);
    end.copy(point).addScaledVector(outward,side===1?.03571:.0374).addScaledVector(forward,side===1?-.071:-.081)
      .addScaledVector(across,side===1?.0104:-.027);
  }
  function place(r:Arm,side:Side,arm:number,opening:number){
    start.copy(r.upper.bone.getWorldPosition(probe)).applyMatrix4(inverse);
    dir.subVectors(end,start);
    reach=dir.length();
    const distance=clamp(reach,Math.abs(r.a-r.b)+.003,r.a+r.b-.0015);
    dir.normalize();
    const high=s(point.y,.935,1.22);
    pole.set(side===1?-1:-.18,side===1?.309+.718*high:.28+1.04*high,.04).addScaledVector(dir,-pole.dot(dir)).normalize();
    const u=(r.a*r.a-r.b*r.b+distance*distance)/(2*distance);
    bend.copy(start).addScaledVector(dir,u).addScaledVector(pole,Math.sqrt(Math.max(0,r.a*r.a-u*u)));
    a.subVectors(bend,start).normalize();
    b.copy(start).addScaledVector(dir,distance).sub(bend).normalize();
    wrist=Math.acos(clamp(b.dot(forward),-1,1));
    error=Math.abs(reach-distance);
    targetA.setFromUnitVectors(r.axisA,a);
    swing.setFromUnitVectors(probe.copy(r.axisB).applyQuaternion(targetA),b).multiply(targetA);
    local.setFromUnitVectors(probe.copy(r.axisB).applyQuaternion(grip),b).multiply(grip);
    tmp.copy(local).multiply(invParent.copy(swing).invert());
    const half=Math.atan2(tmp.x*b.x+tmp.y*b.y+tmp.z*b.z,tmp.w);
    twistAngle=2*half;
    if(twistAngle>Math.PI)twistAngle-=2*Math.PI;
    if(twistAngle< -Math.PI)twistAngle+=2*Math.PI;
    targetA.premultiply(tmp.setFromAxisAngle(a,twistAngle*.44)).multiply(r.upper.rest);
    targetB.copy(swing).slerp(local,.79).multiply(r.lower.rest);
    targetW.copy(grip).multiply(r.hand.rest);
    invParent.copy(r.shoulder.bone.getWorldQuaternion(tmp)).premultiply(invQ).invert();
    local.copy(invParent).multiply(targetA);
    r.upper.bone.quaternion.slerp(local,arm*(1+.26*(1-arm)));
    local.copy(targetA).invert().multiply(targetB);
    r.lower.bone.quaternion.slerp(local,arm);
    local.copy(targetB).invert().multiply(targetW);
    r.hand.bone.quaternion.slerp(local,arm);
    for(const f of r.opened)f.joint.bone.quaternion.slerp(f.open,opening);
  }
  function restore(){
    if(!active)return;
    lining?.restore();
    for(const c of controls)c.bone.quaternion.copy(c.saved);
    root.updateMatrixWorld(true);
    active=false;twistAngle=weight=reach=wrist=error=lean=0;
  }
  const lastPoint=v(),lastNormal=v(),lastRoot=v();
  let lastSide=0;
  function apply(side:Side,t:number,target:PatTarget,scale=1){
    restore();
    if(!available||mesh!.geometry!==source||(side!==-1&&side!==1)||!(t>0&&t<3.6&&scale>0&&Number.isFinite(scale))||
      !target?.normal||!target.point||!Number.isFinite(target.point.lengthSq()+target.normal.lengthSq())||target.normal.lengthSq()<1e-8){
      lastSide=0;return false;
    }
    root.updateWorldMatrix(true,true);inverse.copy(root.matrixWorld).invert();
    invQ.copy(root.getWorldQuaternion(tmp)).invert();
    if(scale<1&&lastSide===side){
      point.copy(lastPoint);outward.copy(lastNormal);
    }else{
      point.copy(target.point).applyMatrix4(inverse);
      outward.copy(target.normal).applyQuaternion(invQ).normalize();
    }
    if(!Number.isFinite(point.lengthSq()+outward.lengthSq())||outward.lengthSq()<.99||point.z>-.18||point.z<-.95){lastSide=0;return false;}
    if(scale>=1){lastSide=side;lastRoot.setFromMatrixPosition(root.matrixWorld);lastPoint.copy(point);lastNormal.copy(outward);}
    active=true;
    for(const c of controls)c.saved.copy(c.bone.quaternion);
    const u=Math.min(t/.70,(3.6-t)/.72,1),gain=Math.min(scale,1);
    const arm=s(u,.07,.88)*gain,opening=s(u,0,.75)*gain;
    weight=s(u,.26,1)*gain*(side===1?gain*gain:1);
    const body=s(u,0,1)*gain,gaze=s(u,0,.61)*gain;
    const r=side===1?rightArm!:left!,other=side===1?left!:rightArm!;
    contact(r,side);
    const low=s(1.26-point.y,0,.46);
    lean=(.137+.456*low+.78*(-point.z-.50)+.108*s(-point.z,.54,.66)+.055*s(-point.y,-.87,-.72))*body;
    const twist=side*(.089+.093*low)*body;
    offset(spine!,-lean*.63,twist*.43,0);
    offset(mid!,-lean*.27,twist*.34,0);
    offset(chest!,-lean*.10,twist*.23,-.018*side*body);
    offset(r.shoulder,0,side*(.17+.25*low)*body,-side*(.07+.09*low)*body);
    offset(other.upper,.74*lean,0,-side*.068*body);
    probe.copy(head!.bone.getWorldPosition(probe)).applyMatrix4(inverse).sub(point);
    const tilt=clamp(.76*Math.atan2(probe.y-.095,Math.hypot(probe.x,probe.z)),.15,.92)*gaze;
    const yaw=clamp(Math.atan2(probe.x-side*.125,probe.z),-.72,.72)*.69*gaze-twist;
    offset(neck!,(lean-tilt)*.42,yaw*.38,.035*side*gaze);
    offset(head!,(lean-tilt)*.58,yaw*.62,-.03*side*gaze);
    end.addScaledVector(outward,(side===1?.185:.238)*(1-weight));
    if(side<0)end.x+=.07*(1-weight);
    let release=0;
    if(gain<1&&lastSide===side){
      // Pull the arm clear as a manual step carries the shoulder
      // past the former contact. Leave stationary releases unchanged.
      probe.setFromMatrixPosition(root.matrixWorld);
      const travel=Math.hypot(probe.x-lastRoot.x,probe.z-lastRoot.z);
      const advance=clamp(probe.copy(target.point).applyMatrix4(inverse).z-point.z,0,.142);
      const lift=Math.sqrt(1-gain**4);
      const near=s(probe.copy(lastRoot).applyMatrix4(inverse).z,-.15,-.01);
      const retreat=side<0?advance+.155*lift:Math.min(.08,advance+.04*Math.sqrt(1-gain))*gain+.112*lift*near;
      const fade=s(travel,0,.012)*s(u,.2,.72);
      end.z+=retreat*fade;
      if(side<0)end.x+=.054*fade;
      else{
        // The walking clip swings the leading arm across the flank
        // on lateral exits. Fold that shoulder back for half a step.
        release=fade*gain*(1-gain);
        const lateral=probe.x;
        const fold=(lateral>0?1.64*gain:.84*Math.sqrt(gain))*fade*(1-gain)*near;
        offset(lateral>0?r.upper:other.upper,-fold*s(Math.abs(lateral),0,.08),0,0);
      }
    }
    place(r,side,arm,opening);
    // Carry the returning forearm around the belt, up to 14 degrees.
    if(release)offset(r.upper,0,0,release);
    if(side<0&&arm>.06){
      lining??=separateSleeve(mesh!);
      lining?.update(s(arm,.06,.82));
    }
    root.updateMatrixWorld(true);
    return true;
  }
  available=true;
  function dispose(){restore();lining?.dispose();lining=undefined;lastSide=0;available=false;}
  return {get available(){return available;},restore,apply,diagnostics,dispose};
}
