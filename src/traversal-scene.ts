import {Traversal,type TravelSpace,type Drive,type Walker} from './traversal.ts';
import {ShoreAccess} from './traversal-shore.ts';
import {FreeDive} from './free-dive.ts';
import {dockProfiles} from './pier-grip.ts';
import {stoneAccess} from './traversal-stone.ts';
import {boatName} from './free-boat-play.ts';
import {SKIFF} from './harbor-fleet.ts';
import {WaterPath} from './water-path.ts';
import {aboveStreet} from './roof-visit.ts';
import {BODY_STEP,type VillagePhysics} from './village-physics.ts';
import type {Obstacle} from './world-layout.ts';
import type {AnimalSpace} from './animal-space.ts';
import type {StreetCrowd} from './residents.ts';
import {BRUSH_REPLY,BRUSH_END,type StreetBump} from './street-contact.ts';
import type {Vec2} from './missions.ts';
import type {setupHarbor} from './harbor.ts';

type ExploreOptions={
  physics:VillagePhysics;
  stones?:readonly Obstacle[];
  harbor:ReturnType<typeof setupHarbor>;
  deck:(x:number,z:number)=>number|null;
  wave:(x:number,z:number,time:number)=>number;
  crowd:()=>StreetCrowd|null;
  animals?:()=>AnimalSpace|null;
  precise?:()=>boolean;
  brush?:(p:Vec2,y:number,vx:number,vz:number)=>StreetBump|null;
  touch?:(p:Vec2,y:number,vx:number,vz:number)=>void;
  other:(x:number,z:number,withNpc?:boolean)=>boolean;
  boat:()=>{x:number;z:number;yaw:number;scale:number}|undefined;
  mayBoard?:()=>boolean;
  say:(text:string,seconds?:number)=>void;
};

/** The guided route still uses the conservative pedestrian map. Only the
 * manually controlled body has vertical motion and water access. */
export function exploration(o:ExploreOptions){
  const {physics,harbor,deck}=o,ride=harbor.ride;
  const motion=new Traversal(),path=new WaterPath();
  let time=0,yaw=0,canChat=false,motionPoint:Vec2={x:0,z:0};
  let impulse=0,swerve=0;
  let exchange:StreetBump|null=null,elapsed=0,impactYaw=0,asideDismissed=false;
  const docks=dockProfiles(physics,harbor.piers,ride.piers,ride);
  const shore=new ShoreAccess(ride.piers,ride,deck,(x,z)=>
    harbor.blocked(x,z)||ride.blocked(x,z)||physics.blocked(x,z)||o.other(x,z)||!!o.crowd()?.occupied(x,z,.31),docks);
  const submersion=new FreeDive((x,z)=>physics.ground(x,z),(x,z)=>shore.canSurface(x,z));
  motion.dive=submersion;
  const stone=stoneAccess(physics,o.stones??[],(x,z)=>
    o.other(x,z)||!!o.crowd()?.occupied(x,z,.33)||harbor.blocked(x,z)||ride.blocked(x,z)||deck(x,z)!==null);
  for(const b of harbor.walkSolids)physics.addBody(b);
  const shoreHeight=(x:number,z:number)=>Math.max(deck(x,z)??-Infinity,harbor.footing(x,z));
  const clear=(a:Vec2,b:Vec2)=>physics.clearLine(a,b);
  function beginAside(line:StreetBump){
    elapsed=0;exchange=line;asideDismissed=false;swerve=0;
  }
  const world:TravelSpace={
    support(x,z,y,standing){
      const floor=physics.supportAt(x,z,y,standing);
      return Math.max(floor,shoreHeight(x,z));
    },
    riser:(x,z,y)=>physics.riserAt(x,z,y),
    ceiling:(x,z,y)=>physics.ceilingAt(x,z,y),
    wave:(x,z)=>o.wave(x,z,time),
    ledge(p,y,angle,drive,speed){
      const wet=y<.2?shore.ledge(p,y,angle,o.mayBoard?.()??true):null;
      if(wet&&!wet.boat){
        // Hands should find the basalt cap, not the taller timber rail.
        const lip=harbor.footing(wet.edge.x,wet.edge.z);
        if(lip>wet.floor+.03)wet.top=lip;
      }
      return wet??stone.ledge(p,y,angle,drive,speed);
    },
    vault:stone.vault,
    climbEnd:g=>{
      path.clear();
      if(g.boat){
        const id=g.vessel??SKIFF;
        if((o.mayBoard?.()??true)&&ride.takeHelm(id)){
          o.say(id===SKIFF?'Você está a bordo.':'Você assumiu o leme. Use o movimento para pilotar.',2.6);
        }
      }
    },
    move(p,dx,dz,y,standing){
      // Do not steer around, collide with or greet someone walking under
      // the terrace. Re-enable their footprint on the way back to street level.
      const high=y>1.5&&aboveStreet(physics,p,y);
      const crowd=high?null:o.crowd();
      const animals=high?null:o.animals?.();
      const precise=o.precise?.();
      const speed=animals?Math.hypot(motion.vx,motion.vz):0;
      if(!precise&&standing&&!motion.swimming&&!motion.airborne)o.touch?.(p,y,motion.vx,motion.vz);
      const pass=precise?undefined:crowd?.pass(p,dx,dz);
      // A prepared approach is already swept on the animal's contour. Keep
      // all vetoes live, but avoid steering it a second time near the neck.
      const slide=precise?undefined:animals?.pass(p,pass?.x??dx,pass?.z??dz,y,standing,motion.vy,speed);
      const point=physics.moveBody(p,slide?.x??pass?.x??dx,slide?.z??pass?.z??dz,y,standing,(x,z)=>{
        if(submersion.active&&!submersion.canMove(x,z,p))return true;
        if(o.other(x,z,!high)||crowd?.blocks(x,z,p)||animals?.blocks(x,z,p,y,standing,motion.vy,speed))return true;
        if(shore.blocked(x,z,p,motion.clearingBoat))return true;
        // The outlying yards keep their own loading and collision index.
        // Their side ropes are already registered as finite volumes above.
        if(ride.quayBlocked(x,z))return true;
        return shoreHeight(x,z)>y+(standing?BODY_STEP:.001)||harbor.steep(x,z,p.x,p.z,y+BODY_STEP);
      });
      if(canChat&&!motion.airborne&&!motion.swimming){
        const hit=o.brush?.(point,y,motion.vx,motion.vz)??crowd?.brush(point,motion.vx,motion.vz,y,clear);
        if(hit){
          beginAside(hit);impactYaw=Math.atan2(motion.vx,-motion.vz);
          swerve=hit.side*hit.strength;
          impulse=(Math.cos(yaw-impactYaw)<0?1:-1)*swerve;
        }
      }
      return point;
    },
  };
  function prepare(body:Walker,t:number,cameraYaw:number,dt:number,allowChat:boolean){
    motionPoint=body.pos;time=t;yaw=cameraYaw;canChat=allowChat;impulse=0;
    if(exchange){
      elapsed+=dt;swerve=exchange.side*exchange.strength*Math.max(0,1-elapsed/.5);
      if(elapsed>BRUSH_END||!allowChat){exchange=null;swerve=0;}
    }
    const story=o.boat();
    ride.prepareFleet(t,dt,story);
    shore.update(body.pos,t,story);
    if(ride.anchored)path.moveAnchor(ride.anchorPoint);
  }
  function manual(body:Walker,dt:number,drive:Drive){
    if(Math.hypot(drive.x,drive.z)>.08||drive.jump)path.cancel();
    const direction=path.direction(body.pos);
    if(direction)drive={...drive,...direction,run:true};
    const wasWet=motion.swimming;
    motion.update(dt,body,drive,world);
    const note=path.track(body.pos,motion,deck(body.pos.x,body.pos.z)!==null,dt);
    if(note)o.say(note,2.55);
    else if(!wasWet&&motion.swimming&&drive.loaded)o.say('Carga guardada para a travessia.',2.75);
  }
  function carry(p:Vec2,ground:number){
    motion.reset(p,ground,false);
    path.clear();swerve=impulse=0;exchange=null;
  }
  function aboard(body:Walker,dt:number,jump:boolean){
    path.clear();swerve=impulse=0;exchange=null;
    motion.ride(dt,body,ride.seat.y,jump);
  }
  function dive(body:Walker,side=1){
    const pose=ride.helmPose,velocity=ride.velocity,height=ride.seat.y;
    if(!pose||!ride.dropAnchor(side))return false;
    path.beginBoat(body.pos);
    motion.jumpOverboard(body,height,(side>0?Math.PI:0)-pose.yaw,velocity);
    return true;
  }
  // Keep the physical sidestep when the player deliberately starts a conversation.
  function endAside(){asideDismissed=true;}
  function dialogue(){
    if(!exchange||asideDismissed)return null;
    return elapsed<BRUSH_REPLY?{speaker:'Você',line:exchange.line}:{speaker:exchange.speaker,line:exchange.reply};
  }
  function diagnose(){
    return {...motion.diagnostics(),back:path.diagnostics(),bump:swerve,exchange:dialogue(),
      vessel:ride.helm===null?null:boatName(ride.helm),nearby:shore.closest(motionPoint,o.mayBoard?.()??true)};
  }
  return {motion,path,world,prepare,manual,carry,aboard,dive,submersion,dialogue,beginAside,endAside,shore,diagnose,
    get responder(){return !asideDismissed&&exchange?exchange.id:null;},
    get aside(){return !asideDismissed?exchange:null;},
    get replying(){return elapsed>=BRUSH_REPLY;},
    get bump(){return swerve;},get sound(){return impulse;}};
}
