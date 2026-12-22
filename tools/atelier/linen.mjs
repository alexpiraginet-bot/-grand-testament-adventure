import {Vector3,MathUtils} from 'three';

// The rope maker's tunic is a double shell, with patches less than 2 mm
// apart. At a distance both sides can be visible through the same crease.
// Align the cloth normals across those patches and preserve the hem.
export function alignTunic({normal,pos,idx}){
  const p=new Vector3(),q=new Vector3(),r=new Vector3(),n=new Vector3(),guide=new Vector3();
  const aligned=new Uint8Array(pos.length/3);
  const {smoothstep}=MathUtils;
  for(let i=0;i<aligned.length;i++){
    const {x,y,z}=p.fromArray(pos,3*i);
    if(y<.38||y>1||Math.abs(x)>.242)continue;
    const distance=Math.hypot(.81*x,z-.029);
    const weight=smoothstep(distance,.079,.118)*smoothstep(y,.38,.465)*(1-smoothstep(y,.84,1));
    if(weight<=0)continue;
    guide.set(.7*x,.001,z-.029).normalize();
    n.fromArray(normal,3*i);
    if(n.dot(guide)<0)n.negate();
    n.lerp(guide,weight*.78).normalize().toArray(normal,3*i);
    aligned[i]=1;
  }
  // Double-sided shading flips backface normals; keep winding coherent.
  for(let i=0;i<idx.length;i+=3){
    const a=idx[i],b=idx[i+1],c=idx[i+2];
    if(!aligned[a]&&!aligned[b]&&!aligned[c])continue;
    p.fromArray(pos,3*a);
    q.fromArray(pos,3*b).sub(p);
    r.fromArray(pos,3*c).sub(p);
    n.fromArray(normal,3*a).add(guide.fromArray(normal,3*b)).add(guide.fromArray(normal,3*c));
    if(q.cross(r).dot(n)<0){idx[i+1]=c;idx[i+2]=b;}
  }
}
