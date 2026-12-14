import * as THREE from 'three/webgpu';
import {STRIDE_SECONDS} from './foot-gait.ts';

// Reviewed against heroi-2fe504810710.glb. GLTFLoader removes ':' from these Mixamo names.
// Each arm segment points down its local +Y. Gameplay forward is root-local -Z.
const NAMES=['Spine2','Neck','Head','LeftShoulder','RightShoulder','RightArm','RightForeArm','RightHand'] as const;
const JOINTS=[...NAMES,'Hips','Spine','LeftArm','LeftForeArm'] as const;
type Joint=typeof JOINTS[number];

/** A procedural acting layer on the delivered skeleton, not a new Tripo animation clip.
 * Only rotations change. Skin weights, bind matrices and translations remain intact.
 */
export function createHeroPosture(root:THREE.Group,scene:THREE.Group) {
  const bones=new Map<Joint,THREE.Bone>();
  for(const name of JOINTS){
    const node=scene.getObjectByName(`mixamorig${name}`)??scene.getObjectByName(`mixamorig:${name}`);
    if((node as THREE.Bone|undefined)?.isBone)bones.set(name,node as THREE.Bone);
  }
  const valid=NAMES.every(name=>bones.has(name)) && bones.get('RightForeArm')!.parent===bones.get('RightArm')
    && bones.get('RightHand')!.parent===bones.get('RightForeArm') && bones.get('Head')!.parent===bones.get('Neck');
  if(!valid)return {restore(){},apply(_speed:number,_dt:number,_idle:number,_invite:boolean){},diagnostics:()=>({available:false,kind:'procedural-invitation',weight:0,bones:[] as string[]})};
  const sprint=bones.size===JOINTS.length&&bones.get('LeftForeArm')!.parent===bones.get('LeftArm');
  const active=sprint?JOINTS:NAMES;
  const originals=new Map(active.map(name=>[name,bones.get(name)!.quaternion.clone()] as const));
  const mixerBase=new Map(active.map(name=>[name,originals.get(name)!.clone()] as const));
  const identity=new THREE.Quaternion(),rootRotation=root.getWorldQuaternion(new THREE.Quaternion());
  const parentRotation=new THREE.Quaternion(),rotation=new THREE.Quaternion(),axis=new THREE.Vector3();
  function rotate(name:Joint,rootAxis:THREE.Vector3,degrees:number){
    const bone=bones.get(name)!;
    bone.parent!.getWorldQuaternion(parentRotation).invert();
    axis.copy(rootAxis).applyQuaternion(rootRotation).applyQuaternion(parentRotation).normalize();
    bone.quaternion.premultiply(rotation.setFromAxisAngle(axis,THREE.MathUtils.degToRad(degrees))).normalize();
  }
  function aim(name:Joint,rootDirection:THREE.Vector3,maxDegrees:number){
    const bone=bones.get(name)!;root.updateMatrixWorld(true);
    const current=new THREE.Vector3(0,1,0).applyQuaternion(bone.getWorldQuaternion(new THREE.Quaternion()));
    const target=rootDirection.clone().normalize().applyQuaternion(rootRotation);
    const delta=new THREE.Quaternion().setFromUnitVectors(current,target);
    const angle=identity.angleTo(delta),limit=THREE.MathUtils.degToRad(maxDegrees);
    if(angle>limit)delta.slerpQuaternions(identity,delta,limit/angle);
    const parent=bone.parent!.getWorldQuaternion(new THREE.Quaternion());
    bone.quaternion.premultiply(parent.clone().invert().multiply(delta).multiply(parent)).normalize();
  }
  const capture=()=>new Map(NAMES.map(name=>[name,bones.get(name)!.quaternion.clone()]));
  const reset=()=>{for(const name of NAMES)bones.get(name)!.quaternion.copy(originals.get(name)!);root.updateMatrixWorld(true);};

  // Small chest/shoulder corrections, with no leg/hip edits or artificial height offset.
  rotate('Spine2',new THREE.Vector3(1,0,0),1.8);
  aim('LeftShoulder',new THREE.Vector3(-.95,-.29,.06),4.8);
  aim('RightShoulder',new THREE.Vector3(.95,-.29,-.045),4.8);
  rotate('Neck',new THREE.Vector3(1,0,0),3.5);
  aim('Head',new THREE.Vector3(0,1,0),7.5);
  const standing=capture();

  // One open invitation in front of the body. No overhead salute, pointed finger or repeated wave.
  // The left sleeve and cloak receive only the small shared chest/shoulder correction above.
  aim('RightArm',new THREE.Vector3(.25,-.78,-.57),38);
  aim('RightForeArm',new THREE.Vector3(.12,.15,-.98),64);
  aim('RightHand',new THREE.Vector3(.08,.20,-.976),16);
  const inviting=capture();reset();
  const across=new THREE.Vector3(1,0,0);
  const vertical=new THREE.Vector3(0,1,0),back=new THREE.Vector3(0,0,1);
  const aimAxis=new THREE.Vector3();
  // Aim the forearm in actor space after the shoulder has moved. The
  // existing grip layer still owns the wrist and fingers for a carried jar.
  function direct(name:Joint,x:number,y:number,z:number,amount:number){
    const joint=bones.get(name)!;
    joint.parent!.getWorldQuaternion(parentRotation).invert();
    axis.set(0,1,0).applyQuaternion(joint.quaternion).normalize();
    aimAxis.set(x,y,z).normalize().applyQuaternion(rootRotation).applyQuaternion(parentRotation);
    rotation.setFromUnitVectors(axis,aimAxis).slerp(identity,1-amount);
    joint.quaternion.premultiply(rotation).normalize();
  }
  let weight=0,appliedWeight=0,drive=0;
  return {
    // AnimationMixer can skip unchanged values. Restore its last base before evaluating it,
    // otherwise a procedural rotation would accumulate across held idle frames.
    restore(){for(const name of active)bones.get(name)!.quaternion.copy(mixerBase.get(name)!);},
    apply(speed:number,dt:number,idle:number,invite:boolean,gaitClock:number|null=null,load=0){
      weight=THREE.MathUtils.damp(weight,invite&&speed<=.06?1:0,invite?7:10,dt);
      const standingWeight=THREE.MathUtils.clamp(idle,0,1);
      // Blend out rapidly with locomotion; never start a speaking gesture while walking.
      const gestureWeight=weight*standingWeight*standingWeight;
      appliedWeight=gestureWeight;
      for(const name of active){
        const bone=bones.get(name)!;mixerBase.get(name)!.copy(bone.quaternion);
        if(name==='Hips'||name==='Spine'||name==='LeftArm'||name==='LeftForeArm')continue;
        bone.quaternion.slerp(standing.get(name)!,standingWeight);
        bone.quaternion.slerp(inviting.get(name)!,gestureWeight);
      }
      // Shift the chest ahead of the hips at a run while keeping the gaze
      // close to horizontal. No wrist, finger, face or camera rotations.
      drive=THREE.MathUtils.damp(drive,gaitClock!==null?THREE.MathUtils.smoothstep(speed,2.5,4.3):0,12,dt);
      const gait=drive*(1-standingWeight);
      if(sprint&&gaitClock!==null&&gait>.0001){
        root.getWorldQuaternion(rootRotation);
        const cycle=2*Math.PI*(gaitClock-.256)/STRIDE_SECONDS;
        const wave=Math.cos(cycle+.39),support=Math.cos(cycle-.77);
        const lean=gait*(1-.33*load)*(1+.048*Math.sin(2*cycle));
        const twist=wave*gait*(1-.72*load);
        // Oppose pelvis and ribcage. The gaze cancels most of the shoulder
        // turn and the loaded upper body remains steadier than a free arm.
        const hips=11*gait*Math.cos(cycle+.79);
        rotate('Hips',vertical,hips);
        rotate('Spine',vertical,-hips);
        rotate('Spine',across,-12*lean);
        rotate('Spine2',across,-4*lean);
        rotate('Spine2',vertical,-7*twist);
        rotate('Spine2',back,-2*support*gait);
        rotate('Neck',across,10*lean);
        rotate('Neck',vertical,5.6*twist);
        rotate('Neck',back,1.6*support*gait);
        for(let side=-1;side<=1;side+=2){
          const rear=side*wave;
          const upper=(14+40*rear)*THREE.MathUtils.DEG2RAD;
          const elbow=(90-14*rear+5*side*Math.sin(cycle+.39))*THREE.MathUtils.DEG2RAD;
          direct(side===1?'RightArm':'LeftArm',side*(.2+.074*rear),-Math.cos(upper),Math.sin(upper),gait);
          direct(side===1?'RightForeArm':'LeftForeArm',side*(-.17+.203*rear),-Math.cos(upper-elbow),Math.sin(upper-elbow),gait);
        }
      }
    },
    diagnostics:()=>({available:true,kind:'procedural-invitation',weight:appliedWeight,bones:NAMES.map(name=>bones.get(name)!.name)}),
  };
}
