// A small set of shared forms instead of an Object3D per pot, post or towel.
// Each plan owns one distance choice for the entire assembly, so the cloth
// and its supporting frame always change tier together.
import * as THREE from 'three/webgpu';
import {nearbyCapacity} from './nearby-capacity.ts';
import type {Dwelling} from './dwelling-plan.ts';
import type {HouseMaps} from './facade-materials.ts';
import type {Vec2} from './missions.ts';
import {loom} from './quarter-cloth.ts';
import {bufferBytes} from './quarter-lod.ts';
import {material,tint} from './village-geometry.ts';
import {roofLayout,type RoofUse} from './roof-life-layout.ts';
import {buildRoofArt} from './roof-life-art.ts';

const radius:Record<RoofUse,number>={reeds:524,linen:524,line:276,jars:118,mat:108};

export function roofLife(homes:readonly Dwelling[],maps:HouseMaps,mobile:boolean){
  const group=new THREE.Group();
  group.name='Terraços da Galileia';
  const plan=roofLayout(homes);
  const materials={
    wood:material(maps.wood,.54),reed:material(maps.reed,.64),linen:loom(mobile),
    clay:material(maps.earth,.38),
    distance:new THREE.MeshStandardMaterial({vertexColors:true,side:THREE.DoubleSide,roughness:1,metalness:0}),
  };
  materials.reed.side=THREE.DoubleSide;
  const near=mobile?26:43,leave=mobile?30:49;
  const reach=(kind:RoofUse)=>radius[kind]*(mobile?.518:1);
  const batches=buildRoofArt(mobile).flatMap(part=>{
    const {geometry,layer,uses,far,wind}=part;
    // The near tier can retain an item up to the exit threshold.
    const n=nearbyCapacity(plan.filter(p=>uses.includes(p.kind)),far?Math.max(...uses.map(reach)):leave);
    if(!n){geometry.dispose();return [];}
    const mesh=new THREE.InstancedMesh(geometry,materials[layer],n);
    mesh.setColorAt(0,new THREE.Color(1,1,1));
    mesh.name=part.title;mesh.castShadow=!far;mesh.receiveShadow=true;
    mesh.count=0;mesh.visible=false;group.add(mesh);
    return [{mesh,uses,far,wind,triangles:geometry.index!.count/3}];
  });
  const pose=new THREE.Object3D();
  const entries=plan.map(p=>{
    pose.position.set(p.x,p.y,p.z);pose.rotation.set(0,p.rot,0);
    pose.scale.set(p.sx,p.sy,p.sz);pose.updateMatrix();
    const list=batches.filter(b=>b.uses.includes(p.kind));
    return {x:p.x,z:p.z,reach:reach(p.kind)**2,
      near:list.filter(b=>!b.far),far:list.filter(b=>b.far),
      matrix:pose.matrix.clone(),color:tint(p.dye,p.gain),natural:tint(0xffecce,p.gain),close:false};
  });
  const stats={
    homes:new Set(plan.map(a=>a.home)).size,shelters:plan.filter(a=>a.kind==='reeds'||a.kind==='linen').length,
    lines:plan.filter(a=>a.kind==='line').length,jarGroups:plan.filter(a=>a.kind==='jars').length,
    mats:plan.filter(a=>a.kind==='mat').length,placements:plan.length,
    batches:batches.length,bufferBytes:bufferBytes(group),drawn:0,instances:0,triangles:0,near:0,far:0,updates:0,
  };
  let lastX=Infinity,lastZ=Infinity,disposed=false;
  function select(p:Vec2){
    lastX=p.x;lastZ=p.z;
    stats.drawn=stats.instances=stats.triangles=stats.near=stats.far=0;
    for(const b of batches)b.mesh.count=0;
    for(const e of entries){
      const d=(p.x-e.x)**2+(p.z-e.z)**2;
      e.close=d<(e.close?leave:near)**2;
      if(d>=e.reach)continue;
      if(e.close)stats.near++;else stats.far++;
      for(const {mesh} of e.close?e.near:e.far){
        mesh.setMatrixAt(mesh.count,e.matrix);
        mesh.setColorAt(mesh.count,mesh.material===materials.wood?e.natural:e.color);
        mesh.count++;
      }
    }
    for(const {mesh,triangles} of batches){
      mesh.visible=mesh.count>0;
      if(!mesh.visible)continue;
      mesh.computeBoundingSphere();
      stats.drawn++;stats.instances+=mesh.count;stats.triangles+=mesh.count*triangles;
      for(const a of [mesh.instanceMatrix,mesh.instanceColor!]){
        a.clearUpdateRanges();a.addUpdateRange(0,mesh.count*a.itemSize);a.needsUpdate=true;
      }
    }
    stats.updates++;
  }
  function update(p:Vec2,time:number){
    if(disposed||!Number.isFinite(p.x+p.z+time))return;
    if((p.x-lastX)**2+(p.z-lastZ)**2>1.6**2)select(p);
    for(const b of batches)if(b.mesh.visible)b.wind?.(time);
  }
  function dispose(){
    if(disposed)return;
    disposed=true;group.removeFromParent();
    for(const {mesh} of batches){mesh.geometry.dispose();mesh.dispose();}
    // The PBR maps also feed the houses. Only the small generated weave
    // texture belongs to the terrace kit.
    materials.linen.map?.dispose();
    for(const m of Object.values(materials))m.dispose();
    group.clear();entries.length=0;batches.length=0;
  }
  return {group,stats,update,dispose};
}
