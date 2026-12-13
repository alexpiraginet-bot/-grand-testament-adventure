import type {Terrain} from './terrain.ts';
import type {Vec2} from './missions.ts';
import type {Obstacle} from './world-layout.ts';
import {rng} from './world-layout.ts';
import {GALILEE_SITES} from './galilee-sites.ts';
import {trailIndex,type Trail} from './galilee-grove-trails.ts';

export type StandKind = 'olive'|'palm'|'basalt'|'brush'|'oats'|'course';
export type Stand = Vec2 & {
  kind:StandKind; y:number; distantY:number; dx:number; dz:number;
  wide:number; tall:number; deep:number; yaw:number; hue:number; light:number;
  radius:number; reach:number; seen:number; level:number; shade:boolean;
};
type Foot=Pick<Stand,'x'|'y'|'z'|'dx'|'dz'|'distantY'>;
// Uniform records keep the visibility loop allocation-free as instances
// switch tiers. The three final fields are private to a single grove's view.
function stand(p:Foot,kind:StandKind,radius:number,yaw:number,wide:number,tall:number,
    deep:number,hue:number,light:number,reach:number):Stand{
  return {x:p.x,z:p.z,y:p.y,dx:p.dx,dz:p.dz,distantY:p.distantY,kind,radius,yaw,
    wide,tall,deep,hue,light,reach,seen:-1,level:-1,shade:false};
}
export type GroveCell = {
  ix:number; iz:number; last:number; roots:Stand[]; low?:Stand[];
};
export const CELL = 96, LOW_STEP = 4;
const BIN = 48, PAD = 24, STEP = 12, ROW = 13;
const TAU = 2*Math.PI;
const clamp = (t:number) => Math.max(0,Math.min(1,t));
const ease = (t:number) => t*t*(3-2*t);
const smooth = (lo:number,hi:number,t:number) => ease(clamp((t-lo)/(hi-lo)));
const key = (x:number,z:number) => x+z*65536;
const seed = (x:number,z:number) => Math.imul(x,0x6a165313)^Math.imul(z,0x2c1b3c6d)^0xed5ad4bb;
function value(x:number,z:number) {
  let a=seed(x,z);
  a=Math.imul(a^(a>>>16),0x7feb352d);
  a=Math.imul(a^(a>>>15),0x846ca68b);
  return ((a^(a>>>16))>>>0)/4294967296;
}
function patch(x:number,z:number,span:number) {
  const a=x/span,b=z/span,i=Math.floor(a),j=Math.floor(b),u=ease(a-i),v=ease(b-j);
  return (value(i,j)*(1-u)+value(i+1,j)*u)*(1-v)+(value(i,j+1)*(1-u)+value(i+1,j+1)*u)*v;
}

type House = Obstacle & {c:number;s:number};
function clearances(lines:readonly Trail[],obstacles:readonly Obstacle[]) {
  const bins=new Map<number,House[]>(),roads=trailIndex(lines);
  for(const b of obstacles){
    const house={...b,c:Math.cos(b.rot),s:Math.sin(b.rot)};
    const pad=Math.hypot(b.hx+13,b.hz+13);
    const x0=Math.floor((b.x-pad)/BIN),x1=Math.floor((b.x+pad)/BIN);
    const z0=Math.floor((b.z-pad)/BIN),z1=Math.floor((b.z+pad)/BIN);
    for(let j=z0;j<=z1;j++)for(let i=x0;i<=x1;i++){
      const id=key(i,j),bin=bins.get(id);
      if(bin)bin.push(house);else bins.set(id,[house]);
    }
  }
  function clear(x:number,z:number,roadMargin:number,houseMargin:number){
    for(const site of GALILEE_SITES){
      const p=site.square;
      if((p.x-x)**2+(p.z-z)**2<(14+roadMargin)**2)return false;
    }
    const bin=bins.get(key(Math.floor(x/BIN),Math.floor(z/BIN)));
    if(bin)for(const b of bin){
      const dx=x-b.x,dz=z-b.z;
      if(Math.abs(dx*b.c-dz*b.s)<b.hx+houseMargin&&Math.abs(dx*b.s+dz*b.c)<b.hz+houseMargin)return false;
    }
    return roads.clear(x,z,roadMargin);
  }
  return {bins,clear,roads};
}

/** Height and tilt of the rendered SW-to-NE triangle. The extended field
 * uses a 12 m visual grid near the player, even though the source is 24 m.
 * The extra two rows on each side reserve at least 20 m of dry shoreline. */
export function floorCell(terrain:Terrain,x0:number,z0:number){
  const heights=new Float64Array(ROW*ROW),dry=new Int8Array(64);
  let land=false,lowest=Infinity,highest=-Infinity;
  for(let j=0;j<ROW;j++)for(let i=0;i<ROW;i++){
    const y=terrain.heightAt(x0-PAD+i*STEP,z0-PAD+j*STEP);
    heights[j*ROW+i]=y;
    if(y>.5)land=true;
    lowest=Math.min(lowest,y);highest=Math.max(highest,y);
  }
  const height=(x:number,z:number,step:number)=>{
    const u=(x-x0+PAD)/step,v=(z-z0+PAD)/step,i=Math.floor(u),j=Math.floor(v);
    const s=step/STEP,k=(j*ROW+i)*s;
    const a=heights[k],b=heights[k+s],c=heights[k+ROW*s],d=heights[k+(ROW+1)*s];
    const fu=u-i,fv=v-j;
    if(fu+fv<=1)return a+fu*(b-a)+fv*(c-a);
    return d+(1-fv)*(b-d)+(1-fu)*(c-d);
  };
  function sample(x:number,z:number,shore=false){
    const u=(x-x0)/STEP,v=(z-z0)/STEP,i=Math.floor(u),j=Math.floor(v),id=i+8*j;
    if(i<0||i>=8||j<0||j>=8)return null;
    if(!shore&&!dry[id]){
      dry[id]=1;
      check:for(let row=j;row<=j+5;row++)for(let col=i;col<=i+5;col++)
        if(heights[row*ROW+col]<.12){dry[id]=-1;break check;}
    }
    if(!shore&&dry[id]<0)return null;
    const k=i+2+(j+2)*ROW,a=heights[k],b=heights[k+1],c=heights[k+ROW],d=heights[k+ROW+1];
    const first=u-i+v-j<=1,dx=(first?b-a:d-c)/STEP,dz=(first?c-a:d-b)/STEP;
    const y=height(x,z,STEP);
    return {x,z,y,dx,dz,slope:Math.sqrt(dx*dx+dz*dz),
      distantY:Math.max(Math.abs(x),Math.abs(z))<terrain.size/2?y:height(x,z,2*STEP)};
  }
  return {land,lowest,highest,sample,ground:(x:number,z:number)=>height(x,z,STEP)};
}

export function groveLayout(terrain:Terrain,roads:readonly Trail[],obstacles:readonly Obstacle[],
    occupied?:(x:number,z:number,r:number)=>boolean){
  const {bins,clear,roads:network}=clearances(roads,obstacles);
  // Query-only cells are kept separately so distant AI and collision tests
  // cannot age a visible tile out of the renderer's working set.
  const cache=new Map<number,GroveCell>();
  const active=new Map<number,GroveCell>();
  const half=terrain.extent/2;
  let made=0,dressed=0;
  function make(ix:number,iz:number,detail:boolean,roots?:Stand[]):Stand[]{
    const points:Stand[]=[],x0=ix*CELL,z0=iz*CELL;
    if(!terrain.region||x0>=half||z0>=half||x0+CELL<=-half||z0+CELL<=-half)return points;
    if(Math.hypot(Math.abs(x0+CELL/2)+CELL/2,Math.abs(z0+CELL/2)+CELL/2)<510)return points;
    const tile=floorCell(terrain,x0,z0);
    if(!tile.land)return points;
    const next=rng(seed(ix,iz)^(detail?0x9e3779b9:0));
    // Cultivated rows in the lower country alternate with irregular pockets
    // of brush and weathered basalt. Density varies across cell boundaries.
    const span=detail?LOW_STEP:12,side=CELL/span;
    for(let j=0;j<side;j++)for(let i=0;i<side;i++){
      const roll=next(),jitterX=next()-.5,jitterZ=next()-.5;
      const a=x0+(i+.5)*span,b=z0+(j+.5)*span;
      const woodland=patch(a,b,155),meadow=patch(a+2831,b-1105,49);
      const field=woodland>.58&&meadow>.24;
      const row=field&&!detail;
      const x=a+(row?jitterX*1.4+1.82*Math.sin(b*.033+a*.009):jitterX*span*.64);
      const z=b+(row?jitterZ*1.2+1.61*Math.sin(a*.04+b*.007):jitterZ*span*.64);
      const strength=smooth(510,842,Math.sqrt(x*x+z*z));
      if(roll>=strength||Math.abs(x)>half-4||Math.abs(z)>half-4)continue;
      const p=tile.sample(x,z);
      if(!p||p.y<.6||p.slope>.57)continue;
      const moisture=clamp(.6*woodland+.38*meadow+p.dz*.32+.12*(1-smooth(5,180,p.y)));
      const fertile=(1-smooth(380,1050,p.y))*(1-smooth(.16,.37,p.slope));
      const chance=roll/strength;
      const yaw=next()*TAU;
      if(detail){
        const bush=chance<.046+.31*smooth(.31,.79,moisture);
        if(!bush&&(chance>.17+.71*smooth(.13,.8,meadow)||p.slope>.38))continue;
        const wide=bush?.52+.86*next():.93+next()*.61;
        if(!clear(x,z,2.36*wide,bush?10.8:4.9))continue;
        const hue=bush?(meadow>.64?0xf3fcda:0xe4d6ac):(next()<.4?0xe1dbbb:0xffebc0);
        points.push(stand(p,bush?'brush':'oats',0,yaw,wide,wide*(.68+next()*.52),
          wide*(.86+next()*.25),hue,.71+.46*next(),next()));
        continue;
      }
      if(occupied&&Math.max(Math.abs(x),Math.abs(z))<1542&&occupied(x,z,4.25))continue;
      const treeChance=(.039+.32*smooth(.24,.75,moisture)+(field?.17:0))*fertile;
      if(chance<treeChance){
        const palm=p.y<112&&p.slope<.21&&next()<(1-p.y/130)*.31;
        const wide=palm?.77+next()*.53:.64+.73*next();
        if(!clear(x,z,wide*(palm?4.12:3.64),10+wide))continue;
        const tall=wide*(palm?.89+next()*.26:.84+next()*.43);
        const hue=palm?0xfff5cc:moisture<.45?0xeddbb2:next()<.46?0xc0d4b4:0xf9f3dd;
        points.push(stand(p,palm?'palm':'olive',wide*(palm?.33:.425),yaw,wide,tall,
          wide*(.83+.25*next()),hue,.83+next()*.36,next()));
      }else if(chance<treeChance+.035+.31*smooth(.12,.37,p.slope)+.068*(1-moisture)){
        const wide=.47+next()*.86;
        if(!clear(x,z,wide*1.48,10+wide))continue;
        points.push(stand(p,'basalt',wide*.74,yaw,wide,wide*(.63+next()*.54),
          wide*(.64+next()*.28),p.y>560?0xf8e7c3:0xddd8ce,.74+next()*.45,next()));
      }
    }
    if(detail&&next()<.47){
      // An intermittent low field edge follows the contour. Each short course
      // gets the slope of its own triangle and ends before a path or threshold.
      const x=x0+22+next()*52,z=z0+22+next()*52,c=tile.sample(x,z);
      if(c&&c.y>6&&c.y<495&&c.slope>.037&&c.slope<.212){
        const yaw=Math.atan2(c.dx,c.dz),a=Math.cos(yaw),b=-Math.sin(yaw);
        for(let k=-3;k<=3;k++){
          const p=tile.sample(x+k*3.77*a,z+k*3.77*b);
          if(!p||p.slope>.263||next()<.12||!clear(p.x,p.z,2.55,12.5))continue;
          if(next()>smooth(510,842,Math.hypot(p.x,p.z)))continue;
          if(roots?.some(q=>(p.x-q.x)**2+(p.z-q.z)**2<(q.radius+2)**2))continue;
          // Do not lay a long rigid row across a sharp change of grade.
          const start=tile.sample(p.x-1.94*a,p.z-1.94*b),end=tile.sample(p.x+1.94*a,p.z+1.94*b);
          const change=1.94*(p.dx*a+p.dz*b);
          if(!start||!end||Math.abs(start.y-p.y+change)>.05||Math.abs(end.y-p.y-change)>.05)continue;
          points.push(stand(p,'course',0,yaw,1,.84+next()*.18,1,0xf3ece2,.89+next()*.22,next()));
        }
      }
    }
    return points;
  }
  function cell(ix:number,iz:number,keep=false){
    const k=key(ix,iz);
    let c=active.get(k)??cache.get(k);
    if(!c){c={ix,iz,last:0,roots:make(ix,iz,false)};made++;}
    if(keep){cache.delete(k);active.set(k,c);}
    else if(!active.has(k)&&!cache.has(k)){
      if(cache.size>=64)cache.delete(cache.keys().next().value!);
      cache.set(k,c);
    }
    return c;
  }
  function carpet(c:GroveCell){
    if(!c.low){c.low=make(c.ix,c.iz,true,c.roots);dressed++;}
    return c.low;
  }
  function blocked(x:number,z:number,r=0){
    if(!terrain.region||!Number.isFinite(x+z+r)||r<0||Math.abs(x)>half+r||Math.abs(z)>half+r)return false;
    if(r<509&&x*x+z*z<(509-r)**2)return false;
    const reach=r+1,side=half/CELL;
    const left=Math.max(-side,Math.floor((x-reach)/CELL)),right=Math.min(side-1,Math.floor((x+reach)/CELL));
    const top=Math.max(-side,Math.floor((z-reach)/CELL)),bottom=Math.min(side-1,Math.floor((z+reach)/CELL));
    for(let j=top;j<=bottom;j++)
      for(let i=left;i<=right;i++)
        for(const p of cell(i,j).roots)
          if((p.x-x)**2+(p.z-z)**2<(p.radius+r)**2)return true;
    return false;
  }
  function dispose(){cache.clear();active.clear();bins.clear();}
  return {active,cell,carpet,blocked,clear,occupied,trails:network,dispose,stats:()=>({cells:active.size,queries:cache.size,made,dressed,bins:bins.size+network.size})};
}
