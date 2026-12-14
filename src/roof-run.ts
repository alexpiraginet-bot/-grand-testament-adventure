import type {Vec2} from './missions.ts';
import {PARAPET,type RoofLadder,type RoofPoint} from './roof-access.ts';
import {MOTION,type Drive,type Traversal} from './traversal.ts';
import {roofLanes,type RoofLane} from './roof-crossings.ts';

type Route=RoofLane&{
  x:number;z:number;dx:number;dz:number;curb:number;
  phase:'run'|'cross'|'stop'|'retreat';onCurb:number|null;elapsed:number;takeoff:number;previous:number;
};
type Result='idle'|'running'|'cancelled'|'blocked'|'lost'|'arrived';
type Pilot=(dt:number,drive:Drive)=>void;
type Clear=(point:RoofPoint)=>boolean;

const START=.42,ON_STONE=.30,AFTER_JUMP=.92;
const along=(r:Route,p:Vec2)=>(p.x-r.x)*r.dx+(p.z-r.z)*r.dz;
const side=(r:Route,p:Vec2)=>(p.z-r.z)*r.dx-(p.x-r.x)*r.dz;
const speed=(motion:Traversal)=>Math.hypot(motion.vx,motion.vz);
const idle:Drive={x:0,z:0,jump:false,run:false};

/** Optional, explicitly requested crossing. Drives the ordinary manual
 * controller only. The caller keeps ownership of input and cancels before
 * the next update on any player command. Clear tests occupied space in 3D,
 * including the approach and landing. Open air over the alley is valid. */
export class RoofRun{
  private lanes:RoofLane[];
  private clear?:Clear;
  private route:Route|null=null;
  private result:Result='idle';
  private jumps=0;
  private crossings=0;

  constructor(ladders:readonly RoofLadder[],clear?:Clear){
    this.clear=clear;
    this.lanes=roofLanes(ladders);
  }
  get active(){return this.route!==null;}

  // The scene checks a 28 cm radius at chest level. Sweep the head
  // and lower body as well, keeping the samples above the supporting slab.
  private clearAt(r:Route,d:number,y:number){
    if(!this.clear)return true;
    const x=r.x+d*r.dx,z=r.z+d*r.dz;
    return this.clear({x,y,z})&&this.clear({x,y:y+.60,z})&&this.clear({x,y:y-.54,z});
  }

  // Probe the swept lane at body height, never the houses on the floor
  // underneath. The last probe includes braking after a long render frame.
  private open(r:Route,d:number,lift=r.curb+ON_STONE){
    if(!this.clear)return true;
    const end=lift+6.65;
    const n=Math.max(1,Math.ceil((end-d)/.25));
    const floor=r.from.end.y,top=floor+PARAPET;
    for(let i=0;i<=n;i++){
      const k=d+(end-d)*i/n,t=Math.max(0,(k-lift)/MOTION.runSpeed);
      const y=k<r.curb?floor:t<.45?top+MOTION.launch*t-.5*MOTION.gravity*t*t:
        Math.max(r.to.end.y,top+MOTION.launch*t-.5*MOTION.gravity*t*t);
      if(!this.clearAt(r,k,y))return false;
    }
    return true;
  }

  private choose(p:Vec2,m:Traversal,id?:number):Route|null{
    if(this.active||!m.standing||m.wet||m.land>.01||speed(m)>.04||m.vy!==0||
      !Number.isFinite(p.x+p.z+m.y+m.ground+m.vx+m.vz))return null;
    for(const lane of this.lanes){
      const {from,to,lip}=lane,a=from.end,b=to.end;
      if(id!==undefined&&from.id!==id||Math.hypot(p.x-a.x,p.z-a.z)>START||
        Math.abs(m.y-a.y)>.01||Math.abs(m.ground-a.y)>.01)continue;
      const ahead=(p.x-a.x)*from.dx+(p.z-a.z)*from.dz;
      if(ahead<-.13)continue;
      const d=Math.hypot(b.x-p.x,b.z-p.z),dx=(b.x-p.x)/d,dz=(b.z-p.z)/d;
      const curb=(lip-ahead)/(dx*from.dx+dz*from.dz);
      const r:Route={...lane,x:p.x,z:p.z,dx,dz,curb,
        phase:'run',onCurb:null,elapsed:0,takeoff:0,previous:0};
      if(this.open(r,0))return r;
    }
    return null;
  }

  available(p:Vec2,m:Traversal){return this.choose(p,m)?.from??null;}

  begin(p:Vec2,m:Traversal,id:number){
    const route=this.choose(p,m,id);
    if(!route)return false;
    this.route=route;this.result='running';
    return true;
  }
  cancel(){if(this.route)this.finish('cancelled');}
  private finish(result:Result){
    this.route=null;this.result=result;
    if(result==='arrived')this.crossings++;
  }

  // If someone enters the lane at the last instant, the normal brake
  // can leave only the heel supported. Stop first and use ordinary steps
  // back onto the launch roof. A player's cancel always returns control
  // immediately, including during this manoeuvre or the fall off the curb.
  private retreat(r:Route,p:Vec2,m:Traversal,h:number,manual:Pilot){
    const d=along(r,p),home=r.curb-.48;
    let reverse=d>home&&m.vx*r.dx+m.vz*r.dz<=.01&&r.elapsed<1.65;
    for(let k=d-.1;reverse&&k>=home-.45;k-=.12){
      if(!this.clearAt(r,k,r.from.end.y+(k>=r.curb?PARAPET:0)))reverse=false;
    }
    manual(h,reverse?{...idle,x:-r.dx,z:-r.dz,walkSpeed:1.4}:idle);
    r.previous=along(r,p);
    r.elapsed+=h;
    if((!reverse&&m.standing&&speed(m)<.04&&r.previous<=home)||r.elapsed>=2)
      this.finish('blocked');
  }

  update(p:Vec2,m:Traversal,dt:number,manual:Pilot){
    const r=this.route;
    if(!r||!(dt>0)||!Number.isFinite(dt))return;
    let left=Math.min(.25,dt);
    const abort=(reason:Result)=>{
      this.finish(reason);
      if(left>1e-9)manual(left,idle);
    };
    const drive:Drive={x:r.dx,z:r.dz,jump:false,run:true};
    const start=along(r,p);
    let jump=false;
    if(!Number.isFinite(start+m.y+m.vx+m.vz)||Math.abs(side(r,p))>.055||
      Math.abs(start-r.previous)>.02||start>r.curb+7.1)return abort('lost');
    if(r.phase==='retreat')return this.retreat(r,p,m,left,manual);
    const blocked=()=>{
      if(!m.standing||along(r,p)<r.curb-.84)return abort('blocked');
      r.phase='retreat';r.elapsed=0;
      if(left>1e-9)this.retreat(r,p,m,left,manual);
    };
    if(r.phase==='run'&&!this.open(r,start))return blocked();

    // Resolve the take-off decision at the physics rate. Once jump is
    // pressed, send the *entire* remaining frame in one call so Traversal
    // retains its leap impulse. Flight and landing also use a single call.
    while(r.phase==='run'&&left>1e-9){
      const d=along(r,p),rise=m.y-r.from.end.y;
      const curb=Math.abs(rise-PARAPET)<.01;
      if(!m.standing||m.wet||Math.abs(side(r,p))>.055||Math.abs(m.ground-m.y)>.01||
        d>.92&&Math.abs(m.vx*r.dx+m.vz*r.dz-MOTION.runSpeed)>.08||
        !curb&&(Math.abs(rise)>.01||r.onCurb!==null||d>r.curb+.07))return abort('lost');
      if(curb){
        if(r.onCurb===null){
          if(Math.abs(d-r.curb)>.07)return abort('lost');
          r.onCurb=d;
        }
        // Check each last planted step, even on a long frame, while
        // enough stone remains underfoot to absorb the braking distance.
        if(!this.open(r,d,Math.max(d,r.onCurb+ON_STONE)))return blocked();
        if(d-r.onCurb>=ON_STONE){
          r.phase='cross';r.takeoff=d;
          jump=true;
          break;
        }
      }
      const h=Math.min(left,MOTION.step);
      manual(h,drive);left-=h;
      r.previous=along(r,p);
      if(m.leap||m.landed)return this.finish('lost');
      if(r.previous-d<=1e-9&&h>.0001)return blocked();
    }
    if(left<=1e-9)return;
    manual(left,r.phase==='stop'?idle:jump?{...drive,jump:true}:drive);
    r.previous=along(r,p);
    if(jump){
      if(!m.leap)return this.finish('lost');
      this.jumps++;
    }
    r.elapsed+=left;
    if(r.elapsed>1.95||m.y<Math.min(r.from.end.y,r.to.end.y)-.10)return this.finish('lost');
    if(r.elapsed>=AFTER_JUMP)r.phase='stop';
    if(r.phase==='stop'&&m.standing&&speed(m)<.04){
      const landed=along(r,p)-r.takeoff;
      this.finish(landed>4.1&&landed<6.7&&Math.abs(m.y-r.to.end.y)<.01?'arrived':'lost');
    }
  }

  diagnostics(){
    const r=this.route;
    return {active:this.active,phase:r?.phase??this.result,from:r?.from.home??null,to:r?.to.home??null,
      takeoff:r?.takeoff??0,elapsed:r?.elapsed??0,jumps:this.jumps,crossings:this.crossings};
  }
}
