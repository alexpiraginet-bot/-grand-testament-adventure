import * as THREE from 'three/webgpu';
import {fixturePoint,WORK_SECONDS} from './household.ts';
import type {Vec2} from './missions.ts';
import type {VillagePhysics} from './village-physics.ts';

// Focus height, eye height and hold time, all in metres or seconds. Set the
// oven lower than the mill so that we can see the opening under its lip.
const framing={
  mill:[.39,1.95,WORK_SECONDS.mill],oven:[.25,1.13,WORK_SECONDS.oven],
  lamp:[.68,1.47,1.42],water:[.45,1.68,1.42],grain:[.44,1.78,1.35],
} as const;
const {clamp,smoothstep}=THREE.MathUtils;
const wrap=(angle:number)=>Math.atan2(Math.sin(angle),Math.cos(angle));

/** A short insert after a successful household interaction. The regular
 * orbit, camera spring, movement axes and game time remain independent. */
export class DomesticCamera{
  private pending='';
  private current='';
  private blend=0;
  private remaining=0;
  private releasing=false;
  private origin={x:0,z:0};
  private eye=new THREE.Vector3();
  private yaw=0;
  private pitch=0;
  private transition=.42;
  private look=new THREE.Vector3();
  private head=new THREE.Vector3();

  start(id:string){
    this.pending=id;
  }

  private stop(){
    this.pending=this.current='';
    this.blend=this.remaining=0;
    this.releasing=false;
    return 0;
  }

  // Search only at the instant of interaction. Sample both shoulders because
  // the same object may be beside a wall, an open leaf or a room divider.
  private compose(camera:THREE.PerspectiveCamera,physics:VillagePhysics,hero:Vec2){
    const [key,id]=this.pending.split(':');
    const home=physics.at(hero.x,hero.z);
    const fixture=home?.fixtures.find(f=>f.kind===key);
    if(!home||home.id!==Number(id)||!fixture||fixture.kind==='mat')return false;
    const [focus,height,duration]=framing[fixture.kind];
    this.remaining=duration;
    this.releasing=false;
    if(this.current===this.pending)return true;
    const base=camera.position,ground=home.plan.y,at=fixturePoint(home,fixture);
    const dx=hero.x-at.x,dz=hero.z-at.z,d=Math.hypot(dx,dz);
    if(d<.2||d>1.55+fixture.radius)return false;
    const front=home.plan.rot+Math.atan2(-fixture.x,-fixture.z);
    const cap=new THREE.Vector3(at.x,ground+fixture.h+.11,at.z);
    const target=new THREE.Vector3(at.x,ground+focus,at.z);
    const trial=new THREE.Vector3(),aim=new THREE.Vector3(),forward=new THREE.Vector3();
    const tangent=Math.tan(camera.fov*Math.PI/360)*camera.aspect;
    const share=clamp((tangent-.18)*.45,.045,.32);
    aim.set(at.x+dx*share,ground+focus+share*.48,at.z+dz*share);
    this.head.set(hero.x,ground+1.55,hero.z);
    camera.getWorldDirection(this.look);
    let best=Infinity;
    for(const side of [1,-1])for(const angle of [48,62,35,76,25,92]){
      const a=side*angle*Math.PI/180,c=Math.cos(a)/d,s=Math.sin(a)/d;
      const x=c*dx-s*dz,z=s*dx+c*dz;
      // Never frame the tool through the actor's back. Also prefer the
      // courtyard-facing side of the oven, where the embers are visible.
      if(d*Math.abs(Math.sin(a))<.395+fixture.radius*.29)continue;
      const facing=x*Math.sin(front)+z*Math.cos(front);
      if(key==='oven'&&facing<.32)continue;
      for(const distance of [2.1,1.76,2.49,1.44]){
        trial.set(at.x+x*distance,ground+height,at.z+z*distance);
        if(physics.at(trial.x,trial.z)!==home)continue;
        const vx=trial.x-base.x,vz=trial.z-base.z;
        const t=clamp(((hero.x-base.x)*vx+(hero.z-base.z)*vz)/(vx*vx+vz*vz||1),0,1);
        if(t>.01&&Math.hypot(base.x+t*vx-hero.x,base.z+t*vz-hero.z)<.43)continue;
        if(trial.distanceToSquared(this.head)<.91**2)continue;
        forward.subVectors(aim,trial).normalize();
        const h=Math.hypot(forward.x,forward.z);
        const offset=(p:THREE.Vector3)=>{
          const u=p.x-trial.x,v=p.y-trial.y,w=p.z-trial.z;
          const depth=u*forward.x+v*forward.y+w*forward.z;
          return depth>.1?Math.abs(w*forward.x-u*forward.z)/(h*depth*tangent):Infinity;
        };
        const actor=offset(this.head),object=offset(target);
        if(actor<.44||object>.44)continue;
        const score=Math.abs(actor-.75)*.85+Math.abs(distance-2.1)*.45+
          (1-this.look.dot(forward))*.72+(1-facing)*(key==='oven'?.85:.21);
        if(score>=best||physics.cameraSolid(trial.x,trial.y,trial.z,.14)||
          physics.ray(this.head,trial,.13)<1||physics.ray(base,trial,.12)<1||
          physics.ray(trial,cap,.06)<1)continue;
        this.eye.copy(trial);best=score;
      }
    }
    if(!Number.isFinite(best))return false;
    forward.subVectors(aim,this.eye).normalize();
    this.yaw=Math.atan2(forward.x,-forward.z);
    this.pitch=Math.asin(forward.y);
    const swing=Math.abs(wrap(this.yaw-Math.atan2(this.look.x,-this.look.z)));
    this.transition=clamp(.3+swing*.18,.4,.65);
    this.origin={x:hero.x,z:hero.z};
    this.current=this.pending;
    return true;
  }

  /** Called after the ordinary orbit is restored each frame. A cut, photo
   * mode or reduced motion bypasses the insert. Input releases it quickly. */
  update(camera:THREE.PerspectiveCamera,physics:VillagePhysics,hero:Vec2,dt:number,disabled:boolean,manual:boolean){
    if(!this.pending&&!this.current)return 0;
    if(disabled)return this.stop();
    if(this.pending){
      if(manual||!this.compose(camera,physics,hero))return this.stop();
      this.pending='';
    }
    if(manual)this.releasing=true;
    if(Math.hypot(hero.x-this.origin.x,hero.z-this.origin.z)>.45||
      physics.ray(camera.position,this.eye,.1)<1)return this.stop();
    const elapsed=clamp(dt,0,.1);
    const speed=this.releasing?-6:(this.remaining>0?1:-1)/this.transition;
    this.blend=clamp(this.blend+elapsed*speed,0,1);
    this.remaining-=elapsed;
    if(this.blend<=0)return this.stop();
    const k=smoothstep(this.blend,0,1);
    camera.getWorldDirection(this.look);
    // Blend yaw on the shortest arc, separately from pitch. This keeps the
    // horizon level and avoids a whip pan when the initial boom is very short.
    const start=Math.atan2(this.look.x,-this.look.z);
    const yaw=start+k*wrap(this.yaw-start);
    const pitch=THREE.MathUtils.lerp(Math.asin(clamp(this.look.y,-1,1)),this.pitch,k);
    const cos=Math.cos(pitch);
    camera.position.lerp(this.eye,k);
    camera.lookAt(this.look.set(cos*Math.sin(yaw),Math.sin(pitch),-cos*Math.cos(yaw)).add(camera.position));
    return k;
  }
}
