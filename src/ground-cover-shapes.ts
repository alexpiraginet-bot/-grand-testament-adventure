import * as THREE from 'three/webgpu';
import {rng} from './world-layout.ts';
import type {CoverKind} from './ground-cover-layout.ts';

const tau=2*Math.PI;

/** All dimensions are metres. Colours are linear multipliers of the tint at
 * each planting point. A blade's flexible tip has a nonzero bend distance. */
class Shape {
  positions:number[]=[];
  rgb:number[]=[];
  bend:number[]=[];
  index:number[]=[];
  at(x:number,y:number,z:number,k:number,bend=0,brown=0){
    this.positions.push(x,y,z);
    this.rgb.push(k*(1+.17*brown),k*(1-.06*brown),k*(1-.26*brown));
    this.bend.push(Math.min(bend,Math.max(0,y)*.175));
    return this.bend.length-1;
  }
  face(i:number,j:number,k:number){
    this.index.push(i,j,k);
  }
  quad(i:number,j:number,k:number,l:number){
    this.index.push(i,j,k,i,k,l);
  }
  geometry(kind:CoverKind){
    const geo=new THREE.BufferGeometry();
    geo.name='ground-cover-'+kind;
    geo.setAttribute('position',new THREE.Float32BufferAttribute(this.positions,3));
    geo.setAttribute('color',new THREE.Float32BufferAttribute(this.rgb,3));
    geo.setAttribute('bend',new THREE.Float32BufferAttribute(this.bend,1));
    geo.setIndex(this.index);
    geo.computeVertexNormals();
    geo.computeBoundingSphere();
    return geo;
  }
}

// Extend one irregular skirt into the soil and leave it open below.
// Only the light-catching bevel needs a second ring of vertices.
function chips(f:Shape,low:boolean){
  const rngStone=rng(3425);
  function chip(x:number,z:number,rx:number,rz:number,h:number,count:number,value:number){
    const base:number[]=[],rim:number[]=[];
    for(let i=0;i<count;i++){
      const a=tau*(i+.24*rngStone())/count;
      const dx=Math.cos(a)*rx*(.78+.32*rngStone()),dz=Math.sin(a)*rz*(.75+.42*rngStone());
      const height=h*(.42+.38*rngStone());
      const color=value*(.77+.38*rngStone());
      base.push(f.at(x+dx*1.08,-h*.32,z+dz*1.11,color*.21));
      rim.push(f.at(x+dx*.71+rx*.11,height,z+dz*.77,color*1.06));
    }
    const mid=f.at(x+rx*.13,h*.91,z-rz*.06,1.12*value);
    for(let i=0;i<count;i++){
      const j=(i+1)%count;
      f.quad(base[i],rim[i],rim[j],base[j]);
      f.face(rim[i],mid,rim[j]);
    }
  }
  chip(-.006,0,.034,.024,.025,low?5:7,1);
  if(!low)chip(.048,-.013,.014,.011,.012,4,.77);
}

function straw(f:Shape,low:boolean){
  // Narrow reed stems taper and split at one end. Their underside touches
  // the triangle close to the centre, while the ends curl up slightly.
  function shaft(x:number,z:number,a:number,length:number,w:number,tint:number){
    const c=Math.cos(a),s=Math.sin(a);
    const at=(u:number,v:number,h:number,color:number)=>f.at(
      x+length*c*u+w*s*v,h,z-length*s*u+w*c*v,tint*color);
    const start=at(-.51,-.75,.0049,.84),edge=at(-.49,.82,.0061,1.03);
    const center=at(.01,-1,.002,.58),seam=at(.03,.91,.0037,.81);
    const cut=at(.506,-.63,.009,1.26),tip=at(.42,.58,.0085,1.07);
    f.quad(start,edge,seam,center);f.quad(center,seam,tip,cut);
    if(!low)f.face(tip,at(.54,1.28,.013,1.34),at(.32,.29,.0064,.97));
  }
  shaft(0,0,.05,.164,.0039,1);
  shaft(-.008,-.024,.54,.095,.0032,.83);
  if(!low)shaft(.018,.032,-.67,.068,.0028,.62);
}

function litter(f:Shape,low:boolean){
  const stem=f.at(-.048,.003,0,.58);
  const folded=f.at(-.025,.002,-.001,.78);
  const spine=f.at(.007,.005,.002,.95);
  const end=f.at(.042,.011,.005,1.12);
  const tip=f.at(.057,.023,.002,1.24,.002);
  for(const side of [-1,1]){
    const k=side>0?.76:.98;
    const base=f.at(-.03,.004,.007*side,.65*k);
    const edge=f.at(.006,.009,.014*side,.95*k);
    const curl=f.at(.032,.016,.009*side+.003,1.14*k,.001);
    if(side>0){
      f.face(stem,base,folded);f.quad(folded,base,edge,spine);
      f.quad(spine,edge,curl,end);f.face(end,curl,tip);
    }else{
      f.face(stem,folded,base);f.quad(folded,spine,edge,base);
      f.quad(spine,end,curl,edge);f.face(end,tip,curl);
    }
    if(!low&&side>0){
      const a=f.at(-.025,.002,.038,.74),b=f.at(-.012,.006,.026,1.13);
      const c=f.at(.009,.003,.038,.69),d=f.at(.012,.011,.026,.92);
      f.quad(a,c,d,b);f.face(c,f.at(.031,.012,.023,1.24),d);
    }
  }
}

// Tapered grass blades bend progressively out from a common buried rosette.
// Varying the curvature along the same stem avoids a radial fan silhouette.
function grass(f:Shape,low:boolean){
  const r=rng(1421);
  for(let i=0;i<(low?7:15);i++){
    const a=i*2.39996+r()*.31,c=Math.cos(a),s=Math.sin(a);
    // Older outer blades arch over and dry at the tip. Only the younger
    // shoots reach their maximum height at the end of the leaf.
    const outer=i%3===1||i===0;
    const spread=outer?.093+r()*.043:.026+r()*.067;
    const h=outer?.074+r()*.071:(.246-.93*spread)*(.69+r()*.36);
    const width=.0034+r()*.0047,tip=.016+r()*.013;
    const twist=r()*.032-.016,k=.79+.49*r(),brown=(outer?.56:.1)+.57*r();
    const crown=outer?.66+.22*r():.89+.08*r();
    const point=outer?.14+r()*.44:.766+.3*r();
    const at=(u:number,v:number,y:number,value:number,bend:number)=>{
      const x=(outer?.018:.013)+.99*spread*u;
      const z=width*v+twist*u*u;
      return f.at(x*c+z*s,y*h,x*s-z*c,k*value,bend,brown*u);
    };
    const a0=at(0,-.86,-.071,.25,0),a1=at(0,.86,-.071,.26,0);
    const mid0=at(.27,-1,outer?.7:.51,.92,tip*.23),mid1=at(.27,1,outer?.69:.53,.76,tip*.24);
    f.quad(a0,a1,mid1,mid0);
    const end=at(1,.23,point,1.32,tip);
    if(low)f.face(mid0,mid1,end);
    else{
      const head0=at(.63,-.58,crown,1.12,tip*.68),head1=at(.63,.49,crown-.012,.98,tip*.7);
      f.quad(mid0,mid1,head1,head0);
      f.face(head0,head1,end);
    }
  }
  if(low)return;
  // Two dried seed heads above the blades.
  for(const sign of [-1,1]){
    const k=sign<0?.93:.78;
    const stem=(x:number,y:number,z:number,b:number)=>f.at(x*sign,k*y,z,b,y>0?y*y*.43:0,.79);
    const a=stem(.003,-.009,-.001,.28),b=stem(.003,-.009,.002,.27);
    const c=stem(.024,.207,.0017,1.04),d=stem(.024,.207,-.0016,.95);
    f.quad(a,b,c,d);
    for(let i=0;i<6;i++){
      const side=i%2?-1:1,x=.024+i*.0025,y=.205+i*.0072;
      f.face(stem(x,y,0,1),stem(x+.003,y+.009,.004*side,1.46),
        stem(x+.011,y+.025,.01*side,1.29));
    }
  }
}

function herbs(f:Shape,low:boolean){
  const r=rng(2321);
  for(let i=0;i<(low?6:10);i++){
    const a=i*2.39996+r()*.4,ca=Math.cos(a),sa=Math.sin(a);
    const spread=.055+r()*.069;
    const peak=.174-spread*.95;
    const h=.016+r()*.024,k=.8+r()*.45;
    const at=(u:number,v:number,y:number,value:number,bend:number)=>f.at(
      u*spread*ca+v*h*sa,y,u*spread*sa-v*h*ca,k*value,bend);
    const stem=at(.03,0,-.012,.21,0),mid=at(.6,0,peak*.78,.86,.003);
    const tip=at(1,.105,peak*(.68+r()*.45),1.06,.008);
    for(const side of [-1,1]){
      const left=at(.49,.75*side,peak*.62,.64,.002);
      const right=low?tip:at(.78,.61*side,peak*.83,1.13,.005);
      if(side<0){
        f.face(stem,left,mid);f.face(mid,left,right);
        if(!low)f.face(mid,right,tip);
      }else{
        f.face(stem,mid,left);f.face(mid,right,left);
        if(!low)f.face(mid,tip,right);
      }
    }
  }
}

export function groundShape(kind:CoverKind,low:boolean){
  const shape=new Shape();
  if(kind==='stone')chips(shape,low);
  if(kind==='straw')straw(shape,low);
  if(kind==='leaf')litter(shape,low);
  if(kind==='grass')grass(shape,low);
  if(kind==='herb')herbs(shape,low);
  return shape.geometry(kind);
}
