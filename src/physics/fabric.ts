import {Color,Mesh,MeshStandardMaterial,InstancedMesh,Matrix4,type Object3D} from 'three/webgpu';
import {clothGroups,type Panel} from '../fabric-source.ts';
import {lakeWind} from '../lake-wind.ts';
import {FabricMotion} from './fabric-motion.ts';
import type {Point} from './props.ts';

const pose=new Matrix4(),dye=new Color();
const visible=(mesh:Object3D)=>{
  for(let p:Object3D|null=mesh;p;p=p.parent)if(!p.visible)return false;
  return true;
};

/** Extract a bounded number of instances just after a layout rebuild.
 * Keep far cloth dyed and instanced. Reuse geometry, material and spring
 * state for the same near placements across reordering and culling. */
class CloseBatch {
  revision=-1;
  private spare:FabricMotion[]=[];
  private used=new Map<string,FabricMotion>();
  private panel:Panel;
  private small:boolean;
  constructor(panel:Panel,small:boolean){this.panel=panel;this.small=small;}
  private make(){
    const {mesh}=this.panel;
    const m=new Mesh(mesh.geometry.clone(),(mesh.material as MeshStandardMaterial).clone());
    m.name=mesh.name+' · perto';
    m.castShadow=mesh.castShadow;m.receiveShadow=mesh.receiveShadow;
    mesh.parent!.add(m);
    return new FabricMotion(this.panel,m,this.small);
  }
  split(hero:Point,range:number){
    const {panel}=this,m=panel.mesh as InstancedMesh;
    if(this.revision===panel.revision)return;
    this.revision=panel.revision;
    const near=new Map<string,number>(),limit=this.small?2:4;
    // The render batch has just been filled by the original culler.
    const rows=m.instanceMatrix.array;
    for(let i=0;i<m.count;i++){
      const j=i*16,x=rows[j+12],z=rows[j+14];
      if(near.size>=limit||(x-hero.x)**2+(z-hero.z)**2>range*range)continue;
      if(panel.kind==='line'&&Math.hypot(rows[j],rows[j+1],rows[j+2])<.68)continue;
      near.set(x+'/'+rows[j+13]+'/'+z,i);
    }
    for(const [key,v] of this.used)if(!near.has(key)){
      this.used.delete(key);v.reset();v.mesh.visible=false;this.spare.push(v);
    }
    if(!near.size)return;
    const omit=new Set<number>();
    for(const [key,i] of near){
      let v=this.used.get(key);
      if(!v){v=this.spare.pop()??this.make();this.used.set(key,v);}
      const copy=v.mesh;
      m.getMatrixAt(i,pose);pose.decompose(copy.position,copy.quaternion,copy.scale);
      const paint=copy.material as MeshStandardMaterial;
      paint.color.copy((m.material as MeshStandardMaterial).color);
      if(m.instanceColor){m.getColorAt(i,dye);paint.color.multiply(dye);}
      copy.visible=true;omit.add(i);
    }
    let n=0;
    for(let i=0;i<m.count;i++)if(!omit.has(i)){
      if(i!==n){
        rows.copyWithin(16*n,16*i,16*i+16);
        m.instanceColor?.array.copyWithin(3*n,3*i,3*i+3);
      }
      n++;
    }
    m.count=n;m.visible=n>0;
    m.instanceMatrix.needsUpdate=true;
    if(m.instanceColor)m.instanceColor.needsUpdate=true;
  }
  collect(out:FabricMotion[]){
    for(const item of this.used.values())if(visible(item.mesh))out.push(item);
  }
  dispose(){
    for(const v of [...this.used.values(),...this.spare]){
      v.mesh.removeFromParent();v.mesh.geometry.dispose();(v.mesh.material as MeshStandardMaterial).dispose();
    }
  }
}

export class FabricField {
  private groups:Panel[][]=[];
  private batches=new Map<Panel,CloseBatch>();
  private singles=new Map<Panel,FabricMotion>();
  private list:FabricMotion[]=[];
  private small:boolean;
  private active=new Set<FabricMotion>();
  private last?:string;
  private touches=0;
  constructor(small=false){this.small=small;}
  attach(scene:Object3D){this.groups=clothGroups(scene);}
  dispose(){
    for(const batch of this.batches.values())batch.dispose();
    for(const v of this.singles.values())v.reset();
    this.groups=[];this.singles.clear();this.batches.clear();this.active.clear();this.list.length=0;
  }
  update(hero:Point,time:number,ticks:number){
    if(!ticks||!Number.isFinite(time)||!this.groups.length)return;
    const limit=this.small?6:12,range=this.small?7:10;
    const wind=lakeWind(time);
    const pool=this.list;pool.length=0;
    for(const source of this.groups)for(const panel of source){
      const {mesh}=panel;
      if(mesh instanceof InstancedMesh){
        let batch=this.batches.get(panel);
        if(!batch)this.batches.set(panel,batch=new CloseBatch(panel,this.small));
        batch.split(hero,range+.9);
        batch.collect(pool);
      }else if(visible(mesh)){
        let v=this.singles.get(panel);
        if(!v)this.singles.set(panel,v=new FabricMotion(panel,mesh,this.small));
        pool.push(v);
      }
    }
    for(const v of pool)v.locate(hero);
    pool.sort((a,b)=>a.distance-b.distance);
    const next=new Set<FabricMotion>();
    for(const v of pool){
      if(next.size>=limit||v.distance>range)break;
      const previous=v.touching;
      v.advance(hero,time,ticks,wind,Math.min(1,(range-v.distance)*.66));
      if(v.touching>0&&!previous){this.touches++;this.last=v.panel.kind;}
      next.add(v);
    }
    for(const v of this.active)if(!next.has(v))v.reset();
    this.active=next;
  }
  diagnostics(){
    return {active:this.active.size,touches:this.touches,last:this.last,
      panels:Array.from(this.active,v=>({kind:v.panel.kind,distance:v.distance,peak:v.grid.peak,contact:v.touching}))};
  }
}
