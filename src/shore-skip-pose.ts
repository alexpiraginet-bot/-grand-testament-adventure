import * as THREE from 'three/webgpu';

export const RELEASE_TIME=.48;
export const SETTLE_TIME=.93;
const {smoothstep}=THREE.MathUtils;
const v=(x=0,y=0,z=0)=>new THREE.Vector3(x,y,z);
const q=()=>new THREE.Quaternion();
const world=(bone:THREE.Object3D)=>bone.getWorldQuaternion(q());

/** Short sidearm motion layered on the current idle clip. All directions
 * are relative to the actor. The mixer retains the feet and joint lengths. */
export function createSkipPose(root:THREE.Group){
  const joints=new Map<THREE.Bone,THREE.Quaternion>();
  function find(name:string){
    const b=(root.getObjectByName('mixamorig'+name)??root.getObjectByName('mixamorig:'+name)) as THREE.Bone|undefined;
    if(!b?.isBone||!b.parent)return undefined;
    joints.set(b,b.quaternion.clone());
    return b;
  }
  const spine=['Spine','Spine1','Spine2','Neck','Head'].map(find);
  const right=find('RightArm'),fore=find('RightForeArm'),hand=find('RightHand');
  const left=find('LeftArm'),balance=find('LeftForeArm');
  const fingers=['Index','Middle','Ring','Pinky'].map(name=>[1,2].map(n=>find('RightHand'+name+n)));
  const thumb=find('RightHandThumb1');
  const available=!!right&&fore?.parent===right&&hand?.parent===fore;
  let applied=false;
  function restore(){
    if(!applied)return;
    for(const [bone,rest] of joints)bone.quaternion.copy(rest);
    applied=false;
  }
  function apply(t:number){
    restore();
    if(!available||!hand||!right||!fore||t<=0||t>=SETTLE_TIME)return null;
    applied=true;
    for(const [bone,rest] of joints)rest.copy(bone.quaternion);
    const basis=world(root);
    const weight=smoothstep(t,0,.25)*(1-smoothstep(t,.60,SETTLE_TIME));
    const swing=smoothstep(t,.32,.63),twist=smoothstep(t,.20,.55);
    const wind=smoothstep(t,.14,.32);
    // Convert a world-space delta back to the joint's animated local frame.
    const rotate=(b:THREE.Bone,delta:THREE.Quaternion)=>{
      const local=world(b.parent!).invert().multiply(delta).multiply(world(b));
      b.quaternion.slerp(local,weight);
    };
    for(const [i,b] of spine.entries()){
      if(!b)continue;
      const k=[.45,.31,.24,-.35,-.4][i];
      const turn=new THREE.Euler(-.24*k,(-.56+1.10*twist)*k,-.15*k,'YXZ');
      rotate(b,basis.clone().multiply(q().setFromEuler(turn)).multiply(basis.clone().invert()));
    }
    function aim(b:THREE.Bone|undefined,back:THREE.Vector3,front:THREE.Vector3){
      if(!b)return;
      const direction=v(0,1,0).applyQuaternion(world(b));
      const target=back.lerp(front,swing).normalize().applyQuaternion(basis);
      rotate(b,q().setFromUnitVectors(direction,target));
    }
    aim(left,v(-.50,-.68,-.51),v(-.53,-.79,.34));
    aim(balance,v(.31,-.50,-.81),v(-.16,-.98,-.08));
    aim(right,v(.68,-.66,.52),v(.05,-.52,-.85));
    aim(fore,v(.87,-.47,.22*wind),v(-.51,.06,-.86));
    aim(hand,v(.86,-.45,.20*wind),v(-.50,.06,-.86));

    const grip=weight*(1-smoothstep(t,RELEASE_TIME-.045,RELEASE_TIME+.025));
    for(const pair of fingers){
      pair[0]?.rotateX(.50*grip);
      pair[1]?.rotateX(.32*grip);
    }
    thumb?.rotateX(.26*grip);
    thumb?.rotateZ(-.36*grip);
    // Palm socket in metres, independent of the imported skeleton's scale.
    return v(.006,.125,.035).applyQuaternion(world(hand)).add(hand.getWorldPosition(v()));
  }
  return {available,restore,apply};
}
