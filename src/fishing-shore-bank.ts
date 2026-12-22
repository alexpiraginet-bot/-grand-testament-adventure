import {Surface,tau,type Point3} from './harbor-mesh.ts';
import type {ShorePlane} from './fishing-shore-tackle.ts';
import {rng} from './world-layout.ts';

// Centres of broken banks on this particular shoreline, in world metres.
// Follow the outside of the bends, leaving the boat slip, route, fishing
// area, approaches to the doors and the open water between beds clear.
// X, Z, half length, angle on XZ, rush height, number of clumps.
type Bank=[number,number,number,number,number,number];
const byNets:Bank[]=[
  [-200.04,436.53,1.43,1.18,0,0],[-202.23,438.48,1.13,1.23,.55,7],
  [-203.96,441.27,.97,.89,.39,5],[-206.64,429.23,1.19,1.18,.38,5],
  [-209.2,426.37,1.94,.86,.66,8],[-205.82,444.17,1.39,1.08,.94,14],
  [-202.45,448.86,2.47,-1.46,.57,8],[-210.67,447.54,2.23,.46,.84,15],
  [-212.9,444.41,1.12,.66,.24,3],[-215.7,448.8,1.72,-.2,.61,7],
  [-214.7,457.19,2.98,-.92,1.32,19],[-219.9,451.16,1.63,-.74,.58,8],
  [-221.55,460.16,2.72,-.26,1.13,14],[-225.55,468.8,2.58,-.62,1.36,16],
  [-231.83,458.34,3.11,.85,1.19,12],[-232.43,473.94,3.81,-1.2,1.24,13],
  [-215.23,464.41,2.21,-.55,.87,11],[-218.91,468.1,2.66,.46,1.38,15],
  [-220.32,424.81,2.57,.73,1.1,12],[-224.7,425.1,1.67,.3,.69,7],
];
const byBoat:Bank[]=[
  [-363.86,537.92,1.21,1.34,.45,5],[-360.01,539.87,1.51,-.53,.62,9],
  [-356.06,543.14,2.08,1.27,.63,8],[-352.16,551.61,2.23,.98,1.05,14],
  [-354.37,555.87,2.22,1.38,1.05,14],[-348.8,561.56,3.65,.64,1.33,16],
  [-366.76,539.13,1.33,.55,.37,5],[-368.64,541.28,1.11,-.46,.64,7],
  [-368.34,527.51,1.03,.32,.28,4],[-372.38,522.47,1.71,.87,.82,11],
  [-375.99,525.46,1.27,.63,.93,9],[-380.52,521.63,2.09,1.23,.98,11],
  [-365.79,524.09,1.14,.94,.44,4],[-363.91,527.47,.89,.37,.23,2],
  [-374.98,530.01,1.83,1.02,.77,10],[-386.49,511.91,3.75,.62,1.07,14],
];

type Noise=()=>number;

// Broad irregular plates of exposed basalt with a bevel and a weathered
// upper face. The fine round pebbles already belong to ground-cover.ts.
function slab(s:Surface,p:ShorePlane,noise:Noise,x:number,z:number,r:number,angle:number){
  const h=Math.min(.147,r*(.32+noise()*.28));
  const n=r>.203&&!p.low?8:6,small=r<.102;
  const layers=small?2:3,base=s.count,c=Math.cos(angle),d=Math.sin(angle);
  const color=noise()<.118?0xb09e81:noise()<.52?0x798794:0x939f9e;
  const damp=p.ground(x,z)<.021;
  s.tint(color,(.7+noise()*.65)*(damp?.69:1));
  const shape=Array.from({length:n},(_,i)=>{
    const a=(i+noise()*.39)*tau/n,m=.78+.34*noise();
    const u=r*m*Math.cos(a),v=-r*m*Math.sin(a)*.67;
    return {dx:c*u-d*v,dz:d*u+c*v,top:.65+.34*noise()};
  });
  for(let j=0;j<layers;j++)for(let i=0;i<n;i++){
    const {dx,dz,top}=shape[i],last=j===layers-1;
    const k=last?.46+.31*noise():1;
    const px=x+k*dx,pz=z+k*dz;
    const y=last?top*h:j===0?-.024:h*.36;
    // Open out the lower bevel in UV space. Projecting all rings at
    // their plan coordinates smears texels down the steep sides.
    const uv=last?k:j===0?1.43:1;
    s.point([px,p.ground(px,pz)+y,pz],x*.47+dx*uv*.26,z*.56-dz*uv*.26,.49+.66*j/(layers-1));
    if(j){
      const a=base+(j-1)*n,b=a+i,e=a+(i+1)%n;
      s.face(b,e,e+n,b+n);
    }
  }
  const cap=base+(layers-1)*n;
  for(let k=1;k<n-1;k+=2)s.face(cap,cap+k,cap+k+1,cap+k+2);
  if(!small)p.shade(x,z,r*1.64,r*1.24,-angle,'shadow');
}

const colours=[0x757737,0x647234,0x6b813e,0x898445,0x70743c,0x536528,0x8e924a,0x807435];

// Folded, split blades with dark submerged bases, arched tips and a few
// ochre seed heads. No alpha cards. Their movement is driven by the same
// simulation clock as the foliage and is strongest at the tips.
function rush(s:Surface,p:ShorePlane,noise:Noise,x:number,z:number,h:number){
  const y=p.ground(x,z)-.032,blades=p.low?7:p.ultra?15:11;
  const dry=y>.058;
  p.shade(x,z,.29+h*.17,.24+h*.27,noise()*tau,'shadow');
  const col=colours[Math.floor(noise()*colours.length)];
  for(let i=0;i<blades;i++){
    const a=tau*noise(),c=Math.cos(a),d=Math.sin(a);
    const spread=noise()**1.42,base=.135*noise();
    const width=(.011+.017*noise())*(.64+.49*h),reach=h*(.64+.47*noise());
    // Each grass blade has its own leading edge; both halves meet at the vein.
    s.tint(noise()<(dry?.28:.135)?0xb29356:noise()<.5?0x637333:col,.69+.51*noise());
    s.patch(p.low||i%4?1:2,p.low?2:3,(u,v)=>{
      const side=u*2-1,w=width*(1-.977*v**1.74),crease=(1-Math.abs(side))*w*.45;
      const radius=base+reach*(v*.065+(.14+.74*spread)*v*v)+crease;
      return [x+c*radius+d*side*w+.063*h*v*v,y+reach*v*(1-.74*spread*v*v),z+d*radius-c*side*w];
    },1,1,0,(u,v)=>.38+.85*v+.085*u);
  }
  if(h<.39||noise()>.61)return;
  const dx=(noise()-.48)*.27,dz=(noise()-.52)*.28,high=Math.min(1.67,h*(1.04+.27*noise()));
  const stem=(u:number):Point3=>[x+u*dx,y+u*high,z+u*dz];
  s.tint(0x918045).beam(stem(0),stem(1),.009,.005,4);
  s.tint(0x927040).beam(stem(.82),stem(.96),.012,.022,5);
  s.tint(0xb7975d).beam(stem(.96),stem(1.03),.022,.003,5);
  if(p.low)return;
  for(let j=0;j<6;j++){
    const a=j*2.4,u=.825+j*.022;
    const base=stem(u),top=stem(u+.064);
    const t=(k:number):Point3=>[top[0]+.047*Math.cos(a+k),top[1],top[2]+.047*Math.sin(a+k)];
    s.tint(0xc2a266,.72+noise()*.47).quad(base,t(-.21),t(.21),stem(u+.025));
  }
}

// Water carries short fragments of dry cane and bark to the protected side
// of the rocks. Both ends of a long piece follow the local slope.
function strandLine(s:Surface,p:ShorePlane,noise:Noise,x:number,z:number,angle:number,length:number){
  const c=Math.cos(angle),d=Math.sin(angle);
  const point=(u:number,bend=0):Point3=>{
    const a=x+c*length*(u-.5)-d*bend,b=z+d*length*(u-.5)+c*bend;
    return [a,p.ground(a,b)+.002+.013*Math.sin(u*3.14),b];
  };
  if(length>.49){
    const arc=(u:number)=>length*.069*Math.sin(u*tau);
    s.tint(0xdab98c,2.18).pipe(u=>point(u,arc(u)),8,.029,.008,5,true);
    s.tint(0xc6996c,1.77).beam(point(.34,arc(.34)),point(.72,.19*length),.019,.003,4);
    p.shade(x,z,length*.61,.14,-angle,'shadow');
  }else{
    s.tint(noise()>.4?0xf5ce88:0xb49263,2.31).beam(point(0),point(1),.008,.003,3);
  }
}

// The general ground cover stops at 2.4 cm above the water. In this
// wet strip, small freshwater shell fragments settle in discontinuous
// arcs following the local contour. Neither region seeds the other.
function wash(s:Surface,p:ShorePlane,boat:boolean){
  if(p.low)return 0;
  const traces=boat?
    [[-364.71,536.03,1.52],[-363.91,538.71,1.22],[-361.41,541.98,2.08],
      [-369.4,528.36,1.32],[-371.6,525.19,1.58],[-376.66,519.91,2.44]]:
    [[-203.47,437.61,1.67],[-206.34,429.7,1.5],[-207.25,426.91,2.51],
      [-202.74,441.54,1.53],[-200.65,448.21,1.49]];
  const floor=p.ground;
  let shells=0;
  for(const [x,z,size] of traces){
    const gx=floor(x+.4,z)-floor(x-.4,z),gz=floor(x,z+.4)-floor(x,z-.4);
    const angle=Math.atan2(-gx,gz),c=Math.cos(angle),d=Math.sin(angle);
    for(let j=0;j<8;j++){
      const noise=rng((x*3754+z*6472+j*811)|0);
      const u=size*(j+noise()-4)*.25,v=.17*Math.sin(2.67*u)+.16*(noise()-.5);
      const a=x+c*u-d*v,b=z+d*u+c*v;
      if(noise()<.22||!p.clear(a,b,.21)||floor(a,b)<-.031||floor(a,b)>=.024)continue;
      p.shade(a,b,.41+.49*noise(),.21+.19*noise(),-angle,'trace');
      for(let i=0;i<(p.ultra?6:3);i++){
        const k=.57*(noise()-.5),w=.28*(noise()-.5);
        const px=a+c*k-d*w,pz=b+d*k+c*w;
        if(floor(px,pz)>=.024||!p.clear(px,pz,.067))continue;
        const spin=noise()*tau,dx=Math.cos(spin),dz=Math.sin(spin),r=.011+.037*noise()**2;
        s.tint(noise()<.38?0xf7e5c9:0x847872,.76+3.5*noise()).patch(3,1,(u,v)=>{
          const l=(u*2-1)*r,h=(v-.5)*r*1.4;
          const sx=px+l*dx-h*dz,sz=pz+l*dz+h*dx;
          return [sx,floor(sx,sz)-.004+r*.46*Math.sin(u*Math.PI)*(1-.52*v),sz];
        },.046,.025);
        shells++;
      }
    }
  }
  return shells;
}

export function banks(p:ShorePlane,boat:boolean){
  const rock=new Surface(),plant=new Surface(),drift=new Surface();
  let clumps=0,plates=0,canes=0;
  const profile=p.low?.45:p.ultra?1:.76;
  const beds=boat?byBoat:byNets;
  for(let i=0;i<beds.length;i++){
    const [x,z,w,angle,height,count]=beds[i];
    const c=Math.cos(angle),d=Math.sin(angle);
    const seed=(boat?43103:98221)+17*i;
    // Separate seeds preserve the position of larger features as density changes.
    function scatter(k:number,noise:Noise){
      // Reeds propagate in close families on a broken, winding edge.
      // Scatter siblings around a root instead of spacing them in rows.
      const parent=k%4===1?.62:k%4===3?-.57:-.095;
      const u=parent+.53*(noise()+noise()-1);
      const v=Math.min(w*.82,1.5)*(.28*Math.sin(4.7*u+i)+.78*(noise()+noise()-1));
      return [x+c*w*u-d*v,z+d*w*u+c*v,1-.32*Math.abs(u)] as const;
    }
    for(let j=0;j<count;j++){
      if(j%2&&p.low||!p.ultra&&j%4===3)continue;
      const noise=rng(seed+301*j);
      const [a,b,falloff]=scatter(j,noise),h=height*(.74+.4*noise())*falloff;
      if(p.clear(a,b,.2+h*.76)&&p.ground(a,b)>-.15){
        rush(plant,p,noise,a,b,h);clumps++;
      }
    }
    for(let j=0;j<17;j++){
      const noise=rng(seed+607*j+1);
      const [a,b,falloff]=scatter(j,noise);
      const r=(j%4===2?.194+.234*noise():.048+.117*noise())*falloff;
      if(noise()>profile&&r<.186)continue;
      if(!p.clear(a,b,r*1.2)||p.ground(a,b)<-.125)continue;
      slab(rock,p,noise,a,b,r,angle+(noise()-.5)*1.25);plates++;
    }
    for(let j=0;j<Math.ceil(15*profile);j++){
      const noise=rng(seed+53*j+2);
      const gap=noise()-.5;
      const [cx,cz]=scatter(j,noise),a=cx+c*gap,b=cz+d*gap;
      const length=j===1&&i%3===1?.71+.67*noise():.124+.34*noise();
      if(!p.clear(a,b,length*.62)||p.ground(a,b)<-.04)continue;
      strandLine(drift,p,noise,a,b,angle+(noise()-.5)*1.57,length);canes++;
    }
    if(p.clear(x,z,w))p.shade(x,z,w*1.41,.6+w*.37,-angle,'damp');
  }
  return {rock,plant,drift,plates,clumps,canes,shells:wash(drift,p,boat)};
}
