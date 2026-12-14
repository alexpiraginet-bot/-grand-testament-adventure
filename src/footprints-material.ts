import * as THREE from 'three/webgpu';
import {attribute,texture,vec3,mix} from 'three/tsl';
import {rng} from './world-layout.ts';

const smooth=THREE.MathUtils.smoothstep;
const clamp=(x:number)=>Math.min(1,Math.max(0,x));
function dataMap(pixels:Uint8Array,width:number,height:number,name:string){
  const map=new THREE.DataTexture(pixels,width,height);
  map.name=name;
  map.magFilter=THREE.LinearFilter;
  map.minFilter=THREE.LinearMipmapLinearFilter;
  map.generateMipmaps=true;
  map.needsUpdate=true;
  return map;
}

// One leather sole in metres, mirrored for the other foot. The heel and
// ball carry most of the load. Taper the inside edge along the arch.
function pressure(x:number,z:number){
  const heel=((x+.009)/.043)**2+((z+.019)/.059)**2;
  const mid=((x-.013)/.041)**2+((z-.06)/.107)**2;
  const fore=((x-.011)/.053)**2+((z-.133)/.073)**2;
  const toe=((x+.006)/.041)**2+((z-.178)/.044)**2;
  const d=Math.sqrt(Math.min(heel,mid,fore,toe));
  if(d>1.17)return 0;
  const grains=Math.sin(x*281+8*Math.sin(z*52))+Math.cos(z*372+4*Math.cos(x*155));
  const border=1-smooth(d+.032*grains,.875,1.105);
  const arch=Math.exp(-((z-.058)**2)/.0019);
  const flex=Math.exp(-((z-.123+.026*Math.sin(x*15))**2)/.000019);
  return border*(.82+.075*Math.sin(d*9.1)-arch*(.32-.093*Math.sin(x*43))-.09*flex+.023*grains);
}

function soleMap(compact:boolean){
  const step=compact?1:2,width=48*step,height=2*width,bytes=new Uint8Array(width*height*4);
  const random=rng(44019),depth=new Float32Array(width*height);
  for(let j=0;j<height;j++)for(let i=0;i<width;i++){
    const x=((i+.5)/width-.5)*.19,z=(j+.5)/height*.38-.12;
    depth[j*width+i]=pressure(x,z);
  }
  for(let j=step;j<height-step;j++)for(let i=step;i<width-step;i++){
    const p=j*width+i,strength=depth[p],grain=random();
    const dx=depth[p+step]-depth[p-step],dz=depth[p+step*width]-depth[p-step*width];
    const rim=clamp(Math.hypot(dx,dz)*1.72);
    const k=p*4;
    bytes[k]=Math.round(255*clamp(dx*.86+.5));
    bytes[k+1]=Math.round(255*clamp(dz*.86+.5));
    bytes[k+2]=Math.round(255*rim*(.6+.4*grain));
    bytes[k+3]=Math.round(255*clamp((strength*.68+rim*.8)*(.53+.58*grain)));
  }
  // Outside the pressure mask no rim is lit. Pack a few detached
  // millimetre-sized beads there, with zero dry opacity and no extra map.
  for(const [u,v,w] of [[17,33,2.5],[11,40,1.5],[80,55,2],[23,82,2],[19,76,1.3],[87,128,2.6],[85,136,1.4],[16,164,2.2],[60,177,1.5]]){
    const x=Math.floor(u*step*.5),y=Math.floor(v*step*.5),r=w*step*.5;
    for(let j=y-3;j<=y+3;j++)for(let i=x-3;i<=x+3;i++){
      const k=(j*width+i)*4;
      if(!bytes[k+3])bytes[k+2]=Math.round(240*(1-smooth(Math.hypot(i-x,j-y),r*.45,r*1.13)));
    }
  }
  return dataMap(bytes,width,height,'Sandal relief');
}

export function imprintMaterial(compact=false){
  const map=soleMap(compact);
  const mat=new THREE.MeshBasicNodeMaterial({transparent:true,depthWrite:false,fog:false});
  mat.name='Sandal contact';
  const uvSample=texture(map),light=attribute('impression','vec4');
  const slope=uvSample.rg.mul(2).sub(1);
  // A lip facing the sun scatters light. The other wall self-shadows.
  // In shade only the darker, compacted impression is left.
  const facing=slope.dot(light.xy).mul(1.75).max(0).min(1);
  // A thin film substantially darkens porous sand. It still fades to zero,
  // but reflectance does not vary linearly with the remaining water.
  const amount=attribute('soleFilm','float');
  const film=amount.mul(5).div(amount.mul(4).add(1));
  const rim=uvSample.b.mul(facing).mul(light.z).mul(film.mul(.74).oneMinus());
  mat.colorNode=mix(vec3(.009,.006,.004),vec3(.72,.55,.35),rim);
  const dry=uvSample.a.mul(light.w);
  // Isolated drops disappear faster than the film inside the sole.
  const drops=uvSample.b.mul(uvSample.a.oneMinus()).mul(film).mul(.77);
  const wet=film.mul(uvSample.a.mul(compact?.98:.82).add(drops));
  mat.opacityNode=dry.add(dry.oneMinus().mul(wet));
  return {mat,map};
}

export function dustMaterial(){
  const size=64,bytes=new Uint8Array(size*size*4),random=rng(812);
  for(let j=0;j<size;j++)for(let i=0;i<size;i++){
    const x=(i+.5)/size*2-1,y=(j+.5)/size*2-1;
    const d=Math.hypot(x,y);
    const grain=.67+.18*Math.sin(y*11+x*7.1+2*Math.sin(x*12))+.11*Math.cos(y*21-x*18)+.59*(random()-.5);
    const k=(j*size+i)*4;
    bytes[k]=bytes[k+1]=bytes[k+2]=255;
    bytes[k+3]=Math.round(255*clamp((1-smooth(d,.03,.97))*grain));
  }
  const map=dataMap(bytes,size,size,'Lofted grains');
  const mat=new THREE.MeshBasicMaterial({map,vertexColors:true,transparent:true,depthWrite:false,fog:false});
  mat.name='Airborne dust';
  return {mat,map};
}
