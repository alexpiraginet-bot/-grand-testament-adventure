import {projectGoods,type Tile} from './quarter-pantry.ts';
import {sweep,soften} from './quarter-curves.ts';
import {rng} from './world-layout.ts';
import {Faces,tint,type V} from './village-geometry.ts';
import type {Service} from './market-layout.ts';

const tau=2*Math.PI;
const tan=tint(0xfff9eb,1.06),cord=tint(0xb4814f,1.27),stain=tint(0x5c3725);
export const tabletop=.864;
export const lots=[-.666,0,.672].map((x,i)=>({x,z:.023+Math.cos(i*4)*.033}));

// Raw coiled reeds. The lip rolls inward over the final coil and is held by
// darker rush bindings, so baskets can be read from the player's eye height.
function basket(f:Faces,tiles:Tile[],x:number,z:number,r:number,height:number,n:number){
  const section:number[][]=[[.001,0,.24],[r*.67,0,.33],[r*.719,.014,.72]];
  const levels=Math.round(height/.023);
  for(let k=1;k<=levels;k++){
    const a=k/levels,rr=r*(.72+.28*a**.87),y=a*height;
    section.push([rr,y-.009,k%4===0?.72:1],[rr-.003,y,.86]);
  }
  section.push([r+.007,height+.008],[r,height+.02],[r-.019,height+.018],[r-.022,height+.006,.69],[.67*r,.037,.58],[.001,.031,.44]);
  const start=f.triangles;
  f.lathe(x,tabletop,z,section,tan,n);
  tiles.push({kind:'basket',start,end:f.triangles,x,z,size:r,spin:0});
  for(let i=0;i<n;i++){
    const a=i*tau/n,co=Math.cos(a),si=Math.sin(a);
    f.pole([x+r*.713*co,tabletop+.012,z+r*.713*si],[x+(r+.011)*co,tabletop+height+.011,z+(r+.011)*si],
      .006,i%3?cord:stain,4,.86);
  }
}

function bread(f:Faces,tiles:Tile[],x:number,z:number,index:number,small:boolean){
  const n=small?16:28;
  basket(f,tiles,x,z,.306,.092,n);
  const seed=rng(2128+index),breadCount=index===2?4:index+2;
  for(let k=0;k<breadCount;k++){
    const cx=x+(seed()-.5)*.055,cz=z+(seed()-.5)*.052;
    const base=tabletop+.033+.050*k;
    const size=.207+seed()*.036;
    const uneven=(a:number)=>Math.cos(3*a+k*4)*.036+.024*Math.sin(5*a+1.38*k)+Math.sin(8*a+k*3.5)*.027;
    const coord=(r:number,y:number,a:number):V=>{
      const radius=r*size*(1+uneven(a)),lift=Math.sin(6*a+k)*.005+Math.sin(13*a)*.0039;
      return [cx+radius*Math.sin(a),base+y+r*lift,cz+radius*.91*Math.cos(a)];
    };
    const color=[0xe1ac7c,0xffdfad,0xf0be8a,0xffe7c8][(k+index)%4];
    const start=f.triangles;
    // The lower loaves compress a little under the weight of the stack.
    const last=k===breadCount-1;
    const profile=[[.64,.003,.5],[.924,.011,.65],[1,.023,.91],[.951,.036,1.01],
      [.81,.044,1.09],[.49,last?.061:.052,1.18],[.001,last?.074:.055,1.16]];
    for(let j=1;j<profile.length;j++)for(let i=0;i<n;i++){
      const [r0,h0,l0]=profile[j-1],[r1,h1,l1]=profile[j],a=i*tau/n,b=(i+1)*tau/n;
      const glow=(a:number)=>.98+Math.sin(3*a+k)*.097+Math.sin(a*5)*.043;
      f.quad(coord(r0,h0,a),coord(r0,h0,b),coord(r1,h1,b),coord(r1,h1,a),
        tint(color,1.42),.05,.035,.13*i,.042*j,[l0*glow(a),l0*glow(b),l1*glow(b),l1*glow(a)]);
    }
    tiles.push({kind:'bread',start,end:f.triangles,x:cx,z:cz,size,spin:seed()*tau});
  }
}

function ceramics(f:Faces,x:number,z:number,index:number){
  const col=tint([0xc7754d,0xbd6847,0xe2a361][index]),wash=tint(0x844631);
  const h=[.49,.615,.41][index],width=[.175,.179,.158][index];
  const section=[[.01,0,.27],[.089,0,.28],[.103,.015,.77],[.097,.036,.77],[width*.78,h*.26],[width,h*.47],
    [width*.988,h*.606],[width*.92,h*.713],[.114,h*.819],[.077,h*.874],[.076,h*.94],[.094,h*.963],
    [.097,h*.991],[.066,h],[.062,h*.932,.45],[.065,h*.836,.23],[.006,h*.662,.073]];
  f.lathe(x,tabletop,z,section,col,22);
  for(const [ratio,w] of [[.47,1],[.57,.997],[.713,.92]]){
    f.lathe(x,tabletop+h*ratio,z,[[w*width+.001,0],[w*width+.001,.011]],wash,22);
  }
  for(const sign of [-1,1]){
    if(index===2&&sign>0)continue;
    const shape=[[.068,.928],[.118,.915],[.17,.88],[.198,.806],[.196,.725],[width*.93,.628]];
    sweep(f,shape.map(([u,v])=>[x+sign*u,tabletop+h*v,z]),t=>.018+.008*(2*t-1)**2,col,12,8);
  }
}

function fruit(f:Faces,tiles:Tile[],x:number,z:number,index:number,small:boolean){
  basket(f,tiles,x,z,.301,.14,small?14:20);
  const random=rng(891+index);
  const n=small?24:36;
  const hues=[0x8b9841,0x8c5360,0xcd7436];
  for(let i=0;i<n;i++){
    const radius=.049+random()*.017,angle=2.399963*i;
    const dist=.224*Math.sqrt(1-i/n),h=tabletop+.13+.119*(i/n)**2;
    const xx=x+dist*Math.sin(angle),zz=z+dist*Math.cos(angle);
    f.lathe(xx,h,zz,[[.006,-radius,.39],[radius*.78,-radius*.64,.71],[radius,.16*radius],
      [radius*.72,.79*radius],[.015,radius*(index===1?1.36:1),.91],[.001,radius,.66]],
      tint(hues[index],.72+random()*.74),small?5:8);
    if(i%2===1)f.pole([xx,h+radius*.96,zz],[xx+.005,h+1.49*radius,zz-.007],.005,stain,3);
  }
}

function grain(f:Faces,tiles:Tile[],x:number,z:number,index:number,small:boolean){
  const r=rng(113+index);
  const h=tabletop+.203,w=.22;
  basket(f,tiles,x,z,.278,.206,small?15:18);
  const col=tint([0xf2c476,0xc28e55,0xe1b887][index],1.12);
  f.lathe(x,h,z,[[.259,0,.65],[.192,.043],[.11,.082],[.005,.106]],col,19);
  for(let i=0;i<(small?20:72);i++){
    const a=r()*tau,len=w*Math.sqrt(r()),xx=x+Math.sin(a)*len,zz=z+Math.cos(a)*len,y=h+.108-len*.31;
    f.pole([xx,y-.002,zz],[xx+.012*Math.sin(a*6),y+.001,zz+.011*Math.cos(a*6)],.0046,col,4,.81);
  }
}

// Fish arranged on a reed platter. A tapering hand-drawn spine gives each
// side a distinct dorsal band, gill, pectoral fin and forked tail.
function catchOfTheDay(f:Faces,tiles:Tile[],x:number,z:number,small:boolean){
  basket(f,tiles,x,z,.302,.083,small?13:17);
  for(let i=-1;i<=1;i++){
    const y=tabletop+.073+Math.abs(i)*.003;
    const offset=z+i*.126;
    const spine=[[-.177,.011,.008],[-.145,.019,.012],[-.049,.059,.033],[.041,.076,.041],
      [.132,.059,.037],[.173,.039,.022],[.208,.007,.005]];
    const coordinate=(j:number,a:number):V=>{
      const [u,r,h]=spine[j];
      const bank=.011*Math.abs(i)+.012*Math.cos(19*u+i);
      return [x+u,y+Math.max(0,-.027-u)*.184+h*Math.cos(a),
        offset+r*.879*Math.sin(a)+bank*(u+.074)*i];
    };
    for(let j=1;j<spine.length;j++)for(let k=0;k<10;k++){
      const a=k*tau/10,b=(k+1)*tau/10;
      const tone=j===6?0x929e93:k===0||k===4?0xc4d2cc:k<4?0xe0d9c3:k>5&&k<8?0x485e5a:0x7a9598;
      f.quad(coordinate(j-1,b),coordinate(j,b),coordinate(j,a),coordinate(j-1,a),tint(tone),.14,.056);
    }
    const p=coordinate(0,0),q=coordinate(3,0);
    for(const sign of [-1,1]){
      f.quad([p[0]-.082,p[1],p[2]+sign*.066],[p[0]-.058,p[1]-.002,p[2]],
        [p[0]+.027,p[1]-.006,p[2]],[p[0]+.022,p[1]-.005,p[2]+.017*sign],tint(0x72827d),.08,.08);
    }
    f.quad([q[0]+.056,q[1],q[2]],[q[0]+.054,q[1],q[2]-.026],[q[0]-.034,q[1]+.007,q[2]-.04],[q[0]-.041,q[1]+.006,q[2]-.024],tint(0x7c8f86),.092,.041);
    const eye=coordinate(5,0);
    f.lathe(eye[0],eye[1]-.002,eye[2],[[.012,.001],[.012,.004],[.006,.006]],tint(0xb9884f),7);
    f.lathe(eye[0],eye[1]+.005,eye[2],[[.007,.001],[.006,.003],[.001,.006]],tint(0x22272a),7);
    for(let j=0;j<5;j++){
      const col=tint(0x637a74,.84+j*.039),d=-.027+.039*j,yy=y+.037-(j-2)**2*.002;
      f.quad([x+d,yy,offset-.006],[x+d-.003,yy+.002,offset-.035],
        [x+d+.013,yy-.006,offset-.042],[x+d+.004,yy+.003,offset-.008],col,.038,.007);
    }
  }
}

export function provisions(kind:Service,mobile:boolean,only?:number){
  const f=new Faces(.51),tiles:Tile[]=[];
  for(const [i,{x,z}] of lots.entries()){
    if(only!==undefined&&i!==only)continue;
    switch(kind){
      case 'bakery':bread(f,tiles,x,z,i,mobile);break;
      case 'potter':ceramics(f,x,z,i);break;
      case 'fish':catchOfTheDay(f,tiles,x,z,mobile);break;
      case 'grains':grain(f,tiles,x,z,i,mobile);break;
      case 'fruit':fruit(f,tiles,x,z,i,mobile);break;
    }
  }
  const geo=f.geometry();
  if(kind==='potter'||kind==='fish')soften(geo);
  return projectGoods(geo,tiles,kind==='potter');
}
