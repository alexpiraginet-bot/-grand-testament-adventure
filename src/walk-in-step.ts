import type {Vec2} from './missions.ts';
import type {Drive} from './traversal.ts';
import {segmentDistance2,squared} from './street-space.ts';

type Clear=(a:Vec2,b:Vec2)=>boolean;
type Mark=Vec2&{s:number};
const GAP=1.82,MAX=2.32,WAIT=2.7;
const stop:Drive=Object.freeze({x:0,z:0,run:false,jump:false});
const clamp=(n:number,a:number,b:number)=>Math.max(a,Math.min(b,n));
const dist=(a:Vec2,b:Vec2)=>Math.sqrt(squared(a,b));
const mark=(p:Vec2,s:number):Mark=>({x:p.x,z:p.z,s});
const valid=(p:Vec2)=>Number.isFinite(p.x+p.z);

/** Assist the ordinary walking controller from the neighbour's actual
 * footsteps. The caller owns movement, collision response and cancellation.
 * clear sweeps the whole segment for the hero, excluding the guide. */
export class WalkInStep{
  private trail:Mark[]=[];
  private last:Vec2={x:0,z:0};
  private cursor=0;
  private visible=0;
  private previousTime=0;
  private speed=0;
  private yaw=0;
  private pace=0;
  private side=0;
  private until=-Infinity;
  private retry=0;
  private held=0;
  private stuck=0;
  private range=0;
  private rest=0;
  get arrived(){return this.rest>=.1;}
  get gap(){return this.range;}
  get blockedSeconds(){return this.stuck;}
  get blocked(){return this.stuck>=WAIT;}

  reset(){
    this.trail.length=0;
    this.previousTime=this.visible=this.rest=this.cursor=0;
    this.speed=this.yaw=this.pace=this.side=0;
    this.retry=this.held=this.stuck=this.range=0;
    this.until=-Infinity;
  }
  start(hero:Vec2,guide:Vec2){
    this.reset();
    if(!valid(hero)||!valid(guide)){this.stuck=WAIT;return;}
    this.range=dist(hero,guide);
    this.yaw=Math.atan2(guide.x-hero.x,hero.z-guide.z);
    this.last.x=hero.x;this.last.z=hero.z;
    this.trail.push(mark(hero,0),mark(guide,this.range));
  }

  // Keep short pieces on the straight and retain a turn even between
  // samples. No references to the mutable resident or player are stored.
  private record(guide:Vec2,moved:number){
    const line=this.trail,a=line[line.length-2],b=line[line.length-1];
    const d=b.s-a.s;
    if(d>.10||(d>.002&&((b.x-a.x)*(guide.x-b.x)+(b.z-a.z)*(guide.z-b.z))<.997*d*moved))
      line.push(mark(guide,b.s+moved));
    else{b.x=guide.x;b.z=guide.z;b.s=a.s+dist(a,b);}
  }

  // Stay on the current leg unless a clear chord was actually walked.
  // On a tight bend that chord may finish on the far side of the turn.
  private follow(hero:Vec2,moved:number){
    const line=this.trail,end=Math.max(this.visible,this.cursor+1.7*moved);
    let best=Infinity,next=this.cursor;
    for(let i=1;i<line.length&&line[i-1].s<=end;i++){
      const a=line[i-1],b=line[i],d=b.s-a.s;
      if(d<1e-7)continue;
      const x=(b.x-a.x)/d,z=(b.z-a.z)/d;
      const u=clamp((hero.x-a.x)*x+(hero.z-a.z)*z,Math.max(0,this.cursor-a.s),Math.min(d,end-a.s));
      const e=(hero.x-a.x-u*x)**2+(hero.z-a.z-u*z)**2;
      if(e<best){best=e;next=a.s+u;}
    }
    this.cursor=Math.max(this.cursor,next);
    while(line.length>2&&line[1].s<=this.cursor+1e-6)line.shift();
  }

  private sample(s:number):Vec2{
    const line=this.trail;
    for(let i=1;i<line.length;i++){
      const a=line[i-1],b=line[i];
      if(b.s<s)continue;
      const u=clamp((s-a.s)/Math.max(1e-7,b.s-a.s),0,1);
      return {x:a.x+(b.x-a.x)*u,z:a.z+(b.z-a.z)*u};
    }
    return line[line.length-1];
  }

  // A pedestrian can occupy a footprint after the guide passed. Inspect a
  // short way around and its return to the trail before taking a side step.
  private pass(hero:Vec2,guide:Vec2,end:number,clear:Clear){
    this.retry=.28;
    const at=Math.min(this.cursor+3.2,end-.96),join=this.sample(at);
    const d=dist(hero,join);
    if(d<1.48||d>3.8)return;
    const x=(join.x-hero.x)/d,z=(join.z-hero.z)/d;
    const open=(a:Vec2,b:Vec2)=>segmentDistance2(guide,a,b)>.87**2&&clear(a,b);
    const joinTrail=(a:Vec2,b?:Vec2)=>{
      const line=this.trail;
      while(line.length&&line[0].s<=at)line.shift();
      const k=b?at-dist(b,join)-dist(a,b):at-dist(a,join);
      this.visible=this.cursor=k-dist(hero,a);
      line.unshift(mark(join,at));
      if(b)line.unshift(mark(b,at-dist(b,join)));
      line.unshift(mark(hero,this.cursor),mark(a,k));
      this.until=at;this.held=0;return true;
    };
    for(const width of [.58,.89,1.15])for(const sign of [this.side||1,-(this.side||1)]){
      const u=width*sign,t=width<.7 ? .35 : width<1 ? .08 : -.17;
      const a={x:hero.x+x*t-z*u,z:hero.z+z*t+x*u};
      if(!open(hero,a))continue;
      if(open(a,join))return joinTrail(a);
      if(width<.7)continue;
      const b={x:join.x-x*t-z*u,z:join.z-z*t+x*u};
      if(!open(a,b)||!open(b,join))continue;
      return joinTrail(a,b);
    }
  }

  update(hero:Vec2,guide:Vec2&{heading:number},dt:number,clear:Clear,destination?:Vec2):Drive{
    const line=this.trail;
    if(!line.length||this.blocked||this.arrived||!(dt>0)||!Number.isFinite(dt))return stop;
    const h=Math.min(.25,dt),observed=this.previousTime,elapsed=observed||h,last=line[line.length-1];
    this.previousTime=h;
    const travel=dist(guide,last),moved=dist(hero,this.last);
    if(!valid(hero)||!valid(guide)||destination&&!valid(destination)||!Number.isFinite(guide.heading)||travel>.8||moved>1.2){
      this.stuck=WAIT;return stop;
    }
    this.range=dist(hero,guide);
    const approaching=(guide.x-last.x)*(guide.x-hero.x)+(guide.z-last.z)*(guide.z-hero.z)<-.16*elapsed*this.range;
    if(travel>1e-6)this.record(guide,travel);
    // A neighbour facing us may have to step around us before leading.
    // Discard that approach once they pass, if there is a clear link.
    if(travel>.001&&this.range<1.55&&this.speed<.16&&clear(hero,guide)){
      this.visible=this.cursor=0;this.until=-Infinity;line.length=0;
      line.push(mark(hero,0),mark(guide,this.range));
    }
    const prior=this.cursor;
    this.follow(hero,moved);
    this.last.x=hero.x;this.last.z=hero.z;
    const final=destination?dist(hero,destination):Infinity;
    if(final<.16){
      this.speed=this.held=this.stuck=0;
      this.rest=moved<elapsed*.025?this.rest+observed:0;
      return stop;
    }
    this.rest=0;
    const end=line[line.length-1].s,left=end-this.cursor;
    if(left>12||line.length>192){this.stuck=WAIT;return stop;}
    const rate=Math.min(1.8,travel/elapsed);
    this.pace+=(rate-this.pace)*(1-Math.exp(-(rate>this.pace?10:17)*h));
    this.retry=Math.max(0,this.retry-h);
    if(!this.side&&travel>.001)
      this.side=(hero.x-guide.x)*Math.cos(guide.heading)+(hero.z-guide.z)*Math.sin(guide.heading)<0?-1:1;
    // Match the observed pace, adding a small speed correction for the gap.
    // The straight-line limit matters when a winding route doubles back.
    const lead=Math.min(left,this.range+.04)-GAP;
    const goal=destination?Math.min(1.42,Math.sqrt(5.2*Math.max(0,final-.154))):clamp(this.pace+lead*1.95,0,MAX);
    if(!destination&&(this.range<1.32||left<1.32||approaching&&this.range<2.28||goal<.034&&this.speed<.09)){
      this.speed=0;this.held=this.stuck=0;return stop;
    }
    const reach=clamp(left-.92,.15,1.12),ahead=this.cursor+reach;
    const from=this.sample(this.cursor),target=this.sample(ahead);
    const open=(p:Vec2)=>segmentDistance2(guide,hero,p)>.84**2&&clear(hero,p);
    this.visible=this.cursor;
    let point:Vec2|null=destination&&final<3.2&&open(destination)?destination:null;
    // Stand just off the guide's line where the street is wide enough.
    // Taper the offset into bends and follow the tested centre in a pinch.
    if(!destination&&this.side&&this.cursor>=this.until&&dist(from,target)>.99*reach){
      const shift=this.side*.34*Math.min(1,(reach-.2)/.71)/reach;
      const q={x:target.x-(target.z-from.z)*shift,z:target.z+(target.x-from.x)*shift};
      if(open(q)){point=q;this.visible=ahead;}
    }
    const hold=destination&&this.range<=1.33;
    if(!point&&!hold&&open(target)){point=target;this.visible=ahead;}
    if(!point&&!hold){
      // Find the last visible footstep before a corner or crossing.
      let lo=this.cursor,hi=ahead;
      for(let k=0;k<6;k++){
        const at=(lo+hi)*.5,q=this.sample(at);
        if(open(q)){lo=at;point=q;this.visible=at;}else hi=at;
      }
    }
    const distance=point?dist(hero,point):0;
    const waiting=distance<.09;
    this.held=waiting?this.held+h:0;
    if((destination||this.range>2.05)&&(waiting||this.speed>.09&&(moved<elapsed*.045||!destination&&this.cursor-prior<elapsed*.025)))this.stuck+=h;
    else this.stuck=0;
    if(this.blocked){this.speed=0;return stop;}
    if(waiting&&this.held>.21&&!this.retry&&this.cursor>=this.until&&left>2.52&&this.pass(hero,guide,end,clear)){
      this.speed=0;return stop;
    }
    if(!point||distance<.019){this.speed=0;return stop;}

    const direction=Math.atan2(point.x-hero.x,hero.z-point.z);
    const delta=Math.atan2(Math.sin(direction-this.yaw),Math.cos(direction-this.yaw));
    // Turn first rather than running a circle round a close target.
    // A zero walking speed still lets Traversal ease the body's heading.
    const yaw=this.yaw+clamp(delta,-4.35*h,4.35*h);
    const pace=goal*Math.max(0,Math.cos(clamp(Math.abs(delta)*1.3,0,Math.PI/2)));
    // The final approach is already swept past the guide's shoulder.
    // A radial speed limit there would stop even a clear tangential pass.
    let room=point===destination?distance-.154:Math.min(distance-.018,this.range-1.31);
    const x=Math.sin(yaw),z=-Math.cos(yaw);
    if(Math.abs(delta)>4.35*h&&room>0){
      // Within this frame the actor may still be turning towards a clear
      // target. Check that intermediate direction too, including braking.
      const speed=Math.min(MAX,this.speed+3.1*h);
      const probe=Math.min(room,speed*h+speed*speed/9.6+.05);
      if(!open({x:hero.x+x*probe,z:hero.z+z*probe})){
        const near=probe*.42;
        room=open({x:hero.x+x*near,z:hero.z+z*near})?near:0;
      }
    }
    this.yaw=yaw;
    // Free segment >= speed * frame + speed² / (2 * deceleration).
    const brake=4.8*h,cap=Math.sqrt(brake*brake+9.6*Math.max(0,room))-brake;
    this.speed=Math.min(cap,this.speed+clamp(pace-this.speed,-4.8*h,3.1*h));
    return {x,z,walkSpeed:this.speed,run:false,jump:false};
  }
}
