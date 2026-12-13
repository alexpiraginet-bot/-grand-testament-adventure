import * as THREE from 'three/webgpu';
import {PortraitActor} from './portrait-actor.ts';
import type {Resident,StreetCrowd} from './residents.ts';
import {cargoGeometry,type Cargo,type CargoDetail} from './portage-art.ts';
import {MAX_WALKERS} from './simulation-settings.ts';
import {gripBasket} from './portage-grip.ts';

type Errand=Pick<Resident,'id'|'purpose'|'station'|'route'|'occupation'|'deck'|'partner'>;
type ActorEntry={actor:{root:THREE.Group};visible:boolean};

/** An errand lasts the whole walk, including short stops. This keeps the
 * same purchase in the resident's hands while waiting or nodding hello.
 * It has no connection to the hero's usable items or trade inventory. */
export function cargoFor(r:Errand):Cargo|null{
  if(r.station||r.partner!==null||r.deck||r.route.length<2)return null;
  if(r.purpose==='shopper')return r.occupation===3?'bread':r.occupation===0?'figs':null;
  if(r.purpose!=='traveller'&&r.purpose!=='neighbour')return null;
  if(r.occupation===1)return 'figs';
  if(r.occupation===5&&r.id%3!==0)return 'bread';
  return null;
}

class CargoBatch {
  readonly mesh:THREE.InstancedMesh;
  readonly pending=new Map<number,THREE.Matrix4>();
  private ids:number[]=[];
  private holes:number[]=[];
  constructor(kind:Cargo,level:CargoDetail,size:number,material:THREE.Material){
    this.mesh=new THREE.InstancedMesh(cargoGeometry(kind,level),material,size);
    this.mesh.name='portage-'+kind+'-'+level;
    this.mesh.castShadow=level<2;
    this.mesh.receiveShadow=true;
    this.mesh.count=0;this.mesh.visible=false;
  }
  sync(){
    const {ids,holes,pending,mesh}=this;
    // Keep previous matrices associated with the same walker for temporal
    // motion. A reorder of the crowd by distance must not shuffle the loads.
    holes.length=0;
    for(let i=0;i<ids.length;i++){
      const p=pending.get(ids[i]);
      if(p){mesh.setMatrixAt(i,p);pending.delete(ids[i]);}
      else holes.push(i);
    }
    for(const [id,m] of pending){
      const i=holes.pop()??ids.length;
      ids[i]=id;mesh.setMatrixAt(i,m);
    }
    pending.clear();
    for(const i of holes){
      if(i>=ids.length)break;
      while(holes[holes.length-1]===ids.length-1){
        holes.pop();ids.pop();
      }
      if(i>=ids.length)break;
      ids[i]=ids.pop()!;
      mesh.instanceMatrix.array.copyWithin(i*16,ids.length*16,ids.length*16+16);
    }
    mesh.count=ids.length;mesh.visible=!!ids.length;
    if(!mesh.visible)return;
    mesh.instanceMatrix.needsUpdate=true;
    mesh.computeBoundingSphere();
  }
}

/** Draw all the close baskets in at most two batches. The light preset
 * skips the woven geometry; every preset uses the same hand calibration. */
export class Portage {
  readonly root=new THREE.Group();
  private batches=new Map<number,CargoBatch>();
  private material=new THREE.MeshStandardMaterial({vertexColors:true,roughness:.91});
  private frames=new WeakMap<PortraitActor,THREE.Matrix4>();

  update(crowd:Pick<StreetCrowd,'near'|'tier'|'limit'>,active:ReadonlyMap<number,ActorEntry>){
    for(const r of crowd.near){
      const e=active.get(r.id);
      if(!e?.visible||!(e.actor instanceof PortraitActor))continue;
      const kind=cargoFor(r);
      if(!kind)continue;
      const actor=e.actor;
      let frame=this.frames.get(actor);
      if(!frame)this.frames.set(actor,frame=new THREE.Matrix4());
      if(!gripBasket(actor,frame))continue;
      const level=actor.lod===0&&crowd.tier!=='light'?0:actor.lod<3?1:2;
      const key=level+(kind==='figs'?3:0);
      let batch=this.batches.get(key);
      if(!batch){
        // A player may change the density while retaining the same batches.
        batch=new CargoBatch(kind,level,MAX_WALKERS,this.material);
        this.batches.set(key,batch);this.root.add(batch.mesh);
      }
      batch.pending.set(r.id,frame);
    }
    for(const batch of this.batches.values())batch.sync();
  }
  counts(){
    let loads=0,calls=0,triangles=0;
    for(const {mesh} of this.batches.values())if(mesh.visible){
      calls++;loads+=mesh.count;triangles+=mesh.count*mesh.geometry.index!.count/3;
    }
    return {loads,calls,triangles};
  }
  dispose(){
    for(const {mesh} of this.batches.values()){
      mesh.geometry.dispose();mesh.dispose();
    }
    this.batches.clear();this.material.dispose();
    this.root.clear().removeFromParent();
  }
}
