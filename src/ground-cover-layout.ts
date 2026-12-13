import type {Terrain} from './terrain.ts';
import {districtStreets,yards} from './districts.ts';
import {buildingPoint,distanceToSegment,rng,type Obstacle,type Segment} from './world-layout.ts';
import {trailIndex,type Trail} from './galilee-grove-trails.ts';
import {renderedGroundHeight} from './village-house-placement.ts';

export type CoverOptions={
  obstacles:readonly Obstacle[];doors:readonly Obstacle[];
  trees:readonly {x:number;z:number;r:number}[];routes:readonly Segment[];
  lanes?:readonly Trail[];low:boolean;ultra:boolean;
};
export const coverKinds=['stone','straw','leaf','grass','herb'] as const;
export type CoverKind=typeof coverKinds[number];
export type CoverSample={
  kind:CoverKind;x:number;y:number;z:number;dx:number;dz:number;heading:number;
  width:number;height:number;depth:number;hex:number;value:number;
};
type Wall=Obstacle&{c:number;s:number;door:boolean};
type Trunk=CoverOptions['trees'][number];
type Bin={walls:Wall[];roots:Trunk[];paths:Segment[]};
type Floor={y:number;dx:number;dz:number;seam:number};

export const COVER_TILE=4;
export const COVER_SPREAD=.4;
const BIN=8;
const tau=2*Math.PI;
const hash=(x:number,z:number)=>x+z*65536;
const smooth=(a:number,b:number,t:number)=>{
  if(t<=a)return 0;
  if(t>=b)return 1;
  const f=(t-a)/(b-a);
  return f*f*(3-2*f);
};
const fades=(a:number,b:number,t:number)=>1-smooth(a,b,t);

// Match the two triangles rendered inside each DEM cell.
// The distance to the nearest edge tells us when a sample might span a crease.
function floorAt(t:Terrain,x:number,z:number):Floor{
  const u=(x+t.size/2)/t.step,v=(z+t.size/2)/t.step;
  const i=Math.floor(u),j=Math.floor(v),fx=u-i,fz=v-j;
  const k=j*t.n+i;
  let a=t.h[k],b=t.h[k+1],c=t.h[k+t.n],d=t.h[k+t.n+1];
  if(t.region&&(i<0||j<0||i>=t.n-1||j>=t.n-1)){
    const x0=i*t.step-t.size/2,z0=j*t.step-t.size/2;
    a=t.heightAt(x0,z0);b=t.heightAt(x0+t.step,z0);
    c=t.heightAt(x0,z0+t.step);d=t.heightAt(x0+t.step,z0+t.step);
  }
  const lower=fx+fz<=1;
  const dx=lower?b-a:d-c,dz=lower?c-a:d-b;
  const y=lower?a+fx*dx+fz*dz:d-(1-fx)*dx-(1-fz)*dz;
  const seam=Math.min(fx,fz,1-fx,1-fz,Math.abs(1-fx-fz)*Math.SQRT1_2)*t.step;
  return {dx:dx/t.step,dz:dz/t.step,seam,y};
}

function support(t:Terrain,x:number,z:number,p:Floor,r:number,tolerance:number){
  if(p.seam>=r)return true;
  for(const a of [-r,r])for(const b of [-r,r]){
    const h=renderedGroundHeight(t,x+a,z+b);
    if(Math.abs(h-(p.y+a*p.dx+b*p.dz))>tolerance)return false;
  }
  return true;
}

function wallDistance(x:number,z:number,body:Wall){
  const u=x-body.x,v=z-body.z;
  const dx=Math.max(0,Math.abs(u*body.c-v*body.s)-body.hx);
  const dz=Math.max(0,Math.abs(u*body.s+v*body.c)-body.hz);
  return Math.sqrt(dx*dx+dz*dz)-(body.door?.24:0);
}

// A parent close to a wall can still seed alongside it. Test the new
// location only when the parent cannot guarantee the full cluster fits.
function fits(b:Bin|undefined,x:number,z:number,r:number,plant:boolean){
  if(!b)return true;
  for(const body of b.walls)if(wallDistance(x,z,body)<r)return false;
  for(const t of b.roots)if((t.x-x)**2+(t.z-z)**2<(t.r+r)**2)return false;
  if(plant)for(const s of b.paths)if(distanceToSegment(x,z,s)<s.r+r)return false;
  return true;
}

const basalt=[0x8e877a,0x817e76,0xb9a389,0x716c62,0x71685e,0xb19c80,0xc1b4a1];
const beach=[0x69635d,0x4f5352,0x928c7d,0x77695c,0xaba696,0x7e7568,0x595552];
const cane=[0xb78d59,0xd2af73,0xa87c49,0xcba565,0x977043,0xc69653];
const leaf=[0x936132,0x7f672e,0x945533,0x906c38,0xb17a37,0x6a6036];
const amber=[0xb09052,0xbf9f62,0x907b47,0xb29554,0x947641,0xcaa967];
const blade=[0x78783e,0x858142,0x6d7334,0x928d4a,0x77773b];
const herb=[0x787c45,0x5e683a,0x70783e,0x696e3b,0x5d6537,0x7d7c42];

/**
 * Index only static footprints. Two visits to the same tile use the same
 * seed and triangle, even after eviction. The low tier keeps a subset of
 * those same samples.
 */
export function createCoverField(terrain:Terrain,options:CoverOptions){
  const buckets=new Map<number,Bin>();
  const lanes=options.lanes?.length?trailIndex(options.lanes):null;
  function insert(x:number,z:number,rx:number,rz:number,add:(b:Bin)=>void){
    const left=Math.floor((x-rx)/BIN),top=Math.floor((z-rz)/BIN);
    const right=Math.floor((x+rx)/BIN),bottom=Math.floor((z+rz)/BIN);
    for(let j=top;j<=bottom;j++)for(let i=left;i<=right;i++){
      const id=hash(i,j);
      let b=buckets.get(id);
      if(!b)buckets.set(id,b={walls:[],paths:[],roots:[]});
      add(b);
    }
  }
  function wall(body:Obstacle,door=false){
    const c=Math.cos(body.rot),s=Math.sin(body.rot);
    const b={...body,c,s,door};
    const pad=door?1:b.hx>=2&&b.hz>=2?8:2.6;
    insert(body.x,body.z,Math.abs(c)*body.hx+Math.abs(s)*body.hz+pad,
      Math.abs(s)*body.hx+Math.abs(c)*body.hz+pad,bin=>bin.walls.push(b));
  }
  function path(s:Segment){
    insert((s.ax+s.bx)*.5,(s.az+s.bz)*.5,Math.abs(s.bx-s.ax)*.5+s.r+3,
      Math.abs(s.bz-s.az)*.5+s.r+3,b=>b.paths.push(s));
  }
  for(const b of options.obstacles)wall(b);
  for(const root of options.trees)insert(root.x,root.z,4.5,4.5,b=>b.roots.push(root));
  for(const segment of [...options.routes,...districtStreets])path(segment);
  for(const yard of yards)path({ax:yard.x,az:yard.z,bx:yard.x,bz:yard.z,r:yard.radius*.91});
  for(const door of options.doors){
    wall(door,true);
    const a=buildingPoint(door,0,-door.hz),b=buildingPoint(door,0,door.hz+1.5);
    path({ax:a.x,az:a.z,bx:b.x,bz:b.z,r:door.hx*.92});
  }
  // The approach behind the first bread stall is part of the worn lane.
  path({ax:-9.46,az:26.24,bx:-9.1,bz:35.1,r:1.12});
  const density=options.low?.43:options.ultra?1:.77;

  function tile(ix:number,iz:number){
    const points:CoverSample[]=[];
    const seed=Math.imul(ix,73856093)^Math.imul(iz,19349663)^0x5a7de6;
    const noise=rng(seed);
    // A tile belongs entirely to one bin, including negative world coordinates.
    let b=buckets.get(hash(Math.floor(ix*COVER_TILE/BIN),Math.floor(iz*COVER_TILE/BIN)));
    if(lanes){
      const x=(ix+.5)*COVER_TILE,z=(iz+.5)*COVER_TILE,near=lanes.at(x,z);
      // A four-metre footprint plus the full verge and its seed dispersal.
      // Copy paths only when needed. Several tiles share the same local bin.
      if(near){
        let local:Bin|undefined;
        for(const s of near){
          if(distanceToSegment(x,z,s)>s.r+7)continue;
          local??={walls:b?.walls??[],roots:b?.roots??[],paths:b?b.paths.slice():[]};
          local.paths.push(s);
        }
        if(local)b=local;
      }
    }
    for(let j=0;j<8;j++)for(let i=0;i<8;i++){
      const x=(ix+(i+noise())/8)*COVER_TILE,z=(iz+(j+noise())/8)*COVER_TILE;
      const chance=noise(),choice=noise(),size=noise(),yaw=noise(),aspect=noise(),tint=noise(),light=noise();
      if(chance>=density||!terrain.inside(x,z,1))continue;
      const floor=floorAt(terrain,x,z);
      if(floor.y<.024||floor.dx**2+floor.dz**2>.28**2)continue;
      let frontage=10,post=4,tree=5,pathDist=4,available=5;
      if(b){
        // Distance to the closest point of the rotated footprint, in metres.
        for(const body of b.walls){
          const d=wallDistance(x,z,body);
          available=Math.min(available,d);
          if(available<.068)break;
          if(body.hx>=2&&body.hz>=2)frontage=Math.min(frontage,d);
          else if(!body.door)post=Math.min(post,d);
        }
        if(available<.068)continue;
        for(const root of b.roots)tree=Math.min(tree,Math.sqrt((x-root.x)**2+(z-root.z)**2)-root.r);
        available=Math.min(available,tree);
        if(available<.068)continue;
        for(const s of b.paths)pathDist=Math.min(pathDist,distanceToSegment(x,z,s)-s.r);
      }
      // Changes along the wind and across it break up the apron of every
      // building. The clear width of the path itself never depends on noise.
      const wave=Math.sin(.94*x+.66*z)+.63*Math.sin(2.18*z-.71*x)+.35*Math.sin(x*3.9+4.77*z);
      const patch=smooth(-.79,.96,wave);
      const shore=fades(.21,.96,floor.y),wash=fades(.055,.33,floor.y);
      const verge=fades(.35,1.82,Math.abs(pathDist-.49));
      const root=fades(.25,3.35,tree),wall=fades(.17,1.32,frontage),stall=fades(.36,2.14,post);
      const rural=smooth(2,7.4,frontage)*(1-stall);
      const sheltered=Math.max(wall,root,stall*.7);
      const drift=.23+.77*patch;
      const edge=smooth(-.45,.48,pathDist);
      const growth=smooth(.18,.68,pathDist)*smooth(.29,.86,floor.y);
      const stones=.028+(edge*.039+.195*sheltered+.23*shore+.19*verge)*(.48+.52*patch);
      const stalks=(.014+.285*stall+.081*wall+.079*verge+.143*shore)*drift*(1-wash);
      const leaves=(.014+.216*root+.096*wall+.027*edge)*(.65+.35*patch)*(1-shore);
      const green=growth*(.019+.237*wall+.145*root+.085*rural+.221*verge)*drift*(1-.83*stall);
      const sum=stones+stalks+leaves+green;
      if(chance>=density*sum)continue;
      const s=choice*sum;
      const kind:CoverKind=s<stones?'stone':s<stones+stalks?'straw':s<stones+stalks+leaves?'leaf':
        s<sum-green*(.16+.17*root+.14*wall)?'grass':'herb';
      const plant=kind==='grass'||kind==='herb';
      const stone=kind==='stone';
      const damp=fades(.68,1.53,floor.y);
      const dry=(light*.7+patch*.22+frontage*.012)>.3+.42*damp+.16*root;
      const palette=stone?(shore>.42?beach:basalt):kind==='grass'?(dry?amber:blade):kind==='herb'?herb:kind==='leaf'?leaf:cane;
      const hex=palette[Math.min(palette.length-1,Math.floor(tint*palette.length))];
      // Smaller, flatter chips survive on the compacted tread. Larger ones
      // collect on the shoulders and in strands just above the wet sand.
      const width=stone?(.62+1.18*size*size)*(.73+.37*edge+.26*shore+.14*sheltered):
        plant?(.73+.83*size)*(.96+.12*rural+.11*verge+.06*wall):.76+.83*size+.29*stall;
      const depth=width*(.71+.45*aspect);
      const height=stone?width*(.55+.42*aspect):plant?width*(.71+.47*aspect):width;
      const radius=Math.max(width,depth)*(stone?.084:kind==='straw'?.123:plant?.163:.087);
      const free=plant?Math.min(available,pathDist):available;
      const tolerance=plant?.018:stone?.007:.002;
      if(radius>free||!support(terrain,x,z,floor,radius,tolerance))continue;
      const heading=kind==='straw'?.56+.24*wave+(yaw-.5)*3.14:yaw*tau;
      const value=(.78+.45*light)*(1-.29*wash);
      points.push({kind,x,z,y:floor.y,dx:floor.dx,dz:floor.dz,heading,width,height,depth,hex,value});
      // Seed heads shed close to the parent. Dry fragments settle along
      // the same lee, leaving open ground between groups. An independent
      // sequence keeps the lighter profiles a subset of the same landscape.
      const group=rng(seed^Math.imul(j*8+i+1,2654435761));
      const gathered=plant?.92:stone?.09+.31*shore+.25*verge:
        kind==='straw'?.11+.49*stall+.25*shore:.16+.54*root;
      if(group()>gathered)continue;
      const count=1+Math.floor(group()*(plant?4.4:stone?1.3:2.1));
      let angle=group()*tau;
      for(let n=0;n<count;n++){
        angle+=1.67+group()*1.29;
        if(options.low&&n===2)break;
        const offset=(plant?.106:stone?.073:.081)+group()*(plant?.282:.15);
        const f=.53+.394*group(),r=radius*f;
        const px=x+Math.cos(angle)*offset,pz=z+Math.sin(angle)*offset;
        if(offset+r>free&&!fits(b,px,pz,r,plant))continue;
        const bed=floorAt(terrain,px,pz);
        if(bed.y<(plant?.29:kind==='leaf'?.27:.024)||bed.dx**2+bed.dz**2>.28**2||
          !support(terrain,px,pz,bed,r,tolerance))continue;
        const spin=(group()-.5)*(kind==='straw'?1.95:tau);
        const color=plant||group()>.43?hex:palette[Math.floor(group()*palette.length)];
        points.push({kind,x:px,z:pz,y:bed.y,dx:bed.dx,dz:bed.dz,heading:heading+spin,
          width:width*f,height:height*f*(plant?.73+.35*group():1),depth:depth*f,
          hex:color,value:value*(.72+.43*group())});
      }
    }
    return points;
  }
  return {tile,dispose:()=>buckets.clear()};
}
