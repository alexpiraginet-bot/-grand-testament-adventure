// Authored household dressing, not an archaeological inventory. All fittings follow the facade.
import * as THREE from 'three/webgpu';
import {hangPanel} from './fabric-source.ts';
import {nearbyCapacity} from './nearby-capacity.ts';
import type {PropSpec} from './physics/props.ts';
import type {Terrain} from './terrain.ts';
import {buildingPoint,distanceToSegment,insideObstacle,rng,type Building,type Segment,type Obstacle} from './world-layout.ts';

import {loom,porchCanopy} from './quarter-cloth.ts';
import {waterJar} from './village-furnishings.ts';
import type {HouseMaps} from './facade-materials.ts';
import {Faces,material,tint} from './village-geometry.ts';
import {renderedGroundHeight} from './village-house-placement.ts';

export function settlementDetails(t:Terrain,plans:Building[],routes:Segment[],buildingBoxes:Obstacle[],wallModel?:THREE.Mesh|null,maps?:HouseMaps){
 const group=new THREE.Group(),boxes:Obstacle[]=[],stoneWalls:Obstacle[]=[],r=rng(417),o=new THREE.Object3D();
 type Placement={x:number;y:number;z:number;rot:number;sx:number;sy:number;sz:number};
 const jarBoxes:Obstacle[]=[],looseJars:PropSpec[]=[];
 const jars:Placement[]=[],beams:Placement[]=[],shades:Placement[]=[],walls:Placement[]=[];
 const safe=(x:number,z:number,radius:number)=>t.heightAt(x,z)>.06&&routes.every(s=>distanceToSegment(x,z,s)>s.r+radius+.4)&&![...buildingBoxes,...boxes].some(b=>insideObstacle(x,z,b,radius));
 const put=(p:Building,lx:number,lz:number,y:number,sx:number,sy:number,sz:number):Placement=>({...buildingPoint(p,lx,lz),y,rot:p.rot,sx,sy,sz});
 for(let i=0;i<plans.length;i++){
  const p=plans[i],front=p.d/2;
  if(i%3!==1){
   const side=i%2?1:-1;
   for(let k=0;k<2+(i%2);k++){
    const at=buildingPoint(p,side*(p.w*.3+k*.34),front+.55+(k%2)*.48),scale=.65+r()*.6;
    if(!safe(at.x,at.z,.3*scale))continue;
    jars.push({...at,y:renderedGroundHeight(t,at.x,at.z),rot:p.rot+r(),sx:scale,sy:scale,sz:scale});
    boxes.push({...at,hx:.25*scale,hz:.25*scale,rot:0,bottom:renderedGroundHeight(t,at.x,at.z),top:renderedGroundHeight(t,at.x,at.z)+.7*scale});
    jarBoxes.push(boxes[boxes.length-1]);
   }
  }
  if(i%3===1)continue;
  const width=Math.min(3.7,p.w*.57),depth=1.35,postZ=front+depth,backZ=front-.15;
  const corners=[buildingPoint(p,-width/2,postZ),buildingPoint(p,width/2,postZ)];
  if(!corners.every(at=>safe(at.x,at.z,.22)))continue;
  const y=p.y+Math.min(2.35,p.h-.32),cy=y-.06;
  corners.forEach(at=>{
   const floor=renderedGroundHeight(t,at.x,at.z),height=y-floor;
   beams.push({...at,y:floor+height/2,rot:p.rot,sx:.10,sy:height,sz:.10});
   boxes.push({...at,hx:.09,hz:.09,rot:p.rot,bottom:floor,top:y+.1});
  });
  beams.push(put(p,0,postZ,y,width+.12,.12,.12));
  beams.push(put(p,0,backZ,y+.14,width+.12,.12,.12));
  for(const side of [-1,1])beams.push(put(p,side*width/2,(postZ+backZ)/2,y+.06,.10,.10,depth+.2));
  shades.push(put(p,0,(postZ+backZ)/2,cy+.13,width,1,depth+.15));
 }
 // Short low walls only in clear yard space; colliders use the actual scaled mesh bounds.
 if(wallModel){
  wallModel.geometry.computeBoundingBox();const bounds=wallModel.geometry.boundingBox!,size=bounds.getSize(new THREE.Vector3());
  for(let i=0;i<plans.length;i+=5){
   const radius=Math.hypot(size.x*.65,size.z*.8)/2;
   const p=plans[i],at=buildingPoint(p,p.w/2+radius+.7,p.d/2),rot=p.rot+Math.PI/2;
   if(!safe(at.x,at.z,radius+.15))continue;
   const y=renderedGroundHeight(t,at.x,at.z);walls.push({...at,y,rot,sx:.65,sy:.55,sz:.8});
   const wall={...at,rot,hx:size.x*.65/2,hz:size.z*.8/2,bottom:y+Math.min(0,bounds.min.y*.55),top:y+bounds.max.y*.55};
   boxes.push(wall);stoneWalls.push(wall);
  }
 }
 let lastX=Infinity,lastZ=Infinity,lastMobile:boolean|undefined;
 const cull:((p:{x:number;z:number},mobile:boolean)=>void)[]=[];
 function sync(p:{x:number;z:number},mobile:boolean){
  if(lastMobile===mobile&&(lastX-p.x)**2+(lastZ-p.z)**2<4)return;
  lastX=p.x;lastZ=p.z;lastMobile=mobile;
  for(const update of cull)update(p,mobile);
 }
 const batch=(geo:THREE.BufferGeometry,material:THREE.Material|THREE.Material[],list:Placement[],
  vary=false,proxy?:THREE.BufferGeometry)=>{
  if(!list.length)return;
  const reach=list===walls?115:list===jars?46:82;
  const threshold=list===jars?19:26;
  const make=(geometry:THREE.BufferGeometry,limit:number)=>{
   const mesh=new THREE.InstancedMesh(geometry,material,limit);
   mesh.castShadow=mesh.receiveShadow=true;
   mesh.visible=false;mesh.count=0;
   if(vary)mesh.setColorAt(0,new THREE.Color());
   group.add(mesh);
   return mesh;
  };
  // Use small spatial batches even for the mobile stock. If the player
  // concentrates more pots in one yard than the original layout allowed,
  // add a batch on demand instead of reallocating a live GPU attribute.
  const im=make(geo,proxy?nearbyCapacity(list,threshold+3):list.length);
  const awnings=list===shades?hangPanel(group,im,'porch'):null;
  const far=proxy?make(proxy,nearbyCapacity(list,reach)):null;
  const close=[im],distant=far?[far]:[];
  const meshes=far?[im,far]:[im];
  const matrices=new Float32Array(list.length*16),colors=vary?new Float32Array(list.length*3):null;
  list.forEach((p,i)=>{
   o.position.set(p.x,p.y,p.z);o.rotation.set(0,p.rot,0);o.scale.set(p.sx,p.sy,p.sz);o.updateMatrix();
   o.matrix.toArray(matrices,i*16);
   if(list===jars){
    const hy=.3835*p.sy;
    looseJars.push({id:'yard:'+i,kind:'jar',angle:p.rot,box:jarBoxes[i],
      center:{x:p.x,y:p.y+hy,z:p.z},half:{x:.271*p.sx,y:hy,z:.271*p.sz},
      paint:({position,rotation})=>{
        p.x=position.x;p.z=position.z;
        o.position.copy(position);o.quaternion.copy(rotation);o.scale.setScalar(p.sy);
        o.translateY(-hy);o.updateMatrix();o.matrix.toArray(matrices,i*16);
        lastX=Infinity;
      }});
   }
   if(colors)new THREE.Color().setHSL(.07+r()*.04,.12+r()*.14,.72+r()*.15).toArray(colors,i*3);
  });
  const detailed=new Uint8Array(list.length);
  cull.push((p,mobile)=>{
   const range=reach*(mobile ? .64 : 1),detail=threshold*(mobile ? .67 : 1);
   for(const mesh of meshes)mesh.count=0;
   let nearBatch=0,farBatch=0;
   for(let i=0;i<list.length;i++){
    const a=list[i],d2=(p.x-a.x)**2+(p.z-a.z)**2;
    if(d2>range*range){detailed[i]=0;continue;}
    // A transition band avoids swapping the model each time a player
    // turns back at a corner. Both tiers use the same matrix and dye.
    const fine=!far||d2<(detail+detailed[i]*3)**2;
    detailed[i]=Number(fine);
    const tier=fine?close:distant;
    let dst=tier[fine?nearBatch:farBatch];
    if(dst.count===dst.instanceMatrix.count){
      const slot=fine?++nearBatch:++farBatch;
      if(!tier[slot]){
        const extra=make(dst.geometry,Math.min(dst.instanceMatrix.count,list.length-slot*dst.instanceMatrix.count));
        tier.push(extra);meshes.push(extra);
      }
      dst=tier[slot];
    }
    const k=dst.count++;
    dst.instanceMatrix.array.set(matrices.subarray(i*16,i*16+16),k*16);
    if(dst.instanceColor&&colors)dst.instanceColor.array.set(colors.subarray(i*3,i*3+3),k*3);
   }
   awnings?.();
   for(const mesh of meshes){
    mesh.visible=mesh.count>0;
    if(!mesh.visible)continue;
    mesh.computeBoundingSphere();
    for(const a of [mesh.instanceMatrix,mesh.instanceColor]){
     if(!a)continue;
     a.clearUpdateRanges();a.addUpdateRange(0,mesh.count*a.itemSize);a.needsUpdate=true;
    }
   }
  });
 };
 const clay=material(maps?.earth,.31);clay.color.setRGB(.61,.648,.69);
 const proxy=new Faces(.75);
 proxy.lathe(0,0,0,[[.113,0,.56],[.237,.224],[.27,.422],[.231,.558],[.102,.66],
  [.123,.755],[.061,.746,.34],[.002,.692,.17]],tint(0xf3b889,2.45),10);
 proxy.lathe(0,0,0,[[.255,.51],[.24,.551]],tint(0x7c3920,1.96),10);
 batch(waterJar(),clay,jars,true,proxy.geometry());
 const wood=new THREE.MeshStandardMaterial({color:0xd6b38e,roughness:.92,...maps?.wood});
 batch(new THREE.BoxGeometry(1,1,1),wood,beams);
 batch(porchCanopy(),loom(true),shades,true,porchCanopy(true));
 if(wallModel)batch(wallModel.geometry,wallModel.material,walls);
 return {group,boxes,looseJars,stoneWalls,sync,counts:{courtyards:walls.length,jars:jars.length,awnings:shades.length}};
}
