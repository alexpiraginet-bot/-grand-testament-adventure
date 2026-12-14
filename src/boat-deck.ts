import {ROWER,SKIFF_FLOATATION as waterline} from './harbor-ride-buoyancy.ts';
import type {PilotInput} from './harbor-ride-pilot.ts';

const clamp=(x:number,w:number)=>Math.max(-w,Math.min(w,x));
const idle:PilotInput={move:{x:0,y:0},run:false};
const wrap=(r:number)=>Math.atan2(Math.sin(r),Math.cos(r));

/** One continuous rower station in the moving frame. x points at the bow,
 * z to starboard. The free span ends before the thwarts and the gunwale. */
export class DeckWalk {
  active=false;
  returning=false;
  x=0;z=0;
  roll=0;pitch=0;
  speed=0;facing=0;
  private bankSpeed=0;
  private trimSpeed=0;
  private vx=0;
  private vz=0;
  toggle(){
    if(!this.active){this.active=true;return;}
    this.returning=true;
  }
  reset(){
    this.active=this.returning=false;
    this.x=this.z=this.vx=this.vz=this.facing=this.speed=0;
    this.roll=this.pitch=this.bankSpeed=this.trimSpeed=0;
  }
  tick(input:PilotInput,delta:number,scale:number,raised:boolean){
    if(!this.active)return input;
    if(!(delta>0&&Number.isFinite(delta)))return idle;
    const dt=Math.min(.5,delta),steps=Math.ceil(dt*120),h=dt/steps;
    const size=Math.max(1,Math.hypot(input.move.x,input.move.y));
    const pace=(input.run?1.58:1.03)/size;
    const width=(raised?.626:.57)*scale,length=(raised?.38:.278)*scale;
    const load=ROWER.mass/(1000*(scale/.93)**4);
    const rollRate=waterline.rollRate*Math.sqrt(.93/scale);
    const trimRate=waterline.pitchRate*Math.sqrt(.93/scale);
    const x0=this.x,z0=this.z;
    for(let i=0;i<steps;i++){
      const u=this.returning?clamp(-this.x*13,1.36):input.move.y*pace;
      const v=this.returning?clamp(-this.z*13,1.36):input.move.x*pace;
      const ease=1-Math.exp(-h*23);
      this.vx+=(u-this.vx)*ease;this.vz+=(v-this.vz)*ease;
      this.x=clamp(this.x+this.vx*h,length);this.z=clamp(this.z+this.vz*h,width);
      if(Math.abs(this.x)===length)this.vx=0;
      if(Math.abs(this.z)===width)this.vz=0;
      const target=this.returning?0:Math.hypot(u,v)>.075?Math.atan2(v,u):this.facing;
      this.facing+=clamp(wrap(target-this.facing),h*8.6);
      // Displaced water and the rower's moment around the waterplane.
      // Positive rotation about local X lowers the starboard rail.
      const bank=load*this.z/waterline.rollMoment,trim=-load*this.x/waterline.pitchMoment;
      this.bankSpeed+=h*(rollRate*rollRate*(bank-this.roll)-1.34*rollRate*this.bankSpeed);
      this.trimSpeed+=h*(trimRate*trimRate*(trim-this.pitch)-1.44*trimRate*this.trimSpeed);
      this.roll+=this.bankSpeed*h;this.pitch+=this.trimSpeed*h;
    }
    this.speed=Math.hypot(this.x-x0,this.z-z0)/dt;
    if(this.returning&&Math.hypot(this.x,this.z)<.006&&Math.abs(wrap(this.facing))<.01&&
      Math.abs(this.roll)<.0025&&Math.abs(this.pitch)<.0025)this.reset();
    return idle;
  }
  snapshot(){
    const {active,returning,x,z,roll,pitch,speed}=this;
    return {active,returning,x,z,roll,pitch,speed};
  }
}
