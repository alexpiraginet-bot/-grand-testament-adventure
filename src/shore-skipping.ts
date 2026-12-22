import * as THREE from 'three/webgpu';
import type {Vec2} from './missions.ts';
import type {Terrain} from './terrain.ts';
import {renderedGroundHeight} from './village-house-placement.ts';
import {createSkipPose,RELEASE_TIME,SETTLE_TIME} from './shore-skip-pose.ts';

type Hooks={
  /** Includes people, wildlife, hulls, piers and scenery, with a safety margin. */
  clear:(x:number,z:number)=>boolean;
  wave:(x:number,z:number)=>number;
  skip:(x:number,z:number,strength:number,heading:number)=>void;
  say:(note:string)=>void;
  storage?:Pick<Storage,'getItem'|'setItem'>|null;
};
type Cast={
  origin:Vec2;foot:number;heading:number;pitch:number;
  dx:number;dz:number;time:number;pose:boolean;
  speed:number;vy:number;quality:number;skips:number;
};
const BEST_KEY='grand-testament.galileia.quiques.v1';
const GRAVITY=9.81,MAX_SKIPS=5,NEAR=.90,FAR=19,WATER=4.5,RADIUS=.014;
const {clamp,smoothstep}=THREE.MathUtils;

export function pebble(){
  const shape=new THREE.IcosahedronGeometry(1,1);
  const vertices=shape.attributes.position;
  for(let i=0;i<vertices.count;i++){
    const x=vertices.getX(i),y=vertices.getY(i),z=vertices.getZ(i);
    const s=1+.067*Math.sin(3*x+2*z)+.04*Math.cos(5*z-y);
    vertices.setXYZ(i,x*.048*s,y*RADIUS*s,z*.038*s);
  }
  shape.computeVertexNormals();
  const stone=new THREE.Mesh(shape,new THREE.MeshStandardMaterial({color:0xe1cba9,roughness:.76}));
  stone.name='Galileia / Seixo do lago';
  stone.visible=false;
  return stone;
}

/** A contextual lakeside pastime. Only a free lane out over the water is
 * eligible. No target selection, character response or movement override. */
export function createShoreSkipping(scene:THREE.Scene,root:THREE.Group,terrain:Terrain,hooks:Hooks){
  const stone=pebble(),pose=createSkipPose(root);
  scene.add(stone);
  let cast:Cast|null=null,disposed=false;
  let record=0,last=0,casts=0,contacts=0;
  let storage:Hooks['storage'];
  try{
    storage=hooks.storage===undefined&&typeof window!=='undefined'?window.localStorage:hooks.storage;
    const saved=Number(storage?.getItem(BEST_KEY));
    if(Number.isInteger(saved)&&saved>=0&&saved<=MAX_SKIPS)record=saved;
  }catch{/* Private browsing can disable storage. */}

  function water(x:number,z:number){
    return terrain.inside(x,z,.1)&&terrain.heightAt(x,z)<-.035&&renderedGroundHeight(terrain,x,z)<-.025;
  }
  function clearLane(p:Vec2,foot:number,dx:number,dz:number,right:number,spacing:number){
    const ox=p.x-dz*right,oz=p.z+dx*right;
    if(!water(ox+dx*WATER,oz+dz*WATER)||!water(ox+dx*FAR,oz+dz*FAR))return false;
    // Permit a little dry shore or the edge of the launch pier under the hand.
    for(let d=NEAR;d<FAR+spacing;d+=spacing){
      const x=ox+dx*Math.min(FAR,d),z=oz+dz*Math.min(FAR,d);
      if(d<WATER?terrain.heightAt(x,z)>foot+.18:!water(x,z))return false;
      if(!hooks.clear(x,z))return false;
    }
    return true;
  }
  function canStart(p:Vec2,foot:number,yaw:number){
    if(disposed||cast||!Number.isFinite(p.x+p.z+foot+yaw)||foot<0||foot>1||!terrain.inside(p.x,p.z))return false;
    const ground=terrain.heightAt(p.x,p.z);
    if(ground>foot+.06||ground<-.01&&foot<.2)return false;
    return clearLane(p,foot,Math.sin(yaw),-Math.cos(yaw),.32,.38);
  }
  function start(p:Vec2,foot:number,yaw:number,pitch:number){
    if(!Number.isFinite(pitch)||!canStart(p,foot,yaw))return false;
    const dx=Math.sin(yaw),dz=-Math.cos(yaw);
    if(!clearLane(p,foot,dx,dz,.32,.10))return false;
    const quality=1-smoothstep(Math.abs(pitch-.14),.02,.46);
    cast={origin:{x:p.x,z:p.z},foot,heading:yaw,pitch,dx,dz,time:0,pose:true,quality,
      speed:11.5+1.45*quality,vy:clamp((.18-pitch)*1.45,-.5,.53),skips:0};
    return true;
  }
  function stop(){
    cast=null;
    stone.visible=false;
    pose.restore();
  }
  function finish(a:Cast){
    last=a.skips;
    const best=last>record;
    if(best){
      record=last;
      try{storage?.setItem(BEST_KEY,String(record));}catch{/* Keep the session record. */}
    }
    stop();
    const score=last===1?'1 quique':last+' quiques';
    const tip=a.pitch>.30?'Erga um pouco a câmera.':'Abaixe um pouco a câmera.';
    hooks.say(score+'. '+(best?'Novo recorde pessoal!':last<3?tip:'Seu recorde é '+record+'.'));
  }
  function release(a:Cast){
    // Sample the same instant of the animation even on a slow frame. The
    // right hand can differ slightly from the preview as the torso turns.
    const hand=pose.apply(RELEASE_TIME);
    const {origin:p,dx,dz,foot}=a;
    if(hand)stone.position.copy(hand);
    else stone.position.set(p.x+.58*dx-.32*dz,foot+1.06,p.z+.58*dz+.32*dx);
    const {x,y,z}=stone.position,side=(z-p.z)*dx-(x-p.x)*dz;
    if(!Number.isFinite(x+y+z)||y<foot+.72||y>foot+1.31||Math.abs(side)>.84||
      !clearLane(p,foot,dx,dz,side,.10))return false;
    stone.visible=true;
    casts++;
    return true;
  }
  function fly(a:Cast,dt:number,player:Vec2){
    const p=stone.position;
    // Integrate exact parabolic segments. Split at the water crossing and
    // carry the rest of that substep into the next, lower arc.
    while(dt>1e-8){
      const step=Math.min(1/120,dt);
      const x=p.x+a.dx*a.speed*step,z=p.z+a.dz*a.speed*step;
      const y=p.y+(a.vy-GRAVITY*step*.5)*step;
      const d=(x-a.origin.x)*a.dx+(z-a.origin.z)*a.dz;
      if(d>FAR||d<WATER&&terrain.heightAt(x,z)>y-RADIUS||d>=WATER&&!water(x,z))return stop();
      if(d>=NEAR&&(!hooks.clear(x,z)||Math.hypot(player.x-x,player.z-z)<.55))return stop();
      const level=hooks.wave(x,z)+RADIUS;
      if(!Number.isFinite(level))return stop();
      if(y>level||a.vy>0){
        p.set(x,y,z);
        a.vy-=GRAVITY*step;
        dt-=step;
        continue;
      }
      const gap=Math.max(0,p.y-hooks.wave(p.x,p.z)-RADIUS);
      const hit=step*gap/Math.max(1e-8,gap+level-y);
      p.x+=a.dx*a.speed*hit;
      p.z+=a.dz*a.speed*hit;
      p.y=hooks.wave(p.x,p.z)+RADIUS;
      if(!water(p.x,p.z)||!hooks.clear(p.x,p.z))return stop();
      dt-=hit;
      const impact=GRAVITY*hit-a.vy;
      const loss=a.skips===0?.25+.215*a.quality:.63+.14*a.quality;
      const nextVy=Math.min(1.92,impact*loss);
      const nextSpeed=a.speed*(.61+.19*a.quality);
      const sink=nextVy<.62||nextSpeed<4||a.skips>=MAX_SKIPS;
      contacts++;
      hooks.skip(p.x,p.z,sink?.25:.26+.63*a.speed/13,a.heading);
      if(sink)return finish(a);
      a.skips++;
      a.speed=nextSpeed;
      a.vy=nextVy;
    }
    stone.rotation.set(.10*Math.sin(a.time*22),a.time*42,.07);
  }
  function update(dt:number,p:Vec2,yaw:number,interrupt=false){
    pose.restore();
    const a=cast;
    if(!a)return;
    if(!Number.isFinite(dt+p.x+p.z+yaw))return stop();
    const moved=Math.hypot(p.x-a.origin.x,p.z-a.origin.z);
    const previous=a.time;
    a.time+=clamp(dt,0,.25);
    // Walking, turning or taking another action frees the arm immediately.
    // A stone that already left the hand keeps its momentum.
    if(interrupt||moved>.19||Math.cos(yaw-a.heading)<.36){
      if(previous<RELEASE_TIME||moved>25)return stop();
      a.pose=false;
    }
    if(a.time<RELEASE_TIME){
      const hand=pose.apply(a.time);
      if(hand)stone.position.copy(hand);
      stone.visible=!!hand;
      stone.rotation.set(.22,-a.heading,.08);
      return;
    }
    if(previous<RELEASE_TIME&&!release(a))return stop();
    if(a.pose&&a.time<SETTLE_TIME)pose.apply(a.time);
    fly(a,a.time-Math.max(RELEASE_TIME,previous),p);
  }
  function diagnostics(){
    const phase=!cast?'idle':cast.time<RELEASE_TIME?'windup':'flight';
    const {x,y,z}=stone.position;
    return {busy:!!cast,phase,record,last,casts,contacts,skips:cast?.skips??0,
      rig:pose.available,heading:cast?.heading??null,stone:stone.visible?{x,y,z}:null};
  }
  function dispose(){
    if(disposed)return;
    disposed=true;
    stop();
    stone.removeFromParent();
    stone.geometry.dispose();
    stone.material.dispose();
  }
  return {canStart,start,restore:pose.restore,update,diagnostics,dispose,
    get busy(){return !!cast;},
    get heading(){return cast?.pose&&cast.time<RELEASE_TIME?cast.heading:null;}};
}
