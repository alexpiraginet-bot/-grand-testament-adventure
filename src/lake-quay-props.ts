import {Faces,block,tint,type V} from './village-geometry.ts';
import {rng} from './world-layout.ts';
import type {Detail,Panels} from './lake-quay-buildings.ts';
import type {Piece,Quay} from './lake-quay-layout.ts';

const tau=2*Math.PI;
const board=tint(0xffd5a4,1.32),pegs=tint(0x8a5731,1.19),straw=tint(0xffdba6,1.72);
const twine=tint(0xedc38b,1.35),flax=tint(0xffefd0,1.22),shadow=tint(0x312722);
const clay=[0xe59363,0xd27b47,0xf2b376,0xc9774c].map(c=>tint(c,1.32));
type Scheme=Pick<Quay,'index'|'ink'|'trim'>;
const fine=(d:Detail)=>d.near&&!d.mobile;

function jar(f:Faces,x:number,y:number,z:number,h:number,i:number,detail:Detail,ink:number){
  const r=h*(i%2?.302:.266),color=clay[i%4];
  const profile=detail.near?[[.39,0,.48],[.46,.04,.68],[.42,.078],[.93,.354],[1,.575],
    [.918,.673],[.423,.826],[.339,.89],[.337,.951],[.452,.965],[.436,1],[.291,1],
    [.284,.887,.42],[.01,.844,.11]]:[[.42,0,.4],[1,.522],[.365,.858],[.402,1],[.01,.996,.1]];
  const n=fine(detail)?13:detail.near?9:6;
  f.lathe(x,y,z,profile.map(([a,b,c])=>[r*a,h*b,c??1]),color,n);
  if(!detail.near)return;
  f.lathe(x,y,z,[[r*1.005,h*.569],[r*.971,h*.623]],tint(ink,1.11),n);
  for(const side of [-1,1]){
    const handle=(u:number):V=>[x+side*r*(.336+.677*u+.338*Math.sin(Math.PI*u)),
      y+h*(.912-.346*u+.093*Math.sin(Math.PI*u)),z];
    const m=fine(detail)?5:3;
    for(let j=0;j<m;j++)f.pole(handle(j/m),handle((j+1)/m),.038*h,color,5,1.03);
  }
}

function basket(b:Pick<Panels,'reed'|'linen'>,x:number,y:number,z:number,r:number,h:number,detail:Detail){
  const f=b.reed,n=fine(detail)?16:detail.near?11:7;
  f.lathe(x,y,z,[[r*.62,0,.5],[r*.72,h*.1],[r,h*.88],[r*1.029,h*.98],[r*.925,h],
    [r*.89,h*.68,.61],[.006,h*.63,.38]],straw,n);
  if(!detail.near)return;
  for(const a of [.21,.8,.95]){
    const d=r*(.692+.361*a);
    b.linen.lathe(x,y,z,[[d,h*a-.011],[d+.007,h*a],[d,h*a+.012]],twine,n);
  }
  for(let i=0;i<n;i++){
    const a=tau*i/n;
    const spoke=(k:number,v:number):V=>[x+r*k*Math.cos(a),y+h*v,z+r*k*Math.sin(a)];
    f.pole(spoke(.701,.085),spoke(1.03,.934),.009,straw,4);
  }
}

/** Little fork-tailed catches lying across reed trays. Each has a darker
 * dorsal half and a lighter belly. No sprite or separate fish draw call. */
function fish(f:Faces,x:number,y:number,z:number,k:number,flip:number){
  const dorsal=tint(0x597779,1.29),belly=tint(0xdce4cf,1.24),fin=tint(0xa17558,1.13);
  const spot=(u:number,v:number,h:number):V=>[x+flip*u*k,y+h*k,z+flip*v*k];
  const sections=[[.15,.006,.004],[.096,.046,.032],[.018,.058,.041],[-.106,.021,.017],[-.137,.009,.011]];
  for(let i=1;i<sections.length;i++){
    const [a,b,h]=sections[i-1],[c,d,j]=sections[i];
    for(const s of [-1,1])f.quad(spot(a,0,h),spot(a,s*b,0),spot(c,s*d,0),spot(c,0,j),
      s===1?belly:dorsal,a-c,b,0,0,[1,.67,.85,1]);
  }
  for(const s of [-1,1])f.quad(spot(-.129,0,.012),spot(-.124,.01*s,.01),
    spot(-.199,.039*s,.009),spot(-.173,0,.011),fin,.07,.04);
  f.lathe(x+flip*.102*k,y+.024*k,z-flip*.014*k,[[.009*k,0],[.009*k,.009*k],[0,.01*k]],shadow,6);
}
type Goods=Pick<Panels,'reed'|'linen'|'pottery'>;
function produce(b:Goods,x:number,y:number,z:number,r:number,seed:number){
  const fruit=[0x874b46,0xbb723b,0x6e8046,0xb3984c].map(c=>tint(c,1.33));
  const rand=rng(seed+82),f=b.pottery;
  for(let i=0;i<27;i++){
    const angle=2.4*i,rho=.83*r*Math.sqrt(i/27),d=r*(.129+rand()*.072);
    const cx=x+rho*Math.cos(angle),cz=z+rho*Math.sin(angle),h=y+.16*(r-rho);
    f.lathe(cx,h,cz,[[.37*d,-d,.56],[d,-.12*d],[.81*d,.56*d],[.21*d,.95*d],[0,d,.61]],
      fruit[(seed+Math.floor(rand()*3))%4],6);
  }
}
function bolts(f:Faces,x:number,y:number,z:number,q:Scheme,count:number){
  for(let i=0;i<count;i++){
    const c=i%3===1?flax:tint(i%2?q.trim:q.ink,1.26);
    const a=x+Math.sin(i*3.67)*.033,b=y+.061+i*.121;
    f.box(block(a,b,z,.602,.117,.447),c,.62,1);
    for(const s of [-1,1])f.box(block(a+s*.208,b,z,.031,.12,.451),i%3===1?tint(q.ink):flax);
  }
}

/** Contents of both the working hoist and the shore counters. */
export function creel(b:Goods,q:Scheme,detail:Detail,x:number,y:number,z:number,seed:number){
  basket(b,x,y,z,.314,.369,detail);
  if(q.index===2)bolts(b.linen,x,y+.329,z,q,2);
  if(!detail.near)return;
  if(q.index===0)produce(b,x,y+.329,z,.31,seed);
  if(q.index===1||q.index===3){
    for(let i=-1;i<=1;i++)for(let j=0;j<2;j++)
      fish(b.linen,x+.052*j,y+.31+j*.038,z+i*.118,1.08,j?1:-1);
  }
}

export function counter(b:Panels,p:Piece,q:Quay,detail:Detail){
  creel(b,q,detail,.735,.864,.535,p.seed);
  if(q.index===2){
    bolts(b.linen,-.699,.877,.52,q,3);
    if(detail.near)for(let j=0;j<4;j++)
      b.linen.pole([-.34,.913+.069*j,.379],[.154,.913+.069*j,.379],.041,flax,7,1);
  }else{
    const f=b.wood;
    f.box(block(-.564,.888,.506,1.207,.03,.604),board);
    for(let i=0;i<2;i++){
      f.box(block(-.564,.93,.215+.587*i,1.219,.071,.028),pegs);
      f.box(block(-1.158+1.184*i,.93,.507,.035,.071,.608),pegs);
    }
    if(detail.near){
      if(!q.index)for(let i=0;i<2;i++)produce(b,-.847+.557*i,.927,.51,.265,p.seed+i);
      else for(let i=0;i<2;i++)for(let j=0;j<4;j++)
        fish(b.linen,-.834+.518*i,.919+j*.004,.316+.13*j,1.34,i===1?1:-1);
    }
  }
  jar(b.pottery,.273,.864,.77,.363,p.seed,detail,q.ink);
  if(!detail.near)return;
  // Storage below the counter and hanging bundles on the rear rail.
  for(let j=0;j<3;j++)jar(b.pottery,-.717+j*.46,-.039,.55,.63,j+p.seed,detail,q.ink);
  for(let j=0;j<5;j++){
    const x=.62+j*.226,z=-1.19,y=2.843,h=1.76+.132*Math.cos(j*4+p.seed);
    b.linen.pole([x,y,z],[x,h,z],.012,twine,4);
    if(q.index===1||q.index===3){
      for(let i=-1;i<=1;i++)b.linen.pole([x,h,z],[x+.068*i,h-.367,z-.071*i],.018,
        i===0?flax:twine,5,1.85);
    }else{
      b.linen.box(block(x,h+.2,z,.172,.49,.134),tint(j%2?q.trim:q.ink,1.17));
      b.linen.box(block(x,h+.371,z,.179,.036,.142),twine);
    }
  }
}

export function stores(b:Panels,p:Piece,q:Quay,detail:Detail,x=0,z=0,seed=p.seed){
  const {wood,linen}=b;
  for(const u of [-.776,.776])wood.box(block(x+u,-.021,z,.169,.389,1.09),pegs);
  wood.box(block(x,.172,z,2.138,.105,1.074),board,.57,1);
  const mode=(seed+q.index)%3;
  if(mode===0){
    for(let i=-1;i<=1;i++)jar(b.pottery,x+.668*i,.224,z,1+(i===0?.161:0),seed+i+4,detail,q.ink);
  }else{
    // Two layers of slatted cargo cases with securing lashings.
    const a=x-.43;
    for(let j=0;j<(mode===2?2:1);j++){
      const y=.237+j*.49;
      if(detail.near){
        for(let i=0;i<4;i++)wood.box(block(a,y+.062+i*.116,z,1.082,.111,.864),i%3?board:pegs);
        for(const s of [-1,1]){
          const u=a+s*.385;
          linen.box(block(u,y+.231,z,.039,.471,.892),twine);
          for(const t of [-1,1])wood.box(block(a+s*.502,y+.227,z+t*.425,.072,.476,.063),board);
        }
      }else wood.box(block(a,y+.23,z,1.082,.462,.864),board);
    }
    if(mode===1){
      if(q.index===2)bolts(linen,a,.712,z,q,4);
      else creel(b,q,detail,a,.713,z,p.seed);
    }
    jar(b.pottery,x+.587,.224,z+.103,.984,seed,detail,q.trim);
  }
  if(detail.near&&p.kind==='stack'){
    for(let j=0;j<3;j++)wood.box(block(x,.228,z+(j-1)*.361,2.177,.013,.017),pegs);
  }
}

export function workshop(b:Panels,p:Piece,q:Quay,detail:Detail){
  for(const side of [-1,1]){
    const x=side*(.5*p.w-1.69),z=1.13-.5*p.d;
    stores(b,p,q,detail,x,z,p.seed+side+3);
    if(!detail.near)continue;
    for(let j=0;j<3;j++){
      const u=side*(1.015+.619*j);
      jar(b.pottery,u,1.874,-.5*p.d+.561,.423+.086*Math.cos(j*4+p.seed),p.seed+j,detail,q.ink);
    }
    if(side===1)for(let j=0;j<3;j++)
      basket(b,p.w*.5-.683,p.h+.156,.35-j*.766,.336,.428,detail);
  }
}

/** Nets have a real open mesh. Two interleaved families of twine deform
 * under the same sag, so floats, selvage and lead weights stay attached. */
export function netRack(b:Panels,p:Piece,q:Quay,detail:Detail){
  const {wood,linen}=b,a=p.w/2-.105,h=p.h-.24,rand=rng(p.seed+4);
  for(const s of [-1,1]){
    wood.pole([a*s,-.25,0],[a*s,h+.26,0],.089,board,7,.862);
    if(detail.near)for(let i=0;i<4;i++)
      linen.lathe(a*s,h+.045+.031*i,0,[[.088,0],[.094,.019],[.088,.031]],twine,7);
  }
  wood.pole([-a-.149,h+.069,0],[a+.149,h+.05,0],.067,pegs);
  const nx=fine(detail)?22:detail.near?14:7,ny=fine(detail)?12:detail.near?8:4;
  function node(i:number,j:number):V{
    const u=2*i/nx-1,v=j/ny,edge=1-u*u;
    return [a*u*.96+.019*Math.sin(8*v+u),h-.192*edge-v*(1.52-.093*edge)+.048*v*Math.cos(u*10),
      .052+.073*edge*Math.sin(4*u-v*4)+v*.054];
  }
  // Ribbon strips have measurable width across their two surface axes.
  function strand(u:V,v:V,r:number,col=twine){
    const dx=v[0]-u[0],dy=v[1]-u[1],len=Math.hypot(dx,dy);
    const pt=(p:V,s:number):V=>[p[0]+r*dy*s/len,p[1]-r*dx*s/len,p[2]];
    linen.quad(pt(u,-1),pt(v,-1),pt(v,1),pt(u,1),col,len,2*r);
  }
  for(let x=0;x<nx;x++){
    for(let j=0;j<ny;j++)strand(node(x,j+(x+j)%2),node(x+1,j+(x+j+1)%2),detail.near?.009:.015);
    for(const j of [0,ny])strand(node(x,j),node(x+1,j),.021);
    if(x%2)continue;
    const [u,y,v]=node(x,0);
    wood.pole([u-.051,y,v],[u+.049,y-.007,v],.046,x%4?board:tint(q.ink,1.53),6);
    if(!detail.near)continue;
    const [wx,wy,wz]=node(x,ny);
    linen.pole([wx,wy,wz],[wx,wy-.099,wz],.013,twine,4);
    b.stone.lathe(wx,wy-.147,wz,[[.013,0],[.041,.016],[.039,.066+rand()*.017],[.01,.076]],pegs,6);
  }
  for(const x of [0,nx])for(let j=0;j<ny;j++)strand(node(x,j),node(x,j+1),.017);
}
