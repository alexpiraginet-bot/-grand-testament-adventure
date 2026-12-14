import type {FaunaAgent} from './fauna-simulation.ts';
import type {Vec2} from './missions.ts';

export type AnimalBody=Pick<FaunaAgent,'kind'|'scale'|'x'|'z'|'heading'|'incline'|'care'>;

// Metres in the R8 meshes' unscaled frame (right, back), measured over
// the idle and walking clips, blanket, head tracking, water and grain.
// Axis start, axis end, thickness and vertical range. The donkey's muzzle turns to its
// left even at rest. A centred disc would block access to both flanks.
const donkey=[
  [.089,.54,.089,-.046,.265,0,1.21],     // hindquarters and saddle
  [.074,-.05,.074,-.421,.224,0,1.13],    // chest and front legs
  [-.055,-.474,-.117,-.675,.242,.38,1.36], // neck and face
  [-.085,-.70,-.296,-.653,.15,.47,.98],  // leftward reach of the muzzle
] as const;
const hen=[[0,.107,0,-.154,.137,0,.456]] as const;
const height=(a:AnimalBody)=>a.kind==='donkey'?1.36:a.kind==='chicken'?.456:0;

/** Conservative vertical reach in metres above a.y, including slope. */
export function animalTop(a:AnimalBody){
  const h=height(a),pitch=a.incline?.pitch??0,roll=a.incline?.roll??0;
  if(!h||!pitch&&!roll)return h*a.scale;
  const tall=a.kind==='donkey';
  return a.scale*(Math.cos(pitch)*(h*Math.cos(roll)+(tall?.43:.13)*Math.abs(Math.sin(roll)))+
    (tall?.90:.28)*Math.abs(Math.sin(pitch)));
}

function point2(x:number,z:number,dx:number,dz:number){
  const d=dx*dx+dz*dz;
  const t=d?Math.max(0,Math.min(1,(x*dx+z*dz)/d)):0;
  return (x-t*dx)**2+(z-t*dz)**2;
}

// Closest point of a motion segment (x,z) + t*(u,v) to the capsule axis
// from (0,0) to (dx,dz). Test the crossing, then the four endpoints.
function edge2(x:number,z:number,u:number,v:number,dx:number,dz:number){
  const d=point2(x,z,dx,dz);
  if(!u&&!v)return d;
  const cross=u*dz-v*dx;
  if(cross){
    const t=(z*dx-x*dz)/cross,s=(z*u-x*v)/cross;
    if(t>=0&&t<=1&&s>=0&&s<=1)return 0;
  }
  return Math.min(d,point2(x+u,z+v,dx,dz),point2(-x,-z,u,v),point2(dx-x,dz-z,u,v));
}

// Pitch and roll map a vertical column to a short segment on the ground.
// The projected capsule axis therefore spans a parallelogram. Keeping its
// actual direction matters on a slope: only the downhill side grows out.
function axisGap(x:number,z:number,u:number,v:number,dx:number,dz:number,rx:number,rz:number){
  const base=edge2(x,z,u,v,dx,dz);
  if(!rx&&!rz)return Math.sqrt(base);
  const d=Math.min(base,edge2(x-rx,z-rz,u,v,dx,dz),
    edge2(x,z,u,v,rx,rz),edge2(x-dx,z-dz,u,v,rx,rz));
  const area=dx*rz-dz*rx;
  if(area&&d){
    const a=(x*rz-z*rx)/area,b=(z*dx-x*dz)/area;
    if(a>0&&a<1&&b>0&&b<1)return -Math.sqrt(d);
  }
  return Math.sqrt(d);
}

/** Signed planar clearance (metres). Negative is overlap. Only the two
 * currently rendered land species have measured collision envelopes. */
export function animalSweep(a:AnimalBody,p:Vec2,q:Vec2,radius=.30,heading=a.heading){
  const h=height(a),s=a.scale;
  if(!h||!(s>0))return Infinity;
  const c=Math.cos(heading),n=Math.sin(heading);
  const x=(p.x-a.x)*c+(p.z-a.z)*n,z=(p.z-a.z)*c-(p.x-a.x)*n;
  const u=(q.x-p.x)*c+(q.z-p.z)*n,v=(q.z-p.z)*c-(q.x-p.x)*n;
  const pitch=a.incline?.pitch??0,roll=a.incline?.roll??0;
  const cr=Math.cos(roll)*s,sr=Math.sin(roll)*s,cp=Math.cos(pitch)*s,sp=Math.sin(pitch);
  const rx=-sr,rz=sp*cr,lean=sp*sr;
  const axes=a.kind==='donkey'?donkey:hen;
  let gap=Infinity;
  for(let i=0;i<axes.length;i++){
    const k=axes[i],dx=k[2]-k[0],dz=k[3]-k[1];
    const rise=k[6]-k[5];
    const d=axisGap(x-cr*k[0]-rx*k[5],z-cp*k[1]-lean*k[0]-rz*k[5],u,v,cr*dx,cp*dz+lean*dx,rx*rise,rz*rise);
    gap=Math.min(gap,d-k[4]*s);
  }
  // Include the clay bowl and both handles only while offering water.
  // It rests below the muzzle from local ground to y=.45 m.
  if(a.kind==='donkey'&&a.care?.response==='water'){
    const d=edge2(x+.213*cr,z+.594*cp+.213*lean,u,v,-.45*sr,.45*sp*cr);
    gap=Math.min(gap,Math.sqrt(d)-.213*s);
  }
  return gap-radius;
}

export function animalGap(a:AnimalBody,p:Vec2,radius=.30,heading=a.heading){
  return animalSweep(a,p,p,radius,heading);
}

/** Initial overlap can occur on sector activation. A separating step is
 * legal, a cut through the body followed by separation is not. */
export function animalClear(a:AnimalBody,p:Vec2,q:Vec2,radius=.30,heading=a.heading){
  const g=animalSweep(a,p,q,radius,heading);
  if(g>=-1e-9)return true;
  const before=animalGap(a,p,radius,heading);
  return before<0&&g>=before-1e-9&&animalGap(a,q,radius,heading)>before+1e-10;
}


const contactBand=(a:FaunaAgent,p:Vec2,span:number)=>{
  const range=span+.3+a.scale*(a.kind==='donkey'?1.56:.52);
  return (a.kind==='donkey'||a.kind==='chicken')&&(p.x-a.x)**2+(p.z-a.z)**2<range*range;
};

/** Reuse the visible list and the temporary points. These methods operate
 * on displacements in metres, not on velocities or the requested input. */
export class AnimalSpace {
  private visible:readonly FaunaAgent[]=[];
  private probe={x:0,z:0};
  private landing={x:0,z:0};
  private result={x:0,z:0};
  private avoiding:FaunaAgent|null=null;
  private side=1;
  private last={x:0,z:0};
  private stalled=0;
  private blocked?: (x:number,z:number,radius:number)=>boolean;
  private lane:FaunaAgent|null=null;
  private laneX=0;
  private laneZ=0;

  constructor(blocked?:(x:number,z:number,radius:number)=>boolean){
    this.blocked=blocked;
  }

  sync(visible:readonly FaunaAgent[]){
    this.visible=visible;
    if(this.avoiding&&!visible.includes(this.avoiding))this.avoiding=null;
    if(this.lane&&!visible.includes(this.lane))this.lane=null;
  }

  private above(a:FaunaAgent,p:Vec2,dx:number,dz:number,y:number,standing:boolean,vy:number,speed:number,forecast=false){
    if(y+1.78<a.y)return true;
    const height=y-a.y-animalTop(a);
    if(standing)return height>.025;
    // A normal jump cannot clear a donkey. Keep the horizontal envelope
    // throughout the arc, including low takeoffs and downhill landings.
    if(a.kind!=='chicken')return false;
    const gap=animalGap(a,p);
    if(gap<0)return height>=.002;
    // The rising and falling roots use Traversal's 12.9 m/s² gravity.
    // Do not wait until contact to discover an unsafe landing and then
    // rotate the entire running velocity sideways in a single step.
    const travel=Math.sqrt(dx*dx+dz*dz),apex=vy*vy+25.8*(height-.002);
    if(!travel||apex<0)return false;
    const crossing=Math.sqrt(apex);
    if(height<.002&&(!forecast||vy<=0||gap<speed*(vy-crossing)/12.9))return false;
    const time=(vy+crossing)/12.9;
    this.landing.x=p.x+speed*time*(dx/travel);
    this.landing.z=p.z+speed*time*(dz/travel);
    // Reserve the whole possible landing disk at the height of the bird.
    // Even reversing in the air can change speed by only 6.3 m/s².
    const drift=a.care?.leading?.82:Math.max(.40,a.speed);
    // Forecast at first entry, when we actually commit. The hard veto
    // always tests the full remaining flight, including one frame of slack.
    const remaining=forecast&&speed>0?time-Math.max(0,gap-travel)/speed:time;
    // Allow 10 cm and another tenth of a second of bird motion to
    // begin a gentle turn early. This preference fades to zero at contact
    // and never increases the actual blocking radius.
    const bias=forecast?Math.min(.10+.10*a.speed,.65*gap):0;
    return remaining>0&&animalGap(a,this.landing,.34+bias+remaining*(drift+3.15*remaining))>=0;
  }

  /** Hard veto for VillagePhysics, including any slide along a wall. */
  blocks(x:number,z:number,p:Vec2,y:number,standing=true,vy=0,speed=0){
    const dx=x-p.x,dz=z-p.z,d=Math.sqrt(dx*dx+dz*dz);
    this.probe.x=x;this.probe.z=z;
    for(let i=0;i<this.visible.length;i++){
      const a=this.visible[i];
      if(contactBand(a,p,d)&&!this.above(a,p,dx,dz,y,standing,vy,speed)&&!animalClear(a,p,this.probe))return true;
    }
    return false;
  }

  /** Map walks use the same oriented bodies as a manual step. The extra
   * margin is only for choosing a side. It never makes a real step legal. */
  routeBlocked(p:Vec2,q:Vec2,y:number,margin:number){
    const reach=Math.hypot(q.x-p.x,q.z-p.z)+margin;
    for(const a of this.visible){
      if(contactBand(a,p,reach)&&!this.above(a,p,q.x-p.x,q.z-p.z,y,true,0,0)&&
        !animalClear(a,p,q,.30+margin))return true;
    }
    return false;
  }

  private ray(a:FaunaAgent,p:Vec2,x:number,z:number,d:number,turn:number){
    const c=Math.cos(turn),s=Math.sin(turn);
    this.probe.x=p.x+(x*c-z*s)*d;this.probe.z=p.z+(z*c+x*s)*d;
    return animalClear(a,p,this.probe);
  }

  private arc(a:FaunaAgent,p:Vec2,x:number,z:number,d:number,side:number){
    // Prefer a small correction. Test the entire segment before accepting
    // a turn, even if both ends appear to be outside the footprint.
    for(let i=1;i<=8;i++){
      const angle=i*Math.PI/16;
      if(this.ray(a,p,x,z,d,angle*side))return angle;
    }
    return Math.PI;
  }

  // At a doorway the shorter turn can lead into a pocket. Find the
  // lateral extent of the inflated silhouette, and compare both flanks
  // before committing to a side. Only a new encounter pays for this.
  private pinched(a:FaunaAgent,x:number,z:number,side:number){
    const span=a.scale*(a.kind==='donkey'?1.36:.45);
    const p=this.probe,q=this.landing;
    let shift=0;
    for(let i=0;i<5;i++){
      const cx=a.x-z*shift*side,cz=a.z+x*shift*side;
      p.x=cx-x*span;p.z=cz-z*span;q.x=cx+x*span;q.z=cz+z*span;
      const gap=animalSweep(a,p,q);
      if(gap>=.015)break;
      shift+=.025-gap;
    }
    const cx=a.x-z*shift*side,cz=a.z+x*shift*side;
    return this.blocked!(cx,cz,.30)||this.blocked!(cx-x*span*.4,cz-z*span*.4,.30)||
      this.blocked!(cx+x*span*.4,cz+z*span*.4,.30);
  }

  /** A short, speed-dependent look ahead. Return no correction when clear.
   * The supplied correction never advances farther than the original step.
   * Skip pass for a preplanned approach but keep blocks active. */
  pass(p:Vec2,dx:number,dz:number,y:number,standing=true,vy=0,speed=0):Vec2|undefined{
    const d=Math.sqrt(dx*dx+dz*dz);
    if(!(d>1e-10)||!this.visible.length)return;
    const x=dx/d,z=dz/d;
    const pace=speed>0?speed:Math.min(5.2,d*120);
    const look=Math.max(d,Math.min(.91,.38+.145*pace));
    if(this.lane&&(!contactBand(this.lane,p,1.8)||this.laneX*x+this.laneZ*z<-.4))this.lane=null;
    let gap=look,a:FaunaAgent|undefined;
    for(let i=0;i<this.visible.length;i++){
      const b=this.visible[i];
      if(!contactBand(b,p,look)||this.above(b,p,dx,dz,y,standing,vy,pace,true))continue;
      const margin=animalGap(b,p);
      if(margin>gap)continue;
      if(!this.ray(b,p,x,z,margin<0?d:look,0)){gap=margin;a=b;}
    }
    if(!a){this.avoiding=null;return;}
    if(gap<0){
      // On sector activation a foot may be inside the footprint. Permit
      // outward movement, avoiding a zero-length turn on a straight flank.
      for(let i=1;i<=24;i++)for(let j=0;j<=1;j++){
        const angle=(j?1:-1)*i*Math.PI/36;
        if(this.ray(a,p,x,z,d,angle)&&animalGap(a,this.probe)>gap+.16*d){
          this.result.x=(this.probe.x-p.x)*.98;this.result.z=(this.probe.z-p.z)*.98;
          return this.result;
        }
      }
      return;
    }
    const same=this.avoiding===a;
    this.avoiding=a;
    this.stalled=same&&(p.x-this.last.x)**2+(p.z-this.last.z)**2<d*d*.02?this.stalled+d:0;
    this.last.x=p.x;this.last.z=p.z;
    if(this.stalled>.12){this.side=-this.side;this.stalled=0;}
    let best=this.arc(a,p,x,z,look,this.side);
    if(this.lane!==a&&(!same||best>Math.PI/2)){
      const other=this.arc(a,p,x,z,look,-this.side);
      if(other<best){this.side=-this.side;best=other;}
    }
    if(this.blocked&&this.lane!==a&&!same){
      const pinched=this.pinched(a,x,z,this.side);
      if(pinched!==this.pinched(a,x,z,-this.side)){
        if(pinched){this.side=-this.side;best=this.arc(a,p,x,z,look,this.side);}
        this.lane=a;this.laneX=x;this.laneZ=z;
      }
    }
    // Bound the change of direction by the current stride length. Brake
    // instead of converting all forward momentum into a lateral shove.
    const limit=Math.min(1.34,d*(1.65+31/Math.max(.25,pace*pace)));
    let turn=this.side*Math.min(best,limit);
    if(!this.ray(a,p,x,z,d,turn)){
      const narrow=this.arc(a,p,x,z,d,this.side);
      turn=this.side*Math.min(narrow,Math.PI/2);
      if(!this.ray(a,p,x,z,d,turn))turn=-turn;
      if(!this.ray(a,p,x,z,d,turn))return;
    }
    const reduced=d*Math.max(.65,1-.05*turn*turn-.10*d);
    const c=Math.cos(turn)*reduced,s=Math.sin(turn)*reduced;
    this.result.x=x*c-z*s;this.result.z=z*c+x*s;
    return this.result;
  }
}
