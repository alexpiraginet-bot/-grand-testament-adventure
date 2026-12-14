import * as THREE from 'three/webgpu';
import {Surface,tau,type HarborMaterials,type Point3} from './harbor-mesh.ts';
import {PIER_SITES} from './harbor-pier.ts';
import type {FreeBoatPilot} from './free-boat-pilot.ts';
import type {WaveSample} from './lake-surface.ts';
import {isPierBoat,type FirstPierChannel} from './first-pier-channel.ts';
import {isRegionalBoat} from './regional-boat.ts';

const {clamp,smoothstep:s,lerp}=THREE.MathUtils;
const pier=PIER_SITES[0],length=3.37;
// World-space push points on the side timber, safely between upright posts.
const push=[355.429,349.61,358.728];
const vec=()=>new THREE.Vector3();
const up=vec().set(0,1,0),zAxis=vec().set(0,0,1);
type Pose=ReturnType<FreeBoatPilot['pose']>;
type Floor=(x:number,z:number)=>number;

function makePole(mats:HarborMaterials,mobile:boolean){
  const wood=new Surface(),n=mobile?6:9;
  // One rigid setting pole. The blunt end pushes off wood. A broad,
  // shallow blade also works as a paddle where the bed is too deep.
  wood.tint(0xe9bd87,1.57).beam([0,0,.015],[0,0,length],.032,.021,n);
  wood.tint(0x694532,1.54).beam([0,0,0],[0,0,.089],.022,.031,n);
  for(const side of [-1,1]){
    const blade=(u:number,v:number):Point3=>{
      const t=2*v-1,w=.022+.059*Math.sin(Math.PI*u)**.65;
      return [side*(.011+.018*(1-t*t)),t*w,.057+.574*u];
    };
    wood.tint(0xe2b079,1.63).patch(n,4,blade,.61,.18);
    wood.tint(0xb78654,1.44).patch(n,1,(u,v)=>{
      const p=blade(u,side<0?0:1);p[0]*=2*v-1;return p;
    },.61,.09);
  }
  wood.tint(0x9f6c3e,1.59).beam([0,0,2.495],[0,0,length-.026],.027,.026,n);
  for(const z of [.584,2.498,length-.052])
    wood.tint(0xe7ca93,1.63).pipe(k=>[.029*Math.cos(3*tau*k),.029*Math.sin(3*tau*k),z+.048*k],mobile?12:20,.007,.007,4);
  return wood.mesh(mats.wood,'Varejão de manobra');
}

function cradle(mats:HarborMaterials,paired:boolean){
  const wood=new Surface();
  for(const sign of paired?[-1,1]:[1]){
    const y=paired?1.233:.88,z=sign*(paired?.461:.688);
    for(const x of [-1.1,.38]){
      wood.tint(0xa2754f,1.45).beam([x,.465,z],[x,y-.04,z],.039,.036,6);
      wood.tint(0xf2c38c,1.45).beam([x,y-.043,z-.07],[x,y-.043,z+.07],.019);
      for(const side of [-1,1])
        wood.tint(0xdeae77,1.46).beam([x,y-.052,z+side*.045],[x,y+.033,z+side*.067],.016,.014);
    }
  }
  return wood.mesh(mats.wood,paired?'Apoios dos remos':'Apoios do varejão');
}

export function createPierTools(frame:THREE.Group,mats:HarborMaterials,mobile:boolean,sample:WaveSample,
  station:Readonly<{x:number;y:number;z:number}>,bed?:Floor){
  const pole=makePole(mats,mobile),rest=cradle(mats,false),rests=cradle(mats,true);
  const socket=new Surface();
  // A socket and an open clip lashed to the mast hold the upright staff.
  socket.tint(0xb08056,1.52).beam([.43,.689,.018],[-.073,.689,.108],.04,.036);
  socket.tint(0xecc78f,1.43).lathe(-.009,.717,.108,[[0,.056],[.018,.054],[.027,.051],[.029,.032],[.02,.029]],8);
  socket.tint(0xe7b889,1.57).beam([.433,1.746,.01],[.063,1.746,.039],.026,.025);
  for(const x of [.009,.107])socket.tint(0xc48d58,1.51).beam([x,1.746,.04],[x,1.746,.128],.016,.011);
  const rack=socket.mesh(mats.wood,'Soquete do varejão');frame.add(rack);
  frame.add(pole,rest,rests);
  const stationWorld=vec(),right=vec(),ahead=vec(),axis=vec(),ex=vec(),ey=vec(),lift=vec(),arm=vec();
  const tip=vec(),handle=vec(),shift=vec(),pivot=vec(),dock=vec(),far=vec(),near=vec(),u=vec(),v=vec();
  const inverse=new THREE.Matrix4(),basis=new THREE.Matrix4(),twist=new THREE.Quaternion();
  let id=-1,side=1,k=1,open=1,scale=1,wet=false,pulse=false,last=-Infinity;
  let guardGrip=0;
  function aim(mesh:THREE.Mesh,dir:THREE.Vector3,feather:number){
    ex.crossVectors(up,dir).normalize();ey.crossVectors(dir,ex);
    mesh.quaternion.setFromRotationMatrix(basis.makeBasis(ex,ey,dir));
    mesh.quaternion.multiply(twist.setFromAxisAngle(zAxis,feather));
  }
  // Hero remains upright on a rolling deck. These two frames are distinct.
  const world=(p:THREE.Vector3,x:number,y:number,z:number)=>p.copy(stationWorld)
    .addScaledVector(right,x).addScaledVector(up,y).addScaledVector(ahead,z);
  function actor(out:THREE.Vector3,p:THREE.Vector3){
    shift.copy(p).applyMatrix4(frame.matrixWorld).sub(stationWorld);
    return out.set(shift.dot(right),shift.y,shift.dot(ahead));
  }
  function start(p:FreeBoatPilot,pose:Pose,q:FirstPierChannel|null|undefined,t:number,reset:boolean){
    id=p.id;scale=p.plan.scale;
    const regional=isRegionalBoat(id),enabled=isPierBoat(id)||regional;
    // Keep the tiller outside the stowed shaft on the starboard side.
    // A heeling hull moves the socket under the upright helmsman.
    guardGrip=id===2||regional?scale*.282+Math.max(0,Math.sin(pose.roll))*1.18:0;
    pole.visible=enabled;rest.visible=rests.visible=id===1;rack.visible=enabled&&id!==1;
    pulse=false;
    if(reset){last=-Infinity;wet=false;}
    if(!enabled){open=k=1;return;}
    const route=q?.id===id?q:null,gear=route?.tackle;
    side=gear?.poleSide??(id===2||regional?1:-1);
    const phase=route?route.fraction*route.stageLength:Infinity;
    // Same phase on return or after braking, including partial reversals.
    k=route?.stowed??1;
    open=id===1?(gear?.oars??1):1;
    rest.scale.z=rack.scale.z=side;
    // The cargo hull has less headroom below the furled yard. Size its
    // implement and sweep together, keeping the same sockets on the mast.
    const size=regional?scale/.91:1;
    pole.scale.setScalar(size/scale);
    if(k<1||open<1){
      inverse.copy(frame.matrixWorld).invert();
      stationWorld.copy(station).applyMatrix4(frame.matrixWorld);
      right.set(Math.sin(pose.yaw),0,Math.cos(pose.yaw));
      ahead.set(right.z,0,-right.x);
    }
    if(k===1){
      if(id===1){
        pole.position.set(1.73/scale,.88,.688*side);
        axis.set(-1,0,0);aim(pole,axis,side*Math.PI/2);
      }else{
        pole.position.set(.044,1.561,.108*side).addScaledVector(axis.set(.065,1,0).normalize(),-.818);
        aim(pole,axis,0);
      }
      wet=false;return;
    }
    const beat=gear?.stroke??p.stroke,cos=Math.cos(beat),sin=Math.sin(beat);
    const brace=route?.brace;
    const contact=brace?1-s(route.push,.56,.965):1-s(phase,.31,1.08);
    const reach=id===1?.445-.034*cos*p.effort:.464*scale;
    const height=1.571+.026*sin*p.effort-(regional?.081*contact:0);
    const offset=side*(-.078+.126*(1-contact));
    far.set(offset,height,reach);
    world(arm,offset,height,reach);
    const pull=clamp(p.speed/.87,-1,1);
    world(tip,side*(regional?2.045:2.617),0,id===1?.43+.546*cos*pull:.283*scale+.214*cos*pull);
    // Keep the returning blade outside the timbers even when the course
    // is reversed. Constrain the tip before lifting it to the fixed beam.
    if(brace){
      dock.copy(brace);
      const gap=(tip.x-brace.x)*brace.nx+(tip.z-brace.z)*brace.nz;
      const back=Math.max(0,.218-gap);
      tip.x+=brace.nx*back;tip.z+=brace.nz*back;
    }else{
      const wall=id===0?-1:1,limit=pier.x+wall*(pier.half+.256);
      tip.x+=wall*Math.max(0,(limit-tip.x)*wall)*(1-s(tip.z,pier.z+pier.length+.26,pier.z+pier.length+1.17));
      dock.set(pier.x+wall*(pier.half+.028),pier.top+.061,push[id]);
    }
    const water=sample(tip.x,tip.z,t);
    const lateral=Math.abs(shift.subVectors(tip,arm).dot(right));
    const cap=pose.y+scale*.957;
    const clearance=arm.y-(arm.y-cap)*lateral/(scale*1.16-offset*side);
    const depth=Math.max((bed?.(tip.x,tip.z)??-Infinity)+.025,clearance);
    tip.y=Math.max(depth,water+(id===2?.111-(.131+.144*sin)*p.effort:.194-(.143+.218*sin)*p.effort));
    tip.lerp(dock,contact);
    const slide=(.371-side*offset)/Math.abs(shift.subVectors(tip,arm).dot(right));
    arm.applyMatrix4(inverse);tip.applyMatrix4(inverse);
    if(id!==1){
      // Fit the shaft through the space between two shrouds opposite the
      // open boarding side while retaining the fixed shore contact.
      const w=(.746+side*arm.z)/(.746+side*tip.z);
      if(!regional&&tip.x>.079)tip.x=lerp(tip.x,.079,s(phase,.39,.71));
      arm.x=clamp(lerp(.155,tip.x,w),-.05,.085);
      actor(far,arm);
    }
    pivot.copy(arm).lerp(tip,slide);
    axis.subVectors(tip,pivot);
    const span=axis.length();
    axis.normalize();
    if(id!==1){
      // Thread the blade back through the shrouds before tipping the
      // staff upright, then drop its shoe into the socket at the mast.
      const gather=s(k,0,.264),feed=s(k,.162,.649),stand=s(k,.478,.92);
      // On the narrower freight hull lift over the cleat first, then
      // roll the handle ahead of the stay running to the furled yard.
      const gripHeight=regional?2.061-.135*s(k,.471,.64):1.618;
      const forward=regional?-.065-.036*Math.sin(Math.PI*stand):-.096+.031*s(stand,.84,.955);
      lift.set(.058,gripHeight,.344*side).lerp(u.set(.044,1.561,.108*side),stand);
      pivot.lerp(lift,gather);
      axis.lerp(u.set(regional?-.021:-.057,regional?-.764:-.584,(regional?.645:.807)*side),gather).normalize();
      axis.lerp(u.set(forward,-1,0),stand).normalize();
      tip.copy(pivot).addScaledVector(axis,lerp(span,.818,feed));
      pole.position.copy(tip);aim(pole,axis.negate(),0);
    }else{
      const raise=s(k,0,.375),turn=s(k,.265,.78),lower=s(k,.793,1);
      const upstroke=.059*Math.sin(Math.PI*turn);
      lift.set(.016,1.47,.438*side).lerp(u.set(-.108,1.432,.685*side),turn);
      lift.lerp(u.set(-.092,.88,.688*side),lower);
      pivot.lerp(lift,raise);
      axis.lerp(u.set(.015,0,side),raise).normalize();
      axis.lerp(u.set(1,upstroke,0),turn).normalize();
      // Keep the handle on the forward side of the chest during the swing.
      // Feed the shaft aft through one palm only once it has cleared the body.
      const spanOut=lerp(span,3.08/scale,raise);
      tip.copy(pivot).addScaledVector(axis,lerp(spanOut,1.73/scale+.092,s(k,.616,.962)));
      pole.position.copy(tip);aim(pole,axis.negate(),side*Math.PI/2*turn);
    }
    actor(near,pivot);
    const dipping=v.copy(tip).applyMatrix4(frame.matrixWorld);
    if(dipping.y<sample(dipping.x,dipping.z,t)){
      if(!wet&&p.effort>.2&&t-last>.32){last=t;pulse=true;}
      wet=true;
    }else wet=false;
  }

  // The hand layer accepts wrist targets. Use the measured displacement
  // to the centre of each clenched palm on the actual fitted skinned hero.
  function wrist(sign:number,w:Point3){
    if(sign>0&&guardGrip){
      w[0]+=clamp((.368-w[0])/.186,0,1)*Math.max(0,guardGrip-.182);
      if(isRegionalBoat(id))w[2]+=.022;
    }
    if(k===1&&open===1)return;
    const close=sign===side;
    const a=close?near:far;
    const release=close?s(k,id===1?.532:.804,1):s(k,.06,.39);
    const dx=sign<0?.002784:.000864,dy=sign<0?.02921:.02626,dz=sign<0?.11162:.114846;
    let x=w[0],y=w[1],z=w[2];
    if(id===1&&open<1){
      const carry=s(open,.125,.836),rise=s(open,0,.412);
      const grip=actor(v,u.set(-.184,1.233,.461*sign));
      x=lerp(grip.x+dx,x,carry);
      y=lerp(grip.y+dy+.302*rise,y,carry);
      z=lerp(dz-grip.z-.107*rise,z,carry);
    }
    w[0]=lerp(a.x+dx,x,release);
    w[1]=lerp(a.y+dy,y,release);
    w[2]=lerp(dz-a.z,z,release);
  }
  function helm(sign:number,palm:THREE.Vector3){
    if(k===1)return palm;
    if(sign<0)u.set(.345,.625,-.61);else u.set(-.015,1.79,.913);
    return u.lerp(palm,s(k,sign===side?.807:.17,sign===side?1:.53));
  }
  function fold(oar:THREE.Mesh,sign:number,palm:THREE.Vector3,dir:THREE.Vector3,feather:number){
    if(open===1)return false;
    const rise=s(open,0,.412),turn=s(open,.119,.951),down=s(open,.666,1);
    const angle=turn*Math.atan2(Math.abs(dir.z),dir.x);
    axis.set(Math.cos(angle),.041*rise,sign*Math.sin(angle));
    axis.lerp(dir,down).normalize();
    if(!open)oar.position.set(-1.65/scale,1.233,.461*sign);
    else oar.position.copy(palm).addScaledVector(axis,-(1.65/scale-.184)*(1-rise));
    aim(oar,axis,lerp(sign*Math.PI/2,feather,down));
    return true;
  }
  function splash(){return pulse?u.copy(tip).applyMatrix4(frame.matrixWorld):null;}
  function snapshot(){
    if(!pole.visible)return null;
    const mat=frame.matrixWorld;
    handle.set(0,0,length*pole.scale.z).applyQuaternion(pole.quaternion).add(pole.position);
    return {stow:k,open,side,wet,tip:u.copy(pole.position).applyMatrix4(mat).toArray(),handle:handle.applyMatrix4(mat).toArray()};
  }
  return {start,wrist,helm,fold,splash,snapshot,opening:()=>open};
}
