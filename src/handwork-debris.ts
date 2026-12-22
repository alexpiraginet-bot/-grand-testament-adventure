import * as THREE from 'three/webgpu';
import type {Vec2} from './missions.ts';
import {fractureKit,type ClayKind,type ShardShape} from './handwork-clay.ts';
import {CLEANUP,MAX_BREAKS,type Breakage} from './handwork-fracture.ts';
import {tint} from './village-geometry.ts';

type Shadow=(x:number,y:number,z:number,width:number,nx?:number,nz?:number)=>void;
type Skin={p:Float32Array;n:Float32Array;uv:Float32Array;c:Float32Array};
const baked=new WeakMap<ShardShape,Skin>();
const lining=tint(0xf3cc92),rim=tint(0x692e21),body=tint(0xc27546,1.17);
const cut=tint(0xf2b177,.98),inside=tint(0x965134);

/** The generated pieces share the vessel material and UV pattern. The
 * exposed cross sections get an unpainted, light terracotta edge. */
function bake(shape:ShardShape,kind:ClayKind){
  const old=baked.get(shape);
  if(old)return old;
  const count=shape.triangles.length*3;
  const p=new Float32Array(count*3),n=new Float32Array(count*3);
  const uv=new Float32Array(count*2),c=new Float32Array(count*3);
  const normal=new THREE.Vector3(),ab=new THREE.Vector3(),ac=new THREE.Vector3(),origin=new THREE.Vector3();
  let i=0;
  for(const [a,b,d,side] of shape.triangles){
    origin.fromArray(a);
    ab.fromArray(b).sub(origin);ac.fromArray(d).sub(origin);
    normal.crossVectors(ab,ac).normalize();
    for(const [x,y,z,u,v] of [a,b,d]){
      p[i*3]=x;p[i*3+1]=y;p[i*3+2]=z;
      normal.toArray(n,i*3);
      uv[i*2]=u;uv[i*2+1]=side==='edge'?.05:v;
      const color=side==='edge'?cut:v>.862?rim:side==='outside'?body:kind==='jar'?inside:lining;
      color.toArray(c,i*3);
      i++;
    }
  }
  const skin={p,n,uv,c};
  baked.set(shape,skin);return skin;
}

/** A single bounded dynamic draw, allocated only if a vessel fractures.
 * Static shards stop uploading vertices as soon as they come to rest. */
export function brokenPottery(material:THREE.Material,tones:readonly number[],mobile:boolean){
  const geometry=new THREE.BufferGeometry();
  const capacity=(kind:ClayKind)=>fractureKit(kind).reduce((n,s)=>n+s.triangles.length*3,0);
  const limit=MAX_BREAKS*Math.max(capacity('jar'),capacity('bowl'));
  const buffer=(name:string,size:number)=>{
    const array=new Float32Array(limit*size);
    geometry.setAttribute(name,new THREE.BufferAttribute(array,size).setUsage(THREE.DynamicDrawUsage));
    return array;
  };
  const p=buffer('position',3),n=buffer('normal',3),c=buffer('color',3),uv=buffer('uv',2);
  const mesh=new THREE.Mesh(geometry,material);
  mesh.name='Cacos de terracota';
  mesh.visible=mesh.frustumCulled=false;
  mesh.castShadow=!mobile;mesh.receiveShadow=true;
  const m=new THREE.Matrix4(),rotation=new THREE.Matrix4(),euler=new THREE.Euler(),col=new THREE.Color();
  let cached:Breakage[]=[];
  function draw(all:readonly Breakage[],viewer:Vec2,maxDistance:number,shadow:Shadow){
    const visible=all.filter(v=>(v.x-viewer.x)**2+(v.z-viewer.z)**2<=maxDistance);
    mesh.visible=visible.length>0;
    if(!mesh.visible)return;
    const stable=visible.every(b=>b.rest&&b.time<CLEANUP-1);
    const skip=stable&&cached.length===visible.length&&visible.every((b,i)=>b===cached[i]);
    let cursor=0;
    for(const b of visible){
      col.setHex(tones[b.id%tones.length]);
      const t=Math.min(1,CLEANUP-b.time),fade=t*t*(3-2*t);
      for(const v of b.parts){
        if(v.sleep)shadow(v.x,v.floor,v.z,v.shape.radius*3.1*fade,v.normalX,v.normalZ);
        if(skip)continue;
        const skin=bake(v.shape,b.kind);
        const y=v.floor+(v.y-v.floor)*fade;
        m.makeRotationFromEuler(euler.set(v.normalX,0,v.normalZ,'XZY'));
        m.multiply(rotation.makeRotationFromEuler(euler.set(v.tilt,v.yaw,0,'YXZ')));
        const r=m.elements;
        uv.set(skin.uv,cursor*2);
        for(let j=0;j<skin.p.length;j+=3){
          const k=3*cursor++,x=skin.p[j]*fade,h=skin.p[j+1]*fade,z=skin.p[j+2]*fade;
          p[k]=v.x+x*r[0]+h*r[4]+z*r[8];
          p[k+1]=y+x*r[1]+h*r[5]+z*r[9];
          p[k+2]=v.z+x*r[2]+h*r[6]+z*r[10];
          const nx=skin.n[j],ny=skin.n[j+1],nz=skin.n[j+2];
          n[k]=nx*r[0]+ny*r[4]+nz*r[8];
          n[k+1]=nx*r[1]+ny*r[5]+nz*r[9];
          n[k+2]=nx*r[2]+ny*r[6]+nz*r[10];
          c[k]=col.r*skin.c[j];c[k+1]=col.g*skin.c[j+1];c[k+2]=col.b*skin.c[j+2];
        }
      }
    }
    if(skip)return;
    geometry.setDrawRange(0,cursor);
    for(const name of ['position','normal','color','uv']){
      const a=geometry.getAttribute(name) as THREE.BufferAttribute;
      a.clearUpdateRanges();a.addUpdateRange(0,cursor*a.itemSize);a.needsUpdate=true;
    }
    cached=stable?visible:[];
  }
  return {mesh,draw};
}
