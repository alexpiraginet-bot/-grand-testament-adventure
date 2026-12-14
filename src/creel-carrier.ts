import * as THREE from 'three/webgpu';
import {VISIT_BOAT} from './visit-boat.ts';
import {vesselScale} from './regional-boat.ts';
import {BOATS,boatPose} from './harbor-fleet.ts';
import type {PoseReader} from './free-boat-water.ts';
import type {WaveSample} from './lake-surface.ts';
import {BASKET_HANDLE} from './fisher-basket.ts';
import {BASKET_OWNER,type BasketStage} from './lake-basket.ts';
import type {Vec2} from './missions.ts';

type Pose=ReturnType<typeof boatPose>;
type MeshOwner={
  model(detail?:boolean):THREE.Mesh;
  update(t:number,dt:number,viewer:Vec2,visible:boolean,read?:PoseReader):void;
};
type Placement='lake'|'back'|'tow'|'deck'|'stern';

/** The body and the basket both use metres. Build the back frame from
 * two points rather than copying a Mixamo quaternion (FBX bone scales
 * and bind-space rotations are not the character's facing direction). */
function carrierFrame(hero:THREE.Group){
  const bone=(name:string)=>hero.getObjectByName('mixamorig'+name)??hero.getObjectByName('mixamorig:'+name);
  const hips=bone('Hips'),neck=bone('Neck');
  const right=new THREE.Vector3(),back=right.clone(),up=right.clone(),base=right.clone();
  const frame=new THREE.Matrix4();
  return (p:THREE.Vector3,q:THREE.Quaternion)=>{
    right.set(1,0,0).applyQuaternion(hero.quaternion);
    if(hips&&neck){
      neck.getWorldPosition(p);
      up.subVectors(p,hips.getWorldPosition(base)).normalize();
    }
    if(!hips||!neck||up.lengthSq()<.9||Math.abs(up.dot(right))>.95){
      up.set(0,1,0);p.copy(hero.position);p.y+=1.45;
    }
    back.crossVectors(right,up).normalize();
    right.crossVectors(up,back).normalize();
    q.setFromRotationMatrix(frame.makeBasis(right,up,back));
    p.addScaledVector(up,-.475).addScaledVector(back,.435);
  };
}

function makeStraps(){
  const position:number[]=[],index:number[]=[];
  // Two woven loops share one very small mesh. Measured in the back
  // frame relative to the knot, never parented to a scaled skeleton.
  for(const side of [-1,1]){
    let i=position.length/3;
    for(const [x,y,z] of [[.042,.522,-.113],[.133,.552,-.296],[.169,.527,-.451],[.166,.440,-.569],[.175,.292,-.491]]){
      position.push(side*x-.016,y,z,side*x+.016,y,z);
      if(i>0&&i%10!==0)index.push(i-2,i,i+1,i-2,i+1,i-1);
      i+=2;
    }
  }
  const geometry=new THREE.BufferGeometry();
  geometry.setAttribute('position',new THREE.Float32BufferAttribute(position,3));
  geometry.setIndex(index);geometry.computeVertexNormals();
  const mesh=new THREE.Mesh(geometry,new THREE.MeshStandardMaterial({color:0xb79157,roughness:.93,side:THREE.DoubleSide}));
  mesh.name='Alças de junco';mesh.frustumCulled=true;
  return mesh;
}

/** One visible creel. Only the durable stage survives a reload. Short
 * transfers follow simulation time, starting from the last rendered pose.
 * A profile change or recovery warp cannot fling a basket across the map. */
export function createCreelCarrier(group:THREE.Group,object:MeshOwner,sample:WaveSample,read:(id:number)=>Pose|undefined){
  let last:Placement|null=null,transfer=0,span=0,arc=0;
  let straps:THREE.Mesh|undefined,carrier:ReturnType<typeof carrierFrame>|undefined,owner:THREE.Group|undefined;
  const start=new THREE.Vector3(),from=new THREE.Quaternion(),point=new THREE.Vector3(),orientation=new THREE.Quaternion();
  const euler=new THREE.Euler(),yAxis=new THREE.Vector3(0,1,0),knot=yAxis.clone(),loop=yAxis.clone(),dir=yAxis.clone();
  let cord:THREE.Mesh|undefined,angle=0,offset=0;
  function tow(t:number,dt:number,p:Vec2,hero:THREE.Group,clear:(x:number,z:number)=>boolean){
    // A little slack leaves room for both elbows. The tow changes side
    // around a piling, or is pulled onto the back if both arcs are blocked.
    const facing=hero.rotation.y;
    angle=last==='tow'?angle+Math.atan2(Math.sin(facing-angle),Math.cos(facing-angle))*(1-Math.exp(-dt*4.6)):facing;
    const slant=offset<0?-.61:.61;
    const safe=(a:number)=>{
      const dx=1.04*Math.sin(a),dz=1.04*Math.cos(a);
      return clear(p.x+dx,p.z+dz)&&clear(p.x+dx*.55,p.z+dz*.55);
    };
    const lean=last==='tow'?THREE.MathUtils.damp(offset,slant,4,dt):slant;
    if(safe(angle+lean))offset=lean;
    else if(safe(angle+slant*1.82))offset=slant*1.82;
    else if(safe(angle-slant))offset=-slant;
    else return false;
    const yaw=angle+offset,x=p.x+1.04*Math.sin(yaw),z=p.z+1.04*Math.cos(yaw);
    const heel=Math.atan2(sample(x,z-.24,t)-sample(x,z+.24,t),.48);
    const bank=Math.atan2(sample(x+.24,z,t)-sample(x-.24,z,t),.48);
    point.set(x,sample(x,z,t)+.006*Math.sin(5*t),z);
    orientation.setFromEuler(euler.set(heel,0,bank,'ZXY')).multiply(twist.setFromAxisAngle(yAxis,yaw));
    return true;
  }
  const twist=new THREE.Quaternion();
  function tether(){
    if(!cord){
      cord=new THREE.Mesh(new THREE.CylinderGeometry(.009,.009,1,5),new THREE.MeshStandardMaterial({color:0xd3b376,roughness:.9}));
      cord.name='Cabo de junco';group.add(cord);
    }
    knot.copy(BASKET_HANDLE).applyQuaternion(orientation).add(point);
    dir.subVectors(knot,loop);
    cord.position.lerpVectors(knot,loop,.5);cord.scale.y=dir.length();
    cord.quaternion.setFromUnitVectors(yAxis,dir.normalize());cord.visible=true;
  }
  function putOnBoat(pose:Pose,id:number,home:boolean){
    orientation.setFromEuler(euler.set(pose.roll,pose.yaw,pose.pitch,'YXZ'));
    // Forward duckboards between the mast and the front rowing bench.
    // At home the aft bench keeps the parcel beside the fisherman.
    const size=vesselScale(id);
    if(id===VISIT_BOAT)point.set(1,.31+.068,0);
    else point.set(home?-2.5*size:1.305*size,(home?.472:.176)*size+.068,0);
    point.applyQuaternion(orientation);
    point.x+=pose.x;point.y+=pose.y;point.z+=pose.z;
  }
  function reset(){
    if(last)object.update(0,0,point,false);
    last=null;transfer=span=arc=offset=0;
    if(cord)cord.visible=false;
    if(straps)straps.visible=false;
  }
  let prepared=NaN;
  // Move the floating target before testing input. The renderer reuses
  // that exact instant instead of integrating the bow wave a second time.
  function prepare(t:number,dt:number,viewer:Vec2){
    object.update(t,dt,viewer,true,read);last='lake';prepared=t;
  }
  function update(t:number,dt:number,viewer:Vec2,stage:BasketStage,hero:THREE.Group,helm:number|null,deck:Pose,clearTow?:((x:number,z:number)=>boolean)){
    if(cord)cord.visible=false;
    if(stage===null&&last===null)return;
    let target:Placement|null=stage==='accepted'?'lake':stage==='returned'?(helm===null?'back':'deck'):stage==='completed'?'stern':null;
    if(straps)straps.visible=false;
    if(target==='lake'){
      if(prepared!==t||last!=='lake')prepare(t,dt,viewer);
      prepared=NaN;return;
    }
    const ownerPose=target==='stern'?read(BASKET_OWNER):undefined,centre=ownerPose??BOATS[BASKET_OWNER];
    const gap=Math.hypot(viewer.x-centre.x,viewer.z-centre.z);
    if(!target||target==='stern'&&gap>65){
      reset();return;
    }
    object.update(t,dt,viewer,false);
    const item=object.model(target!=='stern'||gap<15);
    if(target==='back'){
      if(!hero.visible){item.visible=false;reset();return;}
      if(!carrier||owner!==hero){carrier=carrierFrame(hero);owner=hero;}
      carrier(point,orientation);
      if(clearTow){
        loop.set(offset<0?-.16:.16,.41,-.27).applyQuaternion(orientation).add(point);
        if(tow(t,dt,viewer,hero,clearTow))target='tow';
      }
    }else if(target==='deck'&&helm!==null)putOnBoat(deck,helm,false);
    else putOnBoat(ownerPose??boatPose(BOATS[BASKET_OWNER],t,BASKET_OWNER,sample),BASKET_OWNER,true);

    if(last!==target){
      const d=item.position.distanceTo(point);
      span=last&&d<10?(target==='stern'?Math.min(1.22,.35+.1*d):.41):0;
      transfer=0;arc=target==='stern'?Math.max(.52,1.23*span*span):target==='deck'?.62:.265;
      start.copy(item.position);from.copy(item.quaternion);
      last=target;
    }
    if(transfer<span&&start.distanceToSquared(point)>100)span=0;
    transfer+=Math.max(0,dt);
    if(transfer<span){
      const u=transfer/span,v=target==='stern'?u:u*u*(3-2*u);
      item.position.lerpVectors(start,point,v);
      item.position.y+=4*arc*u*(1-u);
      item.quaternion.slerpQuaternions(from,orientation,v);
    }else{
      item.position.copy(point);item.quaternion.copy(orientation);
      if(target==='tow')tether();
      if(target==='back'){
        if(!straps){straps=makeStraps();group.add(straps);}
        straps.position.copy(point);straps.quaternion.copy(orientation);straps.visible=true;
      }
    }
  }
  return {prepare,update,reset,get towPoint():Readonly<Vec2>|undefined{return last==='tow'?point:undefined;},
    diagnose:()=>({location:last,moving:transfer<span,straps:!!straps?.visible,tether:!!cord?.visible})};
}
