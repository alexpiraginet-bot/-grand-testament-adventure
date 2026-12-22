import type RAPIER from '@dimforge/rapier3d-compat';
import {Euler,Quaternion} from 'three/webgpu';
import {BOATS,hull,boatPose,type BoatPlan} from '../harbor-fleet.ts';
import {VISIT_BOAT,VISIT_RAIL} from '../visit-boat.ts';
import {regionalBoatId,regionalBoatPlan} from '../regional-boat.ts';
import type {Port} from '../lake-voyage-ports.ts';
import type {WaveSample} from '../lake-surface.ts';
import {distance2,type Kit,type Point,type PropPool} from './props.ts';
import {mask,HULL,LOOSE} from './materials.ts';

type Pose=ReturnType<typeof boatPose>;
type Source={
  time:()=>number;wave:WaveSample;ports:()=>readonly Port[];
  moved:(id:number)=>Pose|undefined;story:()=>Pose|undefined;
};
type Vessel={body:RAPIER.RigidBody;frame:number;start:Point;end:Pose;q0:Quaternion;q1:Quaternion};
const roll=new Euler(),rotation=new Quaternion();
const orientation=(p:Pose)=>rotation.setFromEuler(roll.set(p.roll,p.yaw,p.pitch,'YXZ'));

/** A low convex bottom and separate gunwales leave the hold open. Sample
 * the fleet's actual loft lines (or the measured Zebedee model). A flat
 * box would push things away from empty water beside the bow. */
function build(kit:Kit,id:number,scale:number,pose:Pose){
  const {engine:R,world}=kit;
  const body=world.createRigidBody(R.RigidBodyDesc.kinematicPositionBased()
    .setTranslation(pose.x,pose.y,pose.z).setRotation(orientation(pose)));
  const solid=(points:number[])=>{
    const c=R.ColliderDesc.convexHull(new Float32Array(points.map(v=>v*scale)));
    if(c)world.createCollider(c.setCollisionGroups(mask(HULL,LOOSE)).setFriction(.62)
      .setRestitution(.32).setRestitutionCombineRule(R.CoefficientCombineRule.Max),body);
  };
  const story=id===VISIT_BOAT;
  const total=story?VISIT_RAIL.length-1:10;
  const base:number[]=[];
  for(const side of [-1,1]){
    let last:number[]=[];
    for(let i=0;i<=total;i++){
      const t=i*2/total-1;
      const [x,y,z]=story?[VISIT_RAIL[i][0],.71,side*VISIT_RAIL[i][1]]:hull(t,1,side);
      const deck=story?.275:.17;
      const mid=story?[x*.96,-.06,z*.76]:hull(t,.31,side);
      const keel=story?[x*.88,-.36,z*.24]:hull(t,0,side);
      base.push(...keel,...mid,x*.967,deck,z*.88);
      const section=[x*.967,deck-.08,z*.88,x,y,z,x,y,z*.904,x*.967,deck-.08,z*.79];
      if(i)solid(last.concat(section));
      last=section;
    }
  }
  solid(base);
  return body;
}

/** Boat navigation stays authoritative. Interpolate the kinematic surfaces
 * across every 120 Hz tick, only in range of actual loose cargo. */
export class Hulls {
  source?:Source;
  private kit:Kit;
  private frame=0;
  private boats=new Map<number,Vessel>();
  private loads:Point[]=[];
  constructor(kit:Kit){this.kit=kit;}
  get count(){return this.boats.size;}
  private close(p:{x:number;z:number},r=8){
    for(const a of this.loads)if(distance2(p,a)<r*r)return true;
    return false;
  }
  private add(id:number,scale:number,pose:Pose){
    if(!this.close(pose))return;
    let ship=this.boats.get(id);
    if(!ship){
      const body=build(this.kit,id,scale,pose);
      ship={body,frame:this.frame,start:pose,end:pose,q0:new Quaternion(),q1:new Quaternion()};
      this.boats.set(id,ship);
    }
    const {body}=ship;
    ship.frame=this.frame;ship.start=body.translation();ship.end=pose;
    ship.q0.copy(body.rotation());ship.q1.copy(orientation(pose));
  }
  update(pool:PropPool){
    const s=this.source;
    if(!s)return;
    this.loads.length=0;this.frame++;
    for(const p of pool.current.values())if(!p.carried&&(p.changed||!p.settled)&&p.position.y<4)this.loads.push(p.position);
    if(this.loads.length){
      const visit=(id:number,plan:BoatPlan)=>{
        const at=s.moved(id);
        if(at)this.add(id,plan.scale,at);
        else if(this.close(plan,8+(plan.drift??0)))this.add(id,plan.scale,boatPose(plan,s.time(),id,s.wave));
      };
      for(let id=0;id<BOATS.length;id++)visit(id,BOATS[id]);
      for(const port of s.ports())visit(regionalBoatId(port),regionalBoatPlan(port));
      const story=s.story();
      if(story)this.add(VISIT_BOAT,1,story);
    }
    for(const [id,item] of this.boats)if(item.frame!==this.frame){
      this.kit.world.removeRigidBody(item.body);this.boats.delete(id);
    }
  }
  step(k:number){
    for(const {body,start:a,end:b,q0,q1} of this.boats.values()){
      body.setNextKinematicTranslation({x:a.x+k*(b.x-a.x),y:a.y+k*(b.y-a.y),z:a.z+k*(b.z-a.z)});
      body.setNextKinematicRotation(rotation.slerpQuaternions(q0,q1,k));
    }
  }
}
