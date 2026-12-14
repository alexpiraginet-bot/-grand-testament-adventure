import * as THREE from 'three/webgpu';
import {regionalBoatId} from './regional-boat.ts';
import {crankPose,fishingBerth,type CargoMooring} from './lake-quay-rig.ts';
import {quayScene,quayMaterials} from './lake-quay-scene.ts';
import type {PortraitLibrary} from './portrait-geometry.ts';
import type {HouseMaps} from './facade-materials.ts';
import type {HarborMaterials} from './harbor-mesh.ts';
import type {WaveSample} from './lake-surface.ts';
import type {Vec2} from './missions.ts';
import type {Target} from './interactions.ts';
import {mooring,type LakeField,type Port,type ShoreBlocker} from './lake-voyage-ports.ts';
import {intersects,quayLayout,quaySight,surface,type Lane,type Quay} from './lake-quay-layout.ts';

export type QuayOptions={
  maps?:HouseMaps;
  lanes?:readonly Lane[];
  residents?:{portraits:Pick<PortraitLibrary,'models'>};
  signal?:AbortSignal;
};
type Eye=Vec2&{y:number};
const cargo=['figos','pescado salgado','tecidos','pescado'];
const range=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);

/** A hand-operated windlass. Acceleration and braking are bounded and
 * the hanging load swings in response to a short sideways pull on the line. */
export function windlass(){
  let position=0,speed=0,raised=false,angle=0,rate=0;
  const top=1.51;
  const moving=()=>Math.abs((raised?top:0)-position)>.0001;
  function reverse(){
    if(moving())return false;
    raised=!raised;return true;
  }
  function advance(dt:number){
    if(!Number.isFinite(dt)||dt<=0)return;
    const n=Math.ceil(Math.min(.5,dt)*120),h=Math.min(.5,dt)/n;
    for(let i=0;i<n;i++){
      const error=(raised?top:0)-position;
      const target=Math.sign(error)*Math.min(.71,Math.sqrt(2*1.21*Math.abs(error)));
      const accel=THREE.MathUtils.clamp((target-speed)/h,-1.34,1.34);
      speed+=accel*h;
      let dy=speed*h;
      if(Math.abs(dy)>=Math.abs(error)){dy=error;speed=0;}
      position+=dy;
      const length=2.28-position;
      rate+=(-9.81*Math.sin(angle)/length-.22*accel/length-(1.55-2*speed/length)*rate)*h;
      angle+=rate*h;
    }
  }
  return {advance,reverse,moving,get raised(){return raised;},get lift(){return position;},
    get tilt(){return angle;},get rotation(){return position/.105;}};
}
export type Windlass=ReturnType<typeof windlass>;

export function quayYards(group:THREE.Group,mats:HarborMaterials,mobile:boolean,sample:WaveSample,
  field:LakeField,ports:readonly Port[],blocked:ShoreBlocker,options:QuayOptions){
  type Operator={pos:Vec2;heading:number};
  let hand:{q:Quay;lift:Windlass;player:Operator}|undefined;
  const materials=quayMaterials(mats,mobile,options.maps);
  const yards=ports.map(port=>({
    scene:undefined as ReturnType<typeof quayScene>|undefined,
    boat:undefined as ReturnType<typeof fishingBerth>|undefined,idNumber:regionalBoatId(port),berth:mooring(port),
    q:quayLayout(field,port,options.lanes??[],blocked),lift:windlass(),id:'ride:hoist-'+port.site.id,
  }));
  function dispose(){
    for(const yard of yards){yard.boat?.dispose();yard.scene?.dispose();}
    yards.length=0;hand=undefined;
    materials.dispose();
  }
  if(options.signal?.aborted)dispose();
  else options.signal?.addEventListener('abort',dispose,{once:true});
  let lastTime=0;
  function nearby(q:Quay,p:Vec2){
    return q.pieces[0]?.kind==='hoist'&&range(q.anchor,p)<=.91&&!intersects(q,p.x,p.z,.28);
  }
  function targets(p:Vec2):Target[]{
    for(const {q,id,lift} of yards){
      if(!nearby(q,p)||lift.moving())continue;
      return [{id,label:(lift.raised?'Baixar ':'Içar ')+cargo[q.index],kind:'act',anchor:{...q.anchor},
        height:surface(field,q.anchor.x,q.anchor.z),available:true}];
    }
    return [];
  }
  function use(id:string,player:Operator,carrying:boolean,leading:boolean){
    const yard=yards.find(y=>y.id===id);
    if(!yard||!nearby(yard.q,player.pos))return 'Aproxime-se do guincho.';
    if(carrying||leading)return 'Libere as mãos para girar o guincho.';
    if(!yard.lift.reverse())return 'Aguarde a parada do guincho.';
    hand={q:yard.q,lift:yard.lift,player};
    return yard.lift.raised?'A carga sobe pela roldana.':'Baixando a carga até o estrado.';
  }
  function update(t:number,p:Vec2,live?:CargoMooring){
    const dt=Math.min(.5,Math.max(0,t-lastTime));lastTime=t;
    if(hand&&(!hand.lift.moving()||!nearby(hand.q,p)))hand=undefined;
    for(const yard of yards){
      const {q,lift}=yard,d=range(q,p);
      // A borrowed boat can be kilometres from home. Give the one original
      // hull its own lifetime and LOD, independently of the shore buildings.
      const afloat=live&&live.state(yard.idNumber)!=='tied';
      const vesselDistance=afloat?range(live.pose(yard.idNumber),p):range(yard.berth,p);
      if(vesselDistance<(mobile?195:318)){
        yard.boat??=fishingBerth(group,q,mats,mobile,sample);
        yard.boat.update(t,vesselDistance,live);
      }else if(yard.boat){
        if(vesselDistance>(mobile?244:390)){yard.boat.dispose();yard.boat=undefined;}
        else yard.boat.update(t,vesselDistance,live);
      }
      if(d<84||lift.moving())lift.advance(dt);
      if(d>(mobile?349:592)){
        if(yard.scene){yard.scene.dispose();yard.scene=undefined;}
        continue;
      }
      yard.scene??=quayScene(group,q,lift,mats,materials.skin,mobile,options);
      yard.scene.update(t,p,d);
    }
  }
  return {targets,use,update,
    gesture:()=>hand&&crankPose(hand.q,hand.lift,hand.player),
    blocked:(x:number,z:number)=>yards.some(y=>intersects(y.q,x,z,.30)||!!y.scene?.blocks(x,z)),
    solid:(x:number,y:number,z:number,r=.16)=>yards.some(o=>intersects(o.q,x,z,r,y)),
    ray:(a:Eye,b:Eye,r=.16)=>yards.reduce((t,y)=>Math.min(t,quaySight(y.q,a,b,r)),1),
    snapshot:()=>yards.map(({q,lift,scene,boat,idNumber})=>({vessel:idNumber,boatVisible:boat?.visible()??false,...scene?.snapshot()??{lod:0,crew:0},port:q.port.site.id,anchor:q.anchor,lift:lift.lift,
      tilt:lift.tilt,moving:lift.moving(),pieces:q.pieces.length})),
  };
}
