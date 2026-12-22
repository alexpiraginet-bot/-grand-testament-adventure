import type {Vec2} from './missions.ts';
import {localPoint} from './dwelling-plan.ts';
import type {Obstacle} from './world-layout.ts';
import type {MOTION,Drive,TravelSpace} from './traversal.ts';
import {BODY_RADIUS,VAULT_RADIUS,type VillagePhysics} from './village-physics.ts';

type Stone=Required<Obstacle>;
type Busy=(x:number,z:number)=>boolean;
type Point=Vec2&{y:number};
export type VaultPose={
  phase:number;weight:number;side:1|-1;point:Point;
  /** Current height of the hip centre above the feet, for the tuck. */
  hip:number;
  /** Forward distance of the body centre past the planted wrist. */
  offset:number;
};
const clamp=(t:number)=>Math.max(0,Math.min(1,t));
const ease=(t:number)=>{const u=clamp(t);return u*u*(3-2*u);};
const front=Math.cos(15*Math.PI/180);
const reach=VAULT_RADIUS-BODY_RADIUS;

/** Speed vault, never an automatic action. A running jumper who would clear
 * this stone in free flight retains ordinary steering over the entire arc. */
export function runningVault(physics:VillagePhysics,stones:readonly Stone[],busy:Busy,rules:Pick<typeof MOTION,'gravity'|'launch'|'runSpeed'|'step'>){
  return (p:Vec2,y:number,heading:number,drive:Drive,vx:number,vz:number)=>{
    if(!drive.run||!drive.jump||drive.loaded||drive.walkSpeed!=null||y<.15||
      !Number.isFinite(p.x+p.z+y+heading+vx+vz+drive.x+drive.z))return null;
    const speed=Math.hypot(vx,vz),power=Math.hypot(drive.x,drive.z);
    if(speed<3.85||speed>5.25||power<.78)return null;
    const ux=vx/speed,uz=vz/speed;
    if((drive.x*ux+drive.z*uz)/power<front||Math.sin(heading)*ux-Math.cos(heading)*uz<front)return null;
    for(const b of stones){
      const rise=b.top-y;
      if(rise<.51||rise>.825||b.hz>.26||Math.abs(p.x-b.x)>3.4||Math.abs(p.z-b.z)>3.4)continue;
      const q=localPoint(b,p.x,p.z),sign=q.z>0?-1:1;
      const c=Math.cos(b.rot),s=Math.sin(b.rot),dot=sign*(ux*s+uz*c);
      const gap=Math.abs(q.z)-b.hz;
      const toward=sign*(drive.x*s+drive.z*c)/power;
      if(dot<front||toward<front||gap<.755||gap>1.24)continue;
      const entry=(gap-BODY_RADIUS-.01)/dot,exit=(gap+2*b.hz+BODY_RADIUS+.01)/dot;
      // Analogue input can ease off mid-stride. The incoming normal
      // velocity converges towards the requested one without overshooting.
      // Give free flight its longest approach time plus the fraction
      // of a substep it can retain when first touching the stone.
      const approach=Math.min(speed*dot,rules.runSpeed*Math.min(1,power)*toward);
      const t=(gap-BODY_RADIUS)/approach+.75*rules.step;
      if(rules.launch*t-rules.gravity*t*t*.5>=rise)continue;
      const middle=(gap+b.hz)/dot;
      const x=q.x+middle*(ux*c-uz*s);
      if(Math.abs(x)>b.hx-.61||Math.abs(y-physics.ground(p.x,p.z))>.024||
        Math.abs(y-physics.supportAt(p.x,p.z,y,false))>.024)continue;
      const start={...p,y};
      const at=(d:number)=>({x:p.x+ux*d,z:p.z+uz*d});
      const distance=(gap+2*b.hz+.94)/dot;
      const end=at(distance),finish={...end,y:physics.ground(end.x,end.z)};
      const descent=b.top-finish.y,stop=at(distance+.18);
      if(descent<.455||descent>.87||finish.y<.1||!physics.stoneLane(p,stop,b))continue;
      const n=Math.ceil((distance+.37)/.105);
      let safe=true;
      for(let i=0;i<=n&&safe;i++){
        const d=(distance+.37)*i/n,point=at(d);
        for(const delta of [0,-reach,reach]){
          const ax=point.x-uz*delta,az=point.z+ux*delta;
          const ground=physics.ground(ax,az);
          const ref=y+(finish.y-y)*Math.min(1,d/distance);
          if(Math.abs(ground-ref)>.125||busy(ax,az)){safe=false;break;}
        }
      }
      if(!safe)continue;
      // Avoid the chipped negative-X end of the stone mesh. Either hand
      // may take the load; prefer the flatter positive-X ridge.
      const side:1|-1=sign>0?-1:1;
      const d=middle-.021;
      const point={x:p.x+ux*d-uz*side*.345,z:p.z+uz*d+ux*side*.345,y:b.top-.01};
      const speedAcross=Math.max(3.85,Math.min(4.22,speed*.84));
      const duration=distance/speedAcross;
      return {start,finish,entry,exit,distance,duration,top:b.top,point,side,middle:d,
        elapsed:0,ux,uz,speed:speedAcross,busy,rules,clear:(from:Vec2)=>physics.stoneLane(from,stop,b)};
    }
    return null;
  };
}
export type RunningVault=ReturnType<typeof runningVault>;
export type Vault=NonNullable<ReturnType<RunningVault>>;

export function vaultPose(v:Vault):VaultPose{
  const phase=v.elapsed/v.duration;
  const offset=phase*v.distance-v.middle;
  const weight=ease((offset+.965)/.45)*(1-ease((offset+.206)/.395));
  const dy=v.finish.y-v.start.y;
  // A ballistic mass centre, with folded legs: the feet rise much faster
  // than the hips on entry, and unfold for braking on the opposite side.
  const pelvis=v.start.y+.925+dy*phase+.5*v.rules.gravity*v.duration*v.duration*phase*(1-phase);
  return {phase,weight,offset,side:v.side,point:v.point,hip:pelvis-vaultFloor(v,phase*v.distance)};
}
function vaultFloor(v:Vault,d:number){
  const top=v.top+.034;
  const rise=(y:number,x:number,span:number)=>{
    const u=clamp(x/span);
    return y+(top-y)*ease(u)+v.rules.launch*span/v.speed*u*(1-u)*(1-u);
  };
  if(d<v.entry)return rise(v.start.y,d,v.entry);
  if(d>v.exit)return rise(v.finish.y,v.distance-d,v.distance-v.exit);
  return top+.06*Math.sin(Math.PI*(d-v.entry)/(v.exit-v.entry))**2;
}

/** Return null to let ordinary gravity take over at the last safe position
 * if a pedestrian enters the lane or a dynamic collider changes the sweep. */
export function vaultStep(v:Vault,p:Vec2,y:number,h:number,world:TravelSpace,check:boolean){
  const elapsed=Math.min(v.duration,v.elapsed+h),phase=elapsed/v.duration;
  const d=phase*v.distance;
  const x=v.start.x+v.ux*d,z=v.start.z+v.uz*d;
  if(check&&v.elapsed>0){
    if(!v.clear(p))return null;
    const n=Math.max(1,Math.ceil((v.distance-d+.22)/.18));
    for(let i=0;i<=n;i++){
      const t=(v.distance-d+.22)*i/n;
      const ax=x+v.ux*t,az=z+v.uz*t;
      if(v.busy(ax,az)||v.busy(ax-v.uz*reach,az+v.ux*reach)||v.busy(ax+v.uz*reach,az-v.ux*reach))return null;
    }
  }
  const floor=vaultFloor(v,d);
  const q=world.move(p,x-p.x,z-p.z,Math.max(y,floor),false);
  if(Math.hypot(q.x-x,q.z-z)>.00002)return null;
  v.elapsed=elapsed;
  return {x,z,y:floor,vy:(v.finish.y-v.start.y)/v.duration+v.rules.gravity*v.duration*(.5-phase),done:phase>=1};
}
