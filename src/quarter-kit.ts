import * as THREE from 'three/webgpu';
import type {Vec2} from './missions.ts';
import type {Frame} from './village-geometry.ts';
import type {Breeze} from './quarter-cloth.ts';

/** A handful of shared meshes for detail that is smaller than a window.
 * Static placements are grouped into metre cells. Rebuild compact instance
 * buffers on a one-metre walk, without scene graph nodes per stone or vine. */
type Mount=Frame&{tilt?:number;roll?:number};
export type Part={at:(a:Mount,color?:THREE.Color,sx?:number,sy?:number,sz?:number,tilt?:number,roll?:number)=>void};
type Batch={mesh:THREE.InstancedMesh; sync:(p:Vec2)=>void; wind?:Breeze};
type Entry=Frame & {tilt:number;roll:number;sx:number;sy:number;sz:number;r:number;g:number;b:number};
const floor=Math.floor;
const interval=16;
const hash=(x:number,z:number)=>x*65536+z;
const white=new THREE.Color(0xffffff);

export function districtKit(group:THREE.Group,mobile:boolean){
  const batches:Batch[]=[];
  const pose=new THREE.Object3D(),col=new THREE.Color();
  const stats={batches:0,placements:0,drawn:0,instances:0,triangles:0,truncated:0};
  function register(label:string,geometry:THREE.BufferGeometry,mat:THREE.Material,
    radius:number,limit:number,shadow=true,wind?:Breeze):Part{
    const mesh=new THREE.InstancedMesh(geometry,mat,limit);
    mesh.instanceMatrix.setUsage(THREE.DynamicDrawUsage);mesh.count=0;
    mesh.castShadow=shadow;mesh.receiveShadow=true;mesh.name=label;
    mesh.visible=false;
    mesh.setColorAt(0,white);
    mesh.instanceColor!.setUsage(THREE.DynamicDrawUsage);
    group.add(mesh);
    const reach=mobile?radius*.66:radius;
    const cells=new Map<number,Entry[]>();
    if(!geometry.boundingSphere)geometry.computeBoundingSphere();
    const batch:Batch={mesh,wind,sync(p){
      const xa=floor((p.x-reach)/interval),xb=floor((p.x+reach)/interval);
      const za=floor((p.z-reach)/interval),zb=floor((p.z+reach)/interval);
      let n=0;
      for(let ix=xa;ix<=xb;ix++)for(let iz=za;iz<=zb;iz++){
        const list=cells.get(hash(ix,iz));
        if(!list)continue;
        for(const a of list){
          const dx=p.x-a.x,dz=p.z-a.z;
          if(dx*dx+dz*dz>reach*reach)continue;
          if(n===limit){stats.truncated++;continue;}
          pose.position.set(a.x,a.y,a.z);
          pose.scale.set(a.sx,a.sy,a.sz);
          pose.rotation.set(a.tilt,a.rot,a.roll,'YXZ');
          pose.updateMatrix();
          mesh.setMatrixAt(n,pose.matrix);mesh.setColorAt(n,col.setRGB(a.r,a.g,a.b));n++;
        }
      }
      mesh.visible=n>0;mesh.count=n;
      if(!n)return;
      mesh.computeBoundingSphere();
      for(const a of [mesh.instanceMatrix,mesh.instanceColor!]){
        a.clearUpdateRanges();a.addUpdateRange(0,n*a.itemSize);a.needsUpdate=true;
      }
    }};
    batches.push(batch);stats.batches++;
    return {at(a,color=white,sx=1,sy=1,sz=1,tilt=a.tilt??0,roll=a.roll??0){
      const key=hash(floor(a.x/interval),floor(a.z/interval)),list=cells.get(key)??[];
      list.push({x:a.x,y:a.y,z:a.z,rot:a.rot,sx,sy,sz,tilt,roll,r:color.r,g:color.g,b:color.b});
      cells.set(key,list);stats.placements++;
    }};
  }
  let lastX=Infinity,lastZ=Infinity;
  function update(p:Vec2,t:number){
    const changed=(lastX-p.x)**2+(lastZ-p.z)**2>1.21;
    if(changed){stats.truncated=0;lastX=p.x;lastZ=p.z;}
    stats.drawn=stats.instances=stats.triangles=0;
    for(const b of batches){
      if(changed)b.sync(p);
      const mesh=b.mesh;
      if(!mesh.visible||!(mesh.material as THREE.Material).visible)continue;
      b.wind?.(t);
      stats.drawn++;stats.instances+=mesh.count;
      stats.triangles+=mesh.count*(mesh.geometry.index?.count??mesh.geometry.getAttribute('position').count)/3;
    }
    return changed;
  }
  return {register,update,stats};
}
export type QuarterKit=ReturnType<typeof districtKit>;
