import type RAPIER from '@dimforge/rapier3d-compat';
import {MOTION} from '../traversal.ts';
import {loadRapier} from './engine.ts';

export const STEP=MOTION.step;
const MAX_FRAME=1/12;
const HISTORY=1200;

/** The renderer can present several (or zero) fixed ticks per frame. Only the
 * playable clock advances this world. Never catch up a hidden tab or a menu. */
export class GalileePhysics {
  readonly world:RAPIER.World;
  readonly engine:typeof RAPIER;
  private remainder=0;
  private ticks=0;
  private disposed=false;
  private measured=0;
  private samples=new Float32Array(HISTORY);
  static async create(){
    return new GalileePhysics(await loadRapier());
  }

  private constructor(engine:typeof RAPIER){
    this.engine=engine;
    this.world=new engine.World({x:0,y:-9.81,z:0});
    this.world.timestep=STEP;
    this.world.integrationParameters.maxCcdSubsteps=2;
  }

  advance(seconds:number){
    if(this.disposed||!(seconds>0)||!Number.isFinite(seconds))return 0;
    this.remainder+=Math.min(MAX_FRAME,seconds);
    const count=Math.floor((this.remainder+1e-10)/STEP);
    if(!count)return 0;
    this.remainder=Math.max(0,this.remainder-count*STEP);
    const start=performance.now();
    for(let i=0;i<count;i++){
      this.world.step();
      this.ticks++;
    }
    // Time the complete batch. The browser clock is quantized, so a single
    // tiny WASM call often rounds to zero. Report cost per simulated tick.
    const cost=(performance.now()-start)/count;
    for(let i=0;i<count;i++)this.samples[(this.measured++)%HISTORY]=cost;
    return count;
  }

  diagnostics(reset=false){
    let awake=0,sleeping=0;
    if(!this.disposed)this.world.forEachRigidBody(body=>{
      if(body.isDynamic()){if(body.isSleeping())sleeping++;else awake++;}
    });
    const s=this.samples.slice(0,Math.min(HISTORY,this.measured)).sort();
    const stepMs=s.length?s.reduce((sum,x)=>sum+x,0)/s.length:null;
    const result={ticks:this.ticks,awake,sleeping,stepMs,samples:s.length,
      medianMs:s[Math.floor(s.length/2)]??null,p95Ms:s[Math.ceil(s.length*.95)-1]??null};
    if(reset)this.measured=0;
    return result;
  }

  dispose(){
    if(this.disposed)return;
    this.disposed=true;
    this.world.free();
  }
}
