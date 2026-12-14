import * as THREE from 'three/webgpu';
import {Faces,tint,type V} from './village-geometry.ts';
import {rng} from './world-layout.ts';

/** Small tile of beaten earth with crushed aggregate, straw and tracks.
 * A matching normal is derived from the relief before generating mipmaps. */
export function beatenEarth(mobile:boolean){
  const n=mobile?128:256,count=n*n,r=rng(4894);
  const bed=new Float32Array(count),grit=new Float32Array(count),detail=new Float32Array(count);
  const pixels=new Uint8ClampedArray(count*4),normal=new Uint8ClampedArray(count*4);
  const mix=(a:number,b:number,t:number)=>a+(b-a)*t;
  const smooth=(t:number)=>t*t*(3-2*t);
  const at=(x:number,z:number)=>((z+n)%n)*n+(x+n)%n;
  for(const nodes of [4,8,16,32,64,128]){
    const grid=Float32Array.from({length:nodes*nodes},()=>r()-.5);
    const a=.78*(4/nodes)**.39;
    for(let z=0;z<n;z++){
      const v=z*nodes/n,j=Math.floor(v),J=(j+1)%nodes,f=smooth(v-j);
      for(let x=0;x<n;x++){
        const u=x*nodes/n,i=Math.floor(u),I=(i+1)%nodes,t=smooth(u-i);
        const noise=mix(mix(grid[j*nodes+i],grid[j*nodes+I],t),mix(grid[J*nodes+i],grid[J*nodes+I],t),f);
        bed[z*n+x]+=a*noise;
      }
    }
  }
  for(let k=0;k<1400;k++){
    const x=Math.floor(r()*n),z=Math.floor(r()*n),f=r();
    const ash=(f<.29?-1:1)*(.18+r()*.8);
    if(k<170){
      const a=r()*Math.PI,length=n*(.007+.032*r());
      for(let j=0;j<length;j+=.62){
        const i=at(x+Math.round(j*Math.cos(a)),z+Math.round(j*Math.sin(a)));
        detail[i]=ash*(.46-.26*j/length);
      }
    }else{
      const radius=.45+1.41*(n/256)*r()**4;
      for(let j=-2;j<=2;j++)for(let i=-2;i<=2;i++){
        const strength=Math.max(0,1-(i*i+j*j)/(radius*radius));
        detail[at(x+i,z+j)]=ash*strength;
      }
    }
  }
  for(let j=0;j<count;j++){
    const g=r()-.5;
    grit[j]=bed[j]+detail[j]*.21+g*.15;
    const s=bed[j]*51+detail[j]*54+g*23;
    pixels[j*4]=171+s;
    pixels[j*4+1]=141+s*.94;
    pixels[j*4+2]=106+s*.83;
    pixels[j*4+3]=255;
  }
  for(let z=0;z<n;z++)for(let x=0;x<n;x++){
    const dx=(grit[at(x-1,z)]-grit[at(x+1,z)])*1.13;
    const dz=(grit[at(x,z-1)]-grit[at(x,z+1)])*1.13;
    const u=127/Math.hypot(dx,dz,1),j=(z*n+x)*4;
    normal[j]=128+dx*u;normal[j+1]=128+dz*u;normal[j+2]=128+u;normal[j+3]=255;
  }
  const create=(data:Uint8ClampedArray,srgb:boolean)=>{
    const texture=new THREE.DataTexture(new Uint8Array(data.buffer),n,n,THREE.RGBAFormat);
    texture.name=srgb?'Terra batida':'Terra batida · relevo';
    texture.colorSpace=srgb?THREE.SRGBColorSpace:THREE.NoColorSpace;
    texture.generateMipmaps=true;
    texture.magFilter=THREE.LinearFilter;texture.minFilter=THREE.LinearMipmapLinearFilter;
    texture.wrapS=texture.wrapT=THREE.RepeatWrapping;
    texture.anisotropy=mobile?2:4;texture.needsUpdate=true;
    return texture;
  };
  return new THREE.MeshStandardMaterial({map:create(pixels,true),normalMap:create(normal,false),
    normalScale:new THREE.Vector2(.68,.68),roughness:.93,vertexColors:true});
}

export function indoorFloor(){
  const f=new Faces(1.6),sand=tint(0xfff1e0,1.16);
  const x=[0,.018,.074,.16,.33,.5,.67,.84,.926,.982,1],z=[0,.036,.132,.37,.63,.868,.964,1];
  const shade=(u:number,v:number)=>{
    const a=Math.min(u,1-u),b=Math.min(v,1-v);
    const contact=(1-.54*Math.exp(-a*42))*(1-.45*Math.exp(-b*17));
    return contact*(.81+.17*Math.cos((u-.5)*3.25)+.083*Math.sin(v*4.6+u*2.7));
  };
  const p=(u:number,v:number):V=>[u-.5,0,.5-v];
  for(let i=1;i<x.length;i++)for(let j=1;j<z.length;j++){
    const a=x[i-1],b=z[j-1],c=x[i],d=z[j];
    f.quad(p(a,b),p(c,b),p(c,d),p(a,d),sand,(c-a)*5.7,(d-b)*2.18,a*5.7,b*2.18,
      [shade(a,b),shade(c,b),shade(c,d),shade(a,d)]);
  }
  return f.geometry();
}

/** Thin side-wall wash. Split the lower edge around missing chunks of
 * render to reveal the original basalt. Top edge held below roof beams. */
export function clayWash(){
  const f=new Faces(1.81),r=rng(9143);
  const mineral=tint(0xffeed8,1.44),red=tint(0xb66d4f,1.26),buff=tint(0xffdfb8,1.75);
  const pieces=32;
  const profile:number[]=[];
  for(let i=0;i<=pieces;i++){
    const a=i/pieces;
    profile.push(Math.min(.255,.138+.046*Math.cos(a*7)+.047*Math.sin(a*18)+r()*.042));
  }
  const zones:[number,THREE.Color,number][]=[
    [.269,mineral,.79],[.281,red,.94],[.29,buff,.94],[.312,red,.97],
    [.316,mineral,.99],[.63,mineral,1],[.89,mineral,.86],[1,mineral,.47],
  ];
  for(let i=0;i<pieces;i++){
    const u=i/pieces,U=(i+1)/pieces;
    let a=profile[i],b=profile[i+1],low=.47;
    const ambient=(u:number)=>1-.52*Math.exp(-Math.min(u,1-u)*14);
    for(const [top,col,level] of zones){
      const depth=.009;
      const x=u-.5,X=U-.5;
      f.quad([x,a,depth],[X,b,depth],[X,top,depth],[x,top,depth],col,(U-u)*2.2,(top-(a+b)*.5)*2.8,u*2.2,(a+b)*1.4,
        [low*ambient(u),low*ambient(U),level*ambient(U),level*ambient(u)]);
      a=b=top;low=level;
    }
  }
  return f.geometry();
}
