import type {FaunaAgent,FaunaBlocker,FaunaTerrain} from './fauna-simulation.ts';
import {supportIncline} from './fauna-steering.ts';
import {animalGap,animalSweep,animalTop} from './animal-space.ts';

export type PassingHero={x:number;y:number;z:number;vx:number;vz:number;id?:string;clearFor?:FaunaAgent};
export type SideStep={x:number;z:number;until:number;donkey?:string;retry?:number};
type Clear=(x:number,z:number)=>boolean;
type Intent={dx:number;dz:number;speed:number;turn?:number};
const still:Intent={dx:0,dz:0,speed:0};
const distance=(x:number,z:number)=>Math.hypot(x,z);

/** Broad phase for the two approved domestic rigs. Y is the sole of the
 * pedestrian. A bird below a jumping player or on another floor is safe. */
export function nearWalker(a:FaunaAgent,p?:PassingHero){
  if(!p||a.kind!=='chicken'&&a.kind!=='donkey')return;
  const close=(p.x-a.x)**2+(p.z-a.z)**2<4.38**2;
  if(close&&p.y<a.y+animalTop(a)&&p.y+1.76>a.y)return p;
  const donkey=p.clearFor;
  if(a.kind==='chicken'&&donkey&&(a.x-donkey.x)**2+(a.z-donkey.z)**2<3.8**2&&Math.abs(a.y-donkey.y)<.82)return p;
}

// Take the short way out of the approaching person's path. A sideways
// destination is a walking goal; only forward footfalls can get there.
function stepAside(a:FaunaAgent,p:PassingHero,speed:number,clear:Clear,blocked:FaunaBlocker):SideStep|null{
  const ux=p.vx/speed,uz=p.vz/speed,dx=a.x-p.x,dz=a.z-p.z;
  const along=dx*ux+dz*uz,side=dz*ux-dx*uz;
  const large=a.kind==='donkey';
  if(along<=.03||along>Math.max(2.33,speed*1.08+.52)||Math.abs(side)>(large?a.radius+.26:.75))return null;
  const end={x:p.x+ux*along,z:p.z+uz*along};
  if(animalSweep(a,p,end)>.11)return null;
  // A fast walker behind a wall cannot startle a hen on this side.
  const n=Math.ceil(distance(dx,dz)/.24);
  for(let i=1;i<n;i++)if(blocked(p.x+dx*i/n,p.z+dz*i/n))return null;
  const facing=Math.sin(a.heading)*ux-Math.cos(a.heading)*uz;
  const right=-Math.sin(a.heading)*uz-Math.cos(a.heading)*ux;
  const sign=Math.abs(side)>.1?Math.sign(side):right<0?-1:1;
  for(const preferred of [true,false]){
    if(!preferred&&Math.abs(side)>.1)break;
    const dir=preferred?sign:-sign;
    const width=Math.min(large?1.4:.78,Math.max(.23,.36+a.radius-side*dir));
    const forward=Math.max(-.12,.22*facing)+.17;
    const x=ux*forward-uz*width*dir,z=uz*forward+ux*width*dir;
    // The actual curved walk is checked again by stepFauna on every tick.
    for(const amount of [1,.55]){
      if(!clear(a.x+x*amount,a.z+z*amount)||!clear(a.x+x*amount*.5,a.z+z*amount*.5))continue;
      return {x:a.x+x*amount,z:a.z+z*amount,until:a.time+2.05};
    }
  }
  return {x:a.x,z:a.z,until:a.time};
}

// During a recall the grain in the visitor's bag also attracts the hens.
// Leave the returning donkey a track and leave room for the rider to walk
// from the muzzle around either shoulder to the blanket.
function forSaddle(a:FaunaAgent,p:PassingHero,dt:number,clear:Clear):Intent|null{
  const mount=p.clearFor;
  let plan=a.sideStep?.donkey?a.sideStep:undefined;
  if(!mount||mount.kind!=='donkey'){
    if(!plan)return null;
    if(a.time<plan.until&&distance(p.vx,p.vz)<=1.02)return still;
    delete a.sideStep;return null;
  }
  const x=mount.x-p.x,z=mount.z-p.z,d=distance(x,z);
  if(!(d>.45&&d<16))return null;
  const ux=x/d,uz=z/d,dx=a.x-p.x,dz=a.z-p.z;
  const along=dx*ux+dz*uz,side=dx*uz-dz*ux;
  const past=along-d;
  const width=mount.radius+a.radius+.12;
  // ridingBody's width and half-length, plus the rider's 30 cm radius,
  // the 18 cm mounting gap and clearance around the bird.
  const body=.30+.314*mount.scale;
  const edge=a.radius+.10;
  const flank=body+.30+.18+.30+edge,tail=body+.57*mount.scale+edge;
  if(along< -1.4||past>tail+.5||Math.abs(side)>flank+.66)return null;
  if(plan?.donkey!==mount.id){
    plan=a.sideStep={x:a.x,z:a.z,until:0,donkey:mount.id};
  }
  plan.until=a.time+2.5;
  const limit=along<2.58?flank:width;
  const escape=Math.min(along+.75,limit-Math.abs(side),past>0?tail-distance(past,side):Infinity);
  if(escape<=0){
    plan.x=a.x;plan.z=a.z;plan.retry=a.time+.24;
    return still;
  }
  const remaining=distance(plan.x-a.x,plan.z-a.z);
  if(!plan.retry||a.time>=plan.retry&&(!a.moving||remaining<.06)){
    const right=Math.sin(a.heading)*uz+Math.cos(a.heading)*ux;
    const sign=Math.abs(side)>.07?Math.sign(side):right<0?-1:1;
    // Probe short segments rather than searching a whole courtyard. As the
    // donkey turns the next stride can take a different safe line.
    const target=plan;
    const tryStep=(forward:number,out:number)=>{
      const span=distance(forward,out);
      const k=Math.min(1,1.12/span);
      const sx=k*(forward*ux+out*uz),sz=k*(forward*uz-out*ux);
      const safe=Math.min(distance(dx,dz),a.radius+.33);
      for(let i=1;i<=3;i++){
        const u=i/3;
        if(distance(dx+sx*u,dz+sz*u)<safe||!clear(a.x+sx*u,a.z+sz*u))return false;
      }
      target.x=a.x+sx;target.z=a.z+sz;
      return true;
    };
    const shift=sign*(limit+.13)-side;
    const found=along<.18&&tryStep(-.88-along,sign*.24)||
      past>.5&&tryStep(tail+.1-past,sign*.18)||
      tryStep(.12,shift)||tryStep(-.42,shift)||tryStep(.62,shift)||
      Math.abs(side)<.24&&tryStep(.18,-sign*(limit+.13)-side)||tryStep(-.08,.49*shift);
    if(!found){plan.x=a.x;plan.z=a.z;}
    plan.retry=a.time+.42;
  }
  const vx=plan.x-a.x,vz=plan.z-a.z,left=distance(vx,vz);
  if(left<.04)return still;
  return {dx:vx,dz:vz,turn:2.6,speed:Math.min(.535*a.scale,a.speed+1.6*dt,Math.sqrt(2.9*Math.min(left-.03,escape+.008)))};
}

/** Keep the flank available for a person approaching on foot. An unoccupied
 * donkey yields to a runner seen far enough away to take a natural step.
 * The same terrain, occupancy, stride and turning tests apply to both rigs. */
export function courtyardIntent(a:FaunaAgent,p:PassingHero,dt:number,clear:Clear,blocked:FaunaBlocker):Intent|null{
  const cue=a.care;
  if(cue&&(cue.leading||cue.offeredFrom||cue.response!=='quiet')){
    if(a.sideStep)delete a.sideStep;
    return null;
  }
  const dx=a.x-p.x,dz=a.z-p.z,d=distance(dx,dz);
  if(a.kind==='donkey'){
    const pace=distance(p.vx,p.vz);
    if(p.clearFor||cue?.settled||cue?.accompanied){
      if(a.sideStep)delete a.sideStep;
    }else if(!a.sideStep&&pace>3.55&&d>1.4+a.radius){
      const path=stepAside(a,p,pace,clear,blocked);
      if(path)a.sideStep=path;
    }
    const plan=a.sideStep;
    if(plan){
      const dx=plan.x-a.x,dz=plan.z-a.z,remaining=distance(dx,dz);
      if(a.time<plan.until&&remaining>.035&&pace>.65)
        return {dx,dz,speed:Math.min(1.45*a.scale,a.speed+4.2*dt,Math.sqrt(5*remaining)),turn:2.6};
      plan.until=Math.min(plan.until,a.time);
      if(a.time<plan.until+.5)return still;
      delete a.sideStep;
    }
    if(!cue?.attentive&&d>a.radius+1.34)return null;
    const speed=a.speed-2.2*dt;
    return speed>.02&&d>a.radius+.55?{dx:Math.sin(a.heading),dz:-Math.cos(a.heading),speed}:still;
  }
  if(p.clearFor||a.sideStep?.donkey){
    const passage=forSaddle(a,p,dt,clear);
    if(passage)return passage;
    if(a.sideStep?.donkey)delete a.sideStep;
  }
  const pace=distance(p.vx,p.vz);
  if(!a.sideStep&&pace>1.02&&!cue?.settled){
    const plan=stepAside(a,p,pace,clear,blocked);
    if(plan)a.sideStep=plan;
  }
  const plan=a.sideStep;
  if(plan){
    const x=plan.x-a.x,z=plan.z-a.z,remaining=distance(x,z);
    if(a.time<plan.until){
      if(remaining>.035&&(pace>.48||d<1.1)){
        const speed=Math.min(.675*a.scale,a.speed+2.65*dt,Math.sqrt(4.8*remaining));
        return {dx:x,dz:z,speed};
      }
      plan.until=a.time;
    }
    if(a.time<plan.until+.48)return still;
    delete a.sideStep;
  }
  // Do not walk into a passing boot for the sake of a grain lure.
  if(d<a.radius+.63||pace>1.02&&d<a.radius+1.45)return still;
  return null;
}

// In the stationary frame of the animal, the player describes an arc as
// the body turns. Split it into short swept chords, including the change
// in centre. This also covers an in-place turn with zero travel.
export function animalStepClear(a:FaunaAgent,p:PassingHero,t:FaunaTerrain,heading:number,sx=0,sz=0){
  const turn=Math.atan2(Math.sin(heading-a.heading),Math.cos(heading-a.heading));
  const x=p.x-a.x,z=p.z-a.z;
  if(x*x+z*z>(a.radius+.99)**2)return true;
  const parts=Math.max(1,Math.ceil(Math.abs(turn)/.08));
  const minimum=Math.min(.022,animalGap(a,p))-1e-7;
  let last={x:p.x,z:p.z};
  const testGrade=sx||sz||a.incline?.pitch||a.incline?.roll;
  const candidate=testGrade?{...a,incline:{pitch:0,roll:0}}:null;
  for(let i=1;i<=parts;i++){
    const f=i/parts,c=Math.cos(turn*f),s=Math.sin(turn*f),u=x-sx*f,v=z-sz*f;
    const rx=u*c+v*s,rz=v*c-u*s;
    const q={x:a.x+rx,z:a.z+rz};
    if(animalSweep(a,last,q)<minimum)return false;
    if(candidate){
      // The gradient rotates into the new local frame, changing the
      // projected column even on an otherwise uniform slope.
      candidate.x=a.x+sx*f;candidate.z=a.z+sz*f;candidate.heading=a.heading+turn*f;
      supportIncline(candidate,t);
      if(animalGap(candidate,p)<minimum)return false;
    }
    last=q;
  }
  return true;
}

// An offer may start next to the left hoof. If the new bowl overlaps
// that boot, make room in the opposite direction before the bowl appears.
export function offerHeading(a:FaunaAgent,p:PassingHero,t:FaunaTerrain,heading:number,dt:number){
  if(animalStepClear(a,p,t,heading))return heading;
  if(a.care?.response==='water'){
    const gap=animalGap(a,p);
    if(gap<.005){
      const away=a.heading-Math.sign(Math.sin(heading-a.heading))*1.8*dt;
      if(animalGap(a,p,.30,away)>gap&&animalStepClear(a,p,t,away))return Math.atan2(Math.sin(away),Math.cos(away));
    }
  }
  return a.heading;
}
