import {tint,type V} from './village-geometry.ts';
import {rng} from './world-layout.ts';
import type {Detail,Panels} from './lake-quay-buildings.ts';
import {pointAt,type Piece,type Quay} from './lake-quay-layout.ts';

const tau=2*Math.PI;
const bark=tint(0xe8c28e,1.38),old=tint(0x947351,1.23);
const yellow=tint(0xc78737,1.65),sand=tint(0xffddab,1.69);
const shades=[0x687030,0x5e783b,0x748949,0x667039,0x96a24c,0x937737];

/** Arching date fronds. Each pair of pinnae is rooted on a shared rib,
 * and tapers independently, opening real gaps in the shadow of the crown. */
export function palm(b:Panels,p:Piece,detail:Detail){
  const rand=rng(18236+p.seed),{wood,leaves}=b,h=p.h,close=detail.near;
  const k=close&&!detail.mobile?1:.72;
  const end=close?Math.round(h*5.4):6;
  const profile:number[][]=[[.236,-.29,.36],[.263,.08,.61]];
  for(let i=1;i<=end;i++){
    const v=i/end,y=.08+v*(h-.08),r=.179+.055*Math.pow(v,9)+.067*Math.exp(-7*v)+.006*Math.sin(i*3);
    if(close)profile.push([r-.014,y-.049,.56]);
    profile.push([r+.019,y,1.025]);
  }
  wood.lathe(0,0,0,profile,bark,close?10:6);
  const count=close?Math.round(k*21):13;
  for(let j=0;j<count;j++){
    const age=j/(count-1),a=2.39996*j+rand()*.33;
    const radius=.85+(2.23+rand()*.419)*Math.sin(age*2.071),lift=1.61+rand()*.39-3.73*age;
    const c=Math.cos(a),s=Math.sin(a),curve=.779+.369*rand();
    const twist=.168*(rand()-.5),bright=age<.24?4:age>.87?5:Math.floor(rand()*4);
    const col=tint(shades[bright],1.18+rand()*.39);
    function at(u:number,v=0,d=0):V{
      const r=radius*u,w=v+twist*u;
      return [r*c-w*s,h-.23+lift*u+curve*4*u*(1-u)+d,r*s+w*c];
    }
    const n=close?Math.round(9*k):5;
    for(let i=0;i<n;i++){
      const u=i/n,v=(i+1)/n,w=close?.029:.019+.304*Math.sin(u*Math.PI);
      const W=close?.026:.019+.304*Math.sin(v*Math.PI);
      leaves.quad(at(u,w),at(v,W),at(v,-W),at(u,-w),col,radius/n,w*2,u,0,[.62,.84,1,.82]);
    }
    if(!close)continue;
    wood.pole([0,h-.386,0],at(.161),.075,age>.89?old:bark,5,.44);
    const pairs=Math.round(k*(14+5*radius/3));
    for(let i=0;i<pairs;i++)for(const sign of [-1,1]){
      const u=.128+i/pairs*.854;
      const v=Math.sin(Math.PI*u),span=(.034+.478*v)*(.77+.3*rand());
      const w=span*sign,bend=-span*(.363+.74*age+.27*rand());
      const line=Math.min(1.02,u+.047+v*.089);
      const feather=tint(shades[bright],1.06+.612*rand());
      const edge=.034/k;
      leaves.quad(at(u),at(u+edge),at(line+.011,w*.973,bend+.022),at(line,w,bend),
        feather,radius*edge,span,u,0,[.56,.72,1,.86]);
    }
  }
  if(close)for(let j=0;j<4;j++){
    const a=tau*(j+.35)/4,x=.358*Math.cos(a),z=.358*Math.sin(a),y=h-.647-rand()*.317;
    wood.pole([0,h-.116,0],[x,y,z],.032,bark,5,.5);
    for(let i=0;i<9;i++){
      const u=i*2.395,dx=.116*Math.cos(u),dz=.116*Math.sin(u);
      leaves.lathe(x+dx,y-.042*i,z+dz,[[.015,0],[.072,.103],[.082,.18],[.008,.251]],yellow,5);
    }
  }
}

/** Individual rough paving at the workbenches with dark contact shading.
 * Four vertices sample the same triangular heightfield as the player.
 * Keep the road, wet foreshore and original pier entrance unobstructed. */
export function apron(b:Panels,p:Piece,q:Quay,detail:Detail){
  if(!detail.near||p.kind==='rack')return;
  const {paving,leaves,stone}=b,rand=rng(38187+p.seed);
  const h=(x:number,z:number)=>{const u=pointAt(p,x,z);return q.at(u.x,u.z)-p.y;};
  const a=p.w*.5,c=p.d*.5;
  if(p.kind!=='palm'){
    const dx=.632,dz=.487,nx=Math.round(p.w/dx)+1,nz=Math.round(p.d/dz)+1;
    const offset=p.kind==='hoist'?-.71:0;
    for(let j=0;j<nz;j++){
      const z=(j-nz/2)*dz;
      for(let i=0;i<nx;i++){
        const x=(i-nx/2+(j%2?.23:-.23))*dx+offset;
        if((i===0||j===0||j===nz-1||i===nx-1)&&rand()<.43)continue;
        const u=dx*(.93+rand()*.057),v=dz*(.945+rand()*.046);
        const ht=.012+rand()*.013;
        const at=(x:number,z:number):V=>[x,h(x,z)+ht,z];
        const tone=(x:number,z:number)=>{
          const border=Math.max(Math.abs(x-offset)-a,Math.abs(z)-c);
          if(p.kind==='shed'){
            const edge=Math.min(z+c-.36,a-Math.abs(x)-.31);
            return .28+.58*Math.min(1,Math.abs(edge)*1.18)+.19*z/c;
          }
          return border>0?.98:p.kind==='shade'?.744:.469;
        };
        paving.quad(at(x,z+v),at(x+u,z+v),at(x+u,z),at(x,z),tint(q.stone,1.68+rand()*.58),
          u,v,x,-z,[tone(x,z+v),tone(x+u,z+v),tone(x+u,z),tone(x,z)]);
      }
    }
  }
  const count=p.kind==='palm'?13:6;
  for(let j=0;j<count;j++){
    const angle=tau*rand(),r=.31+.481*rand(),s=.039+.072*rand();
    const tree=p.kind==='palm';
    const x=tree?Math.cos(angle)*r:(a+rand()*.421)*(j%2?1:-1);
    const z=tree?Math.sin(angle)*r:(rand()-.633)*c*2;
    const y=h(x,z);
    stone.lathe(x,y,z,[[s*.98,-.036,.44],[s,.027],[s*.68,s*.501],[0,s*.58]],j%3?sand:tint(q.stone),6);
    if(j%3===0)continue;
    for(let k=0;k<7;k++){
      const t=2.39*k,w=Math.sin(t)*.014,v=Math.cos(t)*.014;
      const u=.078+rand()*.225,l=.055+.23*rand();
      const xx=x+u*Math.cos(t),zz=z+u*Math.sin(t);
      leaves.quad([x-w,y-.02,z+v],[x+w,y-.02,z-v],[xx+.14*w,y+l,zz-.14*v],
        [xx-.14*w,y+l,zz+.14*v],tint(shades[(j+k)%6],1.47),.02,l,0,0,[.29,.27,1,.92]);
    }
  }
}

/** Gravel spits and sedges follow the waterline measured on the same
 * terrain. These are loose ground cover outside the approach road. */
export function foreshore(b:Panels,q:Quay,detail:Detail){
  const rand=rng(18881+q.index),{stone,leaves}=b,n=detail.mobile?15:26;
  for(const side of [-1,1])for(let i=0;i<n;i++){
    const u=side*(4.15+19*rand());
    let v=3.1;
    while(v<22&&q.at(u,v)>.126)v+=.61;
    if(v>=22)continue;
    for(let j=0;j<5;j++){
      const x=u+rand()*1.17,z=v+rand()*2.66-1.35,y=q.at(x,z);
      if(y<-.16||y>.245)continue;
      const r=.041+rand()*.169,k=.053+rand()*.056;
      const col=tint(rand()>.53?q.stone:0xc6ae94,1.01+rand()*.61);
      stone.lathe(x,y,z,[[r*.89,-.062,.43],[r,.01,.81],[r*.61,k*.76],[.001,k]],col,6);
    }
    if(rand()>.61)continue;
    for(let j=0;j<17;j++){
      const a=tau*rand(),c=Math.cos(a),s=Math.sin(a),r=.259*rand();
      const x=u+r*c,z=v+.66+r*s,y=q.at(x,z);
      if(y<-.16||y>.23)continue;
      const col=tint(shades[j%6],1.19+rand()*.52);
      const h=.219+.674*rand(),w=.012+.009*rand(),bend=.38-r;
      const pt=(k:number,l:number):V=>[x+c*bend*k*k+s*l,y-.055+h*k,z+s*bend*k*k-c*l];
      leaves.quad(pt(0,-w),pt(0,w),pt(.61,w),pt(.61,-w),col,2*w,h*.61,0,0,[.26,.25,.8,.87]);
      leaves.quad(pt(.61,-w),pt(.61,w),pt(1,.002),pt(1,0),col,2*w,h*.39,0,.61,[.87,.8,1,1]);
    }
  }
}
