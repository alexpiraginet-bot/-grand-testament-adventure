import type {Target} from './interactions.ts';
import type {Station} from './market-layout.ts';
import type {Vec2} from './missions.ts';
import type {Walker,Drive} from './traversal.ts';
import {wellEdge,wellStep,type WellPlan} from './well-edge.ts';
import {WELL_DRAW as D,wellFrame,releaseWell,type WellFrame,type WellSide} from './well-winch.ts';

type Hooks={
  clear:(well:Station,p:Vec2,q:Vec2)=>boolean;
  fill:(well:Station)=>boolean;
  notice:(msg:string,duration:number)=>void;
  hold:(id:number)=>void;
};
type Action={station:Station;side:WellSide;frame:WellFrame};
type Arm=Action&{scale:number};
const still:Drive={x:0,z:0,jump:false,run:false};
const smooth=(u:number)=>u*u*(3-2*u);
const endBoost=2.59;
// A single press queues the extra effort. No button mashing or timed press
// is required. Split at the two transitions so even a long frame spends
// exactly the same amount of time in the assisted part of the lift.
function step(t:number,dt:number,boost:boolean){
  if(!boost||t>=endBoost||t+dt<=1)return t+dt;
  const from=Math.max(t,1);
  const left=dt-(from-t),cost=(endBoost-from)/1.15;
  return left<=cost?from+1.15*left:endBoost+left-cost;
}

/** Approach on the actual walking controller. The draw is a single
 * transaction. Dropping the pail never duplicates or undoes a refill. */
export class WellDraw{
  private h:Hooks;
  private plan:WellPlan|null=null;
  private cooling:Action|null=null;
  private jumping:(Action&{left:number})|null=null;
  private retreat:(Action&{left:number})|null=null;
  private stride?:Vec2;
  private gripX=0;
  private gripZ=0;
  private arm:Arm|null=null;
  private rig:Action|null=null;
  private powered=false;
  private paid=false;
  private back=0;
  private roll=0;
  private finishes=0;
  private refills=0;
  private stops=0;
  private missed=0;
  private boosted=0;
  constructor(h:Hooks){this.h=h;}
  get guard(){return this.jumping??this.retreat;}
  get walkingGuard(){return !!this.retreat&&(!this.jumping||!!this.arm);}
  get boostedPull(){return this.powered;}
  get active(){return !!this.plan;}
  get busy(){return !!(this.plan||this.arm||this.cooling);}
  get touch(){return this.arm;}
  get action(){return this.rig;}
  get station(){return this.plan?.station??null;}
  get side(){return this.plan?.side??this.rig?.side??1;}
  get phase(){
    if(!this.plan)return this.cooling||this.arm?'release':'idle';
    if(!this.arm)return this.plan.phase;
    const t=this.arm.frame.t;
    return t<1?'dip':t<D.lift?'lift':t<D.startFlow?'tilt':t<D.filled?'pour':'lower';
  }
  get objective(){
    if(!this.arm)return 'Chegue à borda';
    return this.paid?'Cantil cheio':this.arm.frame.t<D.lift?'Puxe o balde':'Encha o cantil';
  }
  private get boostAvailable(){return !!this.arm&&!this.powered&&this.arm.frame.t<endBoost;}
  controls(pos:Vec2,height:number){
    const out:Target[]=[];
    if(!this.active)return out;
    const add=(id:string,label:string)=>out.push({id:'rope:'+id,kind:'act',label,anchor:{...pos},height,available:true});
    if(this.boostAvailable)add('pull','Puxar com força');
    add('drop',this.paid?'Soltar a corda':'Cancelar');
    return out;
  }
  begin(p:Vec2,well:Station){
    if(this.busy||well.kind!=='well')return false;
    const plan=wellEdge(p,well,(a,b)=>this.h.clear(well,a,b));
    if(!plan){this.blocked();return false;}
    this.powered=this.paid=false;this.roll=0;this.retreat=this.jumping=null;this.stride=undefined;this.plan=plan;
    this.h.notice('',0);this.h.hold(well.id);
    return true;
  }
  use(code:string){
    if(!this.plan)return false;
    if(code==='drop'){this.drop();return true;}
    if(code!=='pull'||!this.boostAvailable)return false;
    this.powered=true;this.boosted++;return true;
  }
  private blocked(){
    this.missed++;
    this.h.notice('Falta espaço na borda. Dê a volta ou espere a passagem liberar.',3.2);
  }
  private drop(){
    this.stops++;this.stride=undefined;
    if(!this.jumping&&this.rig&&this.arm)this.retreat={...this.rig,left:.50};
    this.cooling=this.rig;this.plan=null;this.back=0;
    this.roll=this.arm&&this.arm.frame.t>.1?.48:0;
    if(!this.paid)this.h.notice('Você interrompeu a coleta.',1.5);
  }
  reset(){
    this.stride=undefined;
    this.retreat=this.jumping=this.cooling=this.arm=this.rig=this.plan=null;
    this.powered=this.paid=false;this.back=this.roll=0;
  }
  prepare(dt:number,allowed:boolean,manual:boolean,jump=false){
    if(!(dt>0))return;
    if(this.jumping&&(this.jumping.left-=dt)<=0)this.jumping=null;
    if(this.retreat&&(this.retreat.left-=dt)<=0)this.retreat=null;
    if(jump&&this.rig)this.jumping={...this.rig,left:1.25};
    if(this.plan&&(!allowed||manual))this.drop();
    if(this.cooling||this.arm&&!this.plan){
      this.back+=dt;
      if(this.arm){
        if(this.back>=.24)this.arm=null;
        else this.arm.scale=1-smooth(this.back/.24);
      }
    }
  }
  // Sample the actual vertical displacement *after* the traversal step. The
  // hands keep their release pose while the jar clears the rising thigh.
  afterMove(y:number,p?:Vec2){
    if(!this.cooling)return;
    const {station,side,frame}=this.cooling;
    // A sideways step pulls the flask away from the thigh. Use the
    // measured stride, including any slide along the curb, in well space.
    // Keep the last horizontal displacement if that step becomes a jump.
    if(this.retreat&&!this.jumping&&p){
      const dx=p.x-this.gripX,dz=p.z-this.gripZ;
      const c=side*Math.cos(station.rot),s=side*Math.sin(station.rot);
      const walk=this.stride??={x:0,z:0};
      walk.x=dx*c-dz*s;walk.z=dz*c+dx*s;
    }
    const next=releaseWell(frame,this.back,this.jumping?Math.max(0,y-station.y-frame.floor):0,this.stride);
    if(next)this.rig={station,side,frame:next};
    else this.cooling=this.rig=null;
  }
  releaseTurn(hero:Walker,before:number,dt:number){
    if(!(this.roll>0&&dt>0))return;
    const d=hero.heading-before;
    // Clear the raised handle before rotating the shoulders. Keep the
    // jump impulse and horizontal acceleration under the player's control.
    const elapsed=.48-this.roll;
    const cap=this.guard?
      dt*(.10+10.45*smooth(Math.max(0,Math.min(1,(elapsed-.135)/.235)))):
      dt*(.35+2.2*(1-(this.arm?.scale??0))+8*smooth(Math.min(1,elapsed/.38)));
    hero.heading=before+Math.max(-cap,Math.min(cap,Math.atan2(Math.sin(d),Math.cos(d))));
    this.roll=Math.max(0,this.roll-dt);
  }
  advance(hero:Walker,y:number,dt:number):Drive{
    const plan=this.plan;
    if(!plan||!(dt>0))return still;
    const {station:w}=plan;
    this.h.hold(w.id);
    const clear=(a:Vec2,b:Vec2)=>this.h.clear(w,a,b);
    if(!this.arm){
      const drive=wellStep(plan,hero,dt,clear);
      if(drive)return drive;
      if(plan.phase!=='arrived'){this.drop();this.blocked();return still;}
      this.gripX=hero.pos.x;this.gripZ=hero.pos.z;
      const frame=wellFrame(0,y-w.y);
      this.rig={station:w,side:plan.side,frame};
      this.arm={...this.rig,scale:1};
      return still;
    }
    if(Math.hypot(hero.pos.x-plan.goal.x,hero.pos.z-plan.goal.z)>.085||
       Math.abs(y-w.y-this.arm.frame.floor)>.08||!clear(hero.pos,hero.pos)){
      this.drop();this.blocked();return still;
    }
    this.gripX=hero.pos.x;this.gripZ=hero.pos.z;
    const t=Math.min(D.duration,step(this.arm.frame.t,dt,this.powered));
    this.arm.frame=wellFrame(t,this.arm.frame.floor);
    this.rig!.frame=this.arm.frame;
    if(!this.paid&&t>=D.filled){
      if(!this.h.fill(w)){this.drop();return still;}
      this.paid=true;this.refills++;
    }
    if(t>=D.duration){
      this.finishes++;this.reset();
    }
    return still;
  }
  diagnostics(){
    const f=this.rig?.frame;
    return {active:this.active,busy:this.busy,phase:this.phase,station:this.station?.id??this.rig?.station.id??null,
      side:this.side,t:f?.t??-1,flow:f?.flow??0,level:f?.level??0,water:this.paid,boost:this.powered,
      scale:this.arm?.scale??0,refills:this.refills,finished:this.finishes,cancelled:this.stops,blocked:this.missed,assisted:this.boosted};
  }
}
