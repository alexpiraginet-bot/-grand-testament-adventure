import {test} from 'node:test';
import assert from 'node:assert/strict';
import {Euler,Mesh,Vector3} from 'three/webgpu';
import {terrain,maps} from '../tools/quarter/fixture.ts';
import {lakeSampler} from '../src/lake-surface.ts';
import {harborMaterials} from '../src/harbor-mesh.ts';
import {BOATS,boatGeometry,boatPose} from '../src/harbor-fleet.ts';
import {PIER_BOATS} from '../src/first-pier-channel.ts';
import {firstPierSteps} from '../src/first-pier-access.ts';

const wave=lakeSampler(terrain,false),mats=harborMaterials(maps,false);
// Heights and horizontal radii above the soles. A triangle can cross a
// leg while all three vertices are outside it (the stored oars do this).
const sections=[[.05,.23,.119],[.23,.43,.174],[.43,.63,.211],[.63,1.52,.305],[1.52,1.8,.206]];
function clip(poly:Vector3[],y:number,above:boolean){
  const inside=(p:Vector3)=>above?p.y>=y:p.y<=y;
  if(poly.every(inside))return poly;
  const out:Vector3[]=[];
  let a=poly.at(-1)!;
  for(const b of poly){
    if(inside(a)!==inside(b))out.push(a.clone().lerp(b,(y-a.y)/(b.y-a.y)));
    if(inside(b))out.push(b);
    a=b;
  }
  return out;
}
function distance(poly:Vector3[],p:Vector3){
  let min=Infinity,area=0,a=poly.at(-1)!,left=false,right=false;
  for(const b of poly){
    const dx=b.x-a.x,dz=b.z-a.z,u=p.x-a.x,v=p.z-a.z;
    const k=Math.min(1,Math.max(0,(u*dx+v*dz)/(dx*dx+dz*dz||1)));
    min=Math.min(min,(u-k*dx)**2+(v-k*dz)**2);
    const cross=dx*v-dz*u;
    if(cross<0)left=true;
    if(cross>0)right=true;
    area+=cross;
    a=b;
  }
  return Math.abs(area)>1e-11&&!(left&&right)?0:Math.sqrt(min);
}

test('the actual rails, oars, sails, thwarts and rigging clear the three walks down to the duckboards',()=>{
  for(const id of PIER_BOATS){
    const plan=BOATS[id],hull=boatGeometry(plan,mats,true,id);
    for(const time of [0,11.9,29.65,49.56,68.04,86.14]){
      const pose=boatPose(plan,time,id,wave),rot=new Euler(pose.roll,pose.yaw,pose.pitch,'YXZ');
      const route=firstPierSteps(id,pose);
      const samples=route.flatMap((b,j)=>j===0?[b]:Array.from({length:10},(_,i)=>{
        const a=route[j-1],k=(i+1)/10,p=a.clone().lerp(b,k);
        p.y+=.45*k*(1-k)*(2*k-1)*(b.y-a.y);
        return p;
      }));
      for(const object of hull.children){
        assert.ok(object instanceof Mesh);
        const attr=object.geometry.getAttribute('position'),idx=object.geometry.index!;
        const vertices=Array.from({length:attr.count},(_,i)=>
          new Vector3().fromBufferAttribute(attr,i).multiplyScalar(plan.scale).applyEuler(rot).add(pose));
        for(let i=0;i<idx.count;i+=3){
          const a=vertices[idx.getX(i)],b=vertices[idx.getX(i+1)],c=vertices[idx.getX(i+2)];
          const lo=Math.min(a.y,b.y,c.y),hi=Math.max(a.y,b.y,c.y);
          const x0=Math.min(a.x,b.x,c.x)-.32,x1=Math.max(a.x,b.x,c.x)+.32;
          const z0=Math.min(a.z,b.z,c.z)-.32,z1=Math.max(a.z,b.z,c.z)+.32;
          for(const p of samples){
            if(p.x<x0||p.x>x1||p.z<z0||p.z>z1||p.y+.05>hi||p.y+1.8<lo)continue;
            for(const [bottom,top,r] of sections){
              if(p.y+bottom>hi||p.y+top<lo)continue;
              const slice=clip(clip([a,b,c],p.y+bottom,true),p.y+top,false);
              assert.ok(distance(slice,p)>r,'boat '+id+' at '+time+' s, part '+object.name+', height '+bottom);
            }
          }
        }
      }
    }
  }
});
