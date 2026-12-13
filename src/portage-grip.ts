import * as THREE from 'three/webgpu';
import {poseBody,type BodyRig} from './portrait-pose.ts';
import type {PortraitActor} from './portrait-actor.ts';

// Calibrated on the skinned surfaces of both hands. The
// rim rests against the two palms and fingertips. Values are local to
// Spine2 in mm, then rotations about the elbow and wrist in radians.
type Measure=[rx:number,rz:number,height:number,y:number,z:number,
  left:number,right:number,yaw:number,roll:number,pitch:number];
const measures:Record<string,Measure>={
  anciao:[143.7, 130.6, 120.4, -280.0, 365.8, 0.0658, 0.0673, -0.0021, -0.5851, 0.1397],
  cordoeiro:[174.5, 132.8, 107.6, -245.2, 340.1, 0.0903, 0.0942, -0.0178, -0.1977, 0.0462],
  escriba:[129.0, 131.0, 97.0, -274.0, 392.0, 0.137, 0.1305, -0.1152, -0.3747, 0.1737],
  feirante:[166.0, 118.9, 114.0, -254.7, 349.1, 0.0665, 0.0615, -0.0081, -0.4603, -0.0424],
  hortela:[145.3, 114.5, 97.0, -238.9, 362.1, 0.1135, 0.1262, -0.1956, -0.4458, -0.0954],
  oleiro:[168.7, 127.0, 97.1, -243.1, 392.4, 0.1347, 0.1467, -0.2117, 0.061, 0.0659],
  padeira:[187.0, 132.0, 97.0, -291.3, 359.0, -0.0076, -0.0459, 0.1068, -0.5526, -0.0857],
  pescador:[168.6, 125.4, 97.0, -247.4, 398.8, -0.2124, -0.2116, -0.0743, -0.2756, 0.0727],
  tecela:[166.3, 121.0, 117.3, -223.7, 391.8, 0.0181, 0.0374, 0.083, -0.491, -0.104],
  viajante:[177.4, 123.7, 106.9, -313.3, 382.5, 0.0578, 0.0315, 0.0671, -0.4874, 0.198],
};
type Grip={arms:THREE.Quaternion[];basket:THREE.Matrix4};
const cache=new WeakMap<BodyRig,Grip>();
const up=new THREE.Vector3(0,1,0),front=new THREE.Vector3(0,0,1),side=new THREE.Vector3(1,0,0);
const joints=[11,12,13,14,15,16,23,24,25,26,27,28];
const swing=new THREE.Quaternion(),pivot=new THREE.Vector3(),motion=new THREE.Matrix4();

function prepare(rig:BodyRig,fit:Measure){
  const [rx,rz,h,y,z,left,right,yaw,roll,pitch]=fit;
  // Sample the same carry clip as the exported GLB once per model. The
  // shoulder girdle is still carried by the original gait and torso turn.
  const b=rig.joints.map(()=>new THREE.Bone());
  poseBody(b,rig,{stride:0,move:0,time:0,look:0,greeting:0,serve:0,work:0,carry:1,talk:0});
  const q=new THREE.Quaternion();
  for(const sign of [1,-1]){
    const j=sign===1?11:23;
    const parent=b[j].quaternion.clone().multiply(b[j+1].quaternion);
    const fore=parent.clone().multiply(b[j+2].quaternion);
    q.setFromAxisAngle(up,sign*(sign===1?left:right));
    b[j+2].quaternion.copy(parent).invert().multiply(q).multiply(fore);
    q.setFromAxisAngle(up,sign*yaw).multiply(parent.setFromAxisAngle(side,pitch))
      .multiply(parent.setFromAxisAngle(front,sign*roll));
    b[j+3].quaternion.premultiply(parent.copy(fore).invert().multiply(q).multiply(fore));
  }
  const basket=new THREE.Matrix4().makeScale(rx*.001,h*.001,rz*.001).setPosition(0,y*.001,z*.001);
  const grip={arms:joints.map(i=>b[i].quaternion.clone()),basket};
  cache.set(rig,grip);
  return grip;
}

/** Stabilise the load after sampling the walk. Feet, trunk and head still
 * follow their live animation. Only reviewed meshes with arm rigs qualify.
 * The result maps the shared basket mesh into the actor parent's space. */
export function gripBasket(actor:PortraitActor,target:THREE.Matrix4){
  const {rig,id}=actor.model.spec;
  const fit=Object.hasOwn(measures,id)&&measures[id];
  const {bones}=actor;
  if(!fit||actor.lod<0||bones.length!==31||bones[3].name!=='Spine2'||
    bones[11].name!=='LeftShoulder'||bones[23].name!=='RightShoulder')return false;
  const grip=cache.get(rig)??prepare(rig,fit);
  for(let i=0;i<joints.length;i++)bones[joints[i]].quaternion.copy(grip.arms[i]);
  // The arms absorb part of each footfall. Pitch them about their common
  // shoulder line and apply the very same rotation to the basket. Sample
  // the animated hip so even a decimated gait never slips against the rim.
  const drop=bones[0].position.y/rig.height-.525;
  swing.setFromAxisAngle(side,drop);
  bones[11].quaternion.premultiply(swing);
  bones[23].quaternion.premultiply(swing);
  const shoulder=bones[11].position;
  pivot.copy(shoulder).applyQuaternion(swing);
  motion.makeRotationFromQuaternion(swing).setPosition(0,shoulder.y-pivot.y,shoulder.z-pivot.z);
  actor.root.updateMatrix();
  target.copy(actor.root.matrix);
  for(let j=0;j<=3;j++){
    const bone=bones[j];
    bone.updateMatrix();
    target.multiply(bone.matrix);
  }
  target.multiply(motion).multiply(grip.basket);
  return true;
}
