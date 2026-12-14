import type {Vec2} from './missions.ts';

// Metres below the surface swimmer's root. The chest sits approximately
// 90 cm above that root. Allow for 45 mm swell and 28 mm stroke bob.
const WATERLINE=1.24,SWELL=.075,CLEARANCE=.95,MAX_OFFSET=6.55;
const MIN_DEPTH=3,EXPLORE=28,STEP=1/120;
const DOWN=1.68,UP=1.98,ACCEL=3.45;
// Offset is measured from the swimming root. A partial ascent stops below
// the camera's water crossing. The floor always wins in shallower water.
const TRIM_MIN=.74,TRIM_SPEED=1.26,HOVER=.085;
const clamp=(v:number,a:number,b:number)=>Math.max(a,Math.min(b,v));
const ease=(t:number)=>{t=clamp(t,0,1);return t*t*(3-2*t);};
type Floor=(x:number,z:number)=>number;
type Open=(x:number,z:number)=>boolean;
type Patch={key:number;depth:number;ahead:number};

// A 1.20 m reach and 80 cm half-span fit in a freely rotating 1.45 m
// disc. Cover all vertices of the 25 cm cells touched by a disc anywhere
// in the central cell. One extra fine ring previews the next physics step.
// A coarser outer ring covers even a 250 ms boosted swim plus cell rounding.
// The rendered 12 m terrain triangles share both grids and their diagonal.
const GRID=4;
const inner=1.45*GRID+1.5*Math.SQRT2,outer=inner+6;
const samples:{dx:number;dz:number;inside:boolean;coarse:boolean}[]=[];
for(let z=-Math.ceil(outer);z<=Math.ceil(outer);z++){
  for(let x=-Math.ceil(outer);x<=Math.ceil(outer);x++){
    const r=Math.hypot(x-.5,z-.5);
    if(r<=outer)samples.push({dx:x,dz:z,inside:r<=inner,coarse:r>inner+1.6});
  }
}

/** Fixed-size, world-aligned cache. Moving one cell generally adds a
 * single column of static height queries. Dynamic hulls never enter it. */
class LakeBed{
  private floor:Floor;
  private tags=new Float64Array(1024).fill(NaN);
  private values=new Float64Array(1024);
  private patches:(Patch|undefined)[]=new Array(64);
  constructor(floor:Floor){this.floor=floor;}
  reset(){this.tags.fill(NaN);this.patches.fill(undefined);}
  at(x:number,z:number):Patch{
    const i=Math.floor(x*GRID),j=Math.floor(z*GRID);
    const key=i*1048576+j,k=(i&7)+8*(j&7);
    const hit=this.patches[k];
    if(hit?.key===key)return hit;
    let depth=Infinity,ahead=Infinity;
    for(const s of samples){
      const u=i+s.dx,v=j+s.dz;
      if(s.coarse&&((u&1)||(v&1)))continue;
      const slot=(u&31)+32*(v&31),tag=u*1048576+v;
      if(this.tags[slot]!==tag){
        const y=this.floor(u/GRID,v/GRID);
        this.tags[slot]=tag;
        this.values[slot]=Number.isFinite(y)?-y:-Infinity;
      }
      const d=this.values[slot];
      if(s.inside&&d<depth)depth=d;
      if(d<ahead)ahead=d;
    }
    return this.patches[k]={key,depth,ahead};
  }
}

function ring(radius:number,count:number){
  return Array.from({length:count},(_,i)=>{
    const t=2*Math.PI*i/count;
    return {x:radius*Math.sin(t),z:radius*Math.cos(t)};
  });
}
const body=[...ring(.79,8),...ring(1.5,16)];
const fringe=ring(1.82,16),longStep=[...ring(2.28,16),...ring(2.78,16)];
const limit=(depth:number)=>Math.max(0,Math.min(MAX_OFFSET,depth-WATERLINE-SWELL-CLEARANCE));
const safeTrim=(ahead:number)=>Math.max(0,limit(ahead)-HOVER);
type Reason='manual'|'shallow'|'obstacle'|'time';

/** Independent vertical controller. Traversal retains all thrust, steering,
 * surface waves, collision sliding and stroke time. Subtract offset once
 * from the ordinary swimming height after each horizontal substep. */
export class FreeDive{
  private bed:LakeBed;
  private open:Open;
  private running=false;
  private reason:Reason|null=null;
  private age=0;
  private distance=0;
  private rate=0;
  private angle=0;
  private nextScan=0;
  private overhead=false;
  private peak=0;
  private dives=0;
  private held:number|null=null;
  private trimAxis=0;
  private trimLimit=0;
  private lastX=0;
  private lastZ=0;
  constructor(floor:Floor,open:Open){
    this.bed=new LakeBed(floor);this.open=open;
  }
  get active(){return this.running;}
  get rising(){return this.running&&this.reason!==null;}
  get offset(){return this.distance;}
  get manual(){return this.held!==null;}
  /** Positive descends, negative ascends, zero holds. Supplying zero
   * every frame never opts an automatic swimmer into manual control. */
  setTrim(axis:number){
    if(!this.running||this.reason)return false;
    const a=Number.isFinite(axis)?clamp(axis,-1,1):0;
    if(this.held===null){
      if(!a)return false;
      this.held=clamp(this.distance,Math.min(TRIM_MIN,this.trimLimit),this.trimLimit);
    }
    this.trimAxis=a;
    return true;
  }
  /** Brake now without requiring a vertical nudge first. */
  holdHere(){
    if(!this.running||this.reason)return false;
    this.held=clamp(this.distance,Math.min(TRIM_MIN,this.trimLimit),this.trimLimit);
    this.trimAxis=0;
    return true;
  }
  resumeBed(){
    const was=this.manual;
    this.held=null;this.trimAxis=0;
    return was;
  }
  get blend(){return ease(this.distance/.63);}
  get pitch(){return this.angle;}
  get remaining(){return this.running&&!this.rising?Math.max(0,EXPLORE-this.age):0;}

  private room(x:number,z:number,probes:Vec2[]){
    for(const a of probes)if(!this.open(x+a.x,z+a.z))return false;
    return true;
  }
  ready(p:Vec2){
    if(this.running||!Number.isFinite(p.x+p.z))return false;
    const b=this.bed.at(p.x,p.z);
    return b.depth>=MIN_DEPTH&&b.ahead>=2.86&&this.open(p.x,p.z)&&
      this.room(p.x,p.z,body)&&this.room(p.x,p.z,fringe);
  }
  start(p:Vec2){
    if(!this.ready(p))return false;
    this.running=true;this.reason=null;this.overhead=false;
    this.distance=this.age=this.rate=this.angle=this.peak=0;
    this.resumeBed();
    this.trimLimit=safeTrim(this.bed.at(p.x,p.z).ahead);
    this.lastX=p.x;this.lastZ=p.z;
    this.nextScan=.07;this.dives++;
    return true;
  }
  rise(){
    if(!this.running||this.reason)return false;
    this.resumeBed();
    this.reason='manual';return true;
  }
  /** Explicit relocation / world change. Ordinary surfacing never cuts. */
  reset(){
    this.running=this.overhead=false;this.reason=null;
    this.distance=this.age=this.rate=this.angle=this.peak=0;
    this.resumeBed();this.trimLimit=this.lastX=this.lastZ=0;
    this.bed.reset();
  }

  /** Speculative body probes can be repeated by the wall-slide solver.
   * They do not advance time, commit a direction or trigger surfacing. */
  canMove(x:number,z:number,current:Vec2){
    if(!this.running)return true;
    const dx=x-current.x,dz=z-current.z,len=Math.hypot(dx,dz);
    if(!Number.isFinite(len))return false;
    if(len===0)return true;
    const n=Math.ceil(len/.10);
    const braking=Math.max(0,this.rate)**2/(2*ACCEL);
    let cx=current.x,cz=current.z;
    for(let i=1;i<=n;i++){
      const px=i===n?x:current.x+dx*i/n,pz=i===n?z:current.z+dz*i/n;
      const bed=this.bed.at(px,pz);
      if(bed.depth<2.67||limit(bed.depth)<this.distance+braking)return false;
      // A hull can drift onto a previously clear swimmer. Always allow
      // separation from an existing overlap, never entry from open water.
      if(!this.open(cx,cz)){
        // The visible portion of the ring points towards free water.
        // If fully enclosed, leave steering to the hull contact solver.
        let escape=0;
        for(const a of body)if(this.open(cx+a.x,cz+a.z))escape+=dx*a.x+dz*a.z;
        if(escape< -1e-8)return false;
      }else{
        if(!this.open(px,pz))return false;
        for(const a of body){
          if(!this.open(px+a.x,pz+a.z)&&
            (dx*a.x+dz*a.z>1e-9||this.open(cx+a.x,cz+a.z)))return false;
        }
      }
      cx=px;cz=pz;
    }
    return true;
  }

  private scanTrim(p:Vec2,dt:number,bed:Patch){
    this.trimLimit=safeTrim(bed.ahead);
    if(this.manual&&this.trimLimit>TRIM_MIN){
      // A kick can carry the body uphill faster than the vertical servo
      // can brake. Preview another 180 ms and part of the current step in
      // the direction actually travelled, never a rejected canMove probe.
      const dx=p.x-this.lastX,dz=p.z-this.lastZ,d=Math.hypot(dx,dz);
      if(d>1e-6){
        const scale=Math.min(1.5/d,.18/dt+.6);
        const ahead=this.bed.at(p.x+dx*scale,p.z+dz*scale).ahead;
        // Limit early lift to 48 cm. This forecast never ends the dive
        // and never replaces the strict clearance and hull tests.
        this.trimLimit=Math.min(this.trimLimit,Math.max(TRIM_MIN,this.trimLimit-.48,safeTrim(ahead)));
      }
    }
    this.lastX=p.x;this.lastZ=p.z;
  }

  private trimRate(held:number,h:number,hover:number){
    const hi=this.trimLimit,lo=Math.min(TRIM_MIN,hi);
    // A shoal temporarily lifts a held depth. An explicit command starts
    // from that safe level, never from a set point buried in the slope.
    let target=clamp(held,lo,hi);
    if(this.trimAxis){
      target=clamp(target+TRIM_SPEED*this.trimAxis*h,lo,hi);
      this.held=target;
    }
    // Keep a little of the same buoyant excursion at rest. Taper near the
    // requested depth and reserve the displacement needed to brake.
    const error=target+.44*(HOVER-hover)-this.distance;
    const speed=Math.max(0,Math.sqrt(2*ACCEL*Math.abs(error))-.5*ACCEL*h);
    return clamp(Math.sign(error)*Math.min(4.6*Math.abs(error),speed),-UP,DOWN);
  }

  update(p:Vec2,dt:number){
    if(!this.running||!(dt>0)||!Number.isFinite(dt+p.x+p.z))return;
    const elapsed=Math.min(.25,dt),steps=Math.ceil(elapsed/STEP),h=elapsed/steps;
    const bed=this.bed.at(p.x,p.z);
    this.scanTrim(p,elapsed,bed);
    for(let i=0;i<steps&&this.running;i++){
      this.age+=h;
      if(!this.open(p.x,p.z))this.overhead=true;
      if(this.age>=this.nextScan){
        this.overhead=!this.open(p.x,p.z)||!this.room(p.x,p.z,body);
        if(!this.reason&&(!this.room(p.x,p.z,fringe)||
          elapsed>.07&&!this.room(p.x,p.z,longStep)))this.reason='obstacle';
        this.nextScan=this.age+.07;
      }
      if(!this.reason){
        if(this.overhead)this.reason='obstacle';
        else if(bed.ahead<2.8)this.reason='shallow';
        else if(this.age>=EXPLORE-1e-9)this.reason='time';
      }
      // A small buoyant excursion keeps the glide alive, including at rest.
      // The shallower outer ring sets the target before the body reaches it.
      const hover=HOVER+.046*Math.sin(1.37*this.age)+.022*Math.cos(.81*this.age);
      // Never complete an ascent through a drifting hull. Keep steering
      // available until there is a clear column above the swimmer again.
      const ceiling=this.overhead?Math.min(1.5,this.distance):0;
      const target=this.reason?ceiling:Math.max(0,limit(bed.ahead)-hover);
      if(this.reason&&this.manual)this.resumeBed();
      const desired=this.held===null?clamp((target-this.distance)*3.4,-UP,DOWN):this.trimRate(this.held,h,hover);
      const rate=this.rate+clamp(desired-this.rate,-ACCEL*h,ACCEL*h);
      const y=this.distance+(this.rate+rate)*.5*h;
      this.distance=clamp(y,ceiling,limit(bed.depth));
      this.rate=this.distance===y?rate:0;
      this.peak=Math.max(this.peak,this.distance);
      const pitch=this.rate>0?.74*this.rate/DOWN:.64*this.rate/UP;
      this.angle+=(pitch-this.angle)*(1-Math.exp(-7.5*h));
      if(this.reason&&!this.overhead&&this.distance<.002&&this.rate<=0){
        this.running=false;
        this.distance=this.rate=this.angle=0;
      }
    }
  }

  diagnostics(){
    const trimMax=this.running&&!this.reason?this.trimLimit:0,trimMin=Math.min(TRIM_MIN,trimMax);
    return {active:this.active,rising:this.rising,reason:this.reason,overhead:this.overhead,
      manual:this.manual,trim:this.trimAxis,trimMin,trimMax,trimTarget:clamp(this.held??trimMax,trimMin,trimMax),
      trimHold:this.held,
      offset:this.offset,blend:this.blend,pitch:this.pitch,rate:this.rate,
      remaining:this.remaining,elapsed:this.age,peak:this.peak,dives:this.dives};
  }
}
