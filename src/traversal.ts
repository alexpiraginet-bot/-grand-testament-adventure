import {OVERBOARD_SPEED} from './boat-contact.ts';
import type {Vec2} from './missions.ts';
import type {FreeDive} from './free-dive.ts';
import {BODY_HEIGHT,BODY_STEP} from './village-physics.ts';
import {vaultPose,vaultStep,type RunningVault,type Vault} from './traversal-vault.ts';

// All positions are in metres. The lake datum is 0. A character stands on
// the actual mesh until buoyancy takes the load, including on submerged rock.
export const MOTION={
  step:1/120,gravity:12.9,launch:4.82,fallLimit:24,grace:.104,buffer:.145,
  snap:.158,waterline:1.24,swimStart:.96,swimEnd:.83,boostTime:.59,
  climbSeconds:1.02,climbReach:.418,runSpeed:5.2,swimSpeed:1.62,swimFast:2.48,
} as const;

export type Walker={pos:Vec2;heading:number};
export type Drive=Vec2&{run:boolean;jump:boolean;walkSpeed?:number|null;loaded?:boolean};
export type Grip={point:Vec2;edge:Vec2;top:number;floor:number;heading:number;alignment?:number;boat?:boolean;helm?:number;vessel?:number;stone?:number};
export type TravelSpace={
  support(x:number,z:number,y:number,standing:boolean):number;
  riser?(x:number,z:number,y:number):number;
  ceiling(x:number,z:number,y:number):number;
  move(p:Vec2,dx:number,dz:number,y:number,standing:boolean):Vec2;
  ledge?(p:Vec2,y:number,heading:number,drive:Drive,speed:number):Grip|null;
  wave?(x:number,z:number):number;
  climbEnd?(g:Grip):void;
  vault?:RunningVault;
};
type Climb=Grip&{start:Vec2;fromY:number;fromHeading:number;time:number};
const clamp=(n:number,a=0,b=1)=>Math.max(a,Math.min(b,n));
const mix=(a:number,b:number,t:number)=>a+(b-a)*t;
const ease=(t:number)=>{const f=clamp(t);return f*f*(3-2*f);};
const lerpAngle=(a:number,b:number,t:number)=>a+Math.atan2(Math.sin(b-a),Math.cos(b-a))*t;
const towards=(a:number,b:number,step:number)=>a+clamp(b-a,-step,step);
const tau=2*Math.PI;
const waterDepth=(floor:number)=>Math.max(0,-floor);
const L=MOTION;

/** One instance per hero. Pauses stop input buffering, stroke, support
 * transitions and all timers. Jump, splash and landing events are impulses
 * accumulated over all substeps of one rendered update. */
export class Traversal {
  // Owned by the shoreline. Interior movement and test decks have no dive.
  dive?:FreeDive;
  y=0;vy=0;vx=0;vz=0;
  ground=0;depth=0;
  wet=false;swimming=false;airborne=false;
  swim=0;air=0;land=0;stroke=0;
  leap=false;kick=false;landed=0;splash=0;grabbed=false;
  private kickLeft=0;
  private cooldown=0;
  private dismount=0;
  private launchHeading=0;
  private aboard=false;
  private platformY=0;
  private platformSpeed=0;
  private deckWorld:TravelSpace={
    support:()=>this.platformY,ceiling:()=>Infinity,move:p=>p,
  };
  private buffer=0;
  private grace=0;
  private sinceWet=0;
  private clock=0;
  private initialized=false;
  private last={x:0,z:0};
  private grip:Grip|null=null;
  private climb:Climb|null=null;
  private vault:Vault|null=null;
  private total={vaults:0,jumps:0,falls:0,landings:0,entries:0,climbs:0,kicks:0,swum:0};
  private fallFrom=0;
  /** Brief compression on a long drop. Running jumps on level ground
   * and boarding a moving deck retain their full range. */
  private compression=0;
  private running=false;
  private catchAt=-Infinity;
  private catchPower=0;
  private stumbleCount=0;
  private caughtOn:'step'|'load'|null=null;
  tripped=false;
  /** Losing one stride never takes control of the feet or consumes a jump.
   * A flight of stairs gives just one response, not one per tread. */
  catchStep(reason:'step'|'load',speed:number){
    if(!this.running||!this.standing||this.aboard||this.wet||this.compression||
      !(speed>3.04)||this.clock-this.catchAt<.74)return false;
    this.catchAt=this.clock;this.caughtOn=reason;this.tripped=true;
    this.catchPower=(.56+.44*clamp((speed-3.04)/2.16))*(reason==='step'?.88:1);
    this.stumbleCount++;
    const brake=1-.265*this.catchPower;
    this.vx*=brake;this.vz*=brake;
    return true;
  }
  get stumble(){
    if(!this.standing||this.wet||this.aboard)return 0;
    const elapsed=this.clock-this.catchAt;
    return elapsed>=.29?0:this.catchPower*ease(elapsed/.064)*(1-ease((elapsed-.064)/.226));
  }
  get standing(){return !this.airborne&&!this.swimming&&!this.climb;}
  get vaulting(){return this.vault!==null;}
  /** The eye follows the small rise of the torso, not the much faster
   * upward sweep of the tucked feet. All other modes retain the sole datum. */
  get followY(){
    const v=this.vault;
    if(!v)return this.y;
    const t=v.elapsed/v.duration;
    return mix(v.start.y,v.finish.y,ease(t))+.112*Math.sin(Math.PI*t)**2;
  }
  get climbing(){return !!this.climb;}
  get climbingBoat(){return !!this.climb?.boat;}
  get clearingBoat(){return this.dismount>0;}
  get inMotion(){return this.airborne||this.swimming||this.climbing;}
  get edgeBoat(){return this.grip?.vessel??this.climb?.vessel??null;}
  get edgeStone(){return this.grip?.stone??this.climb?.stone??null;}
  get button(){return this.grip?'climb':this.swimming?'swim':'jump';}
  get mode(){return this.climb?'climb':this.airborne?(this.vy>0?'jump':'fall'):
    this.swimming?(this.dive?.active?'dive':'swim'):this.wet?'wade':'ground';}
  get pose(){
    const c=this.climb;
    if(this.vault)return {vault:vaultPose(this.vault)};
    if(!c){
      if(this.dive?.active)return {dive:{blend:this.dive.blend,pitch:this.dive.pitch}};
      if(this.grip?.alignment!==undefined)return {pier:true};
      if(this.airborne)return {clearance:Math.max(0,this.y-this.ground)};
      const age=this.clock-this.impactAt;
      return age<.53&&this.depth<.61?{impactAge:age,impactPower:this.impactPower}:{};
    }
    return {climb:Math.max(0,c.time)/L.climbSeconds,pier:c.alignment!==undefined,stone:c.stone,ledgeY:c.top-this.y,
      ledgeZ:(c.edge.x-this.last.x)*Math.sin(c.heading)-(c.edge.z-this.last.z)*Math.cos(c.heading)};
  }
  diagnostics(){
    return {mode:this.mode,y:this.y,ground:this.ground,vy:this.vy,vx:this.vx,vz:this.vz,depth:this.depth,
      vaulting:this.vaulting,followY:this.followY,grounded:this.standing,wet:this.wet,airborne:this.airborne,swimming:this.swimming,climbing:this.climbing,
      button:this.button,edgeBoat:this.edgeBoat,edgeStone:this.edgeStone,air:this.air,swim:this.swim,land:this.land,stroke:this.stroke,boost:this.kickLeft,
      stumble:this.stumble,stumbles:this.stumbleCount,caughtOn:this.caughtOn,
      splash:this.splash,leap:this.leap,landed:this.landed,impact:this.lastFall,recovery:this.compression,...this.pose,...this.total};
  }
  private lastFall=0;
  // Visual response is timed at the contact substep. Neither this clock
  // nor its amplitude feeds back into movement or the jump buffer.
  private impactAt=-Infinity;
  private impactPower=0;
  private events(){
    this.tripped=this.leap=this.kick=this.grabbed=false;
    this.landed=this.splash=0;
  }
  /** For an explicit cut, restore or a separately driven pose (boat / guide).
   * The controller must never try to simulate a fall from the previous town. */
  reset(p:Vec2,floor:number,free=true){
    this.dive?.reset();
    this.impactAt=this.catchAt=-Infinity;this.caughtOn=null;this.running=false;
    this.events();this.initialized=true;this.aboard=false;this.platformSpeed=0;
    this.buffer=this.grace=this.kickLeft=this.cooldown=this.sinceWet=this.dismount=0;
    this.vx=this.vz=this.vy=this.air=this.land=this.compression=0;
    this.vault=this.climb=this.grip=null;
    this.ground=floor;this.depth=free?waterDepth(floor):0;
    this.y=free?Math.max(floor,-L.waterline):floor;
    this.airborne=false;this.wet=this.depth>.025;
    this.swimming=this.depth>=L.swimStart;
    this.swim=this.swimming?1:0;
    this.last.x=p.x;this.last.z=p.z;this.fallFrom=this.y;
  }

  /** The helm is a moving platform. Horizontal displacement is supplied by
   * the pilot. Vertical flight stays in world space, with a take-off impulse
   * from the bobbing deck. Landing is resolved against its new height. */
  ride(dt:number,body:Walker,floor:number,jump:boolean){
    if(!this.aboard){
      this.reset(body.pos,floor,false);
      this.aboard=true;this.platformY=floor;
    }
    if(dt>0)this.platformSpeed=mix(this.platformSpeed,clamp((floor-this.platformY)/dt,-.78,.78),1-Math.exp(-12*dt));
    this.platformY=floor;
    this.last.x=body.pos.x;this.last.z=body.pos.z;
    this.update(dt,body,{x:0,z:0,run:false,jump},this.deckWorld);
  }

  /** Retain the moving boat's velocity on release. Hold the lateral
   * impulse just long enough to clear the gunwale on either side. */
  jumpOverboard(body:Walker,seat:number,heading:number,inertia:Vec2={x:0,z:0}){
    const up=this.aboard?this.platformSpeed:0;
    this.reset(body.pos,seat,false);
    this.airborne=true;this.dismount=.47;this.vy=3.96+up;
    this.launchHeading=heading;
    this.vx=OVERBOARD_SPEED*Math.sin(heading)+inertia.x;this.vz=-OVERBOARD_SPEED*Math.cos(heading)+inertia.z;
  }

  private rise(body:Walker,world:TravelSpace,h:number){
    const c=this.climb!;
    c.time=Math.min(c.time+h,L.climbSeconds);
    const u=Math.max(0,c.time)/L.climbSeconds;
    // A pier can require a short lateral swim into a free bay. Keep
    // the pull and hand lock at phase zero until the swimmer lines up.
    const shift=c.alignment??0;
    const reach=ease((c.time+shift)/(shift+L.climbSeconds*(c.alignment===undefined?.25:.15))),advance=ease((u-.36)/.64);
    const gap=Math.min(L.climbReach,Math.hypot(c.start.x-c.edge.x,c.start.z-c.edge.z));
    const x=c.edge.x-Math.sin(c.heading)*gap,z=c.edge.z+Math.cos(c.heading)*gap;
    body.pos.x=mix(mix(c.start.x,x,reach),c.point.x,advance);
    body.pos.z=mix(mix(c.start.z,z,reach),c.point.z,advance);
    body.heading=lerpAngle(c.fromHeading,c.heading,reach);
    if(c.helm!==undefined)body.heading=lerpAngle(body.heading,c.helm,ease((u-.69)/.31));
    const half=Math.max(c.floor-.78,c.fromY);
    this.y=mix(mix(c.fromY,half,ease((u-.06)/.46)),Math.max(c.floor,c.top+.012),ease((u-.41)/.465));
    this.y=mix(this.y,c.floor,ease((u-.88)/.12));
    this.wet=this.y<-.02;
    this.swim=Math.min(this.swim,1-ease(u/.28));
    if(u<1)return;
    this.reset(body.pos,c.floor,false);
    this.total.climbs++;
    world.climbEnd?.(c);
  }

  update(dt:number,body:Walker,drive:Drive,world:TravelSpace){
    this.events();
    const p=body.pos;
    if(!this.initialized||Math.hypot(this.last.x-p.x,this.last.z-p.z)>.002){
      this.reset(p,world.support(p.x,p.z,-Infinity,false));
    }
    if(!(dt>0)||!Number.isFinite(dt))return;
    if(this.dismount===.47){this.leap=true;this.total.jumps++;}
    const elapsed=Math.min(.25,dt),n=Math.ceil(elapsed/L.step),h=elapsed/n;
    const mag=Math.hypot(drive.x,drive.z),moving=mag>.08;
    const ux=moving?drive.x/mag:0,uz=moving?drive.z/mag:0;
    const intent=moving?Math.min(1,mag):0;
    this.running=drive.run&&moving;
    if(drive.jump&&!this.climb){
      // Test again on the activation frame. A boat or pedestrian may
      // have moved since the icon was painted.
      const ledge=!this.airborne&&!this.dive?.active&&world.ledge?.(p,this.y,body.heading,drive,Math.hypot(this.vx,this.vz));
      if(ledge){
        this.grip=null;
        this.climb={...ledge,start:{x:p.x,z:p.z},fromY:this.y,fromHeading:body.heading,time:-(ledge.alignment??0)};
        this.vx=this.vy=this.vz=this.buffer=this.grace=this.kickLeft=0;
        this.swimming=false;this.grabbed=true;
      }else if(this.swimming){
        if(this.cooldown<=0){
          this.cooldown=1.02;this.kickLeft=L.boostTime;
          this.kick=true;this.splash=this.dive?.active?0:.31;this.total.kicks++;
        }
      }else this.buffer=L.buffer;
    }
    for(let i=0;i<n;i++){
      this.clock+=h;
      if(this.climb){
        const boarding=this.climb.boat;
        this.rise(body,world,h);
        // Ownership has just changed to a moving platform. A remaining
        // substep in the shore solver would see open water under the
        // seat and report a fall before the pilot's first frame.
        if(boarding&&!this.climb){
          this.clock+=(n-i-1)*h;
          return;
        }
        continue;
      }
      this.cooldown=Math.max(0,this.cooldown-h);
      this.compression=Math.max(0,this.compression-h/.516);
      this.land=Math.max(this.compression,this.land-3.45*h);
      if(this.standing)this.grace=L.grace;
      if(this.buffer>0&&this.grace>0&&!this.swimming&&this.compression<.52){
        this.grace=this.buffer=0;
        const room=world.ceiling(p.x,p.z,this.y)-BODY_HEIGHT-this.y;
        if(room>.065){
          this.vy=L.launch*(drive.loaded?.77:1)*(1-.46*ease(this.depth/L.swimStart))+(this.aboard?this.platformSpeed:0);
          this.vault=this.standing&&!this.wet&&!this.aboard&&!this.compression&&drive.jump?
            world.vault?.(p,this.y,body.heading,drive,this.vx,this.vz)??null:null;
          this.airborne=true;this.fallFrom=this.y;this.leap=true;this.total.jumps++;
        }
      }
      this.grace=Math.max(0,this.grace-h);this.buffer=Math.max(0,this.buffer-h);
      if(this.vault){
        const v=this.vault;
        const q=vaultStep(v,p,this.y,h,world,i===0);
        if(q){
          p.x=q.x;p.z=q.z;
          body.heading=lerpAngle(body.heading,Math.atan2(v.ux,-v.uz),1-Math.exp(-15.5*h));
          this.y=q.y;this.vy=q.vy;this.vx=v.ux*v.speed;this.vz=v.uz*v.speed;
          this.ground=world.support(p.x,p.z,this.y,false);
          this.fallFrom=Math.max(this.fallFrom,this.y);
          if(q.done){
            this.vault=null;this.total.vaults++;
            this.vertical(world,p,0);
          }
          this.air=towards(this.air,this.airborne?1:0,h*9.5);
          continue;
        }
        // Do not teleport to either bank if a moving person cuts the route.
        this.vault=null;
        if(v.elapsed>0){this.vx=this.vz=0;this.vy=Math.min(this.vy,.4);}
      }
      const boost=this.swimming?Math.sin(Math.PI*this.kickLeft/L.boostTime):0;
      this.kickLeft=Math.max(0,this.kickLeft-h);
      const slow=drive.walkSpeed??2.5;
      const recovery=this.running&&this.vx*ux+this.vz*uz>0?this.stumble:0;
      const walking=(drive.run?L.runSpeed:slow)*(1-.69*ease(this.compression))*(1-.46*recovery);
      const rate=drive.run?L.swimFast:L.swimSpeed;
      const drag=1-.49*ease(clamp(-this.y,0,1));
      const stride=this.swimming?rate*(1+.095*Math.cos(this.stroke)):walking*drag;
      const tx=ux*intent*stride+Math.sin(body.heading)*boost*1.78;
      const tz=uz*intent*stride-Math.cos(body.heading)*boost*1.78;
      const dvx=tx-this.vx,dvz=tz-this.vz;
      const accel=this.swimming?(boost>0?10:moving?5.5:4.4):
        this.airborne&&!this.wet?(moving?6.3:1.9):moving?24:31;
      const scale=this.clearingBoat?0:Math.min(1,accel*h/(Math.hypot(dvx,dvz)||1));
      this.vx+=dvx*scale;this.vz+=dvz*scale;
      if(this.clearingBoat)body.heading=lerpAngle(body.heading,this.launchHeading,1-Math.exp(-16*h));
      if(moving&&!this.clearingBoat)body.heading=lerpAngle(body.heading,Math.atan2(ux,-uz),1-Math.exp(-(this.swimming?7.2:15.5)*h));
      const x=p.x,z=p.z;
      if(Math.abs(this.vx)+Math.abs(this.vz)>1e-7){
        const step=this.standing||this.swimming&&this.ground>=this.y-.11;
        const pt=world.move(p,this.vx*h,this.vz*h,this.y,step);
        p.x=pt.x;p.z=pt.z;
        // Discard momentum perpendicular to the wall on collision.
        const rvx=(p.x-x)/h,rvz=(p.z-z)/h;
        if(Math.hypot(rvx,rvz)<Math.hypot(this.vx,this.vz)){
          this.vx=rvx;this.vz=rvz;
        }
      }
      // Test depth at the new horizontal position on every physics step.
      // The rise clock must also advance when floating in place.
      if(this.dive?.active)this.dive.update(p,h);
      const beforeY=this.y,onFoot=this.running&&this.standing;
      this.vertical(world,p,h);
      const stepUp=this.y-beforeY;
      const edge=onFoot&&stepUp>.001&&stepUp<.067&&this.clock-this.catchAt>=.74
        ?world.riser?.(p.x,p.z,this.y)??stepUp:stepUp;
      if(onFoot&&edge>=.067&&edge<=BODY_STEP+.001){
        // A narrow lip before a drop is also a running takeoff (e.g. the
        // terrace parapet). Keep launch speed if the next stride has no floor.
        const speed=Math.hypot(this.vx,this.vz);
        if(speed>3.04&&world.support(p.x+1.08*this.vx/speed,p.z+1.08*this.vz/speed,
          this.y,true)>=beforeY-BODY_STEP)this.catchStep('step',speed);
      }
      this.dismount=Math.max(0,this.dismount-h);
      const d=Math.hypot(p.x-x,p.z-z);
      if(this.swimming)this.total.swum+=d;
      this.stroke+=tau*(this.swimming?.29*h+.326*d+.25*h*boost:0);
      this.swim=towards(this.swim,this.swimming?1:0,h*(this.swimming?3.9:4.6));
      this.air=towards(this.air,this.airborne&&!this.wet?1:0,h*9.5);
    }
    this.grip=!this.airborne&&!this.climb&&!this.dive?.active?world.ledge?.(p,this.y,body.heading,drive,Math.hypot(this.vx,this.vz))??null:null;
    this.last.x=p.x;this.last.z=p.z;
  }

  private vertical(world:TravelSpace,p:Vec2,h:number){
    const old=this.y,wasWet=this.wet;
    const floor=this.ground=world.support(p.x,p.z,old,this.standing);
    this.depth=waterDepth(floor);
    const waves=this.depth>.65?(world.wave?.(p.x,p.z)??0):0;
    const bob=.017*Math.cos(this.stroke-.42)+.011*Math.sin(this.clock*2.05);
    // Feather the displaced waterline up to the carrying depth. Switch
    // hysteresis avoids a new entry event on each little crest.
    const upright=Math.max(floor,-L.waterline+waves+bob-(this.dive?.offset??0));
    if(!this.airborne&&old-upright>L.snap){
      this.airborne=true;this.fallFrom=old;this.total.falls++;
      if(this.swimming)this.grace=0;
    }
    if(this.airborne){
      const headroom=world.ceiling(p.x,p.z,old)-BODY_HEIGHT;
      const a=this.vy;
      this.vy=Math.max(-L.fallLimit,a-L.gravity*h);
      if(old<-.015&&this.vy<0)this.vy*=Math.exp(-h*mix(0,5.7,ease(-old/.62)));
      this.y+=.5*(a+this.vy)*h;
      if(this.y>headroom&&this.vy>0){
        this.y=Math.max(old,headroom);this.vy=0;
      }
      this.fallFrom=Math.max(this.fallFrom,this.y);
      // A running jumper can meet an uphill face before the apex. Resolve
      // the contact now, without treating upward velocity as a heavy fall.
      const uphill=!this.aboard&&floor>old&&floor===upright;
      if(this.y<=upright&&(this.vy<=0||uphill)){
        this.lastFall=Math.max(0,this.fallFrom-upright);
        const force=clamp((-this.vy-1.2)/6.6);
        this.impactAt=-Infinity;
        if(this.depth<.61){
          this.impactAt=this.clock-Math.min(h,(upright-this.y)/Math.max(.01,-this.vy));
          this.impactPower=force;
          this.landed=Math.max(this.landed,force);
          this.land=Math.max(this.land,force);
          // Use the normal component, never total speed. A long fall
          // costs a step while the knees flex. Water cushions that step.
          const load=this.aboard?0:ease((-this.vy-5.02)/3.9)*(1-ease(this.depth/.61));
          if(load>0){
            this.compression=load;
            this.vx*=1-.61*load;this.vz*=1-.61*load;
          }
        }
        this.total.landings++;
        this.airborne=false;this.vy=0;this.y=upright;
      }
    }else{
      this.y=upright;this.vy=0;
    }
    this.wet=this.y<(wasWet?-.006:-.025)&&floor<0;
    if(this.wet&&!wasWet){
      this.total.entries++;
      const rush=Math.hypot(this.vx,this.vz);
      const impact=clamp(Math.max(0,(old-this.y)/h-1)/5.9);
      if(this.sinceWet<=0||impact>.4)this.splash=Math.max(this.splash,clamp(.1+.035*rush+impact));
      this.sinceWet=.65;
    }
    this.sinceWet=Math.max(0,this.sinceWet-h);
    const wasSwimming=this.swimming;
    this.swimming=!this.airborne&&this.depth>=(wasSwimming?L.swimEnd:L.swimStart);
    if(this.swimming)this.buffer=this.grace=this.compression=0;
    else this.kickLeft=0;
    if(wasSwimming!==this.swimming){
      this.splash=Math.max(this.splash,wasSwimming?.14:.23);
      if(!wasSwimming)this.stroke=Math.ceil(this.stroke/tau)*tau;
    }
  }
}
