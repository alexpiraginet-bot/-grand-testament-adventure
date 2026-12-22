import type {Scene} from 'three/webgpu';
import type {Walker} from './traversal.ts';
import type {FreeDive} from './free-dive.ts';
import type {WaveSample} from './lake-surface.ts';
import type {Vec2} from './missions.ts';
import type {Target} from './interactions.ts';
import type {HouseMaps} from './facade-materials.ts';
import {stoneAnchor} from './stone-anchor.ts';
import {anchorBuoy,anchorTie} from './anchor-buoy.ts';
import {anchorLens,sternLens} from './anchor-view.ts';
import {AnchorVisit} from './anchor-visit.ts';
import {anchorOffer,useAnchor,type AnchorAt,type AnchorStage} from './anchor-story.ts';

type Floor=(x:number,z:number)=>number;
type Visit=ReturnType<typeof useAnchor>;

// Keep optional discoveries local to the lake. No objects are parented
// to a boat, shared map or player skeleton. Only their stable facts persist.
export function anchorEncounter(scene:Scene,floor:Floor,maps:HouseMaps,mobile:boolean,wave:WaveSample,canSurface:(x:number,z:number)=>boolean){
  const anchor=stoneAnchor(floor,maps,mobile),buoy=anchorBuoy(floor,maps,mobile);
  const point=anchor.point,visit=new AnchorVisit(anchorTie(floor)),lens=anchorLens(point);
  const stern=sternLens();
  scene.add(anchor.group,buoy.group);
  const near=(p:Vec2,r:number)=>(p.x-point.x)**2+(p.z-point.z)**2<=r*r;
  let reply:{speaker:string;line:string;until:number}|null=null;
  function clear(){visit.reset();stern.reset();reply=null;}
  function speak(message:NonNullable<Visit>,time:number){
    if(message.next==='accepted'||message.next==='completed')stern.begin(time);
    // Give the player the entire close-up before the subtitle comes in.
    reply={speaker:message.speaker,line:message.line,until:time+message.seconds+(visit.active?2.15:0)};
  }
  function expire(t:number,visiting:boolean){
    if(!visiting)clear();
    if(reply&&t>=reply.until)reply=null;
  }
  function onBed(pos:Vec2,y:number,dive:FreeDive):AnchorAt|null{
    if(!dive.active||dive.rising||!near(pos,4))return null;
    return {pos,rootY:y,bed:point,diving:true,offset:dive.offset,remaining:dive.remaining};
  }
  function progress(stage:AnchorStage,body:Walker,rootY:number,dive:FreeDive,h:number){
    if(!visit.active)return null;
    if(!dive.active){visit.reset();return null;}
    if(dive.rising)visit.cancel();
    const step=visit.advance(h,body);
    if(!step)return null;
    const c=onBed(body.pos,rootY,dive);
    const result=useAnchor(stage,'anchor:'+step,c,true);
    if(!result)visit.cancel();
    return result;
  }
  function offer(stage:AnchorStage,c:AnchorAt|null){
    return !visit.active&&!reply&&c?anchorOffer(stage,c):null;
  }
  function focus(id:string,stage:AnchorStage,c:AnchorAt|null){
    const request=offer(stage,c);
    if(request?.id!==id||request.step!=='look'&&request.step!=='tie')return false;
    return visit.begin(request.step);
  }
  function answer(id:string,stage:AnchorStage,pos:Vec2,owner:Target|null){
    return !reply&&owner?useAnchor(stage,id,{pos,owner}):null;
  }
  const contact={swimmer:null as Vec2|null,clear:canSurface};
  function update(t:number,h:number,viewer:Vec2,diving:boolean,stage:AnchorStage,active:boolean,swimming:boolean){
    anchor.update(t,active&&diving&&near(viewer,mobile?25:42));
    contact.swimmer=swimming?viewer:null;
    buoy.update(t,h,active&&near(viewer,mobile?46:90),stage==='marked',wave,contact);
  }
  function dispose(){anchor.dispose();buoy.dispose();}
  function prepare(on:boolean){
    anchor.group.visible=on;
    buoy.group.visible=on;
  }
  function report(){return {point,stern:stern.visible,visible:anchor.group.visible,float:{point:{...buoy.point},visible:buoy.group.visible,...buoy.contact()},
    knot:visit.knot,reply,...visit.report()};}
  return {clear,speak,expire,get reply(){return reply;},get spoken(){return visit.blend>.12?null:reply;},offer,focus,onBed,answer,visit,lens,stern,progress,update,dispose,prepare,report};
}
