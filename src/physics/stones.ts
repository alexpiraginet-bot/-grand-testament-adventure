import * as THREE from 'three/webgpu';
import {pebble} from '../shore-skipping.ts';
import type {PropPool} from './props.ts';
import type {VillagePhysics} from '../village-physics.ts';
import type {Pier} from '../harbor-pier.ts';
import {yaw} from './props.ts';

/** Stable placements on the measured beach and by each landing. Reuse the
 * shore pastime's basalt geometry. Each stone has a single finite lifetime. */
export function placeStones(pool:PropPool,scene:THREE.Scene,land:VillagePhysics,piers:readonly Pier[]){
  const sites:{x:number;y:number;z:number}[]=[];
  for(const x of [-88,-73,-53,-45,-32,-21,-15,-9,6,13,19,32,38,49,56,66,72,89]){
    let z=324;
    while(z<353&&land.ground(x,z)>.065)z+=.25;
    for(const [dx,dz] of [[.09,.08],[-.21,-.11],[.35,-.38]]){
      const y=land.ground(x+dx,z+dz);
      if(y>.029&&!land.blocked(x+dx,z+dz,.18))sites.push({x:x+dx,y,z:z+dz});
    }
  }
  for(const p of piers)for(const side of [-1,1]){
    sites.push({x:p.x+.62*side,z:p.z+p.length-1.75,y:p.top});
  }
  const a=pebble(),mesh=new THREE.InstancedMesh(a.geometry,a.material,sites.length);
  mesh.name='Seixos da margem';mesh.castShadow=mesh.receiveShadow=true;
  mesh.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
  scene.add(mesh);
  const o=new THREE.Object3D(),color=new THREE.Color();
  sites.forEach((at,i)=>{
    const angle=i*2.1,k=1.65+.27*Math.sin(i*12);
    const center={...at,y:at.y+.016*k};
    mesh.setColorAt(i,color.setHSL(.075,.11,.37+.25*(i%3)));
    const p=pool.add({id:'shore:'+i,kind:'stone',center,angle,half:{x:.048*k,y:.015*k,z:.038*k},
      paint:({position,rotation})=>{
        o.position.copy(position);o.quaternion.copy(rotation);o.scale.setScalar(k);
        o.updateMatrix();mesh.setMatrixAt(i,o.matrix);
        mesh.boundingSphere=null;mesh.instanceMatrix.needsUpdate=true;
      }});
    p.paint!({position:center,rotation:yaw(angle)});
  });
  return ()=>{mesh.removeFromParent();mesh.dispose();mesh.geometry.dispose();mesh.material.dispose();};
}
