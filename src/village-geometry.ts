// Metric UVs and per-vertex contact tint for masonry, timber and household
// fittings. Everything in a batch is built in the same local house frame.
import * as THREE from 'three/webgpu';
import type { Block } from './dwelling-plan.ts';
import type { Building } from './world-layout.ts';
import type { FacadeMaps } from './facade-materials.ts';

export type V=[number,number,number];
export type Frame=Pick<Building,'x'|'y'|'z'|'rot'>;
export const origin={x:0,y:0,z:0,rot:0};
export const block=(x:number,y:number,z:number,w:number,h:number,d:number):Block=>
  ({x,z,w,d,bottom:y-h/2,top:y+h/2});
export const tint=(rgb:number,f=1)=>new THREE.Color(rgb).multiplyScalar(f);
export const material=(maps?:FacadeMaps,strength=.75)=>new THREE.MeshStandardMaterial({
  vertexColors:true,...maps,normalScale:new THREE.Vector2(strength,strength),
  metalness:0,roughness:1,
});

export class Faces {
  private xyz:number[]=[];
  private uv:number[]=[];
  private colors:number[]=[];
  private indices:number[]=[];
  private frame:Frame=origin;
  private c=1;
  private s=0;
  private tile:number;
  private phase=0;

  constructor(tile=1){this.tile=tile;}
  setFrame(frame:Frame,phase=0){
    this.frame=frame;this.c=Math.cos(frame.rot);this.s=Math.sin(frame.rot);this.phase=phase;
    return this;
  }
  get triangles(){return this.indices.length/3;}
  private vertex([x,y,z]:V,u:number,v:number,col:THREE.Color,f:number){
    this.xyz.push(this.frame.x+x*this.c+z*this.s,this.frame.y+y,this.frame.z-x*this.s+z*this.c);
    this.uv.push(u/this.tile+this.phase,v/this.tile+this.phase*.31);
    this.colors.push(col.r*f,col.g*f,col.b*f);
  }
  quad(a:V,b:V,c:V,d:V,color:THREE.Color,width:number,height:number,
    u=0,v=0,light=[1,1,1,1]){
    const index=this.xyz.length/3;
    this.vertex(a,u,v,color,light[0]);
    this.vertex(b,u+width,v,color,light[1]);
    this.vertex(c,u+width,v+height,color,light[2]);
    this.vertex(d,u,v+height,color,light[3]);
    this.indices.push(index,index+1,index+2,index,index+2,index+3);
  }
  /** Continuous world scale on adjoining blocks. Lower courses, eaves and
   * the underside of a roof carry a soft baked-in contact shadow. */
  box(p:Block,color:THREE.Color,base=1,top=1,course=false){
    const x=p.x-p.w/2,X=x+p.w,y=p.bottom,Y=p.top,z=p.z-p.d/2,Z=z+p.d;
    const at=(lo:number,hi:number,l:number,h:number)=>{
      const t=[l,l,h,h];
      this.quad([x,lo,Z],[X,lo,Z],[X,hi,Z],[x,hi,Z],color,p.w,hi-lo,x,lo,t);
      this.quad([X,lo,z],[x,lo,z],[x,hi,z],[X,hi,z],color,p.w,hi-lo,-X,lo,t);
      this.quad([X,lo,Z],[X,lo,z],[X,hi,z],[X,hi,Z],color,p.d,hi-lo,-Z,lo,t);
      this.quad([x,lo,z],[x,lo,Z],[x,hi,Z],[x,hi,z],color,p.d,hi-lo,z,lo,t);
    };
    if(course&&Y-y>.75){
      at(y,y+.42,base,1);at(y+.42,Y-.24,1,1);at(Y-.24,Y,1,top);
    }else at(y,Y,base,top);
    this.quad([x,Y,Z],[X,Y,Z],[X,Y,z],[x,Y,z],color,p.w,p.d,x,-Z);
    this.quad([x,y,z],[X,y,z],[X,y,Z],[x,y,Z],color,p.w,p.d,x,z,[.49,.49,.49,.49]);
  }
  /** Low-poly log aligned to an arbitrary segment, with bark taper and cut ends. */
  pole(start:V,end:V,radius:number,color:THREE.Color,n=7,taper=.91){
    const a=new THREE.Vector3(...start),b=new THREE.Vector3(...end);
    const y=b.clone().sub(a).normalize(),x=new THREE.Vector3();
    x.crossVectors(y,Math.abs(y.z)<.92?new THREE.Vector3(0,0,1):new THREE.Vector3(1,0,0)).normalize();
    const z=new THREE.Vector3().crossVectors(x,y);
    const length=b.distanceTo(a);
    const ring=(center:THREE.Vector3,r:number,i:number):V=>{
      const q=i/n*Math.PI*2;
      return center.clone().addScaledVector(x,r*Math.cos(q)).addScaledVector(z,r*Math.sin(q)).toArray();
    };
    const step=radius*Math.PI*2/n;
    const foot:V[]=[],head:V[]=[];
    for(let i=0;i<=n;i++){
      foot.push(ring(a,radius,i));head.push(ring(b,radius*taper,i));
      if(!i)continue;
      this.quad(foot[i],foot[i-1],head[i-1],head[i],color,step,length,-i*step,0,[.75,.75,1,1]);
    }
    for(let i=1;i<n-1;i++){
      const index=this.xyz.length/3;
      for(const p of [head[0],head[i+1],head[i],foot[0],foot[i],foot[i+1]])this.vertex(p,p[0]+p[1],p[2]+p[1],color,.82);
      this.indices.push(index,index+1,index+2,index+3,index+4,index+5);
    }
  }
  /** Open and closed vessels share continuous normals along the turned profile.
   * The profile runs from the foot over the lip and down into the mouth. */
  lathe(x:number,y:number,z:number,profile:readonly (readonly number[])[],color:THREE.Color,n=16){
    const base=this.xyz.length/3;
    for(let j=0;j<profile.length;j++){
      const [r,h,shade=1]=profile[j];
      for(let i=0;i<=n;i++){
        const angle=i/n*Math.PI*2;
        this.vertex([x+r*Math.cos(angle),y+h,z+r*Math.sin(angle)],i/n*.95,h,color,shade);
        if(!j||!i)continue;
        const d=base+j*(n+1)+i,a=d-(n+1),b=a-1,c=d-1;
        this.indices.push(a,b,c,a,c,d);
      }
    }
  }
  geometry(){
    const geo=new THREE.BufferGeometry();
    geo.setAttribute('position',new THREE.Float32BufferAttribute(this.xyz,3));
    geo.setAttribute('uv',new THREE.Float32BufferAttribute(this.uv,2));
    geo.setAttribute('color',new THREE.Float32BufferAttribute(this.colors,3));
    geo.setIndex(this.indices);
    geo.computeVertexNormals();geo.computeBoundingSphere();
    this.xyz=[];this.uv=[];this.colors=[];this.indices=[];
    return geo;
  }
  add(group:THREE.Group,mat:THREE.Material,name:string,cast=true){
    const mesh=new THREE.Mesh(this.geometry(),mat);mesh.name=name;
    mesh.castShadow=cast;mesh.receiveShadow=true;group.add(mesh);
    return mesh;
  }
}
