import type RAPIER from '@dimforge/rapier3d-compat';
import type {Vec2} from '../missions.ts';
import type {FaunaAgent} from '../fauna-simulation.ts';
import {animalTop} from '../animal-space.ts';
import {LOOSE,PERSON,mask} from './materials.ts';
import {distance2,type Kit,type Point,type PropPool} from './props.ts';

type Actor={body:RAPIER.RigidBody;from:Point;to:Point;frame:number};
type Contact={id:string;prop:string};
const range=16;

/** Props see the kinematic characters. No collision impulse is written
 * back to a person or animal. Navigation remains the sole owner of feet. */
export class People {
  private kit:Kit;
  private center:Vec2={x:0,z:0};
  private actors=new Map<string,Actor>();
  private ids=new Map<number,string>();
  private frame=0;
  private last?:Contact;
  private stops=0;
  private moving:Actor[]=[];
  constructor(kit:Kit){this.kit=kit;}
  get count(){return this.actors.size;}
  // These capsules are position driven. When all nearby objects are
  // untouched and asleep, contacts are masked out, but feet still move.
  idle(){
    for(const {body,to} of this.moving){
      body.setTranslation(to,false);
      body.setNextKinematicTranslation(to);
    }
  }
  begin(center:Vec2){this.center=center;this.frame++;this.moving.length=0;}
  add(id:string,at:Vec2,ground:number,radius=.32,height=1.73){
    if(!(radius>0)||!(height>0)||distance2(this.center,at)>range**2||!Number.isFinite(at.x+ground+at.z))return;
    const {engine:R,world}=this.kit;
    const y=ground+height*.5;
    let actor=this.actors.get(id);
    if(!actor){
      const origin={x:at.x,y,z:at.z};
      const body=world.createRigidBody(R.RigidBodyDesc.kinematicPositionBased().setTranslation(at.x,y,at.z));
      const collider=world.createCollider(R.ColliderDesc.capsule(Math.max(0,height*.5-radius),radius)
        .setCollisionGroups(mask(PERSON,LOOSE)).setFriction(.08).setRestitution(0)
        .setRestitutionCombineRule(R.CoefficientCombineRule.Min),body);
      this.ids.set(collider.handle,id);
      actor={body,from:origin,to:origin,frame:this.frame};this.actors.set(id,actor);
    }else{
      actor.frame=this.frame;
      const start=actor.to;
      const d=distance2(start,at)+(start.y-y)**2;
      if(d<1e-9)return;
      const goal=actor.from===start?{x:at.x,y,z:at.z}:actor.from;
      goal.x=at.x;goal.y=y;goal.z=at.z;
      actor.from=start;actor.to=goal;
      if(d>1.44){
        // Streamed-in actors have no trajectory through the intervening town.
        actor.body.setTranslation(goal,false);actor.body.setNextKinematicTranslation(goal);
        return;
      }
      this.moving.push(actor);
    }
  }
  animal(a:FaunaAgent){
    if(a.kind==='fish'||distance2(a,this.center)>(range+1)**2)return;
    const id='animal:'+a.id,h=animalTop(a)||a.halfHeight*2;
    if(a.kind!=='donkey'){this.add(id,a,a.y,Math.min(h*.41,a.radius),h);return;}
    // Head and haunches stay covered when turning in a narrow street.
    for(const [suffix,axis,r,size] of [['rear',-.375,.302,.882],['front',.19,.284,.89],['head',.64,.236,1]] as const){
      const d=axis*a.scale;
      this.add(id+':'+suffix,{x:a.x+d*Math.sin(a.heading),z:a.z-d*Math.cos(a.heading)},
        a.y+(suffix==='head'?.39*a.scale:0),r*a.scale,h*size-(suffix==='head'?.39*a.scale:0));
    }
  }
  end(){
    for(const [id,a] of this.actors){
      if(a.frame===this.frame)continue;
      this.ids.delete(a.body.collider(0).handle);
      this.kit.world.removeRigidBody(a.body);
      this.actors.delete(id);
    }
  }
  step(amount:number){
    for(const {body,from:a,to:b} of this.moving)body.setNextKinematicTranslation({
      x:a.x+(b.x-a.x)*amount,y:a.y+(b.y-a.y)*amount,z:a.z+(b.z-a.z)*amount,
    });
  }
  stopProps(pool:PropPool){
    if(this.actors.size===0)return;
    for(const p of pool.current.values()){
      if(p.carried||p.settled)continue;
      const body=p.body!,shape=body.collider(0);
      let touched:string|undefined;
      const world=this.kit.world;
      world.contactPairsWith(shape,other=>{
        const id=this.ids.get(other.handle);
        if(!id)return;
        world.contactPair(shape,other,m=>{
          if(m.numSolverContacts()>0)touched=id;
        });
      });
      if(!touched)continue;
      const v=body.linvel();
      if(v.x*v.x+v.z*v.z>.001||v.y>.05){
        this.stops++;this.last={id:touched,prop:p.id};
      }
      body.setLinvel({x:0,y:Math.min(v.y,0),z:0},false);
      body.setAngvel({x:0,y:0,z:0},false);
    }
  }
  diagnostics(){return {capsules:this.actors.size,stops:this.stops,last:this.last};}
}
