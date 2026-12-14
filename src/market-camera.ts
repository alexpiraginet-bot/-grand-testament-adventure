import * as THREE from 'three/webgpu';
import type {Resident} from './residents.ts';
import type {Vec2} from './missions.ts';
import type {VillagePhysics} from './village-physics.ts';

export class MarketCamera {
  actor:Resident|null=null;
  private remaining=0;
  private blend=0;
  private side=1;
  private eye=new THREE.Vector3();
  private aim=new THREE.Vector3();
  private target=new THREE.Vector3();
  start(actor:Resident,trade:boolean){
    this.actor=actor;
    this.remaining=trade?2.45:4.3;
    this.side=actor.station?.kind==='potter'?-1:actor.id%2?1:-1;
  }
  update(camera:THREE.PerspectiveCamera,physics:VillagePhysics,hero:Vec2,dt:number,cancel:boolean){
    if(!this.actor||cancel){this.actor=null;this.remaining=0;this.blend=0;return 0;}
    const actor=this.actor;
    this.remaining-=dt;
    const dx=hero.x-actor.x,dz=hero.z-actor.z,length=Math.hypot(dx,dz);
    if(length<.12||length>3.5){this.actor=null;this.blend=0;return 0;}
    const vx=dx/length,vz=dz/length,tall=camera.aspect<.88;
    const pottery=actor.station?.kind==='potter'?actor.station:null;
    // The middle jar reaches 1.479 m above the stall pad. The pad is the
    // highest point of the plot and can stand .33 m above a vendor's feet.
    // Aim down slightly, on the vendor side of the tallest jar. The table's
    // movement collider alone does not include the goods displayed on it.
    const distance=Math.min(length-.23,pottery?(tall?1.15:.975):tall?1.37:1.11);
    const offset=(pottery?.324:tall?.23:.32)*this.side;
    const eyeLevel=Math.max(actor.y+actor.height*.924,pottery?pottery.y+1.846:-Infinity);
    this.target.set(actor.x,actor.y+actor.height*(pottery?(tall?.839:.871):tall?.797:.831),actor.z);
    this.eye.set(actor.x+vx*distance+vz*offset,eyeLevel,actor.z+vz*distance-vx*offset);
    if(physics.ray(this.target,this.eye,.073)<1){
      this.eye.x-=2*vz*offset;this.eye.z+=2*vx*offset;
      if(physics.ray(this.target,this.eye,.073)<1){this.actor=null;this.blend=0;return 0;}
    }
    this.blend=THREE.MathUtils.clamp(this.blend+(this.remaining>0?1:-1)*dt*2.65,0,1);
    if(this.blend<=0){this.actor=null;return 0;}
    const k=this.blend**2*(3-2*this.blend);
    camera.getWorldDirection(this.aim);
    this.aim.multiplyScalar(camera.position.distanceTo(this.target)).add(camera.position).lerp(this.target,k);
    // Arc over the player's shoulder, while preserving the user's orbit.
    const arc=Math.sin(k*Math.PI)*this.side*.87;
    camera.position.lerp(this.eye,k);
    camera.position.x+=arc*vz;camera.position.z-=arc*vx;
    const impact=physics.ray(this.target,camera.position,.069);
    if(impact<1)camera.position.lerp(this.target,1-impact+.012);
    camera.lookAt(this.aim);
    return k;
  }
}
