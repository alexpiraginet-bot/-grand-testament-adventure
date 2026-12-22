import type {Target} from './interactions.ts';
import type {Vec2} from './missions.ts';
import type {RoofLadder} from './roof-access.ts';
import type {RoofChoice,RoofPose} from './roof-ascent.ts';
import {BODY_HEIGHT,type VillagePhysics} from './village-physics.ts';

/** The legacy house test uses the footprint. On a terrace or high in the
 * air there must be no door actions, street contacts or indoor cameras. */
export function aboveStreet(physics:Pick<VillagePhysics,'heightAt'>,p:Vec2,y:number){
  // Lake bottoms can be many metres below a swimmer or a deck. Only
  // positive-height streets count, even while jumping over open water.
  if(y<=0)return false;
  const street=physics.heightAt(p.x,p.z);
  return street>=0&&y>street+BODY_HEIGHT;
}
export function stairAction(c:RoofChoice):Target{
  const {ladder:l,up}=c,a=up?l.start:l.end;
  return {id:'roof:'+(up?'up:':'down:')+l.id,kind:'act',label:up?'Subir ao terraço':'Descer a escada',
    anchor:{x:a.x,z:a.z},height:a.y,available:true};
}
export function reverseAction(p:Vec2,y:number,up:boolean,approaching:boolean):Target{
  return {id:'roof:turn:'+(up?'down':'up'),kind:'act',
    label:approaching?'Interromper':up?'Voltar ao chão':'Voltar ao alto',
    anchor:{...p},height:y,available:true};
}
export function roofHome(ladders:readonly RoofLadder[],physics:Pick<VillagePhysics,'at'>,p:Vec2,y:number){
  const h=physics.at(p.x,p.z);
  if(!h)return;
  return ladders.find(l=>l.home===h.id&&Math.abs(y-l.end.y)<.28);
}

/** Contacts are measured by the planted foot, including during a reversal.
 * Report a single strike at the transfer of weight. Never replay old steps
 * after pausing, waiting on a landing or reversing partway through a stride. */
export class RungSound {
  private left:number|null=null;
  private right:number|null=null;
  side=0;
  update(p:RoofPose|null){
    this.side=0;
    const contact=(foot:RoofPose['footL']|undefined)=>foot?.bar&&foot.bar>.98&&foot.hold>.7?foot.y:null;
    const l=contact(p?.footL),r=contact(p?.footR);
    if(l!==null&&this.left===null)this.side=-1;
    if(r!==null&&this.right===null)this.side=1;
    this.left=l;this.right=r;
    return this.side;
  }
}

/** Preserve player look and reduced motion. When the camera is idle its
 * bearing eases to the exterior of the wall before the first loaded step. */
export function followLadder(camera:{yaw:number;pitch:number;idle:number},pose:RoofPose,dt:number){
  if(camera.idle<.56||!(dt>0))return;
  const delta=Math.atan2(pose.dx,-pose.dz)-camera.yaw;
  const turn=Math.atan2(Math.sin(delta),Math.cos(delta));
  const k=1-Math.exp(-dt*3.25);
  camera.yaw+=Math.max(-dt*2.16,Math.min(dt*2.16,turn*k));
  camera.pitch+=(.275-.157*pose.blend-camera.pitch)*k;
}
