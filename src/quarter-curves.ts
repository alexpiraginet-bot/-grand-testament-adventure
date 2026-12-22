import * as THREE from 'three/webgpu';
import {Faces,type V} from './village-geometry.ts';

/** A continuous sweep between knots. Unlike short capped cylinders it leaves
 * no gaps or bright cross sections at the elbows of handles and branches. */
export function sweep(f:Faces,points:V[],radius:(t:number,a:number)=>number,
  color:THREE.Color,segments:number,around:number){
  const curve=new THREE.CatmullRomCurve3(points.map(p=>new THREE.Vector3(...p)));
  const {normals,binormals}=curve.computeFrenetFrames(segments,false);
  const steps=curve.getSpacedPoints(segments);
  const width=2*Math.PI*radius(.47,0)/around;
  let previous:V[]=[],length=0;
  for(let i=0;i<=segments;i++){
    const ring:V[]=[];
    const h=i?steps[i].distanceTo(steps[i-1]):0;
    for(let j=0;j<around;j++){
      const a=2*Math.PI*j/around,r=radius(i/segments,a);
      ring.push(steps[i].clone().addScaledVector(normals[i],r*Math.cos(a))
        .addScaledVector(binormals[i],r*Math.sin(a)).toArray());
    }
    if(i)for(let j=0;j<around;j++){
      const k=(j+1)%around;
      f.quad(previous[j],previous[k],ring[k],ring[j],color,width,h,j*width,length);
    }
    previous=ring;length+=h;
  }
}

/** Smooth a small local mesh across split UV seams while preserving hard
 * folds and cut ends. Four decimal places are enough for these hand props. */
export function soften(geometry:THREE.BufferGeometry){
  const p=geometry.getAttribute('position'),n=geometry.getAttribute('normal');
  const bank=new Map<number,number>();
  const pair=new Uint32Array(p.count);
  for(let i=0;i<p.count;i++){
    const key=(Math.round(p.getX(i)*1e4)*262144+Math.round(p.getY(i)*1e4))*262144+Math.round(p.getZ(i)*1e4);
    const ref=bank.get(key);
    if(ref!==undefined){
      const x=n.getX(i),y=n.getY(i),z=n.getZ(i);
      const dot=x*n.getX(ref)+y*n.getY(ref)+z*n.getZ(ref);
      if(dot>.37){
        n.setXYZ(ref,x+n.getX(ref),y+n.getY(ref),z+n.getZ(ref));
        pair[i]=ref;continue;
      }
    }
    bank.set(key,i);pair[i]=i;
  }
  for(let i=0;i<p.count;i++){
    const id=pair[i];
    if(id!==i){n.setXYZ(i,n.getX(id),n.getY(id),n.getZ(id));continue;}
    const x=n.getX(i),y=n.getY(i),z=n.getZ(i),inv=1/(Math.sqrt(x*x+y*y+z*z)||1);
    n.setXYZ(i,x*inv,y*inv,z*inv);
  }
  return geometry;
}
