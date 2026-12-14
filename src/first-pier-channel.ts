import type {Port} from './lake-voyage-ports.ts';
import {REGIONAL_SECONDS,regionalBoatId,regionalBrace,regionalGate,regionalPassage,regionalPush,type MooringBoat} from './regional-boat.ts';
import {BOATS} from './harbor-fleet.ts';
import type {Contact,Helm} from './free-boat-water.ts';
import type {Vec2} from './missions.ts';

export const PIER_BOATS=[0,1,2] as const;
export type PierBoat=typeof PIER_BOATS[number];
export const isPierBoat=(id:number):id is PierBoat=>id===0||id===1||id===2;
export type ChannelGuard=(from:Helm,to:Helm)=>Contact|null;
type Drive={move:{x:number;y:number};run:boolean};
type Motion=Helm&{speed:number;sway:number;turn:number};
type Driven=Motion&{time:number;distance:number;effort:number;trim:number;windHeel:number;stroke:number;hit:Contact|null};
type Key=readonly [seconds:number,x:number,z:number,yaw:number];
type Stage='ready'|'moving'|'stopped'|'blocked'|'free'|'tied';

const tau=2*Math.PI;
const bound=(v:number)=>Math.max(0,Math.min(1,v));
const ease=(x:number)=>{const k=bound(x);return k*k*(3-2*k);};
const angle=(x:number)=>Math.atan2(Math.sin(x),Math.cos(x));
const mix=(v:number,w:number,k:number)=>v+(w-v)*k;
const distance=(p:Vec2,q:Vec2)=>Math.hypot(p.x-q.x,p.z-q.z);
const origin=(id:PierBoat):Key=>[0,BOATS[id].x,BOATS[id].z,BOATS[id].rot];

// Hermite keys with zero speed at both ends. The first boat goes west
// of the casting circle. The second backs east of the third while the
// latter stays tied. All paths have a free turning circle at the mouth.
const paths:Record<PierBoat,Key[]>={
  0:[origin(0),[1.75,-7.70,356.12,-2.06],[4.54,-10.25,360.49,-2.015],
      [6.67,-11.99,364.53,-1.78],[8.65,-12.37,367.33,-Math.PI/2]],
  1:[origin(1),[1.94,.46,349.59,2.14],[4.82,2.82,353.42,1.992],
      [7.27,3.66,357.64,1.59],[11.32,3.72,365,Math.PI/2],[13.12,3.72,366.86,Math.PI/2]],
  2:[origin(2),[2.23,.09,361.32,-1.43],[3.88,.56,364.65,-1.474],[5.55,.69,366.88,-Math.PI/2]],
};
const last=(id:PierBoat)=>paths[id].at(-1)!;
export function firstPierGate(id:PierBoat):Helm{
  const [,x,z,yaw]=last(id);
  return {x,z,heading:Math.PI/2-yaw};
}
/** Translate first, then turn on the spot before entering the shared
 * channel in reverse. A reversed approach retraces both operations. */
export const firstPierCapture=(id:PierBoat,p:Motion)=>capture(firstPierGate(id),p);
export const regionalCapture=(port:Port,p:Motion)=>capture(regionalGate(port),p);
function capture(gate:Helm,p:Motion){
  const range=distance(gate,p),yaw=angle(p.heading-gate.heading);
  const slow=Math.hypot(p.speed,p.sway)<=.52&&Math.abs(p.turn)<=.28;
  return {gate,range,yaw,slow,ready:range<=2&&slow&&Number.isFinite(yaw)};
}
export class FirstPierChannel {
  readonly id:MooringBoat;
  readonly port?:Port;
  readonly brace?:ReturnType<typeof regionalBrace>;
  readonly outward:1|-1;
  readonly stageLength:number;
  readonly gate:Helm;
  readonly fromLake:boolean;
  private approach:Helm;
  private turnBy:number;
  private align:number;
  private length:number;
  private progress:number;
  private demand=0;
  private checked=false;
  private retry=0;
  private last=0;
  stage:Stage='ready';
  pose:Helm;
  hit:Contact|null=null;
  speed=0;
  sway=0;
  turn=0;
  distance=0;
  stroke=0;
  private constructor(home:PierBoat|Port,t:number,p?:Motion){
    if(typeof home==='number'){
      this.id=home;this.gate=firstPierGate(home);this.stageLength=last(home)[0];
    }else{
      this.port=home;this.id=regionalBoatId(home);this.gate=regionalGate(home);
      this.brace=regionalBrace(home);this.stageLength=REGIONAL_SECONDS;
    }
    this.outward=this.id===1?-1:1;
    this.fromLake=!!p;
    this.approach=p?{x:p.x,z:p.z,heading:p.heading}:this.gate;
    this.turnBy=angle(this.approach.heading-this.gate.heading);
    this.align=Math.abs(this.turnBy)*1.78;
    this.length=this.stageLength+this.align+1.65*distance(this.approach,this.gate);
    this.progress=p?this.length:0;
    this.pose=this.at(this.progress,t);
  }
  static launch(home:PierBoat|Port,t:number){return new FirstPierChannel(home,t);}
  static dock(home:PierBoat|Port,p:Motion,t:number){
    const q=typeof home==='number'?firstPierCapture(home,p):regionalCapture(home,p);
    return q.ready?new FirstPierChannel(home,t,p):null;
  }
  /** A channel can be dismissed before motion. Once the hull has
   * moved, reversing the controls takes the same physical path back. */
  cancel(){
    if(!this.atStart)return false;
    this.speed=this.turn=this.sway=this.demand=0;this.hit=null;
    this.stage=this.fromLake?'free':'tied';return true;
  }
  get finished(){return this.stage==='tied'||this.stage==='free';}
  get fraction(){return bound(this.progress/this.stageLength);}
  // Same contact point for the support stroke, its sound and the stow.
  get stowed(){return bound(1+(this.progress-(this.id===1?11.55:this.stageLength)+.32)/(this.id===1?1.64:2.04));}
  get push(){return this.port?regionalPush(this.progress):0;}
  get progressRatio(){return bound(this.progress/this.length);}
  get atStart(){return !this.finished&&this.progress===(this.fromLake?this.length:0);}
  get inputSign(){return this.fromLake?-this.outward:this.outward;}
  /** Section is the local X argument of hull(). One spring is paid
   * out during the first manoeuvre only. The original pair is restored
   * once the vessel is secure. Never pull a crew boat off its buoy. */
  get tackle(){
    const s=this.progress,attached=s<.0001;
    const spring=this.port?-.764:this.id===1?.366:-.366;
    return {attached,spring,hold:1-ease((s-.72)/.78),longOars:this.id===1&&s>11.55,
      poleSide:this.id===0||this.id===1?-1:1,hoist:0,
      oars:this.id===1?ease((s-11.55)/1.28):0,stroke:this.stroke};
  }
  private at(q:number,clock:number):Helm{
    if(q>this.stageLength){
      const k=q-this.stageLength,portion=ease((k-this.align)/Math.max(.001,this.length-this.stageLength-this.align));
      return {x:mix(this.gate.x,this.approach.x,portion),z:mix(this.gate.z,this.approach.z,portion),
        heading:this.gate.heading+this.turnBy*ease(k/Math.max(.001,this.align))};
    }
    const bob=.016*Math.sin(clock*.47+this.id*2.09)*(1-ease(q/1.75));
    if(!isPierBoat(this.id))return regionalPassage(this.port!,q,bob);
    const data=paths[this.id];let i=1;
    while(i<data.length-1&&q>data[i][0])i++;
    const a=data[i-1],b=data[i],dt=b[0]-a[0],u=bound((q-a[0])/dt);
    const sample=(k:number)=>{
      const slope=(j:number)=>!j||j>=data.length-1?0:(data[j+1][k]-data[j-1][k])/(data[j+1][0]-data[j-1][0]);
      return mix(a[k],b[k],ease(u))+u*(1-u)*dt*((1-u)*slope(i-1)-u*slope(i));
    };
    return {x:sample(1),z:sample(2),heading:Math.PI/2-sample(3)-bob};
  }
  /** Full swept preflight before the lines are released. The movement
   * test below still uses current contacts at each substep. */
  probe(guard:ChannelGuard,clock:number){
    const end=this.fromLake?0:this.length;
    const count=Math.max(1,Math.ceil(Math.abs(end-this.progress)*8));
    let a=this.pose;
    for(let i=1;i<=count;i++){
      const q=mix(this.progress,end,i/count),b=this.at(q,clock+Math.abs(q-this.progress));
      const h=guard(a,b);if(h)return h;
      a=b;
    }
    return null;
  }
  private hold(hit:Contact){
    this.stage='blocked';this.hit=hit;
    this.speed=this.turn=this.sway=this.demand=0;
  }
  tick(input:Drive,delta:number,clock:number,guard:ChannelGuard){
    if(this.finished||!(delta>0)||!Number.isFinite(delta+clock))return;
    const frame=Math.min(.5,delta),n=Math.ceil(frame*60),dt=frame/n;
    const y=Number.isFinite(input.move.y)?input.move.y:0;
    const power=this.outward*Math.sign(y)*bound((Math.abs(y)-.1)/.9)*(input.run?1:.79);
    this.retry=Math.max(0,this.retry-frame);
    if(!this.progress&&!this.demand){
      const home=this.at(0,clock);
      if(!guard(this.pose,home))this.pose=home;
    }
    if(!this.checked&&power*(this.fromLake?-1:1)>0){
      if(this.retry>0)return;
      const blocker=this.probe(guard,clock);
      if(blocker){this.retry=.22;this.hold(blocker);return;}
      this.checked=true;
    }
    if(!power&&!this.demand&&this.hit)return;
    this.hit=null;
    for(let i=1;i<=n;i++){
      this.demand+=Math.max(-3.1*dt,Math.min(3.1*dt,power-this.demand));
      const q=Math.min(this.length,Math.max(0,this.progress+this.demand*dt));
      const b=this.at(q,q===0?clock:clock-frame+dt*i),a=this.pose;
      const h=guard(a,b);
      if(h){this.hold(h);return;}
      const x=b.x-a.x,z=b.z-a.z,s=Math.sin(b.heading),c=Math.cos(b.heading);
      this.speed=(x*s-z*c)/dt;this.sway=(x*c+z*s)/dt;this.turn=angle(b.heading-a.heading)/dt;
      this.distance+=Math.hypot(x,z);
      this.stroke=(this.stroke+tau*dt*.68*Math.abs(this.demand))%tau;
      this.stage=this.demand?'moving':this.checked?'stopped':'ready';
      this.pose=b;this.progress=q;
      if(this.demand<0&&q===0||this.demand>0&&q===this.length){
        this.stage=q===0?'tied':'free';
        this.speed=this.turn=this.sway=this.demand=0;return;
      }
    }
  }
  /** Caller invokes water.track(id,p) after sync. Motion and graphics
   * continue to use the original free-boat response and swell sampler. */
  sync(p:Driven,t:number){
    Object.assign(p,this.pose);
    p.time=t;p.speed=this.speed;p.sway=this.sway;p.turn=this.turn;
    p.trim=p.windHeel=0;p.effort=Math.abs(this.demand);p.stroke=this.stroke;p.hit=this.hit;
    p.distance+=this.distance-this.last;this.last=this.distance;
  }
}

// The same reversible driver, cancellation and assist contract serves both shores.
export {FirstPierChannel as RegionalChannel};
