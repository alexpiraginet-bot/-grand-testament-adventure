// Local prototypes. The two shelters share their timber structure. A distant
// prototype retains the same profile and bakes the coarser material colours.
import {Faces,block,tint,type V} from './village-geometry.ts';
import {hang,type Breeze} from './quarter-cloth.ts';
import {soften} from './quarter-curves.ts';
import {rng} from './world-layout.ts';
import type {RoofUse} from './roof-life-layout.ts';
import type {BufferGeometry} from 'three/webgpu';

const stick=tint(0xe3bc91,1.29),aged=tint(0x986a4a),twine=tint(0xffd895,1.76);
const cord=tint(0x966d49,.84),underdye=tint(0x88593e),washed=tint(0xffebc7,1.19);
const signs=[-1,1];
const pitch=(z:number)=>2.102+z*.106;

// At several hundred metres two crossed strips preserve the readings of
// a post from either side. The distant batch is two-sided.
function upright(f:Faces,x:number,z:number,h:number,r:number){
  f.quad([x-r,0,z],[x+r,0,z],[x+r*.75,h,z],[x-r*.75,h,z],aged,2*r,h);
  f.quad([x,0,z-r],[x,0,z+r],[x,h,z+r*.75],[x,h,z-r*.75],aged,2*r,h);
}

function frame(f:Faces,far:boolean,small:boolean){
  for(const a of signs){
    const x=a*1.306;
    for(const b of signs){
      const z=b*.762,y=pitch(z);
      if(far){upright(f,x,z,y,.077);continue;}
      f.pole([x+.039*a,-.009,z-.034*b],[x,y-.013,z],.078,stick,small?5:7,.74);
      f.pole([x,y-.573,z],[x-a*.424,y-.092,z],.043,stick,5,.88);
      if(!small)for(let i=0;i<3;i++){
        f.lathe(x,y-.169+i*.021,z,[[.063,0],[.078,.01],[.069,.021]],i===1?stick:twine,7);
      }
    }
    if(far)continue;
    const z=a*.762,y=pitch(z);
    f.pole([-1.617,y-.071,z],[1.6,y-.066,z-.01],.079,stick,7,.86);
    f.pole([x,pitch(-.973)-.058,-.973],[x,pitch(.965)-.052,.965],.069,stick,6,.91);
  }
}

function rushes(f:Faces,far:boolean,small:boolean){
  // Two woven screens meet on a seam and turn down along one side.
  const r=rng(1184),strips=far?3:small?19:35;
  const strand=(x:number,z:number):V=>[x,pitch(z)-.015+.027*Math.sin(x*8.42)+.009*Math.cos(13*x+3*z),z];
  for(let i=0;i<strips;i++){
    const x=-1.525+i*3.05/strips,X=x+3.05/strips-(far?0:i%6?.004:.012);
    const z=far?-.951:-.93-.09*r(),Z=far?.972:.88+.148*r();
    const color=far?tint(0xb79759,.83+.17*r()):tint(0xf8d48c,1.7+1.11*r());
    const dx=X-x;
    f.quad(strand(x,Z),strand(X,Z),strand(X,z),strand(x,z),color,dx,Z-z,x,-Z);
    if(far)continue;
    const a=strand(x,Z),b=strand(X,Z);
    f.quad([x,a[1]-.048,Z],[X,b[1]-.037,Z],b,a,color,dx,.045,x,0,[.63,.62,.91,.94]);
    if(!small&&i%2)f.pole(a,strand(x,z),.014,color,4,1.18);
  }
  // Lash the reeds together across their grain, following the uneven mat.
  if(!far)for(const z of [-.751,-.211,.356,.754]){
    const along=(x:number,v:number):V=>{
      const p=strand(x,z+.006*Math.sin(8*x)+v);
      p[1]+=.013;
      return p;
    };
    for(let i=0;i<strips;i++){
      const a=-1.525+i*3.05/strips,b=a+3.05/strips;
      f.quad(along(a,.012),along(b,.012),along(b,-.012),along(a,-.012),cord,b-a,.024,a,0);
    }
  }
  const top=(z:number)=>pitch(z)-.04;
  const panels=far?1:small?7:13;
  for(let i=0;i<panels;i++){
    const z=-.708+i*1.435/panels,Z=z+1.435/panels-.004;
    const color=far?tint(0x947547):tint(0xfad68d,1.24+.67*r());
    const x=-1.363,len=1.11+r()*.054;
    f.quad([x,top(z)-len,z],[x,top(Z)-len,Z],[x,top(Z),Z],[x,top(z),z],color,Z-z,len,z,0,[.89,.89,.61,.62]);
  }
}

const warp=(u:number,v:number):V=>{
  const x=3.03*(u-.5),z=1.891*(v-.5);
  const sag=Math.max(0,1-(x/1.31)**2)*Math.max(0,1-(z/.76)**2);
  const loose=Math.max(0,Math.abs(z)-.76);
  const y=pitch(z)-.144*sag+.021*Math.sin(34*u+2*v)*sag-loose*(.257+.114*Math.cos(22*u));
  return [x,y,z];
};
function linen(f:Faces,far:boolean,small:boolean){
  const cols=far?4:small?16:28,rows=far?2:small?7:10;
  for(let i=0;i<cols;i++){
    const u=i/cols,U=(i+1)/cols,x=3.03*u,w=3.03/cols;
    const edge=Math.min(i+.5,cols-.5-i)/cols;
    const stripe=edge<.033||edge>.075&&edge<.112;
    const color=far?tint(0xe5d0ac,.79):stripe?underdye:washed;
    for(let j=0;j<rows;j++){
      const v=j/rows,V=(j+1)/rows;
      f.quad(warp(u,V),warp(U,V),warp(U,v),warp(u,v),color,w,1.891/rows,x,-1.891*V);
    }
    const point=(a:number,t:number):V=>{
      const [x,y,z]=warp(a,1);
      const wave=Math.sin(a*49)*.018;
      return [x+.042*t*t,y-t*(.247+.059*Math.sin(a*3.32)+wave),z+(.047+wave)*t];
    };
    if(far){f.quad(point(u,1),point(U,1),point(U,0),point(u,0),color,w,.286);continue;}
    for(const [a,b,col] of [[0,.71,color],[.71,.83,underdye],[.83,.93,washed],[.93,1,color]] as const){
      f.quad(point(u,b),point(U,b),point(U,a),point(u,a),col,w,(b-a)*.273,x,-.273*b,[.81,.8,.94,.91]);
    }
    if(!small){
      const at=point((u+U)/2,1),[a,b,c]=at;
      const drop=.052+.019*Math.sin(i*1.52)+.008*Math.cos(i*6.4);
      f.quad([a-.011,b-drop,c],[a+.003,b-drop,c],[a+.012,b+.002,c],at,color,.014,drop);
    }
  }
}

const cordAt=(x:number):V=>{
  const f=x/2.9+.5,curve=Math.sin(f*Math.PI);
  return [x,1.835-.165*f-.14*curve,.068*curve];
};
function posts(f:Faces,far:boolean,small:boolean){
  for(const sign of signs){
    const x=1.45*sign,y=cordAt(x)[1];
    if(far){upright(f,x,0,y+.12,.047);continue;}
    f.pole([x-sign*.04,-.009,.01],[x,y+.128,0],.059,stick,small?5:7,.73);
    f.lathe(x,y-.034,0,[[.04,0],[.061,.012],[.064,.056],[.043,.068]],twine,7);
    f.pole([x,y,0],[x+sign*.046,y-.366,.055],.011,twine,5,.61);
  }
  const n=far?4:12;
  for(let i=0;i<n;i++){
    const a=cordAt(2.9*(i/n-.5)),b=cordAt(2.9*((i+1)/n-.5));
    if(far){
      f.quad([a[0],a[1]-.021,a[2]],[b[0],b[1]-.021,b[2]],b,a,cord,.725,.021);
    }else f.pole(a,b,.013,twine,4,1);
  }
}

function washing(f:Faces,far:boolean,small:boolean){
  const m=far?2:small?9:16,n=far?1:small?6:9;
  const panels=[[-1.312,.752,.889,0xb57b5b],[-.471,.871,1.194,0xeedbad],[.535,.785,.671,0x798f93]];
  for(const [a,w,h,dyed] of panels){
    const at=(u:number,v:number):V=>{
      const [x,y,z]=cordAt(a+w*u);
      const fold=.03*Math.cos(23*u+v)+.028*Math.sin(11*u-v);
      return [x+.026*v*Math.cos(8*u),y+.009-v*(h+.022*Math.sin(u*21)),z+.01+v*(fold+.044+.028*Math.sin(u*5.7))];
    };
    for(let i=0;i<m;i++)for(let j=0;j<n;j++){
      const u=i/m,U=(i+1)/m,v=j/n,V=(j+1)/n;
      const edge=Math.min(i,m-i-1),stripe=j===n-2||edge===1;
      const tone=far?tint(dyed,.84):stripe?underdye:j===n-1||edge===0?washed:tint(dyed,1.56);
      f.quad(at(u,V),at(U,V),at(U,v),at(u,v),tone,w/m,h/n,u*w,-V*h);
      if(!far&&j===0){
        const tuck=(q:number):V=>{
          const [x,y,z]=at(q,0);
          return [x,y-.144+.013*Math.cos(q*16),z-.058+.006*Math.sin(q*21)];
        };
        f.quad(tuck(U),tuck(u),at(u,0),at(U,0),tone,w/m,.144,u*w,0);
      }
    }
  }
}

function vessels(f:Faces,far:boolean,small:boolean){
  for(const [x,z,s,c] of [[-.444,-.145,1,0xe4a373],[.038,.108,.752,0xffd3ad],[.474,-.234,.69,0xbc724f]]){
    const tone=tint(c,far?.76:2.04),rim=tint(0x884124);
    const profile=far?[[.13,0,.52],[.266,.41],[.079,.69],[.111,.794],[.005,.782,.07]]:
      [[.114,0,.43],[.12,.065,.64],[.192,.17,.81],[.26,.36],[.266,.44],[.247,.51],[.169,.592],
       [.092,.678],[.084,.738],[.127,.761],[.114,.795],[.084,.793,.74],[.077,.669,.08],[.003,.615,.015]];
    f.lathe(x,-.004,z,profile.map(([r,y,ao])=>[r*s,y*s,ao??1]),tone,far?5:small?10:16);
    if(far)continue;
    f.lathe(x,0,z,[[.264*s,.443*s],[.253*s,.508*s]],rim,small?10:16);
    for(const side of signs){
      const points:V[]=[[.219,.52],[.268,.597],[.226,.694],[.126,.718],[.074,.691]].map(([u,y])=>[x+side*s*u,y*s,z]);
      for(let i=1;i<points.length;i++)f.pole(points[i-1],points[i],.021*s,tone,small?4:6,.94);
    }
  }
}

function mat(f:Faces,far:boolean,small:boolean){
  const rush=far?tint(0xb48854):tint(0xf5c986,2.71);
  f.box(block(0,.008,0,2.04,.02,1.135),rush);
  f.pole([.903,.135,-.581],[.903,.135,.58],.128,rush,far?5:small?7:10,1);
  if(far)return;
  for(const z of [-.406,.354]){
    f.pole([.903,.135,z],[.903,.135,z+.039],.133,cord,8,1);
    f.box(block(-.135,.02,z,1.745,.009,.035),underdye);
  }
  const r=rng(5905);
  for(let i=0;i<(small?7:14);i++){
    const x=-.786+(i%7)*.226+.049*r(),z=(i<7?.082:-.214)+.101*r(),s=.65+.42*r();
    f.lathe(x,.017,z,[[.065*s,0,.6],[.083*s,.065*s],[.054*s,.105*s],[.006*s,.128*s]],
      tint(i%3?0xd7913d:0x814233,1.56+r()),6);
  }
}

export type RoofPart={
  title:string;uses:RoofUse[];far:boolean;geometry:BufferGeometry;
  layer:'wood'|'reed'|'linen'|'clay'|'distance';wind?:Breeze;
};
export function buildRoofArt(mobile:boolean){
  const items:RoofPart[]=[];
  const wood=new Faces(.72),canopy=new Faces(.57),rack=new Faces(.69),cane=new Faces(1.51);
  const cloth=new Faces(.52),clay=new Faces(.59),surface=new Faces(.92);
  frame(wood,false,mobile);linen(canopy,false,mobile);rushes(cane,false,mobile);
  posts(rack,false,mobile);washing(cloth,false,mobile);
  vessels(clay,false,mobile);mat(surface,false,mobile);
  const fabric=soften(canopy.geometry()),wash=soften(cloth.geometry());
  items.push(
    {title:'Madeiramento',uses:['reeds','linen'],far:false,geometry:wood.geometry(),layer:'wood'},
    {title:'Coberta de caniço',uses:['reeds'],far:false,geometry:cane.geometry(),layer:'reed'},
    {title:'Pano de sombra',uses:['linen'],far:false,geometry:fabric,layer:'linen',
      wind:hang(fabric,(_,y,z)=>z>.919?Math.min(.645,Math.max(0,(pitch(.945)-.058-y)*2.25)):0,2.42)},
    {title:'Estacas do varal',uses:['line'],far:false,geometry:rack.geometry(),layer:'wood'},
    {title:'Panos no varal',uses:['line'],far:false,geometry:wash,layer:'linen',
      wind:hang(wash,(x,y)=>Math.min(1,Math.max(0,cordAt(x)[1]-y-1e-4)),1.29)},
    {title:'Talhas no terraço',uses:['jars'],far:false,geometry:clay.geometry(),layer:'clay'},
    {title:'Esteira de secagem',uses:['mat'],far:false,geometry:surface.geometry(),layer:'reed'},
  );
  for(const kind of ['reeds','linen','line','jars','mat'] as const){
    const f=new Faces();
    if(kind==='reeds'||kind==='linen')frame(f,true,mobile);
    if(kind==='linen')linen(f,true,mobile);
    if(kind==='reeds')rushes(f,true,mobile);
    if(kind==='line'){posts(f,true,mobile);washing(f,true,mobile);}
    if(kind==='jars')vessels(f,true,mobile);
    if(kind==='mat')mat(f,true,mobile);
    items.push({title:'Terraços distantes / '+kind,uses:[kind],far:true,geometry:f.geometry(),layer:'distance'});
  }
  return items;
}
