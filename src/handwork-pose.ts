import * as THREE from 'three/webgpu';
import {TYPES,type ItemKind} from './handwork-physics.ts';

const layers=new WeakMap<THREE.Group,()=>void>();
/** Unwind the previous layer before the animation mixer runs. In particular
 * a paused or constant clip does not rewrite every quaternion every frame. */
export function restoreHandling(root:THREE.Group){layers.get(root)?.();}

type WristTarget=readonly [x:number,y:number,z:number];
export type FishingGesture={
  reach:number;lift:number;
  /** Independent targets, in metres relative to the root of the hero. */
  oars?:{left:WristTarget;right:WristTarget};
};
// Each native hand closes a little differently in the supplied walk clip.
// Offsets are calibrated against its skinned palms and the turned profiles.
type Fit=[halfWidth:number,palmYaw:number,thumbOpening:number];
const fit:Record<ItemKind,{right:Fit;left:Fit}>={
  jar:   {right:[.186,.040,.32],left:[.186,-.026,.12]},
  basket:{right:[.216,.015,.30],left:[.206,-.040,.24]},
  bowl:  {right:[.172,-.028,.35],left:[.177,.042,.27]},
  yarn:  {right:[.143,.097,.25],left:[.131,-.015,.18]},
};
const palms=new THREE.Quaternion().setFromRotationMatrix(new THREE.Matrix4().makeBasis(
  new THREE.Vector3(0,1,0),new THREE.Vector3(0,0,-1),new THREE.Vector3(-1,0,0)));
const smooth=(x:number)=>x*x*(3-2*x);

type Arm={
  arm:THREE.Bone;fore:THREE.Bone;hand:THREE.Bone;thumb?:THREE.Bone;sign:number;
  upper:number;lower:number;start:THREE.Vector3;
};
/** Two-bone arm solve. The pole puts the elbow down, laterally clear of the
 * ribcage. Actual joint lengths and the animation's shoulder positions drive
 * the wrists. Bind matrices, bone scale and translations are left alone. */
export function gripLayer(root:THREE.Group){
  const worldQ=new THREE.Quaternion(),parentQ=new THREE.Quaternion(),q=new THREE.Quaternion();
  const rootQ=new THREE.Quaternion(),invRoot=new THREE.Matrix4();
  const o=new THREE.Vector3(),u=new THREE.Vector3(),v=new THREE.Vector3();
  const pole=new THREE.Vector3(),elbow=new THREE.Vector3(),wrist=new THREE.Vector3();
  const center=new THREE.Vector3(),position=new THREE.Vector3(),lastPosition=new THREE.Vector3();
  const localUp=new THREE.Vector3(0,1,0),thumbAxis=new THREE.Vector3(1,0,0),twist=new THREE.Quaternion();
  const chain:Arm[]=[];
  const originals=new Map<THREE.Bone,THREE.Quaternion>();
  const local=(bone:THREE.Bone,p:THREE.Vector3)=>p.setFromMatrixPosition(bone.matrixWorld).applyMatrix4(invRoot);
  root.updateMatrixWorld(true);invRoot.copy(root.matrixWorld).invert();
  for(const sign of [-1,1]){
    const side=sign===1?'Right':'Left';
    const bone=(name:string)=>(root.getObjectByName('mixamorig'+side+name)??root.getObjectByName('mixamorig:'+side+name)) as THREE.Bone|undefined;
    const arm=bone('Arm'),fore=bone('ForeArm'),hand=bone('Hand');
    if(!arm?.isBone||!fore?.isBone||!hand?.isBone||fore.parent!==arm||hand.parent!==fore)continue;
    const upper=local(arm,o).distanceTo(local(fore,v)),lower=v.distanceTo(local(hand,u));
    if(upper<.14||lower<.14)continue;
    const joint=bone('HandThumb1');
    const thumb=joint?.isBone&&joint.parent===hand?joint:undefined;
    if(thumb)originals.set(thumb,thumb.quaternion.clone());
    chain.push({arm,fore,hand,thumb,upper,lower,sign,start:new THREE.Vector3()});
    for(const node of [arm,fore,hand])originals.set(node,node.quaternion.clone());
  }
  let applied=false,blend=0,lastKind:ItemKind='jar',residual=0;
  let casting=false,extension=0,lift=0,follow=0;
  let oars:FishingGesture['oars'];
  function restore(){
    if(!applied)return;
    for(const [node,rotation] of originals)node.quaternion.copy(rotation);
    applied=false;
  }
  layers.set(root,restore);
  function worldOrientation(bone:THREE.Bone,world:THREE.Quaternion){
    bone.parent!.getWorldQuaternion(parentQ).invert();
    bone.quaternion.copy(parentQ).multiply(world).normalize();
    bone.updateMatrixWorld(true);
  }
  function aim(bone:THREE.Bone,end:THREE.Vector3){
    const direction=v.copy(end).sub(local(bone,o)).normalize().applyQuaternion(rootQ);
    bone.getWorldQuaternion(worldQ);
    u.copy(localUp).applyQuaternion(worldQ).normalize();
    q.setFromUnitVectors(u,direction).multiply(worldQ);
    worldOrientation(bone,q);
  }
  function solve(a:Arm,kind:ItemKind,radius?:number){
    const [width,yaw,opening]=a.sign===1?fit[kind].right:fit[kind].left;
    wrist.copy(center);
    if(oars){
      wrist.set(...(a.sign===1?oars.right:oars.left));
    }else if(casting){
      // Underarm cast followed by the alternating pull of a gathering line.
      wrist.x+=a.sign*(.117+.136*extension);
      wrist.y+=.043*a.sign*(1-extension);
      wrist.z+=.057*a.sign*(1-extension);
    }else{
      wrist.x+=a.sign*(radius===undefined?width:THREE.MathUtils.clamp(radius*.89,.09,.305));wrist.z+=kind==='yarn'?.129:.113;
    }
    const axis=u.copy(wrist).sub(a.start);
    const length=THREE.MathUtils.clamp(axis.length(),Math.abs(a.upper-a.lower)+.001,a.upper+a.lower-.001);
    axis.normalize();
    const distance=(a.upper*a.upper+length*length-a.lower*a.lower)/(2*length);
    const height=Math.sqrt(Math.max(0,a.upper*a.upper-distance*distance));
    pole.set(.29*a.sign,-.61,.72);
    pole.addScaledVector(axis,-pole.dot(axis)).normalize();
    elbow.copy(a.start).addScaledVector(axis,distance).addScaledVector(pole,height);
    aim(a.arm,elbow);aim(a.fore,wrist);
    const angle=oars?0:casting?.26*(1-extension):yaw;
    twist.setFromAxisAngle(localUp,a.sign*angle);
    worldOrientation(a.hand,q.copy(rootQ).multiply(twist).multiply(palms));
    if(a.thumb&&(!casting||oars))a.thumb.quaternion.premultiply(twist.setFromAxisAngle(thumbAxis,-a.sign*(oars?.26:opening)));
    residual=Math.max(residual,local(a.hand,v).distanceTo(wrist));
  }
  function update(kind:ItemKind|null,dt:number,fishing?:FishingGesture,release?:number,radius?:number){
    restore();residual=0;
    if(kind)oars=undefined;
    else if(fishing)oars=fishing.oars;
    if(kind){lastKind=kind;casting=false;}
    else if(fishing){
      casting=true;
      extension=THREE.MathUtils.clamp(fishing.reach,0,1);
      lift=THREE.MathUtils.clamp(fishing.lift,0,1);
    }
    const tossing=!kind&&!fishing&&release!==undefined;
    follow=kind||fishing?0:tossing?smooth(release):follow*Math.exp(-4*dt);
    const active=!!kind||!!fishing||tossing;
    blend=THREE.MathUtils.clamp(blend+(active?4.7:-4.4)*dt,0,1);
    if(!active&&blend===0){casting=false;follow=0;oars=undefined;return lastPosition;}
    root.updateMatrixWorld(true);
    root.getWorldQuaternion(rootQ);invRoot.copy(root.matrixWorld).invert();
    center.set(0,1.066,-.402);
    if(chain.length===2){
      for(const [node,rotation] of originals)rotation.copy(node.quaternion);
      for(const arm of chain)local(arm.arm,arm.start);
      const [a,b]=chain;
      center.x=(a.start.x+b.start.x)*.39;
      center.y=(a.start.y+b.start.y)*.5-.302-.048*Math.sin(Math.PI*blend);
      center.z+=.32*(a.start.z+b.start.z)-Math.max(0,(radius??0)-.22);
      if(follow>0){
        // Follow the two-handed underarm arc, then blend back into the
        // current walk. The pottery has already left the palms.
        center.z-=.125*follow;
        center.y+=.205*follow;
      }else if(casting){
        center.z+=.167-.192*extension;
        center.y+=.302-.321*(1-lift)*(1-.38*extension)+.096*lift;
      }
      for(const arm of chain)solve(arm,lastKind,radius);
      if(blend<1)for(const [node,rotation] of originals)node.quaternion.slerp(rotation,1-smooth(blend));
      root.updateMatrixWorld(true);applied=true;
    }
    position.copy(center);position.y-=TYPES[lastKind].grip;
    lastPosition.copy(position).applyMatrix4(root.matrixWorld);
    return lastPosition;
  }
  return {update,center:()=>position.copy(center).applyMatrix4(root.matrixWorld),diagnostics:()=>({arms:chain.length,blend,casting,error:residual,position:lastPosition.toArray()})};
}
