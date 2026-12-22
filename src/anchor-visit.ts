import type {Drive,Walker} from './traversal.ts';
import type {Vec2} from './missions.ts';
import type {AnchorStep} from './anchor-story.ts';

type Point=Vec2&{y:number};
type Shot=Extract<AnchorStep,'look'|'tie'>;
type Move=(dt:number,drive:Drive)=>void;
const ease=(v:number)=>{v=Math.max(0,Math.min(1,v));return v*v*(3-2*v);};
const delta=(a:number,b:number)=>Math.atan2(Math.sin(a-b),Math.cos(a-b));

// Use the real swim controller to line up. No translating the avatar or
// changing the terrain query to make the knot reach the fisherman's line.
export class AnchorVisit{
  readonly knot:Point;
  readonly place:Vec2;
  private shot:Shot|null=null;
  private age=0;
  private waiting=false;
  private close=0;
  private issued=false;
  private release=0;
  private angle=Math.PI;
  private lastRange=Infinity;
  private cancelled=false;
  private hold=0;
  constructor(knot:Point){
    this.knot=knot;
    this.place={x:knot.x+.20,z:knot.z-.37};
  }
  get active(){return this.shot!==null;}
  get steering(){return this.shot==='tie'&&!this.cancelled;}
  get tying(){return this.shot==='tie';}
  get approaching(){return this.waiting;}
  get seen(){return this.issued;}
  get blend(){return this.close;}
  get reach(){return this.hold;}
  get pose(){return this.hold>0?{x:this.knot.x,y:this.knot.y,z:this.knot.z,weight:this.hold}:undefined;}
  begin(what:Shot){
    if(this.shot)return false;
    this.lastRange=Infinity;
    this.shot=what;this.age=this.close=this.hold=this.release=0;
    this.waiting=what==='tie';this.issued=this.cancelled=false;
    return true;
  }
  reset(){
    this.shot=null;this.age=this.close=this.hold=this.release=0;
    this.waiting=this.issued=this.cancelled=false;
  }
  cancel(){
    if(!this.shot)return;
    this.cancelled=true;this.waiting=false;
  }
  /**
   * Pausing, photo and map inspection give a zero time step. Steering,
   * swimming upwards or losing the body-clearance test releases the
   * approach immediately. The arm and the camera relax on the way out.
   */
  swim(body:Walker,dt:number,move:Move){
    if(!this.steering||!(dt>0))return;
    const span=Math.min(.25,dt),n=Math.ceil(span*45),h=span/n;
    for(let i=0;i<n;i++){
      const x=this.place.x-body.pos.x,z=this.place.z-body.pos.z;
      const d=Math.hypot(x,z);
      const aim=d<.012?0:Math.max(.1,Math.min(1,3.55*d,Math.sqrt(1.94*d)));
      const factor=d?aim/d:0;
      move(h,{x:x*factor,z:z*factor,run:false,jump:false});
      if(!aim){
        const turn=delta(this.angle,body.heading);
        body.heading+=Math.max(-4*h,Math.min(4*h,turn*(1-Math.exp(-11*h))));
        if(this.waiting&&Math.abs(turn)<.008&&Math.abs(d-this.lastRange)<.0001){
          this.waiting=false;this.age=0;
        }
      }
      this.lastRange=d;
    }
  }
  ready(body:Walker){
    return Math.hypot(body.pos.x-this.place.x,body.pos.z-this.place.z)<.022&&
      Math.abs(delta(this.angle,body.heading))<.012;
  }
  advance(dt:number,body:Walker):Shot|null{
    if(!this.shot||!(dt>0))return null;
    dt=Math.min(.25,dt);
    this.age+=dt;
    if(this.waiting){
      if(this.age>4.65)this.cancel();
      else return null;
    }
    if(this.tying&&!this.cancelled&&!this.ready(body))this.cancel();
    if(this.cancelled){
      this.close=Math.max(0,this.close-dt/.34);
      this.hold=Math.max(0,this.hold-dt/.42);
      if(!this.close&&!this.hold)this.reset();
      return null;
    }
    const a=this.age;
    const hit=this.tying?1.07:.72,duration=this.tying?2.6:2.34;
    if(this.tying)this.hold=Math.max(0,Math.min(1,a/1.01,(2.39-a)/.93));
    this.release=ease((a-duration)/.64);
    this.close=ease(a/.64)*(1-this.release);
    if(!this.issued&&a>=hit){
      this.issued=true;
      return this.shot;
    }
    if(this.release===1)this.reset();
    return null;
  }
  report(){return {shot:this.shot,approach:this.waiting,contact:this.issued,cancelled:this.cancelled,
    aim:this.place,age:this.age,blend:this.close,arm:this.hold};}
}
