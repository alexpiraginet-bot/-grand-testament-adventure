import {sailDrive} from './lake-wind.ts';
import {recoil} from './boat-contact.ts';
import type {BoatPlan} from './harbor-fleet.ts';
import {hullAcceleration,hullResponse,hullTurnRate,type HullResponse} from './hull-response.ts';
import {SKIFF_FLOATATION as reference} from './harbor-ride-buoyancy.ts';
import type {WaveSample} from './lake-surface.ts';
import type {Vec2} from './missions.ts';
import type {Contact,FloatPose,PilotBoat,FreeBoatWater,Helm,Seat} from './free-boat-water.ts';

type Drive={move:{x:number;y:number};run:boolean};
const tau=Math.PI*2;
const ease=(v:number,w:number,rate:number,dt:number)=>w+(v-w)*Math.exp(-rate*dt);
const axis=(v:number)=>Number.isFinite(v)&&Math.abs(v)>.075?Math.min(1,Math.max(-1,v)):0;
const angle=(v:number)=>Math.atan2(Math.sin(v),Math.cos(v));
// Geometry scales uniformly. The moment arm and displaced volume together
// scale with the same fourth power of length as the waterplane moments.
const trimPerAcceleration=.24*reference.volume/(9.81*reference.pitchMoment);
const heelPerAcceleration=-.064*reference.volume/(9.81*reference.rollMoment);

/** Hand control only. The original visitor skiff owns the map, port
 * service, landing ramps and return pilot. These boats have no autopilot. */
export class FreeBoatPilot implements Helm{
  readonly id:PilotBoat;
  readonly plan:BoatPlan;
  readonly water:FreeBoatWater;
  readonly response:HullResponse;
  x:number;z:number;heading:number;
  speed=0;sway=0;turn=0;
  stroke=0;effort=0;
  time=0;distance=0;
  trim=0;windHeel=0;
  private list=0;
  private rock=0;
  private rocking=0;
  private tether:Vec2|null=null;
  heel(impulse:number){
    this.rocking=Math.max(-.32,Math.min(.32,this.rocking+impulse*.14/this.response.massKg));
  }
  private pitch=0;
  hit:Contact|null=null;
  anchored=false;
  constructor(id:PilotBoat,water:FreeBoatWater,start?:FloatPose,t=0){
    this.id=id;this.water=water;this.plan=water.plan(id);
    this.response=hullResponse(this.plan);
    this.x=start?.x??this.plan.x;this.z=start?.z??this.plan.z;
    this.heading=angle(Math.PI*.5-(start?.yaw??this.plan.rot));
    this.time=t;
  }
  get yaw(){return Math.PI*.5-this.heading;}
  get velocity():Vec2{
    const s=Math.sin(this.heading),c=Math.cos(this.heading);
    return {x:s*this.speed+c*this.sway,z:-c*this.speed+s*this.sway};
  }
  landing(seat?:Seat,side=0){
    return this.anchored?null:this.water.release(this.id,this,seat,side,this.velocity);
  }
  clearSide(side:number,seat?:Seat){return Math.abs(side)===1&&!!this.landing(seat,side);}
  dropAnchor(side=1,seat?:Seat){
    if(!this.clearSide(side,seat))return false;
    this.anchored=true;
    // A boat already at rest drops its anchor right here. Stretch the
    // line on departure and allow it to pull back, using the same hull
    // sweeps as a moving boat whose anchor still has to bite.
    this.tether=Math.hypot(this.speed,this.sway)<.015?{x:this.x,z:this.z}:null;
    this.sway+=recoil(side,this.response.massKg);
    this.turn=this.effort=0;
    return true;
  }
  drift(delta:number){
    if(!this.anchored||!(delta>0&&Number.isFinite(delta)))return;
    const frame=Math.min(.5,delta),steps=Math.ceil(frame*120),dt=frame/steps;
    this.separate(frame);
    for(let i=0;i<steps;i++){
      this.rocking-=dt*(36*this.rock+6.4*this.rocking);
      this.rock+=dt*this.rocking;
      if(this.tether){
        const dx=this.tether.x-this.x,dz=this.tether.z-this.z;
        const s=Math.sin(this.heading),c=Math.cos(this.heading);
        this.speed+=((s*dx-c*dz)*23-3.9*this.speed)*dt;
        this.sway+=((c*dx+s*dz)*23-3.9*this.sway)*dt;
        if(Math.hypot(dx,dz)<.0005&&Math.hypot(this.speed,this.sway)<.002)this.tether=null;
      }
      if(!this.tether&&Math.hypot(this.speed,this.sway)<.015){
        this.stop();
        if(Math.abs(this.rock)+Math.abs(this.rocking)<1e-5){this.rock=this.rocking=0;break;}
        continue;
      }
      const prior=this.speed;
      this.speed*=Math.exp(-2.84*dt);this.sway*=Math.exp(-3.15*dt);
      this.windHeel*=Math.exp(-4.1*dt);this.trim*=Math.exp(-4.1*dt);
      const v=this.velocity;
      this.advance(v.x*dt,v.z*dt,this.heading,dt);
      this.balance(prior,dt);
    }
    this.water.track(this.id,this);
  }
  takeHelm(t=this.time){
    if(!this.anchored)return false;
    this.tether=null;this.time=t;this.anchored=false;return true;
  }
  stop(){
    this.tether=null;
    this.speed=this.sway=this.turn=this.effort=this.windHeel=this.trim=this.list=this.pitch=0;
    this.hit=null;
  }
  private balance(prior:number,dt:number){
    const accel=Math.max(-3,Math.min(3,(this.speed-prior)/dt));
    const rate=this.response.damping;
    this.pitch=ease(this.pitch,trimPerAcceleration*accel,reference.pitchRate*rate,dt);
    this.list=ease(this.list,heelPerAcceleration*this.speed*this.turn,reference.rollRate*rate,dt);
  }
  /** A fishing crew can move several centimetres between rendered frames.
   * Yield before integrating thrust, even when the user holds the stick. */
  private separate(frame:number){
    const h=this.water.inspect(this.id,this);
    if(h?.kind!=='fleet')return;
    const gap=Math.min(h.depth+.002,2.2*frame);
    const r=this.water.sweep(this.id,this,{x:this.x+h.nx*gap,z:this.z+h.nz*gap,heading:this.heading});
    this.distance+=Math.hypot(r.x-this.x,r.z-this.z);
    this.x=r.x;this.z=r.z;
  }
  private advance(dx:number,dz:number,a:number,dt:number){
    const w=this.water,id=this.id;
    let end=w.sweep(id,this,{x:this.x+dx,z:this.z+dz,heading:a});
    if(end.hit){
      const h=this.hit=end.hit;
      const {nx,nz}=h;
      const prior=h.kind==='fleet'?w.inspect(id,this):null;
      // Keep a low-speed side scrape moving along the plank. Resolve
      // translation separately if swinging bow or stern is the constraint.
      const v=Math.min(0,dx*nx+dz*nz);
      const push=prior?Math.min(prior.depth+.001,dt*2.2):0;
      const slide={x:this.x+dx+nx*(push-v),z:this.z+dz+nz*(push-v),heading:a};
      let alt=w.sweep(id,this,slide);
      if(alt.hit&&Math.abs(this.turn)>.0001){
        const move=w.sweep(id,this,{...slide,heading:this.heading});
        if(!move.hit||Math.hypot(move.x-this.x,move.z-this.z)>Math.hypot(alt.x-this.x,alt.z-this.z)){
          alt=move;this.turn*=Math.exp(-30*dt);
        }
      }
      if(!alt.hit||Math.hypot(alt.x-this.x,alt.z-this.z)>Math.hypot(end.x-this.x,end.z-this.z))end=alt;
      // Remove the inwards component in world coordinates. Reversing and
      // steering away remain immediately responsive after contact.
      if(!w.contacts.resolve(this,this.response.massKg,h,a)){
        const f=Math.sin(a)*nx-Math.cos(a)*nz,r=Math.cos(a)*nx+Math.sin(a)*nz;
        const impulse=Math.min(0,this.speed*f+this.sway*r)*Math.expm1(-62*dt);
        this.speed+=impulse*f;this.sway+=impulse*r;
      }
    }
    this.distance+=Math.hypot(end.x-this.x,end.z-this.z);
    this.x=end.x;this.z=end.z;this.heading=end.heading;
  }
  tick(input:Drive,delta:number){
    if(this.anchored||!(delta>0&&Number.isFinite(delta)))return;
    const frame=Math.min(.5,delta),steps=Math.ceil(frame*120),dt=frame/steps;
    const rudder=axis(input.move.x),power=axis(input.move.y),h=this.response;
    // A square sail is hauled in only while the player commands forward
    // way. Letting go spills the wind. Backing water uses the oars.
    const area=h.sail==='full'?1:h.sail==='reefed'?.155:0;
    const desired=area*Math.max(0,power)*(input.run?1:.46);
    this.hit=null;
    this.separate(frame);
    for(let i=0;i<steps;i++){
      this.time+=dt;
      const prior=this.speed;
      this.turn=ease(this.turn,hullTurnRate(h,this.speed,rudder),3.85*h.damping,dt);
      const a=angle(this.heading+this.turn*dt);
      this.trim=ease(this.trim,desired,desired>this.trim?1.84:6.9,dt);
      // Same westerly breeze and timed gusts as the regional voyage.
      const {heel,speed:wind}=sailDrive(this.time,a,this.trim);
      this.windHeel=heel;
      const pull=power>0?this.trim*wind*(.277+.179*wind)*h.scale**2:0;
      const force=power*(power>0?(input.run?3.55:2.3):1.46)*(1-this.trim);
      const brake=power*this.speed<0?1.65:power?0:.97;
      const stroke=1+.53*Math.sin(this.stroke);
      this.speed+=hullAcceleration(h,this.speed,force,stroke,pull,brake)*dt;
      this.sway=ease(this.sway,-.26*this.speed*this.turn,3.2*h.damping,dt);
      const s=Math.sin(a),c=Math.cos(a);
      this.advance((s*this.speed+c*this.sway)*dt,(-c*this.speed+s*this.sway)*dt,a,dt);
      this.balance(prior,dt);
      this.effort=ease(this.effort,Math.max(Math.abs(power),Math.abs(rudder)*.76),4.4,dt);
      this.stroke=(this.stroke+tau*dt*(.37+.28*this.effort+.05*Math.abs(this.speed)))%tau;
    }
    this.water.track(this.id,this);
  }
  /** Sample the renderer's water grid in world coordinates. Only slope
   * response varies with inertia, preserving true mean water elevation. */
  pose(t:number,sample:WaveSample){
    const {x,z,yaw}=this,c=Math.cos(yaw),s=Math.sin(yaw);
    const {scale,wave,sink}=this.response;
    const a=2.61*scale,b=.97*scale;
    const rear=sample(x-a*c,z+a*s,t),bow=sample(x+a*c,z-a*s,t);
    const port=sample(x-b*s,z-b*c,t),starboard=sample(x+b*s,z+b*c,t);
    return {x,z,yaw,y:(rear+bow+port+starboard)*.25-sink,
      pitch:Math.atan2(bow-rear,2*a)*wave+this.pitch,
      roll:Math.atan2(port-starboard,2*b)*wave+this.windHeel+this.list+this.rock};
  }
}
