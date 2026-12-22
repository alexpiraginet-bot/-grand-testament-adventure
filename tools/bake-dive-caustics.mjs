// Offline CPU bake. A flat bottom receives light refracted by a periodic
// wave spectrum. The texture stores *irradiance*, not a contour threshold.
const period=6.4,span=8,eta=1/1.333;
const sun=[.68,.86,.45].map(v=>v/Math.hypot(.68,.86,.45));
const tau=Math.PI*2;
const spectrum=[
  // integer cycles in x/z, curvature in 1/m, initial phase, temporal cycles.
  [2,1,.091,2.12,1], [3,-2,.11,4.73,1], [1,4,.081,3.26,-1],
  [5,2,.31,.12,1], [7,1,.25,4.13,2], [7,4,.29,2.4,2],
  [9,-2,.23,1.19,2], [4,-6,.242,5.21,1], [1,7,.27,.94,-2],
  [-3,8,.256,2.61,-2], [5,6,.195,.74,2], [3,-8,.207,1.68,2],
  [8,-6,.171,2.91,2], [10,3,.19,.69,2], [4,9,.191,4.29,2],
  [-1,11,.138,5.99,-2], [11,7,.145,1.33,2], [13,-3,.129,2.52,3],
  [-7,9,.117,.34,-2],[9,11,.111,3.83,3],[4,14,.094,3.55,-2],
  [15,6,.078,4.06,3],[17,-5,.073,5.77,3],[13,-11,.064,.82,3],
  [-9,16,.071,3.16,-3], [16,11,.063,2.82,3],[19,2,.049,2.72,3],
  [12,17,.055,.31,3], [22,-6,.04,1.33,3], [17,-16,.038,3.17,3],
];
const base=spectrum.length;
// Capillary ripples retain their own directions and move a little faster.
spectrum.push([17,12,.12,.73,3],[19,-4,.13,3.81,3],[14,-18,.11,2.84,3],
  [-17,20,.104,2.08,-3],[12,23,.121,.91,3],[8,29,.067,4.54,3],
  [21,16,.102,4.93,3],[22,-12,.111,4.77,3],[24,4,.12,.82,3],
  [-6,25,.112,1.21,-3],[15,-24,.085,.74,3],[25,16,.087,4.48,3],
  [29,7,.103,4.60,3],[34,13,.073,1.12,4],[30,-11,.096,.64,4],
  [37,-5,.061,3.84,4],[25,25,.06,1.43,4],[1,36,.071,2.95,-4]);
const waves=spectrum.map(([kx,kz,c,p,speed])=>{
  const k=tau/span,a=c/(k*k*(kx*kx+kz*kz));
  return {kx,kz,p,speed,a,bx:a*k*kx,bz:a*k*kz};
});

function refractedDensity(size,time,{resolution=512,depth=4,amplitude=.74,fine=1,light=sun,limit=waves.length}={}){
  const n=resolution,mask=n-1;
  if((n&mask)||n<size)throw Error('The source lattice must be a power of two at least as large as the output.');
  const h=new Float32Array(n*n),hx=new Float32Array(n*n),hz=new Float32Array(n*n);
  const cs=new Float32Array(n),sn=new Float32Array(n);
  for(let w=0;w<limit;w++){
    const {kx,kz,p,speed,a,bx,bz}=waves[w],scale=amplitude*(w<base?1:fine);
    const phase=p-tau*speed*time/period;
    for(let j=0;j<n;j++){cs[j]=Math.cos(phase+j*tau/n)*scale;sn[j]=Math.sin(phase+j*tau/n)*scale;}
    for(let j=0,d=0;j<n;j++){
      for(let i=0,q=j*kz&mask;i<n;i++,q=(q+kx)&mask,d++){
        h[d]+=a*sn[q];hx[d]+=bx*cs[q];hz[d]+=bz*cs[q];
      }
    }
  }
  // Incident direction -S. Snell's law for air to water, including
  // obliquity, surface height, and a reference plane below y=0.
  const [sx,sy,sz]=light,r=eta,ct=Math.sqrt(1-r*r*(1-sy*sy));
  const shiftX=sx*depth*r/ct,shiftZ=sz*depth*r/ct;
  const out=new Float32Array(size*size),step=size/n,px=size/span,flux=step*step;
  for(let j=0,d=0;j<n;j++)for(let i=0;i<n;i++,d++){
    const nx=-hx[d],nz=-hz[d],inv=1/Math.sqrt(1+nx*nx+nz*nz);
    const ci=(sx*nx+sy+sz*nz)*inv;
    const bend=(Math.sqrt(1-r*r*(1-ci*ci))-r*ci)*inv;
    const travel=(depth+h[d])/(r*sy+bend);
    const x=i*step+px*(shiftX-travel*(r*sx+bend*nx));
    const z=j*step+px*(shiftZ-travel*(r*sz+bend*nz));
    const x0=Math.floor(x),z0=Math.floor(z),fx=x-x0,fz=z-z0;
    const u=(x0+size)%size,v=(z0+size)%size;
    const u1=u+1===size?0:u+1,v1=v+1===size?0:v+1;
    // Bilinear deposits conserve the light of every source patch.
    const e=flux*(ci/(sy*inv)),a=e*(1-fz),b=e*fz;
    out[u+v*size]+=a*(1-fx);out[u1+v*size]+=a*fx;
    out[u+v1*size]+=b*(1-fx);out[u1+v1*size]+=b*fx;
  }
  return out;
}

function blur(src,n,sigma){
  const len=Math.ceil(3*sigma),kernel=Array.from({length:2*len+1},(_,i)=>Math.exp(-((i-len)**2)/(2*sigma*sigma)));
  const sum=kernel.reduce((a,b)=>a+b),pass=new Float32Array(n*n),result=new Float32Array(n*n);
  for(let row=0;row<n;row++)for(let col=0;col<n;col++){
    let a=0;
    for(let k=-len;k<=len;k++)a+=src[row*n+(col+k+n)%n]*kernel[k+len];
    pass[row*n+col]=a/sum;
  }
  for(let row=0;row<n;row++)for(let col=0;col<n;col++){
    let a=0;
    for(let k=-len;k<=len;k++)a+=pass[(row+k+n)%n*n+col]*kernel[k+len];
    result[row*n+col]=a/sum;
  }
  return result;
}

function exposure(density,size,{narrow=.015,wide=.068,mix=.34}={}){
  // Finite angular size of the sun + unresolved micro-ripples. A wide
  // scattered lobe fills the soft patches between concentrated filaments.
  const core=blur(density,size,narrow*size/span),halo=blur(density,size,wide*size/span);
  const gain=core.map((x,i)=>{
    const energy=x*(1-mix)+mix*halo[i];
    return .60+2.6*energy/(4.8+energy);
  });
  const mean=gain.reduce((a,b)=>a+b)/gain.length;
  return gain.map(x=>Math.max(.60,Math.min(2.6,x+(1-mean))));
}

function bakeFrame(size,time,options){
  const gain=exposure(refractedDensity(size,time,options),size,options);
  return Uint8Array.from(gain,x=>Math.round((x-.6)*127.5));
}

// Original procedural lighting mask for Grand Testament Adventure.
// Rebuild with: node tools/bake-dive-caustics.mjs
// No source photograph, network asset, browser or GPU is used.
import {mkdirSync,writeFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import sharp from 'sharp';
sharp.concurrency(1);
const size=152,pad=4,columns=8,rows=6,frames=columns*rows,stride=size+pad*2;
const width=columns*stride,height=rows*stride;
const atlas=Buffer.alloc(width*height);
for(let frame=0;frame<frames;frame++){
  const tile=bakeFrame(size,frame*period/frames,{resolution:1024,amplitude:.74,fine:1.1});
  const x0=frame%columns*stride,y0=Math.floor(frame/columns)*stride;
  for(let y=0;y<stride;y++)for(let x=0;x<stride;x++){
    const u=(x+size-pad)%size,v=(y+size-pad)%size;
    atlas[x+x0+(y+y0)*width]=tile[u+v*size];
  }
}
const directory=new URL('../public/textures/water/',import.meta.url);
mkdirSync(directory,{recursive:true});
const output=new URL('galilee-caustics.webp',directory);
const data=await sharp(atlas,{raw:{width,height,channels:1}}).webp({quality:89,effort:6}).toBuffer();
writeFileSync(output,data);
console.log(output.pathname,width,height,data.length,createHash('sha256').update(data).digest('hex'));
