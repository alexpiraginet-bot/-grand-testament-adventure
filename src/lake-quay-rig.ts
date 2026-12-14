import * as THREE from 'three/webgpu';
import {Surface,ThreadMesh,along,tau,type HarborMaterials,type Point3} from './harbor-mesh.ts';
import {boatGeometry,boatPose,hull} from './harbor-fleet.ts';
import {regionalBoatPlan,regionalBoatId,type RegionalBoat} from './regional-boat.ts';
import type {FirstPierChannel} from './first-pier-channel.ts';
import {mooring,PIER_END,PIER_WIDTH,pierPoint,pierTop} from './lake-voyage-ports.ts';
import {Faces,block,tint} from './village-geometry.ts';
import {creel} from './lake-quay-props.ts';
import {localAt,pointAt,type Piece,type Quay} from './lake-quay-layout.ts';
import type {Windlass} from './lake-quay-yard.ts';
import type {Panels,Detail} from './lake-quay-buildings.ts';
import type {WaveSample} from './lake-surface.ts';
import type {Vec2} from './missions.ts';

const post=tint(0xf4c593,1.59),peg=tint(0x80543a,1.37),rope=tint(0xefc989,1.47);
const outlet=-1.35,top=3.22,axle=1.27,handle=.226,hub=.332,grip=.299;

/** Transform the turning handle into the existing two-arm IK layer. The
 * operator can step away freely. The grip then eases back to locomotion. */
export function crankPose(q:Quay,lift:Windlass,player:{pos:Vec2;heading:number}){
  const p=q.pieces[0];
  if(!lift.moving()||p?.kind!=='hoist')return;
  const body={...player.pos,y:0,rot:-player.heading};
  const u=localAt(q,player.pos);
  const centre=localAt(body,pointAt(q,p.x,p.z+hub+grip));
  if(centre.z>-.13||centre.z<-.93||Math.abs(centre.x)>.54)return;
  const angle=lift.rotation;
  const pin=localAt(body,pointAt(q,p.x+handle*Math.cos(angle),p.z+hub+grip));
  const y=p.y-q.at(u.x,u.z)+axle+handle*Math.sin(angle);
  // Reach the wooden handle with the fingers ahead of the wrist. An
  // offset stance can put the crank on the player's left instead.
  const side=centre.x<-.06?-1:1;
  const gripAt:[number,number,number]=[pin.x,y,Math.max(-.474,pin.z+.11)];
  const steady:[number,number,number]=[-.244*side,1.099+.024*Math.cos(angle),-.225];
  return {reach:.67,lift:.39,oars:side>0?{right:gripAt,left:steady}:{right:steady,left:gripAt}};
}

export function gantry(b:Panels,p:Piece,q:Quay,detail:Detail){
  const {wood,linen}=b,tone=tint(q.ink,1.34);
  wood.box(block(0,1.674,0,.262,3.954,.283),post,.49,1,true);
  wood.box(block(-.711,3.418,0,2.048,.212,.226),post,.83,1);
  wood.box(block(outlet,.073,0,.869,.293,.854),peg,.38,1);
  for(const side of [-1,1]){
    wood.pole([0,.731,0],[.176,-.143,side*.473],.081,peg);
    wood.pole([0,2.11,side*.109],[-.958,3.41,side*.092],.076,post);
    wood.box(block(outlet+.108,3.246,side*.09,.244,.386,.061),post);
    wood.pole([outlet+.109,3.226,-.146],[outlet+.109,3.226,.146],.039,peg,6);
    wood.box(block(0,.187,side*.109,.359,.791,.137),tone);
  }
  wood.pole([outlet+.109,3.219,-.077],[outlet+.109,3.219,.077],.117,peg,10,1);
  if(!detail.near)return;
  linen.pole([outlet+.112,3.321,.024],[0,3.314,.285],.024,rope,6,1);
  linen.pole([.094,3.314,.266],[.102,axle,.253],.021,rope,6,1);
  wood.pole([0,3.217,0],[0,3.217,.322],.119,post,9,1);
  for(const y of [3.093,2.011,.564])for(let i=0;i<4;i++)
    linen.lathe(0,y+i*.033,0,[[.174,0],[.182,.021],[.172,.034]],rope,8);
  for(let j=0;j<5;j++)wood.box(block(outlet,.212,(j-2)*.173,.887,.038,.164),post);
}

/** The moving assemblies share a local pivot with the beam. As the
 * pendulum shortens, the rope still terminates at the sling's apex. */
export function movingGantry(parent:THREE.Group,q:Quay,lift:Windlass,mats:HarborMaterials,mobile:boolean){
  const p=q.pieces.find(t=>t.kind==='hoist');
  if(!p)return;
  const frame=new THREE.Group(),swing=new THREE.Group(),load=new THREE.Group();
  frame.name='Guincho de carga';frame.position.set(p.x,p.y,p.z);
  frame.rotation.y=p.rot;
  parent.add(frame);frame.add(swing);swing.add(load);
  swing.position.set(outlet,top,0);
  const line=new Faces(.41);
  line.pole([0,0,0],[0,-1,0],.021,rope,6,1);
  const suspension=line.add(swing,mats.fabric,'Cabo do guincho');
  const basket={reed:new Faces(.78),linen:new Faces(.56),pottery:new Faces(.67)};
  creel(basket,q,{near:true,mobile},0,-.703,0,916+q.index);
  for(const s of [-1,1])for(const t of [-1,1]){
    const foot:Point3=[.216*s,-.366,.211*t];
    basket.linen.pole([0,0,0],foot,.014,rope,5,1);
    basket.linen.pole(foot,[.156*s,-.701,.147*t],.013,rope,5,1);
  }
  basket.linen.pole([0,.02,0],[0,-.044,0],.039,peg);
  basket.reed.add(load,mats.wicker,'Cesto suspenso');
  basket.linen.add(load,mats.fabric,'Estropos e carga');
  if(basket.pottery.triangles)basket.pottery.add(load,mats.fabric,'Figos do pomar');
  const w=new Surface();
  w.tint(0xdcac72,1.31).beam([0,0,-.293],[0,0,.218],.079,.081);
  w.tint(0x81563c,1.11).beam([0,0,-.177],[0,0,.019],.105,.104,13);
  w.tint(0xf4c985,1.73).pipe(u=>[.113*Math.cos(u*6*tau),.113*Math.sin(u*6*tau),-.173+.191*u],74,.016,.016,5);
  w.tint(0xffca8e,1.64).pipe(u=>[.326*Math.sin(u*tau),.326*Math.cos(u*tau),.069],22,.036,.036,7);
  for(let i=0;i<3;i++){
    const x=.336*Math.cos(i*tau/6),y=.336*Math.sin(i*tau/6);
    w.tint(0xfed198,1.34).beam([x,y,.068],[-x,-y,.068],.031);
  }
  w.tint(0xbd7846,1.71).beam([handle,0,.026],[handle,0,grip+.084],.036);
  const wheel=w.mesh(mats.wood,'Manivela com tambor');
  wheel.position.set(0,axle,hub);frame.add(wheel);
  return ()=>{
    suspension.scale.y=2.28-lift.lift;
    swing.rotation.z=lift.tilt;
    load.position.y=-suspension.scale.y;
    wheel.rotation.z=lift.rotation;
  };
}

export type CargoMooring={
  state:(id:RegionalBoat)=>string;
  pose:(id:RegionalBoat)=>ReturnType<typeof boatPose>;
  channel:FirstPierChannel|null;
};

/** The boat heaves independently. Two catenary approximations join points
 * on its actual gunwale to the nearest two piles of the stationary jetty. */
export function fishingBerth(parent:THREE.Group,q:Quay,mats:HarborMaterials,mobile:boolean,sample:WaveSample){
  const port=q.port,plan=regionalBoatPlan(port),id=regionalBoatId(port);
  const {u}=mooring(port),length=port.length+PIER_END;
  const step=(length-.42)/Math.round(length/3.36);
  const low=boatGeometry(plan,mats,false,379+id-41),frame=new THREE.Group(),boat=new THREE.Group();
  frame.name='Barca de carga · '+port.site.label;
  frame.add(boat);boat.add(low);parent.add(frame);
  boat.scale.setScalar(plan.scale);
  let high:THREE.Group|undefined;
  const ropes=new ThreadMesh(14,'Amarras da barca auxiliar');
  frame.add(ropes.obj);
  const ends=[-1,1].map(side=>{
    const x=.28+step*Math.round((u+side*2.39-.28)/step);
    const pt=pierPoint(port,x,-PIER_WIDTH/2-.03);
    return {section:.764*side,pile:[pt.x,pierTop(port,x)+.523,pt.z] as Point3,rail:new THREE.Vector3(...hull(.764*side,1,1))};
  });
  const v=new THREE.Vector3();
  function update(t:number,d:number,live?:CargoMooring){
    frame.visible=d<(mobile?195:318);
    if(!frame.visible)return;
    const close=d<(mobile?46:68);
    if(close&&!high){high=boatGeometry(plan,mats,true,379+id-41);boat.add(high);}
    if(high)high.visible=close;
    low.visible=!close;
    const pose=live?.pose(id)??boatPose(plan,t,id,sample);
    boat.position.set(pose.x,pose.y,pose.z);
    boat.rotation.set(pose.roll,pose.yaw,pose.pitch,'YXZ');
    const state=live?.state(id)??'tied',line=live?.channel?.id===id?live.channel.tackle:null;
    const secured=state==='tied'||state==='landing'||line?.attached;
    ropes.obj.visible=d<126&&!!(secured||line&&line.hold>.01);
    if(!ropes.obj.visible)return;
    boat.updateMatrix();
    ropes.reset();
    for(const {pile,rail,section} of ends){
      const hold=secured?1:line?.spring===section?line.hold:0;
      if(hold<=.01)continue;
      const at:Point3=v.copy(rail).applyMatrix4(boat.matrix).toArray();
      let last=pile;
      for(let j=1;j<=7;j++){
        const u=j/7,next=along(pile,at,u*hold);
        next[1]-=(.62+1.15*(1-hold))*hold*u*(1-u);
        ropes.draw(last,next,.023);
        last=next;
      }
    }
    ropes.upload();
  }
  return {update,visible:()=>frame.visible,dispose:()=>{
    frame.traverse(node=>{if(node instanceof THREE.Mesh)node.geometry.dispose();});
    (ropes.obj.material as THREE.Material).dispose();
    frame.removeFromParent();
  }};
}
