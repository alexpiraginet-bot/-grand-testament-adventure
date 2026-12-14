import type RAPIER from '@dimforge/rapier3d-compat';
import {MOTION} from '../traversal.ts';
import type {Vec2} from '../missions.ts';
import {PropPool} from './props.ts';
import {FabricField} from './fabric.ts';
import {Hulls} from './hulls.ts';
import {People} from './capsules.ts';
import {WaterContact} from './water.ts';
import {Handling} from './handling.ts';
import {FootContact} from './contact.ts';
import {GroundField} from './land.ts';
import type {Pier} from '../harbor-pier.ts';
import {loadRapier} from './engine.ts';

export {placeStones} from './stones.ts';
export {register} from './placement.ts';
export const STEP=MOTION.step;
const MAX_FRAME=1/12;
const HISTORY=1200;

/** The renderer can present several (or zero) fixed ticks per frame. Only the
 * playable clock advances this world. Never catch up a hidden tab or a menu. */
export class GalileePhysics {
  readonly world:RAPIER.World;
  readonly engine:typeof RAPIER;
  readonly props:PropPool;
  readonly foot:FootContact;
  readonly hands:Handling;
  readonly people:People;
  populate?:(people:People)=>void;
  readonly hulls:Hulls;
  readonly fabric:FabricField;
  private batch=0;
  readonly water=new WaterContact();
  private land?:GroundField;
  private remainder=0;
  private ticks=0;
  private disposed=false;
  private measured=0;
  private samples=new Float32Array(HISTORY);
  static async create(mobile=false){
    return new GalileePhysics(await loadRapier(),mobile);
  }

  private constructor(engine:typeof RAPIER,mobile:boolean){
    this.engine=engine;
    this.world=new engine.World({x:0,y:-9.81,z:0});
    this.props=new PropPool(this,mobile);
    this.foot=new FootContact(this.props);
    this.hands=new Handling(this.props);
    this.people=new People(this);
    this.hulls=new Hulls(this);
    this.fabric=new FabricField(mobile);
    this.world.timestep=STEP;
    this.world.integrationParameters.maxCcdSubsteps=2;
  }

  terrain(land:ConstructorParameters<typeof GroundField>[1],piers:readonly Pier[]=[]){
    this.land=new GroundField(this,land,piers);
    this.props.onMove=p=>this.land!.track(p);
    this.hands.space={
      support:(x,z)=>land.ground(x,z),
      clip:(from,to,p)=>this.land!.clip(from,to,p),
    };
  }

  advance(seconds:number,at?:Vec2){
    this.batch=0;
    if(this.disposed||!(seconds>0)||!Number.isFinite(seconds))return 0;
    this.remainder+=Math.min(MAX_FRAME,seconds);
    const count=Math.floor((this.remainder+1e-10)/STEP);
    if(!count)return 0;
    this.remainder=Math.max(0,this.remainder-count*STEP);
    const start=performance.now();
    this.populate?.(this.people);
    if(at)this.props.focus(at,this.water.afloatAtRest);
    this.props.budget();
    this.land?.update(this.props);
    this.hulls.update(this.props);
    // Only pristine, sleeping SOLID/LOOSE props can take this path. Even
    // a single free load, hull or external test body requires the solver.
    const dormant=this.world.bodies.len()===this.people.count+this.props.current.size&&this.props.dormant;
    if(dormant){
      this.people.idle();
      this.water.step(this.props,STEP);
    }
    for(let i=0;i<count;i++){
      this.foot.step(STEP);
      this.ticks++;
      if(dormant)continue;
      this.people.step((i+1)/count);
      this.hulls.step((i+1)/count);
      this.water.step(this.props,STEP);
      this.world.step();
      this.people.stopProps(this.props);
      this.props.settleNew();
      this.props.budget();
    }
    this.props.syncFrame();
    // Time the complete batch. The browser clock is quantized, so a single
    // tiny WASM call often rounds to zero. Report cost per simulated tick.
    const cost=(performance.now()-start)/count;
    for(let i=0;i<count;i++)this.samples[(this.measured++)%HISTORY]=cost;
    this.batch=count;
    return count;
  }

  /** Draw-dependent panels see the current level of detail and boat pose.
   * Charge their entire CPU cost to the same ticks as the rigid solver. */
  finish(at:Vec2,y:number,time:number){
    const n=this.batch;
    if(!n||this.disposed)return;
    this.batch=0;
    const start=performance.now();
    this.fabric.update({x:at.x,y,z:at.z},time,n);
    const cost=(performance.now()-start)/n;
    for(let i=1;i<=n;i++)this.samples[(this.measured-i+HISTORY)%HISTORY]+=cost;
  }

  diagnostics(reset=false){
    let awake=0,sleeping=0;
    if(!this.disposed)this.world.forEachRigidBody(body=>{
      if(body.isDynamic()){if(body.isSleeping())sleeping++;else awake++;}
    });
    const s=this.samples.slice(0,Math.min(HISTORY,this.measured)).sort();
    const stepMs=s.length?s.reduce((sum,x)=>sum+x,0)/s.length:null;
    const result={ticks:this.ticks,fabric:this.fabric.diagnostics(),contact:this.foot.diagnostics(),people:this.people.diagnostics(),water:{...this.water.diagnostics(),hulls:this.hulls.count},hands:this.hands.diagnostics(),awake,sleeping,limit:this.props.limit,registered:this.props.all.size,stepMs,samples:s.length,
      medianMs:s[Math.floor(s.length/2)]??null,p95Ms:s[Math.ceil(s.length*.95)-1]??null};
    if(reset)this.measured=0;
    return result;
  }

  dispose(){
    if(this.disposed)return;
    this.disposed=true;
    this.fabric.dispose();this.world.free();
  }
}
