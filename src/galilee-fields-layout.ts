import {GALILEE_SITES} from './galilee-sites.ts';
import {PORT_SITES} from './lake-voyage-ports.ts';
import {distanceToSegment,rng} from './world-layout.ts';
import type {Terrain} from './terrain.ts';
import type {Trail} from './galilee-grove-trails.ts';
import {CELL,floorCell,type GroveCell,type groveLayout,type Stand} from './galilee-grove-layout.ts';

export type Crop='grain'|'verge'|'rush'|'shingle';
export type Shoot=Omit<Stand,'kind'> & {kind:Crop};
type Layout=ReturnType<typeof groveLayout>;
type Soil=ReturnType<typeof floorCell>;
type Foot=NonNullable<ReturnType<Soil['sample']>>;
type Plot={x:number;z:number;ax:number;az:number;along:number;across:number;hue:number;
  light:number;seed:number;rise:number};
export type Farm={rows:Shoot[];edge?:Shoot[]};
export const ROW_LENGTH=4.8,ROW_WIDTH=4.4,EDGE_STEP=3;
const key=(i:number,j:number)=>i+j*65536;
const cell=(v:number)=>Math.floor(v/CELL);
const TAU=2*Math.PI;
const seed=(x:number,z:number)=>Math.imul(Math.round(x*10),0x7feb352d)^Math.imul(Math.round(z*10),0x846ca68b);
const rural=(x:number,z:number)=>{
  if(x*x+z*z<538**2)return false;
  for(const {square,id} of GALILEE_SITES){
    const d=id==='tiberias'?247:id==='chorazin'?213:190;
    if((x-square.x)**2+(z-square.z)**2<d*d)return false;
  }
  return true;
};

/** Reserve strips along actual roads. Parcel centres are inexpensive: terrain,
 * individual rows and headlands are evaluated only inside the moving window. */
function farms(lines:readonly Trail[]){
  const around=new Map<number,Plot[]>();
  let count=0;
  function add(x:number,z:number,ax:number,az:number,side:number,random:()=>number){
    const across=5+Math.floor(random()*4),along=10+Math.floor(random()*6);
    const turn=(random()-.5)*.31,s=Math.sin(turn),c=Math.cos(turn);
    const distance=across*ROW_WIDTH*.5+8.2+random()*5;
    x-=az*side*distance;z+=ax*side*distance;
    if(!rural(x,z))return;
    const extent=Math.hypot(across*ROW_WIDTH,along*ROW_LENGTH)*.5;
    const x0=cell(x-extent),x1=cell(x+extent),z0=cell(z-extent),z1=cell(z+extent);
    for(let j=z0;j<=z1;j++)for(let i=x0;i<=x1;i++){
      const near=around.get(key(i,j));
      if(near)for(const p of near){
        const rad=extent+Math.hypot(p.across*ROW_WIDTH,p.along*ROW_LENGTH)*.5;
        if((x-p.x)**2+(z-p.z)**2<rad*rad)return;
      }
    }
    const tone=random();
    const p={x,z,ax:ax*c-az*s,az:ax*s+az*c,along,across,
      hue:tone<.27?0xadac71:tone<.58?0xe7c68b:tone<.81?0xceab6a:0xc5b878,
      rise:.72+random()*.32,light:.82+random()*.31,seed:seed(x,z)};
    count++;
    for(let j=z0;j<=z1;j++)for(let i=x0;i<=x1;i++){
      const id=key(i,j),near=around.get(id);
      if(near)near.push(p);else around.set(id,[p]);
    }
  }
  for(const line of lines){
    if((line.width??4.8)<3||line.points.length<2)continue;
    const first=line.points[0],last=line.points[line.points.length-1];
    const random=rng(seed(first.x,first.z)^seed(last.z,last.x)^0xa52bb316);
    let next=40+random()*49;
    for(let i=1;i<line.points.length;i++){
      const a=line.points[i-1],b=line.points[i],dx=b.x-a.x,dz=b.z-a.z,d=Math.hypot(dx,dz);
      if(!Number.isFinite(d)||!d||d>45000)continue;
      const ax=dx/d,az=dz/d;
      while(next<d){
        const x=a.x+ax*next,z=a.z+az*next;
        const approach=x*x+z*z<1650**2||GALILEE_SITES.some(({square:p})=>(p.x-x)**2+(p.z-z)**2<1180**2);
        const side=random()<.5?-1:1;
        if(random()<(approach?.94:.39))add(x,z,ax,az,side,random);
        if(approach&&random()<.45)add(x,z,ax,az,-side,random);
        next+=75+random()*(approach?28:100);
      }
      next-=d;
    }
  }
  return {around,count};
}

function shoot(p:Foot,kind:Crop,yaw:number,wide:number,tall:number,deep:number,hue:number,
    light:number,reach:number):Shoot{
  return {x:p.x,y:p.y,z:p.z,distantY:p.y,dx:p.dx,dz:p.dz,kind,yaw,wide,tall,deep,
    hue,light,radius:0,reach,seen:-1,level:-1,shade:false};
}

function aligned(soil:Soil,p:Foot,ax:number,az:number,r:number,b:number,max:number){
  for(let i=-r;i<=r;i+=2*r)for(let j=-b;j<=b;j+=2*b){
    const x=ax*i-az*j,z=az*i+ax*j;
    if(Math.abs(soil.ground(p.x+x,p.z+z)-(p.y+x*p.dx+z*p.dz))>max)return false;
  }
  return true;
}

function cultivate(plot:Plot,c:GroveCell,soil:Soil,layout:Layout,rows:Shoot[]){
  const {ax,az}=plot,yaw=Math.atan2(-az,ax);
  const hash=plot.seed;
  for(let j=0;j<plot.across;j++){
    const side=(j-(plot.across-1)*.5)*ROW_WIDTH;
    const shift=.51*Math.sin(hash+j*1.72);
    for(let i=0;i<plot.along;i++){
      const along=(i-(plot.along-1)*.5)*ROW_LENGTH+shift;
      const x=plot.x+ax*along-az*side,z=plot.z+az*along+ax*side;
      if(cell(x)!==c.ix||cell(z)!==c.iz)continue;
      const p=soil.sample(x,z);
      if(!p||p.y<2.1||p.y>480||p.slope>.197||!rural(x,z))continue;
      if(!layout.clear(x,z,3.49,13)||layout.occupied?.(x,z,1.88))continue;
      if(c.roots.some(t=>(t.x-x)**2+(t.z-z)**2<(t.radius+1.6)**2))continue;
      if(!aligned(soil,p,ax,az,2.34,1.96,.119))continue;
      const random=rng(hash^seed(i,j));
      if((i===0||i===plot.along-1)&&random()<.24)continue;
      const gain=.94+.074*Math.sin(i*.94+j*.43)+random()*.075;
      rows.push(shoot(p,'grain',yaw,ROW_LENGTH,plot.rise*gain,ROW_WIDTH,
        plot.hue,plot.light*(.9+.16*random()),random()));
    }
  }
}

function edges(c:GroveCell,soil:Soil,layout:Layout,half:number){
  const out:Shoot[]=[],x0=c.ix*CELL,z0=c.iz*CELL,shore=soil.lowest<1.7;
  if(soil.highest<.13)return out;
  // A tile covers four complete trail bins. Skip any quadrant away from
  // both the roads and the shoreline before sampling the close-up scatter.
  for(let qz=0;qz<=1;qz++)for(let qx=0;qx<=1;qx++){
    const left=x0+qx*48,top=z0+qz*48;
    const paths=layout.trails.at(left+24,top+24);
    if(!paths&&!shore)continue;
    const random=rng(seed(left,top)^0x93127f3b);
    for(let j=0;j<48;j+=EDGE_STEP)for(let i=0;i<48;i+=EDGE_STEP){
      const x=left+i+(.1+.8*random())*EDGE_STEP,z=top+j+(.1+.8*random())*EDGE_STEP;
      const chance=random();
      let road=Infinity;
      if(paths)for(const s of paths)road=Math.min(road,distanceToSegment(x,z,s)-s.r);
      if(road<1.32||(!shore&&road>6.8))continue;
      const p=soil.sample(x,z,true);
      if(!p||p.y<.14+1.58*p.slope||p.slope>.214)continue;
      const coast=p.y<1.66;
      if(!coast&&road>6.8)continue;
      const band=.5+.29*Math.sin(x*.171+z*.35)+.21*Math.sin(z*.156-x*.36);
      if(chance>(coast?.16+.88*band:.42+.58*band)||!rural(x,z))continue;
      if(!layout.clear(x,z,1.32,11)||layout.occupied?.(x,z,1.15))continue;
      if(coast&&PORT_SITES.some(port=>(port.x-x)**2+(port.z-z)**2<3.6**2))continue;
      const pebble=random()<(coast?.22+.38*(1-band):.32);
      const size=pebble?.48+random()*.74:.64+random()*.62;
      const kind=pebble?'shingle':coast?'rush':'verge';
      // The outside shoots reach 1.17 times the width. Leave another
      // 20 cm so even a strong gust cannot carry a reed over the road.
      const width=kind==='rush'?Math.min(size,(road-.2)/1.18):size;
      const tint=pebble?(random()>.42?0xe2c39d:0xbcb8ad):coast?(band>.54?0xd7e4a4:0xf9dfac):0xe0c27e;
      const rise=pebble?.63+.27*random():coast?.32+.54*band+.32*random():.38+.42*random();
      const yaw=TAU*random(),depth=width*(.83+.2*random()),light=.76+.38*random(),reach=random();
      // At the lake edge, avoid even a small patch bridging a break of slope
      // or extending beyond the last dry triangle of the playable ground.
      if(Math.max(Math.abs(x),Math.abs(z))>half-1.6||!aligned(soil,p,1,0,1.5,1.5,.054))continue;
      out.push(shoot(p,kind,yaw,width,rise,depth,tint,light,reach));
    }
  }
  return out;
}

export const FIELD_RANGE=232;
export function regionalFields(terrain:Terrain,layout:Layout,lanes:readonly Trail[]){
  const farmsByCell=farms(lanes),visible=new WeakMap<GroveCell,Farm>();
  function prepare(c:GroveCell,ground:boolean){
    const old=visible.get(c);
    if(old&&(!ground||old.edge))return old;
    const entry=old??{rows:[]},plots=farmsByCell.around.get(key(c.ix,c.iz));
    if(plots||ground){
      const soil=floorCell(terrain,c.ix*CELL,c.iz*CELL);
      if(!old&&plots&&soil.land)for(const p of plots)cultivate(p,c,soil,layout,entry.rows);
      if(ground)entry.edge=edges(c,soil,layout,terrain.extent/2);
    }
    if(!old)visible.set(c,entry);
    return entry;
  }
  return {plots:farmsByCell.count,prepare,get:(c:GroveCell)=>visible.get(c),
    retire(c:GroveCell){
      const record=visible.get(c);
      if(record)record.edge=undefined;
    },
    dispose:()=>farmsByCell.around.clear()};
}
