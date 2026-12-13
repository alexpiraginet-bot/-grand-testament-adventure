import {npcCanTraverse,npcLocalPath,npcSpawn,npcStandable,NPC_MOTION,type NpcGround} from './npc-navigation.ts';
import {heading} from './episode.ts';
import type {Vec2} from './missions.ts';

export type CompanionId='andre'|'tiago'|'joao';
export type Guide={pos:Vec2;heading:number};
export type Occupancy=(x:number,z:number,radius:number)=>boolean;
export type Contact={pos:Vec2;radius:number};
export const COMPANION_MOTION={cruise:1.5,maxSpeed:1.9,acceleration:3.2,radius:NPC_MOTION.radius,visible:100} as const;
const {maxSpeed,cruise,acceleration,radius}=COMPANION_MOTION;
const slots={andre:[-1.34,1.63],tiago:[1.37,1.78],joao:[.98,3.09]};
const dist=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
const angle=(v:number)=>Math.atan2(Math.sin(v),Math.cos(v));
const bound=(v:number,n:number)=>Math.max(-n,Math.min(n,v));
const project=(p:Vec2,h:number,d:number)=>({x:p.x+Math.sin(h)*d,z:p.z-Math.cos(h)*d});
const stops=[0,.33,-.33,.67,-.67,1,-1,1.26,-1.26,1.55,-1.55,1.78,-1.78];
const {trailCap,trailStep,maxLink}=NPC_MOTION;

export function formationSlot(id:CompanionId,hero:Guide,factor=1){
  const [across,back]=slots[id];
  const s=Math.sin(hero.heading),c=Math.cos(hero.heading);
  return {x:hero.pos.x-s*back+c*across*factor,z:hero.pos.z+c*back+s*across*factor};
}

/** True swept-disc check against a body at rest during this substep. When
 * recovering from external QA repositioning, only separation is legal. */
export function clearOf(a:Vec2,b:Vec2,body:Contact,r:number=radius){
  const dx=b.x-a.x,dz=b.z-a.z,x=a.x-body.pos.x,z=a.z-body.pos.z;
  const limit=(r+body.radius)**2;
  const toward=x*dx+z*dz;
  if(x*x+z*z<limit)return toward>=0&&dx*dx+dz*dz>0;
  const t=Math.min(1,Math.max(0,-toward/(dx*dx+dz*dz||1)));
  return (x+t*dx)**2+(z+t*dz)**2>=limit;
}

/** Individual path memory. Each shortcut must be legal for this body; no
 * re-spawn if the player sprints away or crosses a disconnected shore. */
export class CompanionTrail{
  readonly id:CompanionId;
  readonly pos:Vec2;
  heading:number;
  speed=0;
  following=false;
  reason='waiting';
  private readonly ground:NpcGround;
  private readonly budget:number;
  private readonly occupied?:Occupancy;
  private readonly trail:Vec2[]=[];
  private slot:Vec2|null=null;
  private planIn=0;
  private repairIn=0;
  private blockedFor=0;
  private yieldFrom:Vec2|null=null;
  private yieldFor=0;

  constructor(id:CompanionId,ground:NpcGround,pose:Guide,mobile=false,occupied?:Occupancy){
    if(!npcStandable(ground,pose.pos))throw Error('Unsupported companion placement');
    this.id=id;this.pos={...pose.pos};this.heading=pose.heading;this.ground=ground;
    this.budget=mobile?230:440;this.occupied=occupied;
  }

  /** Simão is controlled by the original solver. If he yields his step at
   * a crossing, give him room instead of letting both parties deadlock. */
  makeRoom(other:Vec2){
    if(!this.following)return;
    if(this.yieldFor<=0)this.yieldFrom={...other};
    this.yieldFor=.66;
  }

  private turn(to:number,dt:number){
    const change=angle(to-this.heading);
    this.heading+=bound(change*(1-Math.exp(-10*dt)),dt*5.7);
    return Math.abs(change);
  }

  private plan(hero:Guide,bodies:readonly Contact[],allowSearch:()=>boolean){
    const world=this.ground,gap=dist(this.pos,hero.pos);
    this.slot=null;
    // Take the flank in open ground. A wall, another person or water may
    // close that slot, in which case stay on the last checked trail.
    if(gap<5.6){
      for(const factor of this.id==='joao'?[1,-1,1.34]:[1,.7,1.34]){
        const point=formationSlot(this.id,hero,factor);
        if(this.occupied?.(point.x,point.z,radius+.06)||bodies.some(b=>dist(b.pos,point)<radius+b.radius+.08))continue;
        if(npcCanTraverse(world,this.pos,point)){
          this.trail.length=0;this.slot=point;this.repairIn=0;return;
        }
      }
    }
    const last=this.trail.at(-1)??this.pos;
    if(dist(last,hero.pos)>=trailStep&&dist(last,hero.pos)<=maxLink&&this.trail.length<trailCap){
      const end=npcStandable(world,hero.pos)?hero.pos:npcSpawn(world,hero.pos,3);
      if(end&&dist(last,end)>=trailStep){
        if(npcCanTraverse(world,last,end))this.trail.push({...end});
        else if(this.repairIn<=0&&allowSearch()){
          this.repairIn=1.4;
          const path=npcLocalPath(world,last,end,this.budget);
          if(path)this.trail.push(...path.slice(0,trailCap-this.trail.length));
        }
      }
    }
    for(let i=Math.min(this.trail.length-1,6);i>0;i--){
      if(dist(this.pos,this.trail[i])<6&&npcCanTraverse(world,this.pos,this.trail[i])){
        this.trail.splice(0,i);break;
      }
    }
  }

  update(delta:number,hero:Guide,follow:boolean,bodies:readonly Contact[],paused=false,listen=false,allowSearch=()=>true){
    if(paused||!Number.isFinite(delta)||delta<=0){this.speed=0;return;}
    const dt=Math.min(delta,.05);
    const previous=this.speed;this.speed=0;
    this.following=follow;
    if(!follow||listen){
      if(listen)this.turn(heading(this.pos,hero.pos),dt);
      this.trail.length=0;this.slot=null;this.planIn=0;this.repairIn=0;
      this.reason=listen?'listening':'waiting';return;
    }
    this.planIn-=dt;this.repairIn-=dt;
    if(this.planIn<=0){
      this.plan(hero,bodies,allowSearch);
      this.planIn=this.slot ? .14 : .21;
    }
    while(this.trail.length&&dist(this.pos,this.trail[0])<.17)this.trail.shift();
    this.yieldFor-=dt;
    if(this.yieldFor<=0)this.yieldFrom=null;
    let goal=this.slot??this.trail[0];
    const gap=dist(this.pos,hero.pos);
    if(this.yieldFrom)goal=project(this.pos,heading(this.yieldFrom,this.pos)+.52,.8);
    else if(gap<1.14)goal=project(this.pos,heading(hero.pos,this.pos),.72);
    else if(!goal||(this.slot?dist(this.pos,goal)<(previous>0 ? .15 : .32):gap<1.5)){
      this.reason=gap<5.6?'in-formation':'waiting-for-safe-trail';
      if(gap<5.6)this.turn(heading(this.pos,hero.pos),dt);
      return;
    }
    const desired=heading(this.pos,goal),length=dist(goal,this.pos);
    const pace=this.yieldFrom?1.22:gap>4.6?maxSpeed:cruise;
    const speed=Math.min(previous+acceleration*dt,pace,this.slot?Math.max(.35,length*2.65):pace);
    const step=Math.min(speed*dt,length);
    const nearby=bodies.filter(b=>dist(this.pos,b.pos)<radius+b.radius+.58);
    // A short look-ahead favors a single passing side. All actual movement
    // is checked against the exact body and ground, including diagonal steps.
    for(const look of [.36,step]){
      for(const offset of stops){
        const h=desired+offset;
        const probe=project(this.pos,h,Math.min(length,Math.max(step,look)));
        if(nearby.some(b=>!clearOf(this.pos,probe,b)))continue;
        const next=project(this.pos,h,step);
        // The street grid already tracks local pedestrians. Probe ahead of
        // the body, then validate its actual move without adding moving
        // pedestrians to the static terrain or the long-range search.
        if(this.occupied?.(probe.x,probe.z,radius)||this.occupied?.(next.x,next.z,radius))continue;
        if(!npcCanTraverse(this.ground,this.pos,next))continue;
        const delta=this.turn(h,dt);
        if(delta>1.1){this.reason='turning';return;}
        this.pos.x=next.x;this.pos.z=next.z;this.speed=step/dt;
        this.reason=this.yieldFrom?'giving-way':offset?'passing':'following';
        this.blockedFor=0;
        return;
      }
    }
    this.reason='blocked';this.blockedFor+=dt;
    if(this.blockedFor>.65){this.blockedFor=0;this.planIn=0;}
  }

  diagnostics(){return {id:this.id,pos:{...this.pos},heading:this.heading,speed:this.speed,following:this.following,reason:this.reason,queued:this.trail.length};}
}
