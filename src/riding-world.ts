import {MOUNT_RULES,type MountBarrier,type MountBodyQuery,type MountWorld,type MountedState} from './mount-controller.ts';
import {BODY_HEIGHT,contact,type VillagePhysics} from './village-physics.ts';
import type {FaunaAgent} from './fauna-simulation.ts';
import type {Obstacle} from './world-layout.ts';

type Disc=(x:number,z:number,radius:number)=>boolean;
type Animal=Pick<FaunaAgent,'id'|'kind'|'x'|'z'|'radius'>;
export type RidingWorldOptions={
  physics:VillagePhysics;
  /** House footprints, thresholds, ladders, stalls, work tables and harbor. */
  obstacles:readonly Obstacle[];
  /** Radius-aware trees, movable scenery and story props. */
  blocked:Disc;
  /** Boats, piers and dry-looking quays that should stay on foot. */
  shore:(x:number,z:number)=>boolean;
  /** People only. Never include the ridden animal or its rider here. */
  occupied:Disc;
  /** Current live fauna, including the mount itself. */
  animals:()=>readonly Animal[];
  margin?:number;
};

// R8 hoof-to-ear half height. The fitted rider, including the hand
// offset from the animal's centreline, controls the combined width.
const ARM=.57;
export function ridingBody(scale:number){
  if(!Number.isFinite(scale)||scale<=0)throw Error('Invalid donkey scale');
  const radius=.314*scale+.30;
  return {radius,halfLength:radius+ARM*scale,halfHeight:.70*scale,mountedHeight:1.01*scale+1.05};
}

type Ground=Pick<MountWorld,'heightAt'>;
// Account for a leaning rider on a bank and the animal's projection
// on a grade. Measure on the actual hoof surface, never the water mesh.
function tilted(world:Ground,x:number,z:number,yaw:number,r:number,arm:number){
  const dx=Math.sin(yaw),dz=-Math.cos(yaw);
  const sine=(u:number,v:number,d:number)=>{
    const h=world.heightAt(x+u*d,z+v*d)-world.heightAt(x-u*d,z-v*d);
    return Math.abs(h)/Math.hypot(h,2*d);
  };
  const scale=arm/ARM;
  return {radius:r+scale*sine(-dz,dx,r),arm:arm+1.1*scale*sine(dx,dz,arm)};
}

/** For StreetCrowd.update and the ambient animal simulation. Replace the
 * original donkey disc with these bodies while riding. Neighbours can
 * then avoid the nose and hindquarters before the rider reaches them. */
export function ridingSpace(state:MountedState,world?:Ground){
  const {x,z,radius,heading}=state,arm=(state.halfLength??radius)-radius;
  if(arm<=0)return [{x,z,radius}];
  const size=world?tilted(world,x,z,heading,radius,arm):{radius,arm};
  const dx=Math.sin(heading)*size.arm,dz=-Math.cos(heading)*size.arm;
  // Half the spacing is the largest gap to the nearest disc centre.
  const r=Math.hypot(size.radius,size.arm*.5);
  return [{x:x-dx,z:z-dz,radius:r},{x,z,radius:r},{x:x+dx,z:z+dz,radius:r}];
}

// R8 at scale 1.15 on a 42% cross slope still fits this bin halo.
const CELL=8,REACH=1.65;
const cell=(v:number)=>Math.floor(v/CELL);
const key=(x:number,z:number)=>x+65536*z;
const empty:readonly Obstacle[]=[];

// Reuse the town's boxes, including the full plot of an open house.
// The player's walking grid deliberately permits these doorways.
function scenery(boxes:readonly Obstacle[]){
  const grid=new Map<number,Obstacle[]>();
  for(const b of boxes){
    const c=Math.abs(Math.cos(b.rot)),s=Math.abs(Math.sin(b.rot));
    const x=c*b.hx+s*b.hz+REACH,z=c*b.hz+s*b.hx+REACH;
    for(let i=cell(b.x-x);i<=cell(b.x+x);i++){
      for(let j=cell(b.z-z);j<=cell(b.z+z);j++){
        const k=key(i,j),list=grid.get(k);
        if(list)list.push(b);else grid.set(k,[b]);
      }
    }
  }
  const local=(x:number,z:number,r:number)=>r>REACH?boxes:grid.get(key(cell(x),cell(z)))??empty;
  const blocked=(x:number,z:number,r:number,low:number,high:number)=>{
    for(const b of local(x,z,r)){
      if((b.top??Infinity)<=low||(b.bottom??-Infinity)>=high)continue;
      if(contact(x,z,b,r))return true;
    }
    return false;
  };
  return {local,blocked};
}

const diagonal=Math.SQRT1_2;
const ring=[[1,0],[-1,0],[0,1],[0,-1],[diagonal,diagonal],[-diagonal,diagonal],
  [diagonal,-diagonal],[-diagonal,-diagonal]] as const;

/** A street-only view of the same terrain used for the animal's hooves.
 * Instantiate once after placing village props. The callbacks stay live
 * during a ride, including the recheck of a previously offered side exit. */
export function ridingWorld(options:RidingWorldOptions):MountWorld{
  const {physics,margin=60,blocked,occupied,shore}=options;
  if(!Number.isFinite(margin)||margin<0)throw Error('Invalid riding margin');
  const fixed=scenery(options.obstacles);
  const {dryHeight,maxSlope,groundTolerance,maxFootHeightError,maxQueryDistance}=MOUNT_RULES;
  const heightAt=(x:number,z:number)=>physics.ground(x,z);
  const ground={heightAt};
  const inside=(x:number,z:number)=>Number.isFinite(x+z)&&physics.terrain.inside(x,z,margin)&&!shore(x,z);

  // Use the very same sections as a stationary sweep, but add a short
  // sensing distance. Only fixed boxes steer the mount. People, moving
  // objects and water are still checked by bodyClear on every attempt.
  function barrier(s:MountedState):MountBarrier|null{
    const {x,z,y,radius,heading,height}=s,arm=(s.halfLength??radius)-radius;
    const size=arm>0?tilted(ground,x,z,heading,radius,arm):{radius,arm};
    const sections=Math.ceil(2*size.arm/.22),n=Math.sin(heading),c=Math.cos(heading);
    const reach=.16+.06*s.speed,probe=Math.hypot(size.radius,sections?size.arm/sections:0)+reach;
    let overlap=0,best:MountBarrier|null=null;
    for(let j=0;j<=sections;j++){
      const v=sections?size.arm*(2*j/sections-1):0,px=x+n*v,pz=z-c*v;
      for(const b of fixed.local(px,pz,probe)){
        if((b.top??Infinity)<=y||(b.bottom??-Infinity)>=y+height)continue;
        const push=contact(px,pz,b,probe);
        if(!push)continue;
        const d=Math.hypot(push.x,push.z);
        if(d>overlap){
          overlap=d;
          best={x:push.x/d,z:push.z/d,gap:reach-d};
        }
      }
    }
    return best;
  }

  function clear(x:number,z:number,r:number,root:number,along:number,height:number,
      animals:readonly Animal[],id:string){
    if(!physics.terrain.inside(x,z,margin+r)||shore(x,z)||blocked(x,z,r)||occupied(x,z,r))return false;
    const y=heightAt(x,z);
    if(!Number.isFinite(y)||y<dryHeight||Math.abs(y-root)>along*maxSlope+groundTolerance)return false;
    const low=Math.min(root,y),high=Math.max(root,y)+Math.max(BODY_HEIGHT,height);
    if(fixed.blocked(x,z,r,low,high)||physics.at(x,z)||physics.ceilingAt(x,z,low)<high)return false;
    // The sight grid includes swinging doors, market beams, the stone
    // foundation and the timber ladder. Query a continuous height range.
    const layers=Math.max(1,Math.ceil((high-low)/(2*r)));
    for(let i=0;i<layers;i++){
      const level=layers===1?(low+high)*.5:low+r+i*(high-low-2*r)/(layers-1);
      if(physics.cameraSolid(x,level,z,r))return false;
    }
    for(const a of animals){
      if(a.kind==='fish'||a.kind==='donkey'&&a.id===id)continue;
      if((x-a.x)**2+(z-a.z)**2<(r+a.radius)**2)return false;
    }
    // A hoof or a dismount foot can overhang the lake while the centre
    // remains dry. Recheck the perimeter even on a turn in place.
    for(const [dx,dz] of ring){
      const px=x+dx*r,pz=z+dz*r,foot=heightAt(px,pz);
      if(!Number.isFinite(foot)||foot<dryHeight||Math.abs(foot-y)>maxSlope*r+groundTolerance||
        shore(px,pz))return false;
    }
    return true;
  }

  function bodyClear(q:MountBodyQuery){
    const {from:a,to:b,radius:r,height:h,animalId:id}=q;
    const half=q.halfLength??r,heading=q.fromHeading??0,end=q.toHeading??heading;
    if(!a||!b||!Number.isFinite(a.x+a.y+a.z+b.x+b.y+b.z+r+h+half+heading+end)||!id||
      q.phase!=='ride'&&q.phase!=='mount'&&q.phase!=='dismount'||
      r<MOUNT_RULES.riderRadius||half<r||half>3||h<MOUNT_RULES.riderHeight||h>6||
      half>r&&(q.fromHeading===undefined||q.toHeading===undefined))return false;
    const dx=b.x-a.x,dz=b.z-a.z,d=Math.hypot(dx,dz);
    if(d>maxQueryDistance||!inside(a.x,a.z)||!inside(b.x,b.z))return false;
    const turn=Math.atan2(Math.sin(end-heading),Math.cos(end-heading));
    let spine=half-r,width=r;
    if(spine>0){
      const checks=Math.ceil((d+Math.abs(turn)*spine)/.18);
      for(let i=0;i<=checks;i++){
        const u=checks?i/checks:0;
        const size=tilted(ground,a.x+dx*u,a.z+dz*u,heading+turn*u,r,half-r);
        if(!Number.isFinite(size.radius+size.arm))return false;
        spine=Math.max(spine,size.arm);width=Math.max(width,size.radius);
      }
    }
    const travel=d+Math.abs(turn)*spine;
    const steps=Math.ceil(travel/.18),sections=Math.ceil(2*spine/.22);
    // Cover the space *between* probes. Each longitudinal interval and
    // motion chord adds its squared half-length to the squared radius.
    // The sagitta accounts for the arc swept by the nose and hindquarters.
    const padding=steps?spine*(1-Math.cos(.5*turn/steps)):0;
    const radius=Math.hypot(width,sections?spine/sections:0,steps ? .5*travel/steps : 0)+padding;
    const herd=options.animals();
    let previous=a.y;
    for(let i=0;i<=steps;i++){
      const u=steps?i/steps:0,x=a.x+dx*u,z=a.z+dz*u,y=heightAt(x,z);
      if(!Number.isFinite(y)||y<dryHeight||i===0&&Math.abs(y-a.y)>maxFootHeightError||
        i===steps&&Math.abs(y-b.y)>maxFootHeightError||
        i>0&&Math.abs(y-previous)>maxSlope*d/steps+groundTolerance)return false;
      previous=y;
      const angle=heading+turn*u,s=Math.sin(angle),c=Math.cos(angle);
      for(let j=0;j<=sections;j++){
        const v=sections?spine*(j*2/sections-1):0;
        if(!clear(x+s*v,z-c*v,radius,y,Math.abs(v),h,herd,id))return false;
      }
    }
    return true;
  }
  return {heightAt,inside,bodyClear,barrier};
}
