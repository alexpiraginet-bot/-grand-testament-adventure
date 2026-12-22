import * as THREE from 'three/webgpu';
import {rng} from './world-layout.ts';

export type Cargo='bread'|'figs';
export type CargoDetail=0|1|2;
const turn=2*Math.PI;
type Point=[number,number,number];
const shade=(hex:number)=>new THREE.Color(hex);
const cane=shade(0xb38c58),willow=shade(0xc6a978),reed=shade(0x966640),cord=shade(0xb99767),
  madder=shade(0x713e30),lining=shade(0x754631),leaf=shade(0x606d35),stem=shade(0x93894c);
const radius=(t:number)=>.708+.255*t*(1.68-.68*t);
const oval=(a:number,r:number,y:number):Point=>[165*r*Math.cos(a),y,126*r*Math.sin(a)];

/** All measurements are in mm for the reference basket. The three final
 * axes are fitted to a pair of hands in the bind frame of the chest. */
class Weave {
  xyz:number[]=[];
  color:number[]=[];
  index:number[]=[];
  point(x:number,y:number,z:number,c:THREE.Color,k:number){
    this.xyz.push(x/165,y/130-.5,z/126);
    this.color.push(c.r*k,c.g*k,c.b*k);
  }
  surface(n:number,rows:number,draw:(a:number,j:number)=>void){
    const start=this.xyz.length/3;
    for(let j=0;j<=rows;j++)for(let i=0;i<n;i++){
      draw(turn*i/n,j);
      if(j<rows){
        const a=start+n*j+i,b=start+n*j+(i+1)%n;
        this.index.push(a,a+n,b,b,a+n,b+n);
      }
    }
  }
  // A cane has a flattened elliptical cross-section. The vertices are
  // shared around each loop so grazing light follows the braided fibres.
  strand(path:(u:number)=>Point,n:number,r:number,width:number,c:THREE.Color,upright=false){
    const a=new THREE.Vector3(),b=new THREE.Vector3(),t=new THREE.Vector3(),p=new THREE.Vector3();
    const up=upright?new THREE.Vector3(0,0,1):new THREE.Vector3(0,1,0);
    const start=this.xyz.length/3,sides=upright?4:6;
    for(let i=0;i<(upright?n+1:n);i++){
      const u=i/n;
      p.fromArray(path(u));
      t.fromArray(path(u+.0001)).sub(a.fromArray(path(u-.0001))).normalize();
      a.crossVectors(up,t).normalize();b.crossVectors(t,a);
      for(let j=0;j<sides;j++){
        const d=j*turn/sides,x=r*Math.cos(d),y=width*Math.sin(d);
        this.point(p.x+a.x*x+b.x*y,p.y+a.y*x+b.y*y,p.z+a.z*x+b.z*y,c,
          (.79+.13*Math.cos(d)+.08*Math.sin(u*turn*6)+.04*Math.sin(u*turn*21)));
        if(i===n)continue;
        const h=start+i*sides,k=start+(upright?i+1:(i+1)%n)*sides,q=(j+1)%sides;
        this.index.push(h+j,h+q,k+j,k+j,h+q,k+q);
      }
    }
  }
  finish(){
    const g=new THREE.BufferGeometry();
    g.setAttribute('position',new THREE.Float32BufferAttribute(this.xyz,3));
    g.setAttribute('color',new THREE.Float32BufferAttribute(this.color,3));
    g.setIndex(this.index);g.computeVertexNormals();g.computeBoundingSphere();
    return g;
  }
}

function wicker(g:Weave,level:CargoDetail){
  const n=level===2?14:level===1?20:32;
  const courses=10,stakes=24,rnd=rng(9713);
  type Row=[number,number,THREE.Color,number];
  const side:Row[]=[[.001,1,reed,.37],[.67,1,reed,.52],[.71,5,cane,.70]];
  if(level===0){
    // A recessed inner liner receives the contact shadows visible between
    // alternating willow courses. Ruddy dyed rushes run around the wall.
    side.push([.79,41,lining,.51],[.90,113,lining,.47],[.936,122,reed,.64]);
    for(let i=0;i<stakes;i++)g.strand(t=>{
      const a=turn*i/stakes+.045*t;
      return oval(a,radius(t)-.022,5+119*t);
    },6,3.3,3.3,i%4===0?willow:reed,true);
    for(let i=0;i<courses;i++){
      const t=(i+.5)/courses;
      const col=i===3||i===7?madder:i===4||i===6?willow:cane;
      const base=col.clone().multiplyScalar(.84+rnd()*.24);
      g.strand(u=>{
        const a=turn*u+.045*t;
        const r=radius(t)-.022+.026*Math.cos(u*Math.PI*stakes+i*Math.PI);
        return oval(a,r,5+117*t+.43*Math.cos(a*5));
      },stakes*3,2.95,6.75,base);
    }
    // Two counterposed reeds wind round the edge of the basket.
    for(const half of [0,1])g.strand(u=>{
      const a=turn*u,d=a*23+half*Math.PI;
      return oval(a,.966+.017*Math.cos(d),124.8+2.5*Math.sin(d));
    },138,3.2,3.2,half?cord:willow);
  }else if(level===1){
    for(let k=0;k<=courses;k++){
      const t=k/courses;
      side.push([radius(t),5+114*t,k===3||k===7?madder:k===4||k===6?willow:cane,k%2?.77:1.015]);
    }
    side.push([.98,121,willow,.8],[1,126,cord,1],[.96,131,willow,.99]);
  }else side.push([.86,42,cane,.81],[.945,72,madder,.86],[.998,102,cane,1],[1.02,129,willow,1]);
  side.push([.924,127,reed,.8],[.865,99,lining,.59],[.001,95,lining,.35]);
  g.surface(n,side.length-1,(a,j)=>{
    const [r,h,c,k]=side[j];
    g.point(...oval(a,r,h),c,k*(.96+.04*Math.sin(7*a+j)));
  });
}

/** Slightly blistered bread with a raised, browned edge. The last loaf
 * rests across the overlap of the other two, above the dark liner. */
function loaves(g:Weave,level:CargoDetail){
  const flour=shade(0xe0b27b),toast=shade(0xbb7742),crust=shade(0x874624);
  const circles=[[-42,-16,-.15,.045,1.12],[48,-6,.13,.08,1.07],[-27,22,-.047,-.082,1.02]];
  for(const [i,[cx,cz,tilt,slant,size]] of circles.entries()){
    const y=113+i*18,rnd=rng(187+i);
    const rings=level===0?10:level===1?3:1;
    g.surface(level===0?42:level===1?14:9,4+rings,(a,j)=>{
      const top=j>=4,f=top?Math.max(.003,.94*(1-(j-4)/rings)):j===0?.003:j===1?.91:1;
      const r=size*f*(1+.034*Math.sin(5*a+i)+.022*Math.sin(9*a+1));
      const x=82*r*Math.cos(a),z=70*r*Math.sin(a);
      const dent=top&&j>4&&j<rings+3&&j%2===0&&Math.cos(a*14)>.85;
      const bake=1.25*Math.cos(x*.19)*Math.cos(z*.21)+.94*Math.sin(x*.06+z*.14);
      const rise=16-f*f*7+f*bake+rnd()*2.9-(dent?3.4:0);
      const h=top?rise:j<=1?-10:j===2?-6:4;
      const tint=top&&j>4?flour:j>1?toast:crust;
      const speck=level===0&&top&&rnd()<.095?.52:1;
      const k=(dent?.38:.74+.31*rnd()+.06*bake)*speck*(i===0?.78:.99);
      g.point(cx+x,y+h+tilt*x+slant*z+1.7*f*Math.sin(a*6+i),cz+z,tint,k);
    });
  }
}


const skins=[0x573b48,0x747749,0x433649,0x774749,0xa38244].map(shade);
function harvest(g:Weave,level:CargoDetail){
  const rnd=rng(1167),n=level===0?9:level===1?6:4;
  // Three staggered ellipses. Each stalk leans away from the crown.
  for(const [count,offset,y] of [[15,.70,117],[8,.385,130],[3,.148,142]]){
    for(let i=0;i<count;i++){
      const a=turn*i/count+offset*.52;
      const [x,,z]=oval(a,offset,y);
      const s=.84+.245*rnd(),height=y+rnd()*12;
      const lean=a+1.84*Math.sin(a*4);
      const skin=skins[Math.floor(rnd()*skins.length)];
      const profile=level===0?
        [[1,-22],[17,-16],[22,-3],[21,4],[14,14],[6,21],[3,28],[.4,31]]:
        level===1?[[1,-21],[22,-5],[15,12],[2,25]]:[[20,-8],[18,7],[1,24]];
      g.surface(n,profile.length-1,(u,j)=>{
        const [r,h]=profile[j];
        const width=s*r*(.97+.065*Math.sin(u*5));
        const lift=Math.max(0,h)*.38;
        const col=level===0&&j>5?stem:skin;
        g.point(x+width*Math.cos(u)+lift*Math.cos(lean),height+h*s,z+width*Math.sin(u)+lift*Math.sin(lean),col,
          (.88+.14*Math.cos(u*4)+.049*Math.sin(9*u+j))*(.59+.013*(h+22)));
      });
    }
  }
  if(level===0)for(const a of [.78,3.5,5.49]){
    const [x,,z]=oval(a,.34,0);
    g.surface(7,7,(u,j)=>{
      const v=j/7,l=Math.sin(Math.PI*v);
      const deep=78*v,cross=20*l*Math.cos(u);
      g.point(x+deep*Math.cos(a)-cross*Math.sin(a),161-23*v+9*l+3*l*Math.sin(u),
        z+deep*Math.sin(a)+cross*Math.cos(a),leaf,.8+.15*Math.cos(2*u)+.14*v);
    });
  }
}

export function cargoGeometry(kind:Cargo,level:CargoDetail){
  const g=new Weave();
  wicker(g,level);
  if(kind==='bread')loaves(g,level);else harvest(g,level);
  return g.finish();
}
