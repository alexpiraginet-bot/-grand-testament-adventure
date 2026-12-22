import * as THREE from 'three/webgpu';
import {BODY_RADIUS} from './village-physics.ts';

// Only the fixed, world-space basalt surfaces feed this index. Each upper
// face is projected once, then addressed by quarter-metre cells in the XZ plane.
// A walker stepping off the edge gets air under their feet immediately.
type Face={x:number;y:number;z:number;ux:number;uz:number;vx:number;vz:number;uy:number;vy:number};
// The 118 m strip occupies fewer than 512 columns.
const key=(x:number,z:number)=>x+1024*z;
const r=.13,d=r*Math.SQRT1_2,extra=BODY_RADIUS-r,side=BODY_RADIUS*Math.SQRT1_2;
export function shoreFooting(){
  const cells=new Map<number,Face[]>(),matrix=new THREE.Matrix4();
  const a=new THREE.Vector3(),b=new THREE.Vector3(),c=new THREE.Vector3();
  let minX=Infinity,minZ=Infinity,maxX=-Infinity,maxZ=-Infinity;

  function add(mesh:THREE.Mesh){
    const g=mesh.geometry,position=g.attributes.position,index=g.index?.array;
    const instances=mesh instanceof THREE.InstancedMesh?mesh:null;
    const vertex=(p:THREE.Vector3,i:number)=>p.fromBufferAttribute(position,index?index[i]:i).applyMatrix4(matrix);
    for(let i=0;i<(instances?.count??1);i++){
      if(instances)instances.getMatrixAt(i,matrix);else matrix.identity();
      for(let j=0;j<(index?.length??position.count);j+=3){
        vertex(a,j);vertex(b,j+1);vertex(c,j+2);
        const bx=b.x-a.x,bz=b.z-a.z,cx=c.x-a.x,cz=c.z-a.z;
        const det=bx*cz-bz*cx;
        if(det>=-1e-8)continue; // normal.y = -det
        const face={x:a.x,y:a.y,z:a.z,ux:cz/det,uz:-cx/det,vx:-bz/det,vz:bx/det,uy:b.y-a.y,vy:c.y-a.y};
        const x0=Math.min(a.x,b.x,c.x),x1=Math.max(a.x,b.x,c.x),z0=Math.min(a.z,b.z,c.z),z1=Math.max(a.z,b.z,c.z);
        minX=Math.min(minX,x0-r);maxX=Math.max(maxX,x1+r);minZ=Math.min(minZ,z0-r);maxZ=Math.max(maxZ,z1+r);
        for(let u=Math.floor(4*x0);u<=4*x1;u++)for(let v=Math.floor(4*z0);v<=4*z1;v++){
          const cell=key(u,v),bin=cells.get(cell);
          if(bin)bin.push(face);else cells.set(cell,[face]);
        }
      }
    }
  }
  function sample(x:number,z:number){
    const bin=cells.get(key(Math.floor(4*x),Math.floor(4*z)));
    let y=-Infinity;
    if(bin)for(let i=0;i<bin.length;i++){
      const f=bin[i],dx=x-f.x,dz=z-f.z;
      const u=dx*f.ux+dz*f.uz;
      if(u<0||u>1)continue;
      const v=dx*f.vx+dz*f.vz;
      if(v>=0&&u+v<=1)y=Math.max(y,f.y+u*f.uy+v*f.vy);
    }
    return y;
  }
  // Foot contact is narrower than the leg envelope. Never spread the
  // shoulder radius over a gap and treat the empty space as a floor.
  function ring(x:number,z:number,radius:number,diagonal:number){
    return Math.max(sample(x,z),sample(x-radius,z),sample(x+radius,z),sample(x,z-radius),sample(x,z+radius),
      sample(x-diagonal,z-diagonal),sample(x-diagonal,z+diagonal),
      sample(x+diagonal,z-diagonal),sample(x+diagonal,z+diagonal));
  }
  function height(x:number,z:number,shoe=false){
    if(z<minZ||z>maxZ||x<minX||x>maxX)return -Infinity;
    return shoe?ring(x,z,.014,.014*Math.SQRT1_2):ring(x,z,r,d);
  }
  // On a tall face the shin reaches the stone before the sole. Allow
  // separating and tangential motion if a fall left us next to that face.
  function steep(x:number,z:number,fromX:number,fromZ:number,limit:number){
    if(z<minZ-extra||z>maxZ+extra||x<minX-extra||x>maxX+extra)return false;
    const face=ring(x,z,BODY_RADIUS,side);
    return face>limit&&face>ring(fromX,fromZ,BODY_RADIUS,side)+1e-6;
  }
  return {add,height,steep};
}
