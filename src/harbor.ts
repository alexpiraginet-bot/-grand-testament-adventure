import * as THREE from 'three/webgpu';
import {textiles} from './fabric-source.ts';
import {lakeSampler} from './lake-surface.ts';
import {fishingCrew} from './harbor-ride-crew.ts';
import {firstPierBridges} from './first-pier-bridges.ts';
import {harborRide} from './harbor-ride.ts';
import {fishingNet} from './harbor-fishing.ts';
import {strand} from './harbor-strand.ts';
import {shoreFooting} from './shore-footing.ts';
import type {Terrain} from './terrain.ts';
import type {HouseMaps} from './facade-materials.ts';
import type {Vec2} from './missions.ts';
import {createFisherBasket} from './fisher-basket.ts';
import {createCreelCarrier} from './creel-carrier.ts';
import {BOATS,fleet,SKIFF} from './harbor-fleet.ts';
import {harborMaterials} from './harbor-mesh.ts';
import {FISHING_SPOT,harborLayout,pierMeshes} from './harbor-pier.ts';

/** Reduce excess ground albedo showing through atmospheric fog. Colour
 * only: preserve all distant heights as well as the near-zone DEM. */
export function balanceHorizon(far:THREE.Mesh){
  const mat=far.material;
  if(Array.isArray(mat)||!(mat instanceof THREE.MeshStandardMaterial)||far.userData.harborHaze)return;
  const {position,color}=far.geometry.attributes;
  if(!position||!color)return;
  // At 10–15 km the default white linear fog eliminates every contour.
  // Mix a cooler aerial tint into the albedo, still lit by the active sun.
  const tone=new THREE.Color(),air=new THREE.Color(0x658398);
  for(let i=0;i<position.count;i++){
    const distance=Math.hypot(position.getX(i),position.getZ(i));
    const haze=THREE.MathUtils.smoothstep(distance,700,14900);
    tone.fromBufferAttribute(color,i).lerp(air,.16+.72*haze);
    color.setXYZ(i,tone.r,tone.g,tone.b);
  }
  color.needsUpdate=true;mat.fog=false;mat.color.setHex(0xbdd0dc);
  far.userData.harborHaze=true;
}

export function setupHarbor(scene:THREE.Scene,terrain:Terrain,houseMaps:HouseMaps,mobile=false,far?:THREE.Mesh){
  if(far)balanceHorizon(far);
  const group=new THREE.Group(),mats=harborMaterials(houseMaps,mobile);
  textiles(group); // The high-detail sails join this catalogue on demand.
  const layout=harborLayout(terrain),sample=lakeSampler(terrain,mobile);
  const footing=shoreFooting();
  const piers=pierMeshes(group,terrain,layout,mats,mobile,sample,footing.add);
  const shore=strand(group,terrain,layout,mats,mobile,footing.add);
  const sail=fleet(group,mats,mobile,sample),net=fishingNet(group,mobile,sample);
  const ride=harborRide(group,mats,mobile,sample,terrain,layout.solids),crew=fishingCrew(group,mobile,sample,ride.moved);
  const bridges=firstPierBridges(group,mats,ride.access,piers.openings);
  const basket=createFisherBasket(group,mats,mobile,sample);
  const carrier=createCreelCarrier(group,basket,sample,id=>id===SKIFF?ride.pose:ride.moved(id));
  const diagnostics={get ride(){return ride.snapshot();},get crew(){return crew.snapshot();},boats:BOATS.length,piers:layout.piers.length,visible:0,near:0,fishingSpot:FISHING_SPOT,get fishing(){return net.act.snapshot();}};
  group.name='Porto de Cafarnaum';scene.add(group);
  return {
    gear:piers.gear,walkSolids:layout.walkSolids,footing:footing.height,steep:footing.steep,
    piers:layout.piers,barriers:layout.barriers,lamps:piers.lamps,baskets:layout.baskets,
    obstacles:layout.obstacles,solids:layout.solids,diagnostics,ride,crew,basket,carrier,useCrew:crew.attach,
    targets:(p:Vec2)=>net.act.targets(p),use:(p:Vec2)=>net.act.use(p),fishingSpot:FISHING_SPOT,
    get gesture(){return ride.gesture??net.act.gesture;},
    blocked:layout.blocked,deckHeight:layout.deckHeight,ray:layout.ray,
    update:(t:number,p:Vec2)=>{
      const light=scene.environmentIntensity;
      ride.update(t,p,light);piers.update(p,t,light,!ride.secured,ride.mooring);bridges(p);shore(p);net.animate(t,p);
      Object.assign(diagnostics,sail(t,p,light,ride.pose,ride.moved));crew.update(t,p);
    },
  };
}
