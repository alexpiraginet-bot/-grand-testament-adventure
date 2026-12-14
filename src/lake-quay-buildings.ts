import {Faces,block,tint,type V} from './village-geometry.ts';
import {rng} from './world-layout.ts';
import type {Piece,Quay} from './lake-quay-layout.ts';

export function surfaces(){
  return {stone:new Faces(2.16),earth:new Faces(2.04),wood:new Faces(1.06),reed:new Faces(1.19),
    linen:new Faces(1.05),pottery:new Faces(.74),paving:new Faces(1.62),leaves:new Faces(.83)};
}
export type Panels=ReturnType<typeof surfaces>;
export type Detail={near:boolean;mobile:boolean};
const board=tint(0xffd29d,1.51),dark=tint(0xb5784b,1.28),rope=tint(0xecba78,1.48);
const straw=tint(0xffd98e,1.46),soot=tint(0x4c3729),flax=tint(0xffedcc,1.24);
const tau=2*Math.PI;

/** Cut a hanging cloth from a curved profile. Stripes and the loose woven
 * edge share the cloth's surface rather than sitting on a second plane. */
function canvas(f:Faces,w:number,h:number,depth:number,ink:number,trim:number,
  detail:Detail,origin:V,drape=0){
  const [x0,y0,z0]=origin,n=detail.near?(detail.mobile?16:28):8,m=detail.near?6:2;
  const spread=(u:number,v:number):V=>{
    const s=u*2-1,k=1-s*s,t=Math.sin(v*Math.PI);
    const fold=Math.sin(8*tau*u+.35*v)*.027+Math.cos(5*tau*u)*.034;
    return [x0+w*s*.5,y0-h*v-.161*k-.093*t+.063*t*k+fold*.7,
      z0+depth*v+drape*Math.sin(v*2.3)+fold*(.47+v*.36)];
  };
  for(let i=0;i<n;i++){
    const u=i/n,U=(i+1)/n,edge=Math.min(i,n-i-1),dye=edge===0?trim:edge===1||edge===3?ink:null;
    const color=dye?tint(dye,1.27):i%7===1?tint(0xe9d3ab,1.13):flax;
    for(let j=0;j<m;j++)f.quad(spread(u,j/m),spread(U,j/m),spread(U,(j+1)/m),spread(u,(j+1)/m),
      color,w/n,Math.hypot(depth,h)/m,w*u,j/m,[.87,.88,1,1]);
    const a=spread(u,1),b=spread(U,1),fringe=(p:V,d:number):V=>[p[0],p[1]-d,p[2]+.012];
    f.quad(a,b,fringe(b,.105),fringe(a,.105),tint(ink,1.19),w/n,.105,w*u);
    f.quad(fringe(a,.105),fringe(b,.105),fringe(b,.142),fringe(a,.142),tint(trim),w/n,.037,w*u);
    if(detail.near)for(let j=0;j<3;j++){
      const p=fringe(spread(u+j/(n*3),1),.139),d=.052+.024*Math.cos(4.3*i+j);
      const q:V=[p[0]+.024,p[1],p[2]];
      f.quad(p,q,fringe(q,d),fringe(p,d),color,.024,d);
    }
  }
}

/** Three open bays with a work aisle. All end walls, posts and the roof
 * have corresponding pedestrian or camera volumes in the layout. */
export function shed(b:Panels,p:Piece,q:Quay,detail:Detail){
  const {stone,wood,earth,linen,reed}=b,{w,d,h}=p;
  const a=w/2,c=d/2,random=rng(4983+p.seed),near=detail.near;
  const civic=q.index===2,high=q.index===1;
  const lower=civic?.81:high?1.47:1.02;
  const wash=tint(civic?0xffebcd:p.seed%3?0xecd6af:0xffead0,1.16);
  const base=tint(q.stone,civic?1.48:1.56);
  const stripe=tint(q.ink,1.16),band=tint(q.trim,1.17);
  function wall(x:number,z:number,w:number,d:number){
    stone.box(block(x,(lower-.43)*.5,z,w,lower+.43,d),base,.47,.88,true);
    earth.box(block(x,(lower+h)*.5,z,w-.024,h-lower,d-.024),wash,.83,.61,true);
    earth.box(block(x,lower+.08,z,w+.01,.117,d+.01),stripe);
    if(near)earth.box(block(x,lower+.186,z,w+.007,.036,d+.007),band);
  }
  wall(0,-c+.21,w,.42);
  for(const side of [-1,1]){
    const x=side*(a-.18);
    // Narrow ventilation lights in the lateral walls, above eye height.
    const top=h-.42,span=d-1.12;
    stone.box(block(x,(lower-.44)*.5,-.14,.36,lower+.44,span),base,.46,.92,true);
    earth.box(block(x,lower+.114,-.14,.35,.228,span),stripe);
    const sill=top-.68;
    earth.box(block(x,(lower+.228+sill)*.5,-.14,.34,sill-lower-.228,span),wash,.78,.91);
    for(let i=-1;i<=1;i++){
      const section=span/3;
      earth.box(block(x,sill+.34,-.14+section*i,.34,.68,section-.298),wash,.94,.72);
      if(near)wood.box(block(x,top-.04,-.14+section*i,.38,.099,section+.004),dark);
    }
    earth.box(block(x,h-.21,-.14,.34,.42,span),wash,.75,.58);
    stone.box(block(x,lower*.42,c-.735,.47,lower*1.18,.29),base);
    if(near)for(let j=0;j<4;j++)
      earth.box(block(x,lower+.147+j*.42,c-.718,.388,.404,.184),j%2?wash:base);
  }
  for(const [i,x] of [-a+.25,-w/6,w/6,a-.25].entries()){
    const z=c-.24;
    if(civic){
      const plaster=tint(0xfff0d1,1.14);
      earth.box(block(x,.026,z,.581,.63,.581),base,.49,1);
      earth.lathe(x,0,z,[[.3,.32,.72],[.32,.39],[.32,.46],[.254,.52],[.251,.59],
        [.207,.62],[.18,h-.799],[.228,h-.755],[.27,h-.62],[.31,h-.595]],plaster,near?14:6);
      earth.box(block(x,h-.53,z,.669,.164,.649),plaster);
      if(near)for(const y of [.59,h-.78])earth.lathe(x,y,z,[[.239,0],[.25,.035],[.242,.063]],band,12);
    }else{
      const end=i===0||i===3;
      stone.box(block(x,.084,z,.447,.81,.447),base,.46,.91,true);
      if(end||high){
        earth.box(block(x,h*.5-.01,z,.353,h-1,.348),wash,.71,.72,true);
        earth.box(block(x,lower+.097,z,.369,.192,.364),stripe);
        earth.box(block(x,h-.604,z,.484,.203,.49),base);
      }else{
        wood.pole([x,.44,z],[x,h-.41,z],.137,board,near?9:6,.85);
        for(const s of [-1,1])wood.pole([x,h-1.073,z],[x+s*.626,h-.444,z],.073,board,6);
        if(near)for(let j=0;j<4;j++)
          wood.lathe(x,h-1.126+.03*j,z,[[.14,0],[.143,.017],[.14,.031]],rope,8);
      }
    }
  }
  wood.box(block(0,h-.391,c-.23,w+.38,.19,.31),board,.69,.86);
  wood.box(block(0,h-.223,-c+.18,w+.34,.174,.19),dark);
  const joists=Math.round(w/.399);
  if(near)for(let j=0;j<joists;j++){
    const x=(j-(joists-1)/2)*(w/joists);
    wood.pole([x,h-.213,-c-.13],[x,h-.225,c+.307+random()*.165],.083,
      j%3?board:dark,7,.91);
  }
  reed.box(block(0,h-.126,0,w+.38,.121,d+.50),straw,.62,.83);
  earth.box(block(0,h+.033,0,w+.31,.246,d+.39),wash,.74,.96);
  for(const sign of [-1,1]){
    earth.box(block(0,h+.239,sign*(c+.038),w+.2,.242,.24),wash);
    earth.box(block(sign*(a-.026),h+.228,0,.253,.248,d+.19),wash);
  }
  if(civic)for(const [yy,l,col] of [[.035,.077,stripe],[.128,.093,band],[.374,.113,wash]] as const)
    for(const side of [-1,1]){
      earth.box(block(0,h+yy,side*(c+.08),w+.47,l,.358),col);
      earth.box(block(side*(a+.072),h+yy,0,.326,l,d-.20),col);
    }
  if(p.seed%2||q.index===3){
    // Extra shade over one side of the roof, open on the lake side.
    const aw=w*.505,ox=-w*.124;
    for(const x of [ox-aw/2,ox+aw/2])for(const z of [-1.34,.72]){
      wood.pole([x,h+.112,z],[x,h+1.95-.129*z,z],.058,board,6);
      if(z>0)wood.pole([x,h+2.12,-1.49],[x,h+1.829,.82],.043,board,6);
    }
    for(const z of [-1.34,.72])wood.pole([ox-aw*.54,h+1.95-.129*z,z],[ox+aw*.54,h+1.95-.129*z,z],.051,dark);
    canvas(linen,aw+.29,.30,2.32,q.trim,q.ink,detail,[ox,h+2.18,-1.46]);
  }
  if(!near)return;
  // Roof-edge spillways, shelf, pegs, and suspended work cloth.
  for(const side of [-1,1]){
    wood.box(block(side*(a-.61),h+.158,c+.293,.229,.137,.78),dark);
    wood.box(block(side*(a-.61),h+.191,c+.676,.127,.053,.015),soot);
  }
  wood.box(block(0,1.826,-c+.504,w-.69,.096,.35),board);
  for(let j=-1;j<=1;j++)wood.pole([j*.26*w,1.39,-c+.398],[j*.26*w,1.81,-c+.61],.062,dark);
  canvas(linen,1.46,1.51,.103,q.ink,q.trim,detail,[.31,h-.372,-c+.61],.084);
  for(const x of [-a+.59,a-.59]){
    for(let j=0;j<3;j++)wood.box(block(x,.62+j*.67,c-.539,.069,.063,.37),dark);
  }
}

export function marketShade(b:Panels,p:Piece,q:Quay,detail:Detail){
  const {w,d,h}=p,{wood,linen}=b,a=w*.5-.16,c=d*.5-.16;
  for(const x of [-a,a]){
    for(const z of [-c,c]){
      const y=h-.121*z;
      wood.pole([x,-.33,z],[x,y+.19,z],.088,board,detail.near?8:5,.761);
      wood.pole([x,y-.517,z],[x-Math.sign(x)*.509,y-.012,z],.046,dark,6);
      if(detail.near)for(let i=0;i<3;i++)wood.lathe(x,y-.056+i*.033,z,[[.093,0],[.099,.019],[.094,.032]],rope,8);
    }
    wood.pole([x,h+.148,-c-.18],[x,h-.167,c+.24],.064,dark,6);
  }
  for(const z of [-c,c])wood.pole([-a-.24,h-.121*z,z],[a+.22,h-.121*z,z],.063,board,6);
  canvas(linen,w+.21,.324,d+.228,q.ink,q.trim,detail,[0,h+.222,-d/2-.089]);
  // A real counter of five separate planks and a short runner.
  for(const x of [-1.11,1.11])for(const z of [.245,.84])
    wood.pole([x,-.239,z],[x,.841,z],.079,board,7);
  wood.box(block(0,.722,.24,2.34,.113,.097),dark);
  wood.box(block(0,.26,.78,2.29,.081,.074),dark);
  for(let i=0;i<5;i++)wood.box(block(0,.823,.209+.168*i,2.595,.082,.161),i%3?board:dark);
  linen.box(block(-.49,.87,.543,.834,.013,.839),flax);
  linen.box(block(-.49,.684,.964,.834,.373,.021),flax);
  for(const side of [-1,1])linen.box(block(-.49+.31*side,.688,.982,.055,.369,.018),tint(q.ink));
}
