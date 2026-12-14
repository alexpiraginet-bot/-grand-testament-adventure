import {headingTo} from './interactions.ts';
import type {Vec2} from './missions.ts';
import type {Resident} from './residents.ts';
import {cargoFor} from './street-cargo.ts';
import type {WellWalk} from './street-guide-path.ts';
import type {Other} from './street-motion.ts';
import type {StreetNeighbours} from './street-neighbours.ts';
import {PEDESTRIAN_RADIUS,segmentDistance2,squared,type StreetSpace} from './street-space.ts';

export type GuidePhase='idle'|'greet'|'out'|'wait'|'there'|'back';
export type GuideReason='arrived'|'cancelled'|'blocked'|'left';
type Wait='hero'|'path';
type Walker=Resident&{guidePose?:{
  phase:Exclude<GuidePhase,'idle'|'back'>;t:number;hero:Vec2;target:Vec2;
}};
const copy=(p:Vec2)=>({x:p.x,z:p.z});
const distance=(a:Vec2,b:Vec2)=>Math.sqrt(squared(a,b));
const angle=(yaw:number)=>Math.atan2(Math.sin(yaw),Math.cos(yaw));
const clamp=(v:number,l:number,h:number)=>Math.max(l,Math.min(h,v));
const valid=(p:Vec2)=>Number.isFinite(p.x+p.z);
const PACE=1.32,PERSON=.745,HERO=.79;
const around=(p:Vec2,a:Vec2,b:Vec2,r:number)=>{
  // A passer-by may already be brushing a shoulder. Allow separation.
  const gap=r*r,from=squared(a,p);
  if(from<gap)return squared(b,p)<=from||segmentDistance2(p,a,b)<from-1e-9;
  return segmentDistance2(p,a,b)<gap;
};

export function guideCandidate(r:Resident){
  return !r.station&&!r.deck&&!r.loop&&r.partner===null&&r.travellingWith===undefined&&
    r.purpose!=='vendor'&&r.y>.06&&!cargoFor(r);
}

// Small local grid, only when a stationary obstacle has blocked the way.
// Each link is swept, including the shortcuts used to soften grid corners.
function skirt(a:Vec2,b:Vec2,clear:(p:Vec2,q:Vec2)=>boolean,step:number):Vec2[]|null{
  type Node=Vec2&{i:number;j:number;cost:number;score:number;parent:Node|null};
  const first:Node={...copy(a),i:0,j:0,cost:0,score:distance(a,b),parent:null};
  const costs=new Map([[0,0]]),open=[first];
  for(let visits=0;open.length&&visits<100;visits++){
    let k=0;
    for(let j=1;j<open.length;j++)if(open[j].score<open[k].score)k=j;
    const p=open.splice(k,1)[0];
    if(p.cost>costs.get(p.i+p.j*32)!)continue;
    if(clear(p,b)){
      const chain=[b];
      for(let q:Node|null=p;q?.parent;q=q.parent)chain.push(copy(q));
      chain.reverse();
      const path:Vec2[]=[];
      let last=a;
      for(let j=0;j<chain.length;j++){
        while(j+1<chain.length&&clear(last,chain[j+1]))j++;
        path.push(last=chain[j]);
      }
      return path;
    }
    for(let u=-1;u<=1;u++)for(let v=-1;v<=1;v++){
      const i=p.i+u,j=p.j+v,key=i+j*32;
      if(i*i+j*j>8**2||!u&&!v)continue;
      const cost=p.cost+step*(u&&v?Math.SQRT2:1);
      if(cost+1e-8>=(costs.get(key)??Infinity))continue;
      const q={x:a.x+i*step,z:a.z+j*step};
      if(!clear(p,q))continue;
      costs.set(key,cost);
      open.push({...q,i,j,cost,score:cost+distance(q,b),parent:p});
    }
  }
  return null;
}

/** Own the one volunteer while the rest of the neighbourhood continues
 * in StreetMotion. The original errand, partner and route are never edited.
 * Tick before StreetMotion.frame, and skip this actor in motion.update. */
export class GuidingNeighbour {
  private space:StreetSpace;
  private bodies:StreetNeighbours;
  private nearby:Resident[]=[];
  private guide:Walker|null=null;
  private plan:WellWalk|null=null;
  private state:GuidePhase='idle';
  private reason:GuideReason|null=null;
  private waiting:Wait|null=null;
  private heroAhead=false;
  private time=0;
  private stayUntil=10;
  /** Do not restart the pointing animation while waiting for the guest. */
  stayForWater(id:number){
    if(this.state==='there'&&this.plan?.well.id===id)
      this.stayUntil=Math.max(this.stayUntil,this.time+7);
  }
  private stuck=0;
  private retry=0;
  private reroutes=0;
  private travelled=0;
  private goals:Vec2[]=[];
  private trail:Vec2[]=[];
  constructor(space:StreetSpace,bodies:StreetNeighbours){
    this.space=space;this.bodies=bodies;
  }
  get actor():Resident|null{return this.guide;}
  get walk(){return this.plan;}
  get phase(){return this.state;}
  get phaseTime(){return this.time;}
  get waitingFor(){return this.waiting;}
  get heroBlocking(){return this.waiting==='path'&&this.heroAhead;}
  get lastReason(){return this.reason;}
  diagnostics(){
    return {phase:this.state,phaseTime:this.time,waitingFor:this.waiting,heroBlocking:this.heroBlocking,lastReason:this.reason,
      resident:this.guide?.id??null,well:this.plan?.well.id??null,metres:this.travelled,reroutes:this.reroutes};
  }

  /** Also usable by wellWalk, including a zero-length check at the well. */
  avoid(a:Vec2,b:Vec2,except:Resident){
    const mid={x:(a.x+b.x)*.5,z:(a.z+b.z)*.5};
    this.bodies.collect(mid,distance(a,b)*.5+PERSON,this.nearby);
    for(const p of this.nearby)if(p!==except&&around(p,a,b,PERSON))return true;
    return false;
  }
  private set(phase:GuidePhase,waiting:Wait|null=null){
    this.state=phase;this.waiting=waiting;this.time=0;this.retry=0;this.stayUntil=10;
  }
  private clear(a:Vec2,b:Vec2){
    return this.space.clear(a,b,true)&&this.space.clear(b,a,true);
  }
  start(r:Resident,walk:WellWalk,hero:Vec2){
    if(this.guide||!guideCandidate(r)||!valid(hero)||!valid(r)||squared(r,hero)>2.8**2||
      this.space.blocked(r,hero,true)||walk.well.kind!=='well'||walk.path.length<2||
      !walk.path.every(valid)||squared(r,walk.path[0])>.08**2)return false;
    const path=walk.path.map(copy);
    path[0]=copy(r);
    let length=0;
    for(let i=1;i<path.length;i++){
      const a=path[i-1],b=path[i];
      length+=distance(a,b);
      if(length>105.1||!this.clear(a,b))return false;
    }
    const end=path.at(-1)!;
    if(length<3.9||squared(end,walk.well.approach)<1.1**2||!this.space.clear(end,end))return false;
    this.plan={well:walk.well,path,length};
    this.guide=r;
    this.trail=[path[0]];this.goals=path.slice(1);
    this.travelled=this.stuck=this.reroutes=0;this.reason=null;
    this.set('greet');
    r.attention=.1;r.speed=0;r.gesture='idle';r.reaction=r.passing=undefined;
    this.pose(r,hero);
    return true;
  }
  private finish(r:Walker){
    delete r.guidePose;
    r.speed=0;r.attention=0;r.passing=undefined;
    this.guide=null;this.plan=null;this.goals=[];this.trail=[];
    this.set('idle');
  }
  private leave(reason:GuideReason){
    const r=this.guide;
    if(!r||this.state==='back')return;
    this.reason=this.state==='there'?'arrived':reason;
    this.goals=this.trail.slice().reverse();this.trail=[];
    this.stuck=0;this.set('back');
    delete r.guidePose;
    if(this.goals.length===1&&squared(r,this.goals[0])<1e-12)this.finish(r);
  }
  cancel(){
    this.leave(this.state==='there'?'arrived':'cancelled');
  }
  private pose(r:Walker,hero:Vec2){
    const phase=this.state;
    if(phase==='back'||phase==='idle'){delete r.guidePose;return;}
    const target=phase==='there'?this.plan!.well:this.goals[0];
    r.guidePose={phase,t:this.time,hero:copy(hero),target:copy(target)};
  }

  // Rejoin ahead of an obstruction, including a hero using the water
  // point on the way back. Remember every change of course for the return.
  private detour(r:Resident,free:(a:Vec2,b:Vec2)=>boolean){
    let origin:Vec2=r,along=0;
    // A finer second attempt can fit a narrow corner without shrinking
    // either body. Alternate afterwards in case the crowd has shifted.
    const step=Math.floor(this.stuck/.56)%2?.32:.5;
    for(let i=0;i<this.goals.length&&along<6;i++){
      const to=this.goals[i],d=distance(origin,to);
      along+=d;
      if((along>=2.55||i===this.goals.length-1)&&free(to,to)){
        const via=skirt(r,to,(a,b)=>free(a,b)&&this.clear(a,b),step);
        if(!via)return false;
        if(this.state!=='back')this.trail.push(copy(r));
        this.goals.splice(0,i+1,...via);
        this.reroutes++;
        return true;
      }
      origin=to;
    }
    return false;
  }
  private turn(r:Resident,yaw:number,h:number){
    r.heading+=clamp(angle(yaw-r.heading),-3.86*h,3.86*h);
  }
  private step(r:Walker,hero:Vec2,h:number,others:readonly Other[],inLane:boolean){
    r.time+=h;this.time+=h;this.retry=Math.max(0,this.retry-h);
    r.look*=Math.exp(-7*h);
    r.attention=.1;r.gesture='idle';r.passing=undefined;
    const gap=distance(r,hero);
    if(this.state!=='back'&&(!inLane||gap>12))return this.leave('left');
    if(this.state==='greet'||this.state==='there'){
      const there=this.state==='there';
      const person=headingTo(r,hero),well=headingTo(r,this.plan!.well);
      this.turn(r,there?well+clamp(.48*angle(person-well),-.85,.85):person,h);
      if(there&&this.time>=this.stayUntil)this.leave('arrived');
      else if(!there&&this.time>=2.13)this.set('out');
      return;
    }
    const back=this.state==='back';
    if(!back&&gap>4.5&&this.waiting!=='hero')this.set('wait','hero');
    if(this.waiting==='hero'){
      r.speed=0;this.turn(r,headingTo(r,hero),h);
      if(gap<=2.75&&this.time>=.5)this.set('out');
      else if(this.time>=12)this.leave('left');
      return;
    }
    while(this.goals.length&&squared(r,this.goals[0])<1e-12){
      const q=this.goals.shift()!;
      if(!back)this.trail.push(q);
    }
    if(!this.goals.length){
      r.speed=0;
      if(back)this.finish(r);else this.set('there');
      return;
    }
    const free=(a:Vec2,b:Vec2)=>{
      if(inLane&&around(hero,a,b,HERO)||this.avoid(a,b,r))return false;
      for(const p of others)if(p.kind!=='fish'&&around(p,a,b,PEDESTRIAN_RADIUS+(p.radius??.35)+.055))return false;
      return true;
    };
    const q=this.goals[0],d=distance(r,q);
    const at=(v:number)=>v>=d?q:{x:r.x+(q.x-r.x)*v/d,z:r.z+(q.z-r.z)*v/d};
    const ahead=at(.49);
    if(!free(r,ahead)){
      this.heroAhead=inLane&&around(hero,r,ahead,HERO);
      r.speed=0;this.stuck+=h;
      if(!back){
        if(this.waiting!=='path')this.set('wait','path');
        this.turn(r,headingTo(r,hero),h);
        // A customer can take the final standing place after the route
        // was planned. If we are already beside the well, leave the
        // interaction point free and indicate it from the current spot.
        // Never shorten an approach turn or move the customer.
        if(this.stuck>=.55&&this.goals.length===1&&d<=1.1&&!this.heroAhead&&
          squared(q,this.plan!.path.at(-1)!)<1e-10&&!free(q,q)){
          const stop=this.plan!.path.at(-2)!,rim=this.plan!.well.approach;
          // Shorten the last step, retaining its swept collision test and
          // the walk back. A zero-length choice simply waits in place.
          for(let j=7;j>=0;j--){
            const near=at(d*j/8);
            if(squared(near,stop)<1.1**2||squared(near,rim)<1.1**2||!free(r,near)||
              !free(near,near)||!this.space.clear(near,near)||!this.clear(stop,near)||!this.clear(rim,near))continue;
            this.goals[0]=near;this.stuck=0;this.set('out');return;
          }
        }
        if(this.stuck>=7||this.reroutes>28)return this.leave('blocked');
      }
      if(this.stuck>=.52&&!this.retry){
        this.retry=.56;
        if(this.detour(r,free)){
          this.stuck=0;
          if(!back)this.set('out');
        }else if(back&&this.stuck>4&&this.goals.length===1&&d<1.9&&
          this.space.clear(r,r)&&this.space.clear(r,r.detour??r.route[r.next])){
          // Someone took the old post. Hand back to the routine only
          // when its own next step can be reached from this side.
          this.finish(r);
        }
      }
      return;
    }
    if(this.waiting==='path')this.set('out');
    this.stuck=0;
    const yaw=headingTo(r,q);
    this.turn(r,yaw,h);
    const pace=back?1.16:PACE*clamp(1-(gap-3.35)*.38,.55,1);
    const align=Math.max(0,Math.cos(yaw-r.heading));
    const desired=Math.min(pace,Math.sqrt(5.8*d))*align;
    r.speed=Math.min(pace*align,r.speed+clamp(desired-r.speed,-h*5.5,3.55*h));
    const v=Math.min(d,r.speed*h);
    if(v<1e-10)return;
    const p=at(v),y=this.space.height(p);
    this.bodies.move(r,p);
    r.y=y;r.stride+=v*2*Math.PI/(1.03*r.height/1.73);
    this.travelled+=v;
  }

  tick(hero:Vec2,dt:number,others:readonly Other[]=[],inLane=true){
    if(!this.guide||!(dt>0)||!Number.isFinite(dt)||!valid(hero))return;
    const span=Math.min(dt,.25),n=Math.ceil(span/.05);
    for(let i=0;i<n&&this.guide;i++)this.step(this.guide,hero,span/n,others,inLane);
    if(this.guide)this.pose(this.guide,hero);
  }
}
