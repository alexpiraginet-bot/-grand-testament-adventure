import {createPierTools} from './pier-tools.ts';
import type {FirstPierChannel} from './first-pier-channel.ts';
import * as THREE from 'three/webgpu';
import {hull} from './harbor-fleet.ts';
import {Surface,ThreadMesh,tau,type HarborMaterials,type Point3} from './harbor-mesh.ts';
import {sweep,shaftLength,eddies,wake} from './harbor-ride-rig.ts';
import {lakeContacts,type WaveSample} from './lake-surface.ts';
import type {FishingGesture} from './handwork-pose.ts';
import type {FreeBoatPilot} from './free-boat-pilot.ts';
import {VISIT_BOAT,VISIT_STATION} from './visit-boat.ts';

// Duckboards run between the -1.1 and +.38 thwarts. The free hulls
// have no raised skiff grating. Local +X is bow, +Z is starboard.
export const FREE_STATION={x:-.4,y:.176,z:0} as const;
type Pose=ReturnType<FreeBoatPilot['pose']>;
const {clamp,smoothstep}=THREE.MathUtils;
const vector=()=>new THREE.Vector3();
const socketX=FREE_STATION.x+.493,socketY=1.066,socketZ=.971;
const steeringHead=vector().set(-1.68,1.04,.66);
const portBlock=vector().fromArray(hull(-.39,1,-1));
const belay=vector().set(.38,.542,-.48);

// The imported boat has a lower rail and a raised bench further aft.
// Its braces land on the measured rim, clear of the rower's hands.
const visitSocket={dx:VISIT_STATION.x-FREE_STATION.x,dy:.05,z:1.02};
function tholes(mats:HarborMaterials,visit=false){
  const wood=new Surface();
  for(const sign of [-1,1]){
    const z=(visit?visitSocket.z:socketZ)*sign;
    const rail=hull(socketX/4.15,1,sign);
    wood.tint(0xb58554,1.84).beam([socketX,visit?.3:.428,z],[socketX,socketY-.048,z],.061,.056);
    wood.tint(0x7c583b,1.43).beam([socketX-.094,1.009,z],[socketX+.094,1.009,z],.016);
    for(const side of [-1,1]){
      wood.tint(0xe6b27e,1.44).beam([socketX+.034*side,.946,z],[socketX+.142*side,1.16,z],.038,.027);
      wood.tint(0xb58862,1.68).beam([socketX+.28*side,visit?.3:.7,visit?z:rail[2]],[socketX,.91,z],.04,.03);
    }
    wood.tint(0xf8ddb1,1.34).pipe(u=>[socketX+.06*Math.cos(tau*5*u),.929+.071*u,z+.06*Math.sin(tau*5*u)],24,.011,.011,4);
  }
  return wood.mesh(mats.wood,'Forquetas dos remos');
}

function helm(mats:HarborMaterials,mobile:boolean){
  const fittings=new Surface(),lever=new Surface(),fin=new Surface();
  // Continue the existing sheet through its port block. Secure the tail
  // on a cleat on the forward thwart, clear of the mast and both feet.
  fittings.tint(0x875833,1.55).beam([.38,.45,-.48],[.38,.555,-.48],.04);
  fittings.tint(0xefca92,1.45).beam([.38,.55,-.61],[.38,.55,-.35],.022);
  fittings.tint(0xfbdfaa,1.25).coil(.38,.482,-.645,4,.027,.011);
  const {x,y,z}=portBlock;
  fittings.tint(0xae8052,1.58).pipe(t=>[x+.054*Math.cos(tau*t),y+.043+.065*Math.sin(tau*t),z],14,.016);
  fittings.tint(0xb5905e,1.61).beam([-1.68,.965,.66],[-1.68,1.108,.66],.055);
  // A rigid extension pivots on the steering sweep in the source boat.
  // Drop the shank below the sleeve. The palm slides along the bound
  // grip as the boat heels, without stretching the wooden extension.
  lever.tint(0xe4b886,1.61).beam([0,0,0],[0,-.108,1.44],.042,.027,mobile?6:9);
  lever.tint(0xe4b886,1.61).pipe(t=>[0,-.108*(1-smoothstep(t,0,1)),1.437+.183*t],6,.028,.024,mobile?6:9);
  lever.tint(0xa66e42,1.5).beam([0,0,1.612],[0,0,1.905],.027,.024);
  for(const end of [1.612,1.866]){
    lever.tint(0xf3d3a2,1.42).pipe(t=>[.027*Math.cos(3*t*tau),.027*Math.sin(3*t*tau),end+.04*t],18,.006,.006,4);
  }
  // The original stern sweep terminates here. Its immersed shoe rotates
  // about that pintle with the helm, without moving the fixed shaft.
  fin.tint(0xb78856,1.48).box(-.135,-.073,0,.372,.345,.054);
  fin.tint(0xd5a276,1.51).beam([.065,.107,0],[-.32,-.135,0],.043,.062);
  const base=fittings.mesh(mats.wood,'Moita e cunho da escota');
  const tiller=lever.mesh(mats.wood,'Cana do leme');
  const shoe=fin.mesh(mats.wood,'Pá do leme de popa');
  tiller.position.copy(steeringHead);
  shoe.position.set(-4.36,-.22,1.06);
  const count=mobile?5:9;
  const line=new ThreadMesh(count*2,'Escota de bombordo');
  const a:Point3=[0,0,0],b:Point3=[0,0,0];
  function span(start:THREE.Vector3,end:THREE.Vector3,sag:number){
    start.toArray(a);
    for(let i=1;i<=count;i++){
      const t=i/count;
      b[0]=start.x+(end.x-start.x)*t;
      b[1]=start.y+(end.y-start.y)*t-4*sag*t*(1-t);
      b[2]=start.z+(end.z-start.z)*t;
      line.draw(a,b,.017);
      a[0]=b[0];a[1]=b[1];a[2]=b[2];
    }
  }
  function sheet(grip:THREE.Vector3,tension:number){
    line.reset();
    span(portBlock,grip,.158-.137*tension);
    span(grip,belay,.115+.023*tension);
    line.upload();
  }
  const root=new THREE.Group();
  root.add(base,tiller,shoe,line.obj);
  return {root,tiller,shoe,sheet};
}

/** Extra working gear for one occupied free hull. Contact is sampled from
 * the avatar after the handwork layer. All controls are hull-local, so
 * jumping aboard leaves the oars in their sockets on the moving boat. */
export function createFreeBoatRig(group:THREE.Group,mats:HarborMaterials,mobile:boolean,sample:WaveSample,bed?:(x:number,z:number)=>number){
  const root=new THREE.Group(),frame=new THREE.Group(),row=new THREE.Group(),steer=helm(mats,mobile);
  root.name='Comandos do barco emprestado';root.visible=false;
  const forks=tholes(mats);
  let visitForks:ReturnType<typeof tholes>|undefined;
  group.add(root);root.add(frame);frame.add(row,steer.root);row.add(forks);
  const trail=wake(root,mobile,sample),rings=eddies(root,sample,mobile);
  const pier=createPierTools(frame,mats,mobile,sample,FREE_STATION,bed);
  const flow={active:false,speed:0,distance:0};
  const pressure=(x:number,z:number,power:number)=>{
    let scene:THREE.Object3D=root;
    while(scene.parent)scene=scene.parent;
    if(scene instanceof THREE.Scene)lakeContacts(scene)?.strike(x,z,power,0,false);
  };
  const grips=[-1,1].map(sign=>{
    const oar=sweep(mats,mobile);row.add(oar);oar.visible=true;
    return {sign,oar,hand:null as THREE.Object3D|null,finger:null as THREE.Object3D|null,
      wrist:[0,0,0] as Point3,palm:vector(),socket:vector().set(socketX,socketY,sign*socketZ),
      tip:vector(),wet:false,last:-Infinity};
  });
  const [port,starboard]=grips;
  const command={reach:.52,lift:.25,oars:{left:port.wrist,right:starboard.wrist}} satisfies Required<FishingGesture>;
  const up=vector().set(0,1,0),ex=vector(),ey=vector(),axis=vector(),basis=new THREE.Matrix4();
  const twist=new THREE.Quaternion(),zAxis=vector().set(0,0,1),finger=vector(),world=vector();
  const inverse=new THREE.Matrix4();
  let pierCue=false;
  let current:FreeBoatPilot|null=null,rider:THREE.Group|null=null;
  let t=0,scale=1,rowing=false,active=false,disposed=false,splashes=0,yaw=0;
  let wakeAt=-Infinity,lastX=0,lastZ=0,lastSound=-Infinity,lastDriven=-Infinity;
  function gesture(){return active?command:undefined;}
  function targets(p:FreeBoatPilot){
    if(rowing){
      const pull=.5+.5*Math.sin(p.stroke),swing=.115*Math.cos(p.stroke)*p.effort;
      for(const {sign,wrist:w} of grips){
        const drive=clamp(p.speed/1.23-1.32*sign*p.turn,-1,1);
        const lift=p.effort*(.41+.59*Math.abs(drive))*pull;
        w[0]=sign*(.187+.021*lift);w[1]=1.094+.227*lift;w[2]=-.335+swing*drive;
      }
    }else{
      const turn=clamp(p.turn*1.4,-1,1),pull=clamp(p.trim,0,1);
      const taut=.028*Math.sin(t*1.61)*(.27+.73*pull)+.38*p.windHeel;
      const a=port.wrist,b=starboard.wrist;
      a[0]=-.263-.045*pull;a[1]=1.106+.119*pull+taut;a[2]=-.338+.099*pull+taut;
      b[0]=.275-.093*turn;b[1]=1.07-.022*turn-taut*.48;b[2]=-.236+.033*turn;
    }
  }
  // Construct the shaft frame from its vertical blade plane. A rotation
  // directly from +Z to the port blade is singular near a straight pull.
  function aim(mesh:THREE.Mesh){
    ex.crossVectors(up,axis).normalize();ey.crossVectors(axis,ex);
    mesh.quaternion.setFromRotationMatrix(basis.makeBasis(ex,ey,axis));
  }
  function controls(p:FreeBoatPilot,contact:boolean){
    if(!rowing){
      axis.subVectors(pier.helm(1,starboard.palm),steeringHead).normalize();
      aim(steer.tiller);
      steer.shoe.rotation.y=clamp(p.turn*.53,-.46,.46);
      steer.sheet(pier.helm(-1,port.palm),clamp(p.trim,0,1));
      return;
    }
    for(const g of grips){
      const {oar,palm,socket,tip}=g;
      axis.subVectors(socket,palm).normalize();
      const feather=smoothstep(-Math.sin(p.stroke),.02,.87)*p.effort*g.sign*1.16;
      if(pier.fold(oar,g.sign,palm,axis,feather)){
        tip.copy(zAxis).applyQuaternion(oar.quaternion).multiplyScalar(shaftLength/scale).add(oar.position);
      }else{
        oar.position.copy(palm);aim(oar);
        oar.quaternion.multiply(twist.setFromAxisAngle(zAxis,feather));
        tip.copy(palm).addScaledVector(axis,shaftLength/scale);
      }
      tip.applyMatrix4(frame.matrixWorld);
      if(!contact)continue;
      const wet=tip.y<sample(tip.x,tip.z,t);
      if(wet&&!g.wet&&p.effort>.22&&t-g.last>.32){
        rings.emit(tip,t,yaw);pressure(tip.x,tip.z,.27+.49*p.effort);
        g.last=t;splashes++;
      }
      g.wet=wet;
    }
  }
  function update(p:FreeBoatPilot|null,pose:Pose|null,time:number,light:number,channel?:FirstPierChannel|null){
    if(disposed)return;
    // Releasing the helm hides the controls immediately. The old wake
    // remains in world space while the hull loses speed and settles.
    if(!p&&!pose&&current?.anchored&&time>=t&&time-lastDriven<5){
      p=current;pose=p.pose(time,sample);
    }
    const reset=current!==p||time<t||!!pose&&Math.hypot(pose.x-lastX,pose.z-lastZ)>9;
    t=time;current=p;
    active=!!(p&&pose&&!p.anchored);
    root.visible=!!(p&&pose);frame.visible=active;
    if(!p||!pose)return;
    if(reset){
      flow.active=false;trail(flow,pose,t,light);wakeAt=lastSound=-Infinity;
      for(const g of grips){g.wet=false;g.last=-Infinity;}
    }
    lastX=pose.x;lastZ=pose.z;
    scale=p.plan.scale;yaw=pose.yaw;
    frame.position.set(pose.x,pose.y,pose.z);
    frame.rotation.set(pose.roll,yaw,pose.pitch,'YXZ');
    frame.scale.setScalar(scale);
    frame.updateWorldMatrix(true,false);
    flow.active=true;flow.speed=p.speed;flow.distance=p.distance;
    trail(flow,pose,t,light);rings.step(t,light);
    // A pressure pulse near the actual leading waterline accompanies the
    // visible foam. Reverse motion swaps bow/stern, without a second clock.
    if(Math.abs(p.speed)>1.27&&t-wakeAt>.38){
      const lead=scale*(p.speed>0?3.13:-3.29);
      pressure(p.x+Math.cos(yaw)*lead,p.z-Math.sin(yaw)*lead,Math.min(.84,Math.abs(p.speed)*.17));
      wakeAt=t;
    }
    if(!active)return;
    lastDriven=time;
    rowing=p.plan.sail==='bare';row.visible=rowing;steer.root.visible=!rowing;
    pier.start(p,pose,channel,t,reset);
    // Keep the forks low until both shafts clear the gunwales.
    const deployed=p.id===1?.48+.457*smoothstep(pier.opening(),.36,.73):1;
    const visit=p.id===VISIT_BOAT,station=visit?VISIT_STATION:FREE_STATION;
    if(visit&&!visitForks){
      visitForks=tholes(mats,true);
      visitForks.position.set(visitSocket.dx,visitSocket.dy,0);row.add(visitForks);
    }
    if(visitForks)visitForks.visible=visit;
    forks.visible=!visit;
    forks.scale.y=deployed;forks.position.y=.428*(1-deployed);
    for(const g of grips)g.socket.set(socketX+(visit?visitSocket.dx:0),
      socketY+(visit?visitSocket.dy:0),g.sign*(visit?visitSocket.z:socketZ));
    targets(p);
    for(const g of grips)pier.wrist(g.sign,g.wrist);
    const strike=pier.splash();
    pierCue=!!strike;
    if(strike){rings.emit(strike,t,yaw);pressure(strike.x,strike.z,.32);splashes++;}
    if(reset){
      for(const g of grips){
        const w=g.wrist;
        g.palm.set(station.x+(.11-w[2])/scale,station.y+(w[1]-.031)/scale,w[0]/scale);
        g.oar.scale.setScalar(1/scale);
      }
    }
    controls(p,false);
  }
  function hands(hero:THREE.Group){
    if(!active||!current)return false;
    if(hero!==rider){
      rider=hero;
      for(const g of grips){
        const side=g.sign===1?'Right':'Left';
        const bone=(s:string)=>hero.getObjectByName('mixamorig'+side+s)??hero.getObjectByName('mixamorig:'+side+s)??null;
        g.hand=bone('Hand');g.finger=bone('HandMiddle1');
      }
    }
    if(!port.hand||!starboard.hand)return false;
    inverse.copy(frame.matrixWorld).invert();
    for(const g of grips){
      g.hand!.getWorldPosition(g.palm);
      if(g.finger)g.palm.lerp(g.finger.getWorldPosition(finger),.81);
      g.palm.y-=.031;
      g.palm.applyMatrix4(inverse);
    }
    const previous=splashes;
    controls(current,true);
    const cue=pierCue||splashes!==previous;
    pierCue=false;
    if(!cue||t-lastSound<=.32)return false;
    lastSound=t;
    return true;
  }
  const position=(v:THREE.Vector3)=>world.copy(v).applyMatrix4(frame.matrixWorld).toArray();
  function snapshot(){
    return {id:current?.id??null,active,pier:active?pier.snapshot():null,mode:active?rowing?'oars':'helm':'idle',splashes,
      oars:active&&rowing?grips.map(g=>({hand:position(g.palm),socket:position(g.socket),tip:g.tip.toArray(),wet:g.wet})):[],
      helm:active&&!rowing?{hand:position(starboard.palm),pivot:position(steeringHead),angle:steer.shoe.rotation.y,
        sheet:position(port.palm),block:position(portBlock),cleat:position(belay)}:null};
  }
  function dispose(){
    if(disposed)return;
    disposed=true;active=false;rider=current=null;
    root.removeFromParent();
    const geometries=new Set<THREE.BufferGeometry>(),materials=new Set<THREE.Material>();
    root.traverse(o=>{
      if(!(o instanceof THREE.Mesh))return;
      geometries.add(o.geometry);
      if(o.material!==mats.wood)materials.add(o.material);
    });
    for(const g of geometries)g.dispose();
    for(const m of materials)m.dispose();
    root.clear();
  }
  return {update,hands,gesture,snapshot,dispose};
}
