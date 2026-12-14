import * as THREE from 'three/webgpu';
import {rng} from './world-layout.ts';

const tau=2*Math.PI;
const clamp=(n:number)=>Math.max(0,Math.min(1,n));
const mix=(a:number,b:number,u:number)=>a+(b-a)*u;
const ease=(n:number)=>n*n*(3-2*n);

// A small material atlas, including height-derived normals. It is authored in
// metric patterns, built once, and shared by all the food and pottery draws.
// Three tiles separate the blistered crust, interlaced rushes and patina.
export function pantryMaterial(small:boolean){
  const n=small?128:256,w=n*2;
  const rgb=new Uint8ClampedArray(4*w*w);
  const bump=new Float32Array(w*w);
  const r=rng(53151);
  const noise=new Float32Array(n*n);
  for(const m of [4,8,16,32,64,128]){
    const grid=Float32Array.from({length:m*m},()=>r()-.5);
    const amplitude=(4/m)**.47,step=m/n;
    for(let y=0;y<n;y++){
      const p=y*step,y0=Math.floor(p),y1=(y0+1)%m;
      const ry=ease(p-y0);
      for(let x=0;x<n;x++){
        const q=x*step,x0=Math.floor(q),x1=(x0+1)%m,rx=ease(q-x0);
        noise[y*n+x]+=amplitude*mix(mix(grid[y0*m+x0],grid[y0*m+x1],rx),mix(grid[y1*m+x0],grid[y1*m+x1],rx),ry);
      }
    }
  }
  const char=new Float32Array(n*n),rise=new Float32Array(n*n);
  for(let k=0;k<270;k++){
    const x0=r()*n,y0=r()*n,rx=(.004+.035*r()**3)*n,ry=rx*(.5+.86*r());
    const dark=r()<.83?(.37+r()*.58):-.28;
    for(let y=Math.floor(y0-ry);y<=y0+ry;y++){
      for(let x=Math.floor(x0-rx);x<=x0+rx;x++){
        const rel=((x-x0)/rx)**2+((y-y0)/ry)**2;
        if(rel>1)continue;
        const i=((y+n)%n)*n+(x+n)%n;
        const a=1-rel;
        char[i]+=dark*(ease(clamp((a-.17)*1.6))-.22*Math.sin(a*2*Math.PI));
        rise[i]+=a*a*.56;
      }
    }
  }
  const set=(i:number,red:number,green:number,blue:number,h:number)=>{
    rgb[4*i]=red;rgb[4*i+1]=green;rgb[4*i+2]=blue;rgb[4*i+3]=255;bump[i]=h;
  };
  for(let y=0;y<n;y++)for(let x=0;x<n;x++){
    const k=y*w+x,j=y*n+x,grain=r()-.5,v=noise[j];
    const shade=clamp(.741+.438*v-.84*char[j]+grain*.184+(r()>.975?-.26:0));
    set(k,56+206*shade,19+191*shade**1.35,5+141*shade**1.8,2.9*v+.53*grain+rise[j]*3.16);
    const reed=39*x/n+.18*v,unroll=15*y/n+.094*v;
    const twist=Math.sin(Math.PI*unroll)*Math.sin(Math.PI*reed);
    const edge=Math.abs(Math.sin(Math.PI*unroll));
    const crossing=Math.abs(Math.sin(Math.PI*reed));
    const upright=twist>0&&crossing>.749;
    const height=upright?.19+crossing:edge*(1+.24*twist);
    const wicker=clamp(.62+.238*height+.086*v+.156*grain-(edge<.222&&!upright?.42:0));
    set(k+n,235*wicker,184*wicker,124*wicker,height*1.38+.24*grain);
    const dust=clamp(.92+.117*v+.105*grain-(r()>.992?.21:0));
    const warm=247*dust;
    set(k+n*w,warm+7,warm,warm-3,.81*v+.29*grain);
    set(k+n*w+n,warm+8,warm-2,warm-8,.47*v+.32*grain+.19*Math.sin(tau*47*y/n));
  }
  const normals=new Uint8ClampedArray(4*w*w);
  const gain=small?.23:.41;
  for(let y=0;y<w;y++)for(let x=0;x<w;x++){
    const i=y*w+x,dx=gain*(bump[i-(x%n>0?1:1-n)]-bump[i+(x%n<n-1?1:1-n)]);
    const dy=gain*(bump[i-w*(y%n>0?1:1-n)]-bump[i+w*(y%n<n-1?1:1-n)]);
    const norm=127/Math.sqrt(1+dx*dx+dy*dy);
    normals[4*i]=128+dx*norm;normals[4*i+1]=128+dy*norm;
    normals[4*i+2]=128+norm;normals[4*i+3]=255;
  }
  const texture=(data:Uint8ClampedArray,srgb:boolean)=>{
    const map=new THREE.DataTexture(new Uint8Array(data.buffer),w,w);
    map.name=srgb?'Pão, junco e argila':'Relevo das mercadorias';
    map.colorSpace=srgb?THREE.SRGBColorSpace:THREE.NoColorSpace;
    map.generateMipmaps=true;map.minFilter=THREE.LinearMipmapLinearFilter;
    map.magFilter=THREE.LinearFilter;map.anisotropy=small?2:4;
    map.needsUpdate=true;
    return map;
  };
  return new THREE.MeshStandardMaterial({map:texture(rgb,true),normalMap:texture(normals,false),
    side:THREE.DoubleSide,vertexColors:true,roughness:.87});
}

export type Tile={start:number;end:number;kind:'bread'|'basket';x:number;z:number;size:number;spin:number};
export function projectGoods(geo:THREE.BufferGeometry,tiles:Tile[],clay:boolean){
  const pos=geo.getAttribute('position'),uv=geo.getAttribute('uv'),normal=geo.getAttribute('normal');
  const indices=geo.getIndex()!;
  const firstVertex=(triangle:number)=>{
    // The first triangle of a lathe starts on vertex one, then visits
    // vertex zero. Quads start directly on zero.
    const i=triangle*3;
    return i===indices.count?pos.count:Math.min(indices.getX(i),indices.getX(i+1),indices.getX(i+2));
  };
  const starts=tiles.map(tile=>firstVertex(tile.start));
  let t=0;
  for(let i=0;i<pos.count;){
    if(i!==starts[t]){
      const x=pos.getX(i),z=pos.getZ(i),y=pos.getY(i);
      uv.setXY(i++,clay?.758+x*.209+z*.06:.25+x*.21+z*.078,.512+.664*(y-.829+z*.072));
      continue;
    }
    // Faces emits consecutive vertices for each independent product.
    const {kind,end,x,z,size,spin}=tiles[t++];
    const last=firstVertex(end);
    const sa=Math.sin(spin),ca=Math.cos(spin);
    for(;i<last;i++){
      const u=(pos.getX(i)-x)/size,v=(pos.getZ(i)-z)/size;
      if(kind==='basket'){
        uv.setXY(i,.505+.49*uv.getX(i)*.51/.95,.005+.488*uv.getY(i)*.51/.238);
      }else{
        uv.setXY(i,.25+.205*(ca*u+sa*v),.25+.205*(ca*v-sa*u));
        // A round crust with a puffed, slightly crimped edge. Use the
        // analytical edge normals to smooth the duplicated UV seams.
        const ny=normal.getY(i),r=Math.sqrt(u*u+1.18*v*v);
        const angle=clamp((r-.59)/.406);
        const vert=ny<0?-.49:1-angle**2*.86;
        const radial=.09+angle**1.58*.83;
        const s=1/Math.hypot(radial*u,radial*v,vert);
        normal.setXYZ(i,radial*u*s,vert*s,radial*v*s);
      }
    }
  }
  return geo;
}
