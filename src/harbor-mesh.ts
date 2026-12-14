// Original geometry in metres. One indexed surface per material and boat,
// instead of a draw call per plank, spar, rope, piece of ballast or pebble.
import * as THREE from 'three/webgpu';
import type {HouseMaps} from './facade-materials.ts';
import {rng} from './world-layout.ts';

export type Point3=[number,number,number];
export type Path=(f:number)=>Point3;
export const tau=2*Math.PI;
const shade=new THREE.Color();
export const along=(a:Point3,b:Point3,k:number):Point3=>[
  a[0]+(b[0]-a[0])*k,a[1]+(b[1]-a[1])*k,a[2]+(b[2]-a[2])*k,
];
export const span=(a:Point3,b:Point3)=>Math.hypot(a[0]-b[0],a[1]-b[1],a[2]-b[2]);

/** Values above one here are multipliers of the scanned material's albedo.
 * They represent different boards and wear, not extra light. */
export class Surface {
  private p:number[]=[];
  private uv:number[]=[];
  private color:number[]=[];
  private idx:number[]=[];
  private paint=[1,1,1];
  get count(){return this.p.length/3;}
  tint(rgb:number,scale=1){
    shade.setHex(rgb);
    this.paint[0]=shade.r*scale;this.paint[1]=shade.g*scale;this.paint[2]=shade.b*scale;
    return this;
  }
  point(p:Point3,u:number,v:number,scale=1){
    this.p.push(...p);this.uv.push(u,v);
    this.color.push(this.paint[0]*scale,this.paint[1]*scale,this.paint[2]*scale);
  }
  face(a:number,b:number,c:number,d:number){
    this.idx.push(a,b,d,b,c,d);
  }
  quad(a:Point3,b:Point3,c:Point3,d:Point3,repeats=1,offset=0){
    const i=this.count,w=span(a,b)*repeats,h=span(a,d)*repeats;
    this.point(a,0,offset);this.point(b,w,offset);this.point(c,w,h+offset);this.point(d,0,h+offset);
    this.face(i,i+1,i+2,i+3);
    return this;
  }
  patch(cols:number,rows:number,sample:(u:number,v:number)=>Point3,
    uw=1,vh=1,v0=0,shade?:(u:number,v:number)=>number){
    const base=this.count;
    for(let row=0;row<=rows;row++)for(let col=0;col<=cols;col++){
      const u=col/cols,v=row/rows;
      this.point(sample(u,v),u*uw,v0+v*vh,shade?.(u,v));
      if(col&&row){
        const i=base+row*(cols+1)+col;
        this.face(i-cols-2,i-cols-1,i,i-1);
      }
    }
  }
  /** Top is on the XZ plane, with optional yaw. Depth runs along local Z. */
  box(x:number,y:number,z:number,w:number,h:number,d:number,yaw=0,v0=0){
    const c=Math.cos(yaw),s=Math.sin(yaw);
    const pt=(a:number,b:number,g:number):Point3=>[x+a*w*c/2+g*d*s/2,y+b*h/2,z+g*d*c/2-a*w*s/2];
    const a=pt(-1,-1,-1),b=pt(1,-1,-1),e=pt(1,-1,1),f=pt(-1,-1,1);
    const A=pt(-1,1,-1),B=pt(1,1,-1),E=pt(1,1,1),F=pt(-1,1,1);
    this.quad(A,F,E,B,.85,v0);this.quad(a,b,e,f,.85,v0);
    this.quad(b,a,A,B,.85,v0);this.quad(f,e,E,F,.85,v0);
    this.quad(a,f,F,A,.85,v0);this.quad(e,b,B,E,.85,v0);
  }
  /** Parallel transport limits twists in the rig and coiled lines. */
  pipe(path:Path,n:number,r:number,end=r,sides=6,caps=false){
    const base=this.count;
    const axis=new THREE.Vector3(),left=new THREE.Vector3(),other=new THREE.Vector3();
    const start=path(0);
    let prev=start,p=start,d=0;
    for(let j=0;j<=n;j++){
      const next=j===n?p:path((j+1)/n);
      axis.set(next[0]-prev[0],next[1]-prev[1],next[2]-prev[2]).normalize();
      if(j===0)left.set(Math.abs(axis.x)<.9?1:0,0,Math.abs(axis.x)<.9?0:1);
      other.crossVectors(axis,left).normalize();left.crossVectors(other,axis);
      const width=r+(end-r)*j/n;
      d+=span(prev,p);
      for(let k=0;k<=sides;k++){
        const a=width*Math.cos(k*tau/sides),b=width*Math.sin(k*tau/sides);
        this.point([p[0]+left.x*a+other.x*b,p[1]+left.y*a+other.y*b,p[2]+left.z*a+other.z*b],
          k*tau*r/sides,d*.85,.98+.12*Math.cos(tau*k/sides));
        if(k&&j){
          const i=base+j*(sides+1)+k;
          this.face(i-sides-2,i-sides-1,i,i-1);
        }
      }
      prev=p;p=next;
    }
    if(caps){
      const cap=base+n*(sides+1);
      for(let i=1;i<sides-1;i++)this.idx.push(base,base+i+1,base+i,cap,cap+i,cap+i+1);
    }
  }
  beam(a:Point3,b:Point3,r:number,end=r,sides=8){
    this.pipe(k=>along(a,b,k),1,r,end,sides,true);
  }
  line(a:Point3,b:Point3,r=.013,sag=.15,n=7){
    this.pipe(k=>{const p=along(a,b,k);p[1]-=4*k*(1-k)*sag;return p;},n,r,r,4);
  }
  coil(x:number,y:number,z:number,loops:number,r:number,width:number){
    this.pipe(k=>{const d=r+k*loops*width*1.85;
      return [x+d*Math.cos(k*tau*loops),y+Math.sin(k*39)*width*.15,z+d*Math.sin(k*tau*loops)*.86];
    },loops*15,width,width,5);
  }
  lathe(x:number,y:number,z:number,profile:[number,number][],sides=12){
    this.patch(sides,profile.length-1,(u,v)=>{
      const [h,r]=profile[Math.round(v*(profile.length-1))];
      return [x+r*Math.cos(u*tau),y+h,z-r*Math.sin(u*tau)];
    },profile.reduce((m,r)=>Math.max(m,r[1]),0)*tau,profile.at(-1)![0]);
  }
  mesh(material:THREE.Material,name:string,cast=true){
    const geo=new THREE.BufferGeometry();
    geo.setAttribute('position',new THREE.Float32BufferAttribute(this.p,3));
    geo.setAttribute('color',new THREE.Float32BufferAttribute(this.color,3));
    geo.setAttribute('uv',new THREE.Float32BufferAttribute(this.uv,2));
    geo.setIndex(this.idx);geo.computeVertexNormals();geo.computeBoundingSphere();
    const obj=new THREE.Mesh(geo,material);obj.name=name;obj.castShadow=cast;obj.receiveShadow=true;
    return obj;
  }
}

/** Woven flax and a few irregular warp threads. Seam lines and patches in
 * the sail are separate geometric details. No external sail bitmap. */
function linen(){
  const size=256,random=rng(9867),pixels=new Uint8Array(size*size*4);
  const stripes=Array.from({length:size},()=>random());
  for(let j=0;j<size;j++)for(let i=0;i<size;i++){
    const grain=(stripes[i]-.5)*16+(stripes[j]-.5)*8+(random()-.5)*21;
    const wave=(1+Math.cos(i/size*4*tau))*(4+2*Math.sin(j/size*tau));
    const thread=(i%3===1?9:0)+(j%4===1?12:0);
    const v=Math.round(224-wave-thread+grain);
    pixels.set([v,v-2,v-8,255],(j*size+i)*4);
  }
  const map=new THREE.DataTexture(pixels,size,size);
  map.wrapS=map.wrapT=THREE.RepeatWrapping;map.generateMipmaps=true;map.magFilter=THREE.LinearFilter;
  map.minFilter=THREE.LinearMipmapLinearFilter;map.colorSpace=THREE.SRGBColorSpace;map.needsUpdate=true;
  return map;
}
export function harborMaterials(maps:HouseMaps,mobile:boolean){
  const opts={vertexColors:true,side:THREE.DoubleSide,metalness:0};
  const mapped=(name:string,key:keyof HouseMaps,normal:number)=>{
    const base=maps[key];
    const m=new THREE.MeshStandardMaterial({...opts,...(mobile?{map:base?.map??null}:base),roughness:.91,
      normalScale:new THREE.Vector2(normal,normal)});
    m.name=name;
    return m;
  };
  const fabric=new THREE.MeshStandardMaterial({...opts,roughness:.84,map:linen()});
  fabric.name='Linho do velame';fabric.addEventListener('dispose',()=>fabric.map?.dispose());
  return {wood:mapped('Madeira do porto','wood',.52),rock:mapped('Basalto da enseada','paving',.78),
    wicker:mapped('Cestaria','reed',.56),fabric};
}
export type HarborMaterials=ReturnType<typeof harborMaterials>;


/** Dynamic lines, one reusable position buffer. Each segment has a
 * triangular cross-section and an actual radius. */
export class ThreadMesh {
  position:THREE.BufferAttribute;
  obj:THREE.Mesh;
  index=0;
  constructor(segments:number,name:string){
    const g=new THREE.BufferGeometry(),ix:number[]=[];
    this.position=new THREE.BufferAttribute(new Float32Array(segments*18),3);
    this.position.setUsage(THREE.DynamicDrawUsage);
    for(let j=0;j<segments;j++){
      for(let i=0;i<3;i++){
        const a=j*6+i,b=j*6+(i+1)%3;
        ix.push(a,b,a+3,b,b+3,a+3);
      }
    }
    g.setIndex(ix);g.setAttribute('position',this.position);
    const mat=new THREE.MeshStandardMaterial({color:0xb89059,roughness:.89,flatShading:true,side:THREE.DoubleSide});
    this.obj=new THREE.Mesh(g,mat);this.obj.frustumCulled=false;this.obj.name=name;
  }
  reset(){this.index=0;}
  draw(a:Point3,b:Point3,r:number){
    const dx=b[0]-a[0],dy=b[1]-a[1],dz=b[2]-a[2];
    const len=Math.hypot(dx,dy,dz);
    if(len<.0001)return;
    const run=Math.hypot(dx,dz),x=run>0?-dz/run:1,z=run>0?dx/run:0;
    const xx=dy*z/len,yy=(dz*x-dx*z)/len,zz=-dy*x/len;
    for(let j=0;j<3;j++){
      const k=j===0?r:-r*.5,m=j===0?0:j===1?r*.866:-r*.866;
      const u=k*x+m*xx,v=yy*m,w=k*z+m*zz;
      this.position.setXYZ(this.index+j,a[0]+u,a[1]+v,a[2]+w);
      this.position.setXYZ(this.index+j+3,b[0]+u,b[1]+v,b[2]+w);
    }
    this.index+=6;
  }
  upload(){
    this.obj.geometry.setDrawRange(0,this.index*3);
    this.position.needsUpdate=true;
  }
}
