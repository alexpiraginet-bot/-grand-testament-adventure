import {Vector3,type BufferAttribute,type Mesh} from 'three/webgpu';
import type {Panel} from '../fabric-source.ts';
import type {Point} from './props.ts';
import {Weave} from './weave.ts';
import {lakeWind} from '../lake-wind.ts';

const clamp=(v:number)=>Math.min(1,Math.max(0,v));
const origin=new Vector3(),axis=new Vector3(),sample=new Vector3();
const tmp=new Vector3();

/** Bilinear binding in fabric space. Duplicates on UV seams and the
 * weighted hem follow the same field as the body of the net. */
export class FabricMotion {
  readonly panel:Panel;
  readonly mesh:Mesh;
  readonly grid:Weave;
  readonly center:Vector3;
  private rest:Float32Array;
  private pos:BufferAttribute;
  private nodes:Uint32Array;
  private cells:Uint16Array;
  private alpha:Float32Array;
  private normal:number;
  private version=-1;
  private lastPaint=-Infinity;
  touching=0;
  distance=Infinity;
  constructor(panel:Panel,mesh:Mesh,small:boolean){
    const {kind}=this.panel=panel;
    this.mesh=mesh;
    const grid=this.grid=new Weave(kind,small);
    const {cols:w,rows:h}=grid;
    const sail=kind==='sail'||kind==='furled'||kind==='rig';
    const roof=kind==='awning'||kind==='porch'||kind==='shade';
    this.normal=roof?1:sail?0:2;
    const geo=mesh.geometry;
    const pos=this.pos=geo.getAttribute('position') as BufferAttribute;
    const rest=this.rest=new Float32Array(pos.array);
    this.cells=new Uint16Array(pos.count);
    this.alpha=new Float32Array(pos.count*2);
    this.nodes=new Uint32Array(w*h);
    const scores=new Float32Array(w*h).fill(Infinity);
    geo.computeBoundingBox();
    if(!geo.boundingSphere)geo.computeBoundingSphere();
    const box=geo.boundingBox!,extent=box.getSize(new Vector3());
    this.center=box.getCenter(new Vector3());
    if(kind==='rig')this.center.copy(geo.boundingSphere!.center);
    geo.boundingSphere!.radius+=.5;
    for(let i=0;i<pos.count;i++){
      const x=rest[3*i],y=rest[3*i+1],z=rest[3*i+2];
      let u=sail?(z-box.min.z)/extent.z:(x-box.min.x)/extent.x;
      let v=roof?(z-box.min.z)/extent.z:(box.max.y-y)/Math.max(.01,extent.y);
      if(kind==='line')v=0;
      if(kind==='mesh'||kind==='edge'){
        u=clamp(x/3.438+.5);
        const bottom=1.12+.251*Math.sin(5.32*u+.48)-.16*Math.cos(12.56*u);
        v=(-.261*Math.abs(Math.sin(Math.PI*2*u))-.11*u-y)/bottom;
      }else if(kind==='net'){
        u=clamp((x-this.center.x)/3.74+.5);
        v=(1.88-.12*Math.sin(u*Math.PI)-y)/(.93-.31*Math.cos(u*3*Math.PI)-.26*u);
      }else if(kind==='sail'){
        v=(5.1+.069*z-y)/3.64;
        u=.5+.5*z/(2.16+.45*clamp(v));
      }else if(kind==='rig'){
        // This sail is ruled in the yard frame. Reefing changes both
        // span and drop, but the panel indices remain constant.
        const stride=pos.count%25===0?25:13;
        u=(i%stride)/(stride-1);v=Math.floor(i/stride)/(pos.count/stride-1);
      }
      const a=clamp(u)*(w-1),b=clamp(v)*(h-1);
      const s=Math.min(w-2,Math.floor(a)),t=Math.max(0,Math.min(h-2,Math.floor(b)));
      this.cells[i]=t*w+s;this.alpha[2*i]=a-s;this.alpha[2*i+1]=b-t;
      const nx=Math.round(a),ny=Math.round(b),k=ny*w+nx;
      const cost=(a-nx)**2+(b-ny)**2;
      if(cost<scores[k]){scores[k]=cost;this.nodes[k]=3*i;}
    }
    for(let i=0;i<scores.length;i++)if(!Number.isFinite(scores[i])){
      let best=Infinity;
      for(let j=0;j<scores.length;j++){
        if(!Number.isFinite(scores[j]))continue;
        const d=(j%w-i%w)**2+(Math.floor(j/w)-Math.floor(i/w))**2;
        if(d<best){best=d;this.nodes[i]=this.nodes[j];}
      }
    }
    this.version=pos.version;
  }

  locate(hero:Point){
    this.mesh.updateWorldMatrix(true,false);
    origin.copy(this.center).applyMatrix4(this.mesh.matrixWorld);
    this.distance=Math.hypot(origin.x-hero.x,origin.y-hero.y-1.1,origin.z-hero.z);
    return this.distance;
  }
  private write(factor:number){
    const {cells,alpha,pos,normal,grid,rest}=this;
    const q=grid.displacement,row=grid.rows>1?grid.cols:0;
    for(let i=0,k=normal;i<cells.length;i++,k+=3){
      const j=cells[i],a=alpha[i*2],b=alpha[i*2+1];
      const l=q[j]+(q[j+1]-q[j])*a;
      const m=q[j+row]+(q[j+row+1]-q[j+row])*a;
      pos.array[k]=rest[k]+factor*(l+(m-l)*b);
    }
    pos.needsUpdate=true;this.version=pos.version;
  }
  reset(){
    this.grid.reset();this.touching=0;
    if(this.pos.version===this.version)this.write(0);
    this.lastPaint=-Infinity;
  }
  advance(hero:Point,time:number,ticks:number,wind:ReturnType<typeof lakeWind>,gain:number){
    const matrix=this.mesh.matrixWorld,kind=this.panel.kind;
    const rig=kind==='rig',sheet=this.normal===2;
    if(rig&&this.pos.version!==this.version){
      this.rest.set(this.pos.array);this.version=this.pos.version;
    }
    axis.setFromMatrixColumn(matrix,this.normal);
    const unit=axis.length()||1;
    axis.multiplyScalar(1/unit);
    const grid=this.grid,targets=grid.contact,base=this.rest;
    let hits=0;
    const reef=rig?Math.max(.08,this.panel.trim?.()??0):1;
    if(this.distance<4.3&&kind!=='furled'){
      // Capsule from the legs to the crown, in world metres even when
      // the parent has a non-uniform scale or is rolling on the lake.
      for(let i=0;i<targets.length;i++){
        const k=this.nodes[i];
        sample.fromArray(base,k).applyMatrix4(matrix);
        const dx=sample.x-hero.x,dz=sample.z-hero.z,dy=sample.y-hero.y;
        tmp.set(dx,dy-Math.max(.39,Math.min(1.49,dy)),dz);
        const delta=tmp.dot(axis),r=kind==='net'||kind==='line'?.47:.414;
        const radial=r*r-(tmp.lengthSq()-delta*delta);
        if(radial<=0||Math.abs(delta)>r+.24){targets[i]=0;continue;}
        const reach=Math.sqrt(radial);
        const gap=delta+grid.displacement[i];
        if(Math.abs(gap)>=reach&&Math.abs(delta)>=reach){targets[i]=0;continue;}
        const side=Math.sign(gap)||Math.sign(delta)||1;
        targets[i]=side*reach-delta;hits++;
      }
    }else targets.fill(0);
    this.touching=hits;
    const across=wind.x*axis.x+wind.z*axis.z;
    // Cross-flow lifts a horizontal awning. Vertical nets spill most of
    // the wind, but their lower edge still trails the downwind face.
    const pressure=this.normal===1?.38*wind.gust+.56*across:
      across+(sheet?.1:.08)*Math.cos(.86*time+matrix.elements[12]);
    for(let i=0;i<ticks;i++)grid.tick(time+(i+1-ticks)/120,pressure*reef);
    if(hits||rig||time-this.lastPaint>1/43||time<this.lastPaint){
      this.write(gain*reef/unit);this.lastPaint=time;
    }
  }
}
