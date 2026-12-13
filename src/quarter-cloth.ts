import * as THREE from 'three/webgpu';
import {soften} from './quarter-curves.ts';
import {rng} from './world-layout.ts';
import {Faces,tint,type V} from './village-geometry.ts';

// A repeatable plain weave. Warp, weft, slubs and narrow warp-dyed borders
// share one small, generated tile, even in the high-resolution profile.
export function loom(mobile:boolean){
  const w=mobile?128:256,n=w*w,pixels=new Uint8Array(n*4),seed=rng(27441);
  const twist=new Float32Array(w);
  for(let i=0;i<w;i++)twist[i]=(seed()-.5)*14;
  for(let y=0;y<w;y++)for(let x=0;x<w;x++){
    const a=x/w,b=y/w;
    const warp=(x>>2)^(y>>2);
    const ridges=(warp&1?Math.sin((x+.5)*Math.PI/4):Math.sin((y+.5)*Math.PI/4));
    const patina=5*Math.cos((7*a+b)*Math.PI*2)+4*Math.sin((a+9*b)*Math.PI*2);
    const fibre=206+ridges*27+(seed()-.5)*24+twist[x]+twist[y]+patina;
    const k=(y*w+x)*4;
    pixels[k]=Math.min(255,fibre+3);
    pixels[k+1]=Math.min(255,fibre);
    pixels[k+2]=Math.min(255,fibre*.978);
    pixels[k+3]=255;
  }
  const map=new THREE.DataTexture(pixels,w,w,THREE.RGBAFormat);
  map.colorSpace=THREE.SRGBColorSpace;
  map.generateMipmaps=true;
  map.minFilter=THREE.LinearMipMapLinearFilter;map.magFilter=THREE.LinearFilter;
  map.wrapS=map.wrapT=THREE.RepeatWrapping;map.anisotropy=mobile?2:4;
  map.name='Trama de lã e linho';map.needsUpdate=true;
  return new THREE.MeshStandardMaterial({map,vertexColors:true,side:THREE.DoubleSide,roughness:1,metalness:0});
}

export type Breeze=(t:number)=>void;

/** Animate only the unsupported cloth. Identical positions receive identical
 * motion, including duplicate vertices at the border and tassel roots.
 * The deformation is an analytic travelling wave with a second, slower gust,
 * evaluated against rest coordinates so pausing and resuming causes no drift. */
export function hang(geometry:THREE.BufferGeometry,weight:(x:number,y:number,z:number)=>number,phase=0):Breeze {
  const pos=geometry.getAttribute('position') as THREE.BufferAttribute;
  pos.setUsage(THREE.DynamicDrawUsage);
  // Expand sin(time + phase) into two coefficients per wave once. At
  // runtime only four oscillators are evaluated, even on a full market roof.
  const rest=pos.array.slice(),rows:number[]=[];
  for(let i=0;i<pos.count;i++){
    const x=pos.getX(i),y=pos.getY(i),z=pos.getZ(i),gain=weight(x,y,z);
    if(gain<=0)continue;
    const a=1.24*y-3.16*x,b=y-5.2*x;
    rows.push(3*i,gain*.071*Math.cos(a),gain*.071*Math.sin(a),gain*.018*Math.cos(b),gain*.018*Math.sin(b));
  }
  const coefficients=new Float32Array(rows);
  let previous=-Infinity;
  geometry.computeBoundingSphere();geometry.boundingSphere!.radius+=.16;
  return (t:number)=>{
    if(Math.abs(previous-t)<1/42)return;
    previous=t;
    const gust=.62+.38*Math.sin(t*1.48+phase),air=t*3.73+phase;
    const s=Math.sin(air)*gust,c=Math.cos(air)*gust,u=Math.sin(air*1.73)*gust,v=Math.cos(air*1.73)*gust;
    const dst=pos.array,m=coefficients;
    for(let i=0;i<m.length;i+=5){
      const k=m[i],shift=m[i+1]*s+m[i+2]*c+m[i+3]*u+m[i+4]*v;
      dst[k]=rest[k]+shift*.24;dst[k+1]=rest[k+1]+Math.abs(shift)*.22;dst[k+2]=rest[k+2]+shift;
    }
    pos.needsUpdate=true;
  };
}

const ecru=0xffeccb;
// Muted plant and mineral dye families, varied in linear colour per instance.
const dyes=[0xb97e63,0x84928b,0xb99b76,0xa49072,0x927560,0x91432c] as const;
const nearBlack=0x895f45;
const ribbon=(u:number)=>Math.min(u,1-u);
function stripe(u:number,dye:number){
  const d=ribbon(u);
  if(d<.018||d>.112&&d<.13)return tint(nearBlack);
  if(d>.037&&d<.092)return tint(dye);
  return tint(ecru,1.3);
}

/** Frayed hand-stitched hem. The weft is sampled separately at the trim so the
 * stitches follow the folds instead of a rigid border floating over the cloth. */
function hem(f:Faces,at:(u:number)=>V,width:number,dye:number,count:number,seed:number){
  const r=rng(seed);
  for(let i=0;i<count;i++){
    const u=(i+.5)/count,a=at(u),height=.028+.061*r(),drop=(r()-.5)*.037;
    const fine=width/count*.21,c=i%3?stripe(u,dye):tint(ecru,1.24);
    f.quad([a[0]-fine*.48+drop,a[1]-height,a[2]+.014],[a[0]+fine*.48+drop,a[1]-height,a[2]+.014],
      [a[0]+fine,a[1]+.004,a[2]],[a[0]-fine,a[1]+.004,a[2]],c,.018,height);
  }
}

/** A tent skin supported at the four rails, cut in alternating broad bands.
 * Both front and rear hang below the rail, with a stitched valance and knots. */
export function marketShade(mobile:boolean){
  const cloth=new Faces(.43),dye=0xa18165;
  const cols=mobile?22:36,rows=mobile?8:12;
  const roof=(u:number,v:number):V=>{
    const x=(u-.5)*2.79,z=v*2.31-1.155,overhang=Math.max(0,Math.abs(z)-.94)/.215;
    const sag=Math.max(0,1-(x/1.236)**2)*Math.max(0,1-(z/.94)**2);
    const ripple=Math.sin(48*u+v+.25*Math.sin(75*u))*.012+Math.sin(26*u+v*2)*.019;
    const rail=2.416-z*.12+.032*(x/1.236)**4;
    return [x,rail-.161*sag-.037*overhang**2+ripple*(.17+.93*sag+.7*overhang),z];
  };
  for(let x=0;x<cols;x++){
    const u=x/cols,U=(x+1)/cols,d=ribbon((u+U)/2);
    const col=d<.032||d>.075&&d<.124||d>.176&&d<.202||d>.428&&d<.449?tint(dye):tint(0xfff4dc,1.21);
    for(let z=0;z<rows;z++){
      const v=z/rows,V=(z+1)/rows;
      cloth.quad(roof(u,V),roof(U,V),roof(U,v),roof(u,v),col,2.79/cols,2.31/rows,u*2.79,-V*2.31);
    }
    for(const v of [0,1]){
      const edge=(a:number,depth:number):V=>{
        const p=roof(a,v),sign=v?1:-1;
        return [p[0],p[1]-depth*(v?.147:.124)-.021*Math.sin(a*57+v)*depth,p[2]+sign*(.019*depth+.022*Math.sin(48*a)*depth)];
      };
      for(const [low,high,c] of [[0,.65,col],[.65,.76,tint(0x875a39)],[.76,.88,tint(0xffddac)],[.88,1,col]] as const)
        cloth.quad(edge(u,high),edge(U,high),edge(U,low),edge(u,low),c,2.79/cols,.15*(high-low),u*2.79,-.15*high,[.88,.88,.94,.94]);
    }
  }
  hem(cloth,u=>{const p=roof(u,1);return [p[0],p[1]-.147-.021*Math.sin(u*57+1),p[2]+.019+.022*Math.sin(48*u)];},2.79,dye,cols*2,551);
  const geometry=soften(cloth.geometry());
  const breeze=hang(geometry,(_x,y,z)=>{
    // Raising the weight only below the rails fixes all four corners.
    return Math.max(0,Math.min(1,(2.407-z*.112-y)*5))*Math.max(0,(Math.abs(z)-.98)*5.4);
  },.45);
  return {geometry,breeze};
}

export function tableRunner(mobile:boolean){
  const f=new Faces(.38),n=mobile?19:32;
  const point=(u:number,v:number):V=>[(u-.5)*1.93,.8625+.0016*Math.cos(u*31),v*.844-.381+.004*Math.sin(u*23)];
  const fold=(u:number,t:number):V=>{
    const a=point(u,1),ripple=.035*Math.sin(43*u+Math.sin(u*35)*.5)+.02*Math.cos(72*u);
    return [a[0]+.01*Math.sin(u*39)*t,a[1]-t*(.303+.017*Math.sin(u*31)+.021*Math.cos(u*16)),a[2]+.016+(ripple+.052)*t];
  };
  const rows=mobile?6:10;
  const shade=(u:number,v:number)=>{
    const x=(u-.5)*1.93,z=v*.844-.393;
    const d=(x-Math.round(x/.668)*.668)**2+z*z;
    return 1-.64*Math.exp(-d/.049);
  };
  for(let i=0;i<n;i++){
    const u=i/n,U=(i+1)/n,col=stripe((u+U)/2,0xb37c5b);
    for(let j=0;j<rows;j++){
      const v=j/rows,V=(j+1)/rows;
      f.quad(point(u,V),point(U,V),point(U,v),point(u,v),col,1.93/n,.844/rows,1.93*u,-.844*V,
        [shade(u,V),shade(U,V),shade(U,v),shade(u,v)]);
    }
    f.quad(fold(u,0),fold(U,0),point(U,1),point(u,1),col,1.93/n,.016,1.93*u,0);
    for(const [a,b,c] of [[0,.22,col],[.22,.48,col],[.48,.64,col],[.64,.68,tint(0x8f6b49)],
      [.68,.82,tint(0xc18b69)],[.82,.87,tint(0xfcedc3)],[.87,.94,tint(0x8a684d)],[.94,1,col]] as const){
      f.quad(fold(u,b),fold(U,b),fold(U,a),fold(u,a),c,1.93/n,(b-a)*.32,u*1.93,-b*.32);
    }
  }
  hem(f,u=>fold(u,1),1.93,0xb4775a,n*2,774);
  return f.geometry();
}

/** One metre wide cloth hanging from its selvage over a line or sill. */
export function hangingRug(style:number,mobile:boolean){
  const f=new Faces(.39),cols=mobile?17:30,dye=dyes[style%dyes.length];
  const at=(u:number,v:number):V=>{
    const w=Math.sin(u*32+Math.cos(u*16+v))*.031+Math.cos(u*11+v*3)*.022;
    return [u-.5+Math.cos(v*4+u*17)*.006*v,-v*(1+.008*Math.sin(u*31)+.016*Math.cos(u*9+style)+.031*u),
      .018+.012*Math.sin(u*51)+w*(v+.05)];
  };
  for(let i=0;i<cols;i++){
    const u=i/cols,U=(i+1)/cols,d=ribbon((u+U)/2),light=tint(ecru,1.32),rich=tint(dye,1.34);
    const bright=style%2===0,col=bright?stripe((u+U)/2,dye):d<.018||d>.059&&d<.092?light:d>.031&&d<.059?tint(nearBlack):rich;
    for(const [j,J,c] of [
      [0,.035,rich],[.035,.1,col],[.1,.156,col],[.156,.176,bright?rich:light],[.176,.205,col],
      [.205,.36,col],[.36,.54,col],[.54,.7,col],[.7,.73,light],[.73,.75,tint(nearBlack)],
      [.75,.844,rich],[.844,.863,tint(nearBlack)],[.863,.904,light],[.904,.928,rich],
      [.928,.978,col],[.978,1,tint(nearBlack)],
    ] as const){
      f.quad(at(u,J),at(U,J),at(U,j),at(u,j),c,1/cols,J-j,u,-J,[1,1,.97,.97]);
    }
    // The folded back hangs past the line so it reads from either side.
    const b=(a:number):V=>[a-.5,-.14,-.045-.017*Math.sin(31*a)];
    f.quad(b(u),b(U),at(U,0),at(u,0),col,1/cols,.15,u,0);
  }
  hem(f,u=>at(u,1),1,dye,cols*2,83+style);
  const geometry=soften(f.geometry());
  const breeze=hang(geometry,(_x,y,z)=>z<-.04&&y>-.15?0:Math.max(0,-y)**1.54,style);
  return {geometry,breeze};
}

/** A porch is an almost flat linen sail tied along two timbers. The front
 * edge drops over the beam. Its local size is scaled by the existing posts. */
export function porchCanopy(simple=false){
  const f=new Faces(.5),n=simple?12:22,rows=simple?2:4;
  const at=(u:number,v:number):V=>{
    const x=u-.5,z=v-.5;
    const sag=-.112*Math.sin(Math.PI*u)*Math.sin(Math.PI*v);
    const fold=.022*Math.sin(42*u+v*2)*Math.sin(Math.PI*u);
    return [x*1.031,sag-z*.109+fold+.075,z*1.037];
  };
  const hemAt=(u:number,v:number):V=>{
    const [x,y,z]=at(u,1);
    return [x,y-v*(.147+.017*Math.cos(12*u)+.016*Math.sin(36*u)),z+v*(.033+.016*Math.cos(u*32))];
  };
  const flax=tint(0xf2d2a0,1.39),reed=tint(0x926744,1.2),warm=tint(0xc79661,1.29);
  for(let i=0;i<n;i++){
    const u=i/n,U=(i+1)/n,k=Math.min(i,n-i-1),col=k===0||k===3?reed:k===2?warm:flax;
    for(let j=0;j<rows;j++){
      const v=j/rows,V=(j+1)/rows;
      f.quad(at(u,V),at(U,V),at(U,v),at(u,v),col,3.71/n,1.55/rows,3.71*u,-1.55*V);
    }
    for(const [a,b,c] of [[0,.646,col],[.646,.81,reed],[.81,1,warm]] as const){
      f.quad(hemAt(u,b),hemAt(U,b),hemAt(U,a),hemAt(u,a),c,3.71/n,(b-a)*.17,3.71*u,-b*.17);
    }
  }
  return soften(f.geometry());
}
