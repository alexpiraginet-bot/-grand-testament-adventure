import type {Vec2} from './missions.ts';
import {PARAPET,type RoofLadder,type RoofPoint} from './roof-access.ts';
import {MOTION,type Drive,type Traversal} from './traversal.ts';

// The two measured open corridors. Distances are along the ladder axis
// from its landing to the first point of support on the opposite curb.
// A raised stone elsewhere on a roof must never trigger a jump.
const pairs=[
  {a:337,b:338,span:18.58,rise:.189,lipA:7.96,lipB:6.83},
  {a:396,b:397,span:18.85,rise:.346,lipA:7.93,lipB:6.46},
];
type Lane={from:RoofLadder;to:RoofLadder;lip:number};
type Route=Lane&{
  x:number;z:number;dx:number;dz:number;curb:number;
  phase:'run'|'cross'|'stop';onCurb:number|null;elapsed:number;takeoff:number;previous:number;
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
  private lanes:Lane[]=[];
  private clear?:Clear;
  private route:Route|null=null;
  private result:Result='idle';
  private jumps=0;
  private crossings=0;

  constructor(ladders:readonly RoofLadder[],clear?:Clear){
    this.clear=clear;
    for(const pair of pairs){
      const a=ladders.find(l=>l.home===pair.a),b=ladders.find(l=>l.home===pair.b);
      if(!a||!b)continue;
      const x=b.end.x-a.end.x,z=b.end.z-a.end.z,d=Math.hypot(x,z);
      if(!Number.isFinite(d+a.end.y+b.end.y+a.dx+a.dz+b.dx+b.dz)||
        Math.abs(d-pair.span)>.08||Math.abs(b.end.y-a.end.y-pair.rise)>.055||
        (x*a.dx+z*a.dz)/d<.998||(x*b.dx+z*b.dz)/d>-.998)continue;
      this.lanes.push({from:a,to:b,lip:pair.lipA},{from:b,to:a,lip:pair.lipB});
    }
  }
  get active(){return this.route!==null;}

  // Probe the swept lane at body height, never the houses on the floor
  // underneath. The last probe includes braking after a long render frame.
  private open(r:Route,d:number){
    if(!this.clear)return true;
    const lift=r.curb+ON_STONE,end=lift+6.65;
    const n=Math.max(1,Math.ceil((end-d)/.25));
    const floor=r.from.end.y,top=floor+PARAPET;
    for(let i=0;i<=n;i++){
      const k=d+(end-d)*i/n,t=Math.max(0,(k-lift)/MOTION.runSpeed);
      const y=k<r.curb?floor:t<.45?top+MOTION.launch*t-.5*MOTION.gravity*t*t:
        Math.max(r.to.end.y,top+MOTION.launch*t-.5*MOTION.gravity*t*t);
      if(!this.clear({x:r.x+k*r.dx,z:r.z+k*r.dz,y}))return false;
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
    if(r.phase==='run'&&!this.open(r,start))return abort('blocked');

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
        if(d-r.onCurb>=ON_STONE){
          if(!this.open(r,d))return abort('blocked');
          r.phase='cross';r.takeoff=d;
          jump=true;
          break;
        }
      }
      const h=Math.min(left,MOTION.step);
      manual(h,drive);left-=h;
      r.previous=along(r,p);
      if(m.leap||m.landed)return this.finish('lost');
      if(r.previous-d<=1e-9&&h>.0001)return abort('blocked');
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
