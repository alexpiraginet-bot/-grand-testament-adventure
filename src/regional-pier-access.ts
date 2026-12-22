import {Euler,Vector3} from 'three/webgpu';
import type {boatPose} from './harbor-fleet.ts';
import {FREE_STATION} from './free-boat-rig.ts';
import {PIER_END,PIER_WIDTH,mooring,pierCoords,pierPoint,pierTop,type Port} from './lake-voyage-ports.ts';
import {regionalBoatId,type RegionalBoat} from './regional-boat.ts';
import type {PierOpening} from './first-pier-gates.ts';
import type {Vec2} from './missions.ts';

type Pose=ReturnType<typeof boatPose>;
const offset=1.45;
const foot=(p:Port)=>mooring(p).u-offset;
export function regionalPierSpot(port:Port){
  const u=foot(port);
  return {...pierPoint(port,u,-.42),y:pierTop(port,u)};
}
export function nearRegionalPier(port:Port,p:Vec2){
  const {u,v}=pierCoords(port,p.x,p.z);
  return Math.abs(u-foot(port))<.85&&v>-.60&&v<.32;
}
// Same pitch and post numbers as the remote jetty mesh. The opposite
// side and the last nine metres stay dedicated to the visiting skiff.
export function regionalPierOpening(port:Port):PierOpening<RegionalBoat>{
  const length=port.length+PIER_END,step=(length-.42)/Math.round(length/3.36);
  const index=Math.floor((foot(port)-.28)/step);
  const knot=(i:number):[number,number,number]=>{
    const u=.28+step*i,p=pierPoint(port,u,-PIER_WIDTH/2-.03);
    return [p.x,pierTop(port,u)+.61,p.z];
  };
  return {id:regionalBoatId(port),a:knot(index),b:knot(index+1),down:.57};
}
export function regionalGap(port:Port,side:number,from:number,to:number){
  const u=foot(port);
  return side<0&&from<u&&to>u;
}

// Three fixed supports on the timber deck. The hinge, raised tread over
// the stored oars and steps down to the duckboards follow the entire hull.
export function regionalPierSteps(port:Port,pose:Pose){
  const {scale}=mooring(port),u=foot(port);
  const rot=new Euler(pose.roll,pose.yaw,pose.pitch,'YXZ');
  const local=(x:number,y:number,z:number)=>new Vector3(x,y,z).multiplyScalar(scale).applyEuler(rot).add(pose);
  const dock=(v:number,h:number)=>{
    const p=pierPoint(port,u,v);
    return new Vector3(p.x,pierTop(port,u)+h,p.z);
  };
  return [
    dock(-.42,0),dock(-.7,.058),dock(-.985,.122),
    local(-.526,.865,1.07),local(-.602,.719,.35),local(-.656,.436,.129),
    local(-.635,.176,-.112),
    local(FREE_STATION.x,FREE_STATION.y,FREE_STATION.z),
  ];
}
