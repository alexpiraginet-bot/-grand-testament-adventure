import * as THREE from 'three/webgpu';
import {rng} from './world-layout.ts';
import {Faces,material,tint,type V} from './village-geometry.ts';
import {facadePoint} from './quarter-masonry.ts';
import {soften} from './quarter-curves.ts';
import type {Dwelling} from './dwelling-plan.ts';
import type {HouseMaps} from './facade-materials.ts';
import type {QuarterKit} from './quarter-kit.ts';

// Crossed linen threads. Filtering the transparent openings keeps the net
// legible in the distance without the cost of several thousand tiny ropes.
function meshThread(){
  const n=64,data=new Uint8Array(n*n*4),r=rng(5743);
  for(let y=0;y<n;y++)for(let x=0;x<n;x++){
    const i=(y*n+x)*4;
    const a=Math.abs(Math.sin(Math.PI*(x+y)/n)),b=Math.abs(Math.sin(Math.PI*(x-y)/n));
    const near=Math.min(a,b),knot=Math.max(a,b)<.223;
    const tone=(a<b?1:.81)*(.74+.26*r());
    data[i]=255*tone;data[i+1]=226*tone;data[i+2]=186*tone;
    data[i+3]=knot?255:Math.max(0,Math.min(255,366-1655*near));
  }
  const map=new THREE.DataTexture(data,n,n);
  map.name='Rede / malha';map.colorSpace=THREE.SRGBColorSpace;map.needsUpdate=true;
  map.minFilter=THREE.LinearMipmapLinearFilter;map.magFilter=THREE.LinearFilter;
  map.generateMipmaps=true;map.wrapS=map.wrapT=THREE.RepeatWrapping;
  return new THREE.MeshStandardMaterial({map,vertexColors:true,side:THREE.DoubleSide,depthWrite:false,
    transparent:true,roughness:.95});
}

function net(small:boolean){
  const web=new Faces(),edge=new Faces(.55),n=small?18:30,m=small?4:7;
  const color=tint(0xf3d2a3,1.29),cord=tint(0xd9b281,1.84);
  const at=(u:number,v:number):V=>{
    const belly=Math.abs(Math.sin(Math.PI*2*u));
    const x=3.438*(u-.5)+.086*v*Math.cos(u*18)+.012*Math.sin(u*47);
    const bottom=1.12+.251*Math.sin(5.32*u+.48)-.16*Math.cos(12.56*u);
    return [x,-.261*belly-.11*u-v*bottom,.128+.032*Math.sin(27*u+.77*v)+.017*Math.cos(42*u-v*4)];
  };
  const step=3.438/n;
  for(let i=0;i<n;i++){
    const u=i/n,U=(i+1)/n;
    for(let j=0;j<m;j++){
      const v=j/m,V=(j+1)/m;
      web.quad(at(u,V),at(U,V),at(U,v),at(u,v),color,step/.148,1.12/m/.177,
        u*3.438/.148,-V*1.12/.177,[.87+.16*v,.87+.16*v,.98,.98]);
    }
    edge.pole(at(u,0),at(U,0),.018,cord,4,1);
    edge.pole(at(u,1),at(U,1),.012,cord,4,1);
    if(i%3===1){
      const p=at(u,0),q=at(u,1);
      edge.pole([p[0]-.054,p[1],p[2]],[p[0]+.054,p[1],p[2]],.039,tint(0xdaac72,1.78),6);
      edge.lathe(q[0],q[1],q[2],[[.011,-.074],[.028,-.044],[.024,-.021],[.012,0]],tint(0x77716b),6);
    }
  }
  for(const u of [0,.5,1]){
    const p=at(u,0);
    edge.pole([p[0],p[1],-.034],[p[0],p[1],.19],.036,cord,7);
    edge.pole([p[0],p[1],.18],[p[0]-.008,p[1]+.083,.196],.028,cord,5);
  }
  return {lace:soften(web.geometry()),floats:edge.geometry()};
}

export function fishingNets(kit:QuarterKit,homes:Dwelling[],maps:HouseMaps,mobile:boolean){
  const {lace,floats}=net(mobile);
  const web=kit.register('Redes / linho',lace,meshThread(),31,36,false,undefined,'mesh');
  const line=kit.register('Redes / boias e pesos',floats,material(maps.wood,.4),31,36,true,undefined,'edge');
  const rngNet=rng(184828);
  let count=0;
  for(const h of homes){
    const b=h.plan;
    if(h.id!==7&&(b.z<14||h.id%9!==0))continue;
    const side=h.id===7?1:h.id%2===0?-1:1;
    const base=facadePoint(b,side*b.w/2,2.133,0,side*Math.PI/2);
    const width=.811+.295*rngNet(),height=.774+.264*rngNet();
    const tone=tint(h.id%2===0?0xcabcab:0xfff1d0,1.019);
    web.at(base,tone,width,height);line.at(base,tone,width,height);count++;
  }
  return count;
}
