import * as THREE from 'three/webgpu';
import {surfaces,marketShade,shed,type Panels,type Detail} from './lake-quay-buildings.ts';
import {netRack,stores,counter,workshop} from './lake-quay-props.ts';
import {palm,apron,foreshore} from './lake-quay-shore.ts';
import {gantry} from './lake-quay-rig.ts';
import {localAt,pointAt,surface,type Quay} from './lake-quay-layout.ts';

export type Panel={
  key:keyof Panels;position:Float32Array;normal:Float32Array;uv:Float32Array;color:Float32Array;
  index:Uint16Array|Uint32Array;center:[number,number,number];radius:number;sway?:Float32Array[];
};
export type Job={site:Omit<Quay,'at'>;mobile:boolean;heights:number[]};

// The outlying ports all lie on exact 12 m lattice vertices. A small
// height stencil reproduces the terrain under each apron in a worker.
// No lake-sized elevation map, textures or actor hierarchy are copied.
export function jobFor(q:Quay,mobile:boolean):Job{
  const {at,...site}=q;
  const heights:number[]=[];
  for(let j=-4;j<=4;j++)for(let i=-4;i<=4;i++){
    const local=localAt(q,{x:q.x+12*i,z:q.z+12*j});
    heights.push(at(local.x,local.z));
  }
  return {site,heights,mobile};
}
export function unpackJob({site,heights}:Job):Quay{
  const field={heightAt:(x:number,z:number)=>heights[((z-site.z)/12+4)*9+(x-site.x)/12+4]};
  return {...site,at:(x,z)=>{
    const a=pointAt(site,x,z);
    return surface(field,a.x,a.z);
  }};
}

// Two phase-shifted branch displacements are baked once. The wind changes
// only the two morph weights at runtime, never uploads a fresh crown mesh.
function fronds(g:THREE.BufferGeometry){
  const pos=g.attributes.position;
  g.morphTargetsRelative=true;
  g.morphAttributes.position=[0,Math.PI*.5].map(phase=>{
    const a=new THREE.Float32BufferAttribute(new Float32Array(pos.count*3),3);
    for(let i=0;i<pos.count;i++){
      const x=pos.getX(i),y=pos.getY(i),z=pos.getZ(i);
      const wind=.104*THREE.MathUtils.smoothstep(y,1.5,7.1)*Math.sin(phase+.55*x+.41*y+.21*z);
      a.setXYZ(i,.93*wind,.24*wind,-.51*wind);
    }
    return a;
  });
}

/** Construction is incremental. Pending geometry is not attached to the
 * group until every panel has its final indices, normals and bounds. */
export function* architecture(q:Quay,detail:Detail){
  const b=surfaces(),panels=Object.values(b);
  for(const p of q.pieces){
    for(const f of panels)f.setFrame(p,p.seed*.367);
    switch(p.kind){
      case 'hoist':gantry(b,p,q,detail);break;
      case 'shed':
        shed(b,p,q,detail);
        if(detail.near)yield;
        workshop(b,p,q,detail);break;
      case 'shade':marketShade(b,p,q,detail);counter(b,p,q,detail);break;
      case 'stack':stores(b,p,q,detail);break;
      case 'rack':netRack(b,p,q,detail);break;
      case 'palm':palm(b,p,detail);break;
    }
    apron(b,p,q,detail);
    yield;
  }
  if(detail.near){
    for(const f of panels)f.setFrame({x:0,y:0,z:0,rot:0});
    foreshore(b,q,detail);
    yield;
  }
  const result:Panel[]=[];
  for(const key of Object.keys(b) as (keyof Panels)[]){
    if(!b[key].triangles)continue;
    const geometry=b[key].geometry();
    const moving=key==='leaves'&&detail.near&&!detail.mobile;
    if(moving)fronds(geometry);
    const a=geometry.attributes,sphere=geometry.boundingSphere!;
    result.push({key,position:a.position.array as Float32Array,normal:a.normal.array as Float32Array,
      uv:a.uv.array as Float32Array,color:a.color.array as Float32Array,
      index:geometry.index!.array as Uint16Array|Uint32Array,
      sway:geometry.morphAttributes.position?.map(attr=>attr.array as Float32Array),
      center:sphere.center.toArray(),radius:sphere.radius+(moving?.19:0)});
    yield;
  }
  return result;
}
