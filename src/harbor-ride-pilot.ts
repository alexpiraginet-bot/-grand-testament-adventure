import {recoil} from './boat-contact.ts';
import {hullResponse,hullAcceleration,hullTurnRate} from './hull-response.ts';
import {BOATS,SKIFF} from './harbor-fleet.ts';
import type {FreeBoatWater} from './free-boat-water.ts';
import type {FreeBoatPilot} from './free-boat-pilot.ts';
import type {Vec2} from './missions.ts';
import {LakeChart,fleetLanes,clearLanes,clearance,type Margin,type Leg} from './lake-voyage-water.ts';
import type {Port} from './lake-voyage-ports.ts';

/** The working skiff is the bare hull alongside the *second* quay. Never
 * borrow the story boat, alter the layout, or write to a shared fleet plan. */
export const BERTH=BOATS[SKIFF];
const heading=Math.PI/2-BERTH.rot;
const response=hullResponse(BERTH);
const idle:PilotInput={move:{x:0,y:0},run:false};
export const GATE={x:BERTH.x,z:369.4};
// Conservative fallback when neither a terrain nor a chart is available.
export const ROWING_PATCH={west:-132,east:147,north:366,south:546};
const clamp=(x:number,a:number,b:number)=>Math.min(b,Math.max(a,x));
const angle=(a:number)=>Math.atan2(Math.sin(a),Math.cos(a));
const distance=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
const tau=Math.PI*2;
const blend=(x:number)=>x*x*(3-2*x);
const near=(x:number,y:number,k:number,dt:number)=>y+(x-y)*Math.exp(-k*dt);
const maxStep=(x:number,y:number,n:number)=>x+clamp(y-x,-n,n);

const lanes=fleetLanes(ROWING_PATCH);
export function waterMargin(x:number,z:number){return clearance(ROWING_PATCH,lanes,x,z);}

export type PilotInput={move:{x:number;y:number};run:boolean};
type Phase='tied'|'board'|'launch'|'free'|'floating'|'brake'|'return'|'dock'|'moored'|'land'|
  'voyage'|'anchor'|'quay'|'ashore'|'reboard'|'depart';
const legSeconds=2.25;
const WARP=BERTH.z+6.4;
export class SkiffPilot {
  phase:Phase='tied';
  x=BERTH.x;z=BERTH.z;
  heading=heading;
  speed=0;turn=0;sway=0;
  stroke=0;effort=0;
  elapsed=0;time=0;
  distance=0;excursions=0;
  alert:'fleet'|'edge'|null=null;
  chart:LakeChart|null=null;
  port:Port|null=null;
  landings=0;
  canvas=false;hoist=0;pace=1;windHeel=0;
  private course:Leg[]=[];
  private path:Leg[]=[GATE];
  private contacts:Margin[]=[];
  private checked:Vec2|null=null;
  private crossingSeconds=legSeconds;
  private dockedAt=0;
  private fleet?:ReturnType<FreeBoatWater['skiffGuard']>;
  private local?:LakeChart;
  private get navigation(){return this.chart??this.local;}
  get shallow(){return this.alert==='edge'&&!!this.navigation&&!this.navigation.atLimit(this.x,this.z);}
  bindFleet(water:FreeBoatWater,boats:ReadonlyMap<number,FreeBoatPilot>){
    this.fleet=water.skiffGuard(boats);
    // The surveyed 3 km map supports the same depth and pier checks,
    // without introducing regional destinations or the voyage sail.
    if(!this.chart)this.local=new LakeChart(water.field,GATE,0,()=>true);
    this.navigation!.observeFleet(this.fleet.vacated,this.fleet.occupied);
  }
  private change(phase:Phase){
    this.phase=phase;this.elapsed=0;this.alert=null;
    if(phase!=='brake')this.checked=null;
  }
  get active(){return this.phase!=='tied'&&this.phase!=='ashore'&&this.phase!=='floating';}
  get canHop(){return this.phase==='free'||this.phase==='moored'||this.auto;}
  get canSwim(){return this.clearSide(1)||this.clearSide(-1);}
  get velocity(){
    const x=Math.sin(this.heading),z=-Math.cos(this.heading);
    return {x:x*this.speed-z*this.sway,z:z*this.speed+x*this.sway};
  }
  /** A side jump is always a deliberate helm action. Check the path to
   * the landing, including forward momentum, before releasing the oars. */
  clearSide(side:number){
    if(this.phase!=='free'||this.canvas||this.hoist>.02||Math.abs(side)!==1)return false;
    const chart=this.navigation,here=chart?.margin(this.x,this.z)??waterMargin(this.x,this.z);
    if(here.margin<.28)return false;
    const v=this.velocity;
    if(this.fleet&&!this.fleet.clearSide(this,side,v))return false;
    const dx=Math.cos(this.heading)*side*3.85+v.x*.81;
    const dz=Math.sin(this.heading)*side*3.85+v.z*.81;
    for(const k of [.52,.8,1]){
      const x=this.x+k*dx,z=this.z+k*dz;
      if(chart?chart.field.heightAt(x,z)>-1.36:z<366.5)return false;
      const room=chart?.margin(x,z)??waterMargin(x,z);
      // Each margin is already inflated by the radius of a turning boat.
      if(room.margin< -2.23)return false;
    }
    return true;
  }
  dropAnchor(side=1){
    if(!this.clearSide(side))return false;
    this.sway+=recoil(side,response.massKg);
    this.turn=this.effort=this.windHeel=0;this.pace=1;
    this.change('floating');return true;
  }
  /** The anchor bites over a short distance. Apply the same chart and
   * trail checks as under oars to keep a valid route back to the quay. */
  drift(delta:number){
    if(this.phase!=='floating'||!(delta>0)||!Number.isFinite(delta)||!this.speed&&!this.sway)return;
    const frame=Math.min(.25,delta),n=Math.ceil(frame*120),dt=frame/n;
    for(let i=0;i<n;i++){
      const x=this.x,z=this.z;
      this.speed*=Math.exp(-2.45*dt);this.sway*=Math.exp(-3.15*dt);
      this.manual(idle,dt);
      this.distance+=Math.hypot(this.x-x,this.z-z);
      if(Math.hypot(this.speed,this.sway)<.015){this.speed=this.sway=0;break;}
    }
  }
  /** Explicit recovery in the pause menu only. Keep history, chart and
   * trips. Rebuild the most recent safe berth from chart coordinates. */
  secure(portId?:string|null){
    this.speed=this.turn=this.sway=this.effort=this.hoist=this.windHeel=this.stroke=0;
    this.x=BERTH.x;this.z=BERTH.z;this.heading=heading;this.time=0;this.pace=1;
    this.canvas=false;this.path=[GATE];this.course=[];this.port=null;
    this.change('tied');
    if(portId)this.restorePort(portId);
    this.fleet?.reserve(this);
  }
  takeHelm(){
    if(this.phase!=='floating')return false;
    this.change('free');return true;
  }
  /** A swimmer has already climbed to the seat. Skip the gangway only,
   * preserving each berth's protected departure and return path. */
  climbAboard(){
    if(this.phase==='floating')return this.takeHelm();
    if(this.phase==='ashore'&&this.port){this.change('depart');return true;}
    if(!this.board())return false;
    this.change('launch');return true;
  }
  get boardingAway(){return this.phase==='quay'||this.phase==='reboard';}
  get deckLoad(){
    if(this.phase==='ashore'||this.phase==='floating')return 0;
    if(!this.boardingAway)return 1;
    const away=this.phase==='quay'?this.elapsed:this.crossingSeconds-this.elapsed;
    return 1-blend(clamp(away/.92,0,1));
  }
  get onPier(){return this.phase==='ashore'||this.boardingAway;}
  get flying(){return this.hoist>.12;}
  get rowing(){return this.active&&!this.secured&&!this.boardingAway&&!this.flying;}
  get auto(){return this.phase==='voyage'||this.phase==='return';}
  get canHoist(){
    return !!this.chart&&this.phase==='free'&&distance(this,GATE)>114&&
      this.chart.field.heightAt(this.x,this.z)<-2.2&&this.chart.margin(this.x,this.z).margin>6;
  }
  get secured(){return this.phase==='board'||this.phase==='land'||this.phase==='moored'||this.phase==='tied';}
  get crossing(){return this.phase==='board'||this.phase==='land'||this.boardingAway;}
  get progress(){
    const k=clamp(this.elapsed/this.crossingSeconds,0,1);
    return this.phase==='land'||this.phase==='quay'?1-k:this.crossing?k:this.active?1:0;
  }
  get reach(){
    if(this.secured||this.onPier)return 0;
    if(this.phase==='anchor'||this.phase==='depart')return blend(clamp((distance(this,this.port!.berth)-4)/2,0,1));
    return this.phase==='launch'||this.phase==='dock'?blend(clamp((this.z-WARP)/1.85,0,1)):1;
  }
  get rampFold(){
    if(this.phase==='launch')return blend(clamp(this.elapsed/.82,0,1));
    // Disembarking may start the instant the warp is secured. The board
    // keeps moving until lowered, while the player approaches the lip.
    if(this.phase==='moored'||this.phase==='land')return 1-blend(clamp((this.time-this.dockedAt)/.57,0,1));
    return this.secured?0:1;
  }
  get waypoints():readonly Vec2[]{return this.phase==='voyage'?this.course:this.path;}
  get rolling(){return this.phase==='free'||this.auto||this.phase==='brake';}

  board(approach=0){
    if(this.phase!=='tied')return false;
    this.crossingSeconds=legSeconds+clamp(approach,0,4)*.52;
    this.change('board');this.time=0;this.distance=0;this.path=[GATE];
    return true;
  }
  /** Reconstitute a mooring only for an unplayed visitor session. Take
   * every coordinate from the validated chart, never from save data. */
  restorePort(id:string){
    if(this.phase!=='tied'||this.time!==0||!this.chart)return false;
    const port=this.chart.ports.find(p=>p.site.id===id);
    if(!port)return false;
    this.port=port;this.x=port.berth.x;this.z=port.berth.z;this.heading=port.heading;
    this.speed=this.turn=this.sway=this.effort=this.hoist=this.windHeel=0;
    this.canvas=false;this.pace=1;
    this.path=[GATE,...this.chart.course(GATE,port,[GATE]).map(({x,z})=>({x,z}))];
    this.change('ashore');return true;
  }
  reboard(approach:number){
    if(this.phase!=='ashore'||!this.port)return false;
    this.crossingSeconds=legSeconds+approach/2.24;
    this.change('reboard');return true;
  }
  toggleSail(){
    if(this.phase!=='free'||!this.canvas&&!this.canHoist)return false;
    this.canvas=!this.canvas;
    return true;
  }
  headTo(port:Port){
    if((this.phase!=='free'&&!this.auto)||!this.chart?.ports.includes(port)||port===this.port)return false;
    this.port=port;this.canvas=false;
    this.change('brake');return true;
  }
  returnNow(){
    if(this.phase!=='free'&&this.phase!=='voyage')return false;
    this.port=null;this.canvas=false;
    this.change('brake');return true;
  }
  resume(){
    if(!this.auto)return false;
    this.canvas=false;this.port=null;
    this.change('free');return true;
  }
  land(){
    if(this.phase!=='moored')return false;
    this.crossingSeconds=legSeconds;this.change('land');return true;
  }

  // Keep only corners of the outbound route that are needed to avoid the
  // fleet. The manual safety margin is wider than a physics substep. Thus
  // even the previous sample is a guaranteed safe waypoint. No reset,
  // hidden teleport, or late pathfinding failure at the edge of the lake.
  private trail(before:Vec2){
    const chart=this.navigation;
    if(chart){
      const last=this.path.at(-1)!;
      const probe=this.checked??=before;
      // Outside the contact envelope there is at least 3.8 m of room.
      // Inside it, sample at 12 cm, less than the 39 cm manual reserve.
      // A final check on braking covers a partially travelled interval.
      if(this.phase==='free'&&distance(probe,this)<(this.contacts.length?.12:1.25))return;
      if((distance(this,last)>=96||!chart.clear(last,this))&&distance(probe,last)>1e-5){
        const prev=this.path.at(-2);
        if(prev){
          // An exactly straight run can last 15 km. Merge collinear
          // forward links without a distant raycast or 150 HUD markers.
          const ax=last.x-prev.x,az=last.z-prev.z,bx=probe.x-last.x,bz=probe.z-last.z;
          if(ax*bx+az*bz>0&&Math.abs(ax*bz-az*bx)<1e-9*Math.hypot(ax,az))this.path.pop();
        }
        this.path.push(probe);
      }
      this.checked={x:this.x,z:this.z};
      return;
    }
    for(let i=0;i<this.path.length;i++){
      if(clearLanes(lanes,this,this.path[i])){this.path.length=i+1;return;}
    }
    this.path.push(before);
  }
  private manual(input:PilotInput,dt:number){
    const steering=this.phase==='free'?clamp(input.move.x,-1,1):0;
    const thrust=this.phase==='free'?clamp(input.move.y,-1,1):0;
    const power=Math.abs(thrust)>.075?thrust:0;
    const rudder=Math.abs(steering)>.075?steering:0;
    if(this.canvas&&(power<0||distance(this,GATE)<82||this.chart!.atLimit(this.x,this.z)||this.chart!.field.heightAt(this.x,this.z)>-1.7))this.canvas=false;
    const rate=hullTurnRate(response,this.speed,rudder);
    this.turn=near(this.turn,rate,3.85*response.damping,dt);
    const prior=this.heading;
    this.heading=angle(this.heading+this.turn*dt);
    // Stroke impulses, linear skin drag, and quadratic wave drag. Pulling
    // against the motion brakes before the shaft drives the hull astern.
    const force=power*(power>0?(input.run?3.55:2.3):1.46)*(1-this.hoist);
    const stroke=1+.53*Math.sin(this.stroke);
    const brake=(force*this.speed<0||this.phase==='brake')?1.65:0;
    const wind=this.trimSpeed();
    const pull=this.canvas?this.hoist*wind*(.277+.179*wind):0;
    this.speed+=hullAcceleration(response,this.speed,force,stroke,pull,brake)*dt;
    this.sway=near(this.sway,-.26*this.speed*this.turn,3.2*response.damping,dt);
    const sx=Math.sin(this.heading),cz=Math.cos(this.heading);
    let dx=(sx*this.speed+cz*this.sway)*dt,dz=(-cz*this.speed+sx*this.sway)*dt;
    const before={x:this.x,z:this.z};
    this.contacts.length=0;this.alert=null;
    const chart=this.navigation;
    const edge=chart?.margin(this.x,this.z,this.contacts)??clearance(ROWING_PATCH,lanes,this.x,this.z,this.contacts);
    // The side of a traffic lane can meet the boundary of the bay. Resolve
    // both in one step so a boat moving parallel to one can leave the other.
    for(const {margin,nx,nz,traffic} of this.contacts){
      const push=dx*nx+dz*nz;
      if(push>=-1e-6*dt)continue;
      this.alert=traffic?'fleet':'edge';
      const soften=1-blend(clamp((margin-.55)/2.3,0,1));
      if(!soften)continue;
      dx-=push*soften*nx;dz-=push*soften*nz;
      // Only the inward velocity loses energy. Resolve the contact normal
      // in the hull's frame, with drag per second independent of frame rate.
      const along=sx*nx-cz*nz,across=cz*nx+sx*nz;
      const into=this.speed*along+this.sway*across;
      if(into<0){
        const impulse=into*Math.expm1(-58*soften*dt);
        this.speed+=impulse*along;this.sway+=impulse*across;
      }
    }
    const slide=this.fleet?.slide(this,prior,dx,dz,dt);
    if(slide){dx=slide.dx;dz=slide.dz;this.alert='fleet';}
    const room=(chart?.margin(this.x+dx,this.z+dz)??waterMargin(this.x+dx,this.z+dz)).margin;
    // A player who retakes the oars on an automatic shortcut can start
    // inside the extra manual buffer. Always allow motion away from it.
    if(room>.39||room>edge.margin){
      this.x+=dx;this.z+=dz;
      if(dx*dx+dz*dz>1e-12)this.trail(before);
    }else{
      // No feasible motion at a tight corner. Leave the rudder available
      // for a pivot and release both velocity components to allow backing.
      this.speed=0;this.sway=0;
    }
    if(this.phase==='brake'&&Math.hypot(this.speed,this.sway)<.11){
      this.speed=0;this.sway=0;
      if(chart){
        this.trail(before);
        const route=chart.course(this,this.port,this.path).reverse();
        if(this.port){
          this.course=route;
          if(distance(this,this.path.at(-1)!)>1e-6)this.path.push({x:this.x,z:this.z});
        }else this.path=route;
      }
      this.change(this.port?'voyage':'return');
    }
    return Math.max(Math.abs(power),Math.abs(rudder)*.76);
  }

  // Local westerly breeze and gusts are an artistic assumption. The
  // helmsman trims the yard to the bearing. An effective upwind speed
  // folds in the lost distance of tacking, rather than simulating sails
  // and sheets at cloth resolution.
  private trimSpeed(){
    if(!this.canvas&&!this.hoist){this.windHeel=0;return 0;}
    const relative=Math.PI*.5+.23*Math.sin(.053*this.time)-this.heading;
    const gust=.94+.06*Math.sin(this.time*.27);
    // Positive local Z is starboard. A positive roll about the bow
    // lowers that rail, so downwind heel follows the transverse wind.
    this.windHeel=.038*this.hoist*gust*Math.sin(relative);
    return (5.95+1.18*Math.cos(relative)+.64*Math.sin(relative)**2)*gust;
  }
  private point(angleGoal:number,dt:number){
    const delta=angle(angleGoal-this.heading);
    const old=this.heading;
    this.heading=angle(this.heading+clamp(delta,-1.24*dt,1.24*dt));
    this.turn=near(this.turn,angle(this.heading-old)/dt,7.3,dt);
    return Math.abs(angle(angleGoal-this.heading));
  }
  private advance(prior:number,dx:number,dz:number,goal:Vec2,dt:number){
    if(this.fleet&&!this.fleet.pass(this,prior,dx,dz,goal,dt)){
      this.heading=prior;this.speed=this.turn=0;this.alert='fleet';
      return false;
    }
    this.x+=dx;this.z+=dz;this.alert=null;
    return true;
  }
  private home(dt:number){
    const route=this.phase==='voyage'?this.course:this.path;
    const next=route[route.length-1];
    const d=distance(this,next);
    let bearing=Math.atan2(next.x-this.x,this.z-next.z);
    // Interpolate the curve tangents instead of snapping the bow to
    // each short chord, particularly visible in accelerated travel.
    if(next.arc){
      const {start,end,length}=next.arc;
      bearing=start+angle(end-start)*clamp(1-d/length,0,1);
    }
    const prior=this.heading,error=d>.03?this.point(bearing,dt):0;
    if(this.chart)this.canvas=(next.through||d>45)&&distance(this,GATE)>114&&error<.22&&this.chart.field.heightAt(this.x,this.z)<-2;
    const cruise=3.55+this.hoist*(this.trimSpeed()-3.55);
    const aim=error>.71?0:next.through?cruise:Math.min(cruise,Math.sqrt(2*1.6*d));
    this.speed=maxStep(this.speed,aim,dt*(this.speed>aim?1.75:1.28));
    const step=Math.min(this.speed*dt,d);
    const k=d<1e-8?1:step/d;
    if(!this.advance(prior,(next.x-this.x)*k,(next.z-this.z)*k,next,dt))return 0;
    if(step>=d){
      if(!next.through)this.speed=0;
      if(this.phase==='voyage')this.path.push({x:next.x,z:next.z});
      if(route.length>1)route.pop();
      else this.change(this.port?'anchor':'dock');
    }
    return Math.min(1,.39+this.speed*.18);
  }
  private channel(outward:boolean,dt:number){
    const dest=outward?GATE.z:BERTH.z;
    const d=Math.abs(dest-this.z);
    const want=heading+angle(Math.PI-heading)*blend(clamp((this.z-BERTH.z)/5,0,1));
    const prior=this.heading,error=this.point(want,dt);
    // Stern first on the way back, so a turn never sweeps over the jetty.
    const target=error>.15?0:Math.min(outward?2.17:1.85,Math.sqrt(2*1.12*d));
    this.speed=maxStep(this.speed,outward?target:-target,1.23*dt);
    const step=Math.min(Math.abs(this.speed)*dt,d);
    if(!this.advance(prior,0,outward?step:-step,outward?GATE:BERTH,dt))return 0;
    if(step>=d){
      this.z=dest;this.speed=0;this.turn=0;this.sway=0;
      this.heading=outward?Math.PI:heading;
      this.change(outward?'free':'moored');
      if(!outward){this.dockedAt=this.time;this.excursions++;}
    }
    return .63;
  }
  private approach(outward:boolean,dt:number){
    const p=this.port!,dest=outward?p.approach:p.berth;
    const prior=this.heading,d=distance(this,dest),error=this.point(p.heading,dt);
    const aim=error>.04?0:Math.min(1.78,Math.sqrt(2*1.16*d));
    this.speed=maxStep(this.speed,outward?aim:-aim,1.27*dt);
    const step=Math.min(Math.abs(this.speed)*dt,d);
    const k=d<1e-8?1:step/d;
    if(!this.advance(prior,(dest.x-this.x)*k,(dest.z-this.z)*k,dest,dt))return 0;
    if(step>=d){
      this.heading=p.heading;this.turn=this.speed=this.sway=0;
      if(outward){
        // Once back in the marked channel only the preflighted trip
        // home matters. Previous visits must not grow the HUD forever.
        this.path=this.chart!.course(this,null,this.path).reverse();
        this.port=null;this.change('free');
      }else{
        this.crossingSeconds=legSeconds+distance(p.site,p.gate)/2.24;
        this.change('quay');
      }
    }
    return .57;
  }
  tick(input:PilotInput,delta:number){
    if(!this.active||!Number.isFinite(delta)||delta<=0)return;
    // The game already caps real time. Keep motion stable when frames are
    // expensive and in debug builds that allow half-second deltas.
    const frame=Math.min(.5,delta);
    // Optional travel compression affects the clock, never the spatial
    // step. Helm input or shallow water restores normal steering time.
    const fast=this.canvas&&(this.auto||input.run&&input.move.y>=0&&Math.abs(input.move.x)<.08)&&
      this.chart!.field.heightAt(this.x,this.z)<-3.1;
    const goal=1+(fast?3*blend(this.hoist):0);
    this.pace=this.auto?maxStep(this.pace,goal,frame*3.8):goal;
    const steps=Math.ceil(frame*this.pace*120),dt=frame*this.pace/steps;
    for(let i=0;i<steps;i++){
      if(!this.active)break;
      this.elapsed+=dt;this.time+=dt;
      this.hoist=maxStep(this.hoist,this.canvas?1:0,(this.canvas?.53:.81)*dt);
      const x=this.x,z=this.z;
      let desired=0;
      switch(this.phase){
        case 'board': if(this.elapsed>=this.crossingSeconds)this.change('launch');break;
        case 'launch': desired=this.channel(true,dt);break;
        case 'free':case 'brake':desired=this.manual(input,dt);break;
        case 'return':case 'voyage':desired=this.home(dt);break;
        case 'anchor':desired=this.approach(false,dt);break;
        case 'quay':if(this.elapsed>=this.crossingSeconds){this.landings++;this.change('ashore');}break;
        case 'reboard':if(this.elapsed>=this.crossingSeconds)this.change('depart');break;
        case 'depart':desired=this.approach(true,dt);break;
        case 'dock': desired=this.channel(false,dt);break;
        case 'land': if(this.elapsed>=this.crossingSeconds)this.change('tied');break;
      }
      this.distance+=Math.hypot(this.x-x,this.z-z);
      this.effort=near(this.effort,desired,4.4,dt);
      const cadence=.37+.28*this.effort+.05*Math.abs(this.speed);
      this.stroke=(this.stroke+cadence*tau*dt)%tau;
    }
  }
}
