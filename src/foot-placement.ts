import {boardingFeet,type BoardingPath} from './boarding-feet.ts';
import * as THREE from 'three/webgpu';
import {cadence,footPath,gaitFrame} from './foot-gait.ts';

export type SupportHeight=(x:number,z:number)=>number;
const clamp=THREE.MathUtils.clamp;
const vec=()=>new THREE.Vector3();
const quat=()=>new THREE.Quaternion();
const up=vec().set(0,1,0),across=vec().set(1,0,0),back=vec().set(0,0,1);
const at=(bone:THREE.Bone,p:THREE.Vector3)=>p.setFromMatrixPosition(bone.matrixWorld);
const pos=(bone:THREE.Bone)=>at(bone,vec());
const rotation=(bone:THREE.Bone)=>bone.getWorldQuaternion(quat());
const smooth=(u:number)=>{const x=clamp(u,0,1);return x*x*(3-2*x);};
const sq=(x:number)=>x*x;

type Sole={mesh:THREE.SkinnedMesh;indices:number[];dense:number[]};
type Contact={x:number;z:number;pitch:number;toe:number;lift:number};

/** Collect low points of the supplied, actually skinned sandal. Sampling the
 * animated hull also measures flexion at the ball of the foot and the skin
 * shared with the calf, both missed by a fixed ankle-height approximation. */
function probeSole(scene:THREE.Group,ankle:THREE.Bone,toe:THREE.Bone,invRoot:THREE.Matrix4){
  const soles:Sole[]=[];
  const ankleY=pos(ankle).applyMatrix4(invRoot).y,v=vec();
  scene.traverse(obj=>{
    const mesh=obj as THREE.SkinnedMesh;
    if(!mesh.isSkinnedMesh)return;
    const {skinIndex:index,skinWeight:weight}=mesh.geometry.attributes;
    const a=mesh.skeleton.bones.indexOf(ankle),b=mesh.skeleton.bones.indexOf(toe);
    if(!index||!weight||a<0||b<0)return;
    const cells=new Map<number,{id:number;y:number}>(),edge=new Map<number,{id:number;y:number}>();
    const sample=(map:typeof cells,cell:number,id:number,y:number)=>{
      if(!map.has(cell)||map.get(cell)!.y>y)map.set(cell,{id,y});
    };
    for(let i=0;i<index.count;i++){
      let foot=0;
      for(let k=0;k<4;k++){
        const j=index.getComponent(i,k);
        if(j===a||j===b)foot+=weight.getComponent(i,k);
      }
      if(foot<.38)continue;
      mesh.getVertexPosition(i,v).applyMatrix4(mesh.matrixWorld).applyMatrix4(invRoot);
      if(v.y>ankleY-.048)continue;
      sample(cells,Math.floor(v.x*28)+256*Math.floor(v.z*28),i,v.y);
      // At toe-off the upper lip of the sandal can reach a tread first.
      // Keep its depth as well as the lowest point at a given X/Z.
      sample(edge,Math.floor(v.x*88)+256*Math.floor(v.z*88)+65536*Math.floor(v.y*64),i,v.y);
    }
    if(cells.size)soles.push({mesh,indices:Array.from(cells.values(),s=>s.id),dense:Array.from(edge.values(),s=>s.id)});
  });
  return soles;
}

function chain(scene:THREE.Group,left:boolean,invRoot:THREE.Matrix4,invYaw:THREE.Quaternion){
  const side=left?'Left':'Right';
  const bone=(name:string)=>(scene.getObjectByName('mixamorig'+side+name)??scene.getObjectByName('mixamorig:'+side+name)) as THREE.Bone|undefined;
  const hip=bone('UpLeg'),knee=bone('Leg'),ankle=bone('Foot'),toe=bone('ToeBase');
  if(!hip?.isBone||!knee?.isBone||!ankle?.isBone||!toe?.isBone||
     knee.parent!==hip||ankle.parent!==knee||toe.parent!==ankle)return;
  const thigh=pos(hip).distanceTo(pos(knee)),shin=pos(knee).distanceTo(pos(ankle));
  if(thigh<.32||thigh>.52||shin<.32||shin>.52)return;
  const probes=probeSole(scene,ankle,toe,invRoot);
  if(!probes.length)return;
  const base=pos(ankle).applyMatrix4(invRoot);
  const pose:Contact={x:base.x,z:base.z,pitch:0,toe:0,lift:0};
  return {hip,knee,ankle,toe,left,sign:left?-1:1,thigh,shin,probes,base,
    pose,brake:{...pose},second:false,duty:1,
    shoe:rotation(ankle).premultiply(invYaw),tip:rotation(toe).premultiply(invYaw),
    goal:vec(),pole:vec(),targetAnkle:quat(),targetToe:quat(),
    plant:vec(),locked:false,phase:-1,dx:0,dz:0,
    sample:probes[0],vertex:-1,anchor:vec(),drift:vec(),retain:0,
    floor:0,gx:0,gz:0,rough:false,stance:false};
}
type Leg=NonNullable<ReturnType<typeof chain>>;

/** Runtime layer for the approved hero. The physics root, camera, hierarchy,
 * translations, scales and clip tracks remain untouched. The visual group
 * can lower the pelvis so a support leg never stretches past its length. */
export function footPlacement(root:THREE.Group,visual:THREE.Group,scene:THREE.Group,heightAt:SupportHeight,boarding?:()=>BoardingPath|undefined){
  root.updateMatrixWorld(true);
  const steps=boardingFeet();
  const yaw=root.getWorldQuaternion(quat());
  const invRoot=new THREE.Matrix4().copy(root.matrixWorld).invert();
  const invYaw=yaw.clone().invert();
  const l=chain(scene,true,invRoot,invYaw),r=chain(scene,false,invRoot,invYaw);
  if(!l||!r)return null;
  const hipHeight=pos(l.hip).lerp(pos(r.hip),.5).applyMatrix4(invRoot).y;
  const legs=[l,r],originals=new Map<THREE.Bone,THREE.Quaternion>();
  for(const leg of legs)for(const joint of [leg.hip,leg.knee,leg.ankle,leg.toe])originals.set(joint,joint.quaternion.clone());

  const u=vec(),v=vec(),w=vec(),a=vec(),b=vec(),dir=vec(),pole=vec(),joint=vec(),origin=vec();
  const right=vec(),rear=vec(),tilt=quat(),q=quat(),parent=quat(),local=quat(),rot=quat();
  const matrix=new THREE.Matrix4();
  let pace=0,pelvis=0,grade=0,running=0,braking=1,restart=1,applied=false;
  function restore(){
    if(!applied)return;
    for(const [node,basis] of originals)node.quaternion.copy(basis);
    applied=false;
  }
  function direct(node:THREE.Bone,tip:THREE.Bone,target:THREE.Vector3){
    parent.setFromRotationMatrix(matrix.extractRotation(node.parent!.matrixWorld)).invert();
    u.copy(tip.position).normalize().applyQuaternion(node.quaternion).normalize();
    v.subVectors(target,at(node,w)).normalize().applyQuaternion(parent);
    node.quaternion.premultiply(q.setFromUnitVectors(u,v)).normalize();
    node.updateWorldMatrix(false,false);tip.updateWorldMatrix(false,false);
  }
  function orient(node:THREE.Bone,target:THREE.Quaternion){
    parent.setFromRotationMatrix(matrix.extractRotation(node.parent!.matrixWorld)).invert();
    node.quaternion.copy(parent).multiply(target).normalize();
    node.updateWorldMatrix(false,false);
  }
  function solve(leg:Leg){
    const {hip,knee,ankle,toe,goal,thigh,shin}=leg;
    at(hip,a);
    dir.subVectors(goal,a);
    const length=clamp(dir.length(),Math.abs(thigh-shin)+.01,thigh+shin-.001);
    dir.normalize();
    pole.copy(leg.pole).addScaledVector(dir,-dir.dot(leg.pole)).normalize();
    const projected=(sq(thigh)-sq(shin)+sq(length))/(2*length);
    joint.copy(a).addScaledVector(dir,projected).addScaledVector(pole,Math.sqrt(Math.max(0,sq(thigh)-sq(projected))));
    direct(hip,knee,joint);
    direct(knee,ankle,goal);
    orient(ankle,leg.targetAnkle);orient(toe,leg.targetToe);
  }
  function height(x:number,z:number,ref:number,max:number){
    const h=heightAt(x,z);
    return Number.isFinite(h)&&Math.abs(h-ref)<=max?h:ref;
  }
  // Sample a footprint, not an arbitrary slope at the centre of the player.
  // Reject unsupported ledges and short, very steep gradients at a wall.
  function floor(leg:Leg){
    const {x,z}=leg.goal;
    const mid=height(x,z,origin.y,.41);
    const fore=height(x-rear.x*.244,z-rear.z*.244,mid,.25);
    const heel=height(x+rear.x*.089,z+rear.z*.089,mid,.20);
    const lateral=height(x+right.x*.083,z+right.z*.083,mid,.20);
    const medial=height(x-right.x*.083,z-right.z*.083,mid,.20);
    const xSlope=clamp((lateral-medial)/.166,-.43,.43);
    const zSlope=clamp((heel-fore)/.333,-.48,.48);
    leg.gx=right.x*xSlope+rear.x*zSlope;
    leg.gz=right.z*xSlope+rear.z*zSlope;
    leg.floor=mid;
    leg.rough=Math.abs(grade)>.24||Math.abs(xSlope)>.23||Math.abs(zSlope)>.23||
      Math.abs(fore+zSlope*.244-mid)>.003||Math.abs(heel-zSlope*.089-mid)>.003||
      Math.abs(lateral-xSlope*.083-mid)>.003||Math.abs(medial+xSlope*.083-mid)>.003;
    tilt.setFromUnitVectors(up,u.set(-leg.gx,1,-leg.gz).normalize());
  }
  // A second solve closes the residual gap from blended skin weights after
  // ankle roll, instead of shifting the body and both feet indiscriminately.
  function clearance(leg:Leg,sample=false){
    let gap=Infinity;
    for(const probe of leg.probes){
      for(const i of leg.rough?probe.dense:probe.indices){
        probe.mesh.getVertexPosition(i,u).applyMatrix4(probe.mesh.matrixWorld);
        const ground=leg.rough?height(u.x,u.z,leg.floor,.25):leg.floor+(u.x-leg.goal.x)*leg.gx+(u.z-leg.goal.z)*leg.gz;
        if(u.y-ground<gap){
          gap=u.y-ground;
          if(sample){leg.sample=probe;leg.vertex=i;}
        }
      }
    }
    return gap;
  }
  function requiredOffset(run:number){
    let offset=0;
    for(const leg of legs){
      at(leg.hip,b);
      const {x,y,z}=leg.goal;
      const drop=Math.sqrt(Math.max(0,sq(leg.thigh+leg.shin-.004-.007*run)-sq(b.x-x)-sq(b.z-z)));
      // In recovery the knee can flex further. Only a load-bearing leg
      // should pull the whole torso down towards the terrain.
      offset=Math.min(offset,y+drop-b.y+Math.min(.10,leg.pose.lift*(3-1.9*run)));
    }
    return offset;
  }
  // Finish a stop in two short steps. Re-centering both feet at once would
  // visibly drag the loaded foot over the floor as the mixer fades to idle.
  function settle(leg:Leg){
    const {pose,base,brake,second}=leg;
    const t=smooth((braking-(second?.145:0))/.172);
    const distance=Math.hypot(brake.x-base.x,brake.z-base.z);
    pose.x=brake.x+(base.x-brake.x)*t;
    pose.z=brake.z+(base.z-brake.z)*t;
    pose.pitch=brake.pitch*(1-t);pose.toe=brake.toe*(1-t);
    const step=Math.min(.045,distance*.23)*Math.sin(Math.PI*t);
    pose.lift=brake.lift*(1-(second?smooth(braking/.065):t))+step;
    leg.locked=false;leg.stance=pose.lift<.002;
  }
  function apply(speed:number,dt:number,weight:number,clock:number,load=0){
    for(const [node,basis] of originals)basis.copy(node.quaternion);
    applied=true;
    root.updateMatrixWorld(true);
    origin.setFromMatrixPosition(root.matrixWorld);
    yaw.setFromRotationMatrix(matrix.extractRotation(root.matrixWorld));
    right.copy(across).applyQuaternion(yaw);
    rear.copy(back).applyQuaternion(yaw);
    const walking=speed>.06;
    if(walking){
      if(braking>0&&braking<.317){
        // Input can reverse a stop while the supporting foot is still far
        // from rest. Crossfade from the actual last pose, not the idle pose.
        for(const leg of legs)Object.assign(leg.brake,leg.pose);
        restart=0;
      }
      restart=Math.min(1,restart+dt/.14);
      pace=braking>=.317?speed:THREE.MathUtils.damp(pace,speed,13,dt);
      braking=0;
      const h=(d:number)=>height(origin.x+rear.x*d,origin.z+rear.z*d,origin.y,.33);
      const slope=clamp((h(.34)-h(-.34))/.68,-.56,.56);
      grade=THREE.MathUtils.damp(grade,slope,12,dt);
    }else{
      restart=1;
      grade=THREE.MathUtils.damp(grade,0,10,dt);
      if(braking===0){
        const score=(leg:Leg)=>leg.pose.lift*8+Math.abs(leg.pose.z-leg.base.z);
        const first=score(legs[0])>score(legs[1])?legs[0]:legs[1];
        for(const leg of legs){Object.assign(leg.brake,leg.pose);leg.second=leg!==first;}
      }
      braking+=dt;
    }
    const g=gaitFrame(pace,grade,load);
    const pathOnDeck=boarding?.(),tread=steps.weight(pathOnDeck);
    for(const leg of legs){
      const {pose,base}=leg;
      const path=footPath(clock,leg.left,g,leg.duty);
      const {phase,stance,swing}=path;
      if(!walking||weight<.86||phase>.8)leg.duty=1;
      else leg.duty=Math.min(leg.duty,g.duty);
      if(walking){
        const lastX=pose.x,lastZ=pose.z;
        pose.x=base.x+(-.018+leg.sign*.078-base.x)*weight;
        pose.z=base.z+(path.back+.01+clamp(grade*.29,-.074,.074)-base.z)*weight;
        leg.goal.copy(origin).addScaledVector(right,pose.x).addScaledVector(rear,pose.z);
        if(stance&&weight>.48){
          if(!leg.locked||phase<leg.phase)leg.plant.copy(leg.goal);
          const dx=leg.plant.x-leg.goal.x,dz=leg.plant.z-leg.goal.z;
          const drift=Math.hypot(dx,dz);
          // Limit the pin during a turn and release it on a teleport.
          const blend=drift>.54?0:Math.min(1,.085/Math.max(.001,drift));
          leg.dx=dx*blend;leg.dz=dz*blend;
          leg.plant.set(leg.goal.x+leg.dx,origin.y,leg.goal.z+leg.dz);
          leg.locked=true;
        }else{
          if(stance||weight<=.48)leg.dx=leg.dz=0;
          leg.locked=false;
        }
        const pin=1-smooth(swing);
        pose.x+=(right.x*leg.dx+right.z*leg.dz)*pin;
        pose.z+=(rear.x*leg.dx+rear.z*leg.dz)*pin+path.roll*weight;
        pose.lift=path.lift*weight;pose.pitch=path.pitch*weight;pose.toe=path.toePitch*weight;
        if(restart<1){
          const from=leg.brake,t=smooth(restart);
          pose.x=from.x+(pose.x-from.x)*t;pose.z=from.z+(pose.z-from.z)*t;
          pose.pitch=from.pitch+(pose.pitch-from.pitch)*t;pose.toe=from.toe+(pose.toe-from.toe)*t;
          pose.lift=from.lift+(pose.lift-from.lift)*t;
        }
        // Sudden run input can shorten stance by a fifth of the cycle.
        // Bound the recovery speed instead of skipping the intervening arc.
        const distance=Math.hypot(pose.x-lastX,pose.z-lastZ),limit=(3+speed*.65)*dt;
        if(distance>limit){
          pose.x=lastX+(pose.x-lastX)*limit/distance;
          pose.z=lastZ+(pose.z-lastZ)*limit/distance;
        }
        leg.stance=stance;
      }else{
        settle(leg);
      }
      if(phase<leg.phase||!walking){leg.vertex=-1;leg.drift.set(0,0,0);}
      leg.retain=1-smooth(swing/.16);
      leg.phase=phase;
      leg.goal.copy(origin).addScaledVector(right,pose.x).addScaledVector(rear,pose.z);
      floor(leg);
      if(tread)steps.fit(pathOnDeck!,leg,rear,right,tilt,tread);
      leg.goal.y=leg.floor+.103+pose.lift+Math.max(pose.pitch*.05,-pose.pitch*.103);
      // Foot and ToeBase have different rest axes. Leave the ball in
      // contact as the heel rises, then flex the toes freely during swing.
      local.copy(tilt).multiply(yaw).multiply(rot.setFromAxisAngle(back,leg.sign*.047));
      leg.targetAnkle.copy(local).multiply(rot.setFromAxisAngle(across,.1396+pose.pitch)).multiply(leg.shoe);
      leg.targetToe.copy(local).multiply(rot.setFromAxisAngle(across,.0698+pose.toe)).multiply(leg.tip);
      leg.pole.set(leg.sign*.16,0,-1).applyQuaternion(yaw);
    }
    const run=g.run*weight;running=run;
    // Replace the walk clip's vertical excursion with compression at
    // mid-stance and a high point between supports. Measure hip height
    // before solving both feet so the supporting sandal stays planted.
    if(run>.0001){
      const mid=(at(legs[0].hip,u).y+at(legs[1].hip,v).y)*.5-origin.y;
      const wave=Math.cos(4*Math.PI*(legs[1].phase-g.duty*.49));
      const target=hipHeight-.068-.031*wave-.008*load;
      const delta=run*(target-mid);
      visual.position.y+=delta;
      visual.updateMatrixWorld(true);
    }
    if(tread){
      const mid=(at(legs[0].hip,u).y+at(legs[1].hip,v).y)*.5-origin.y;
      visual.position.y+=tread*(hipHeight-.032-mid);visual.updateMatrixWorld(true);
    }
    const flex=-(.023*(1-run)+.12*Math.abs(grade))*weight*smooth((pace-.55)/1.7);
    const required=clamp(requiredOffset(run),-.16,0);
    pelvis=Math.min(required,THREE.MathUtils.damp(pelvis,Math.min(required,flex),13,dt));
    visual.position.y+=pelvis;
    visual.updateMatrixWorld(true);
    for(const leg of legs){
      solve(leg);
      // A rotating heel is not stationary at the ankle. Track the actual
      // lowest point of the skinned sole in world space, switching to the
      // toe as it loads. Keep this correction off discontinuous treads.
      const lock=leg.stance&&leg.locked&&run>.001&&!leg.rough;
      if(lock&&leg.vertex>=0){
        leg.sample.mesh.getVertexPosition(leg.vertex,u).applyMatrix4(leg.sample.mesh.matrixWorld);
        leg.drift.subVectors(leg.anchor,u);leg.drift.y=0;
        if(leg.drift.lengthSq()>.09**2)leg.drift.set(0,0,0);
        leg.drift.clampLength(0,.053);
      }
      leg.vertex=-1;
      const residual=leg.pose.lift+.001-clearance(leg,lock);
      leg.goal.y=at(leg.ankle,u).y+clamp(residual,-.065,leg.rough?.20:.06);
      if(leg.retain&&run&&!leg.rough){
        const dx=leg.drift.x*leg.retain*run,dz=leg.drift.z*leg.retain*run;
        leg.goal.x+=dx;leg.goal.z+=dz;
        leg.goal.y+=dx*leg.gx+dz*leg.gz;
      }
    }
    const extra=clamp(requiredOffset(run),Math.min(0,-.16-pelvis),0);
    if(extra<-.0001){
      pelvis+=extra;visual.position.y+=extra;visual.updateMatrixWorld(true);
    }
    for(const leg of legs){
      solve(leg);
      if(leg.vertex>=0)leg.sample.mesh.getVertexPosition(leg.vertex,leg.anchor).applyMatrix4(leg.sample.mesh.matrixWorld);
      if(leg.rough){
        // A steep edge can move from heel to toe when reach is limited.
        const gap=clearance(leg);
        if(gap<-.002){leg.goal.y=at(leg.ankle,u).y-gap+.002;solve(leg);}
      }
    }
  }
  return {apply,restore,cadence:(speed:number,load=0)=>cadence(speed,grade,load),diagnostics:()=>({pelvis,running,legs:legs.map(leg=>({
    side:leg.left?'left':'right',stance:leg.stance,
    lift:leg.pose.lift,gap:clearance(leg),phase:leg.phase,probes:leg.probes.reduce((n,s)=>n+s.indices.length,0)
  }))})};
}
