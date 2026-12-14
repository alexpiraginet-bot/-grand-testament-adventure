import type {Vec2} from './missions.ts';
import type {Household} from './household.ts';
import {doorPin,fixturePin,distance,type MapPin} from './cartography.ts';
import {headingTo,reach} from './interactions.ts';

/** Choose a body heading only when the guide will stop at the street
 * entrance of the marked house. A nearby bench, ladder, interior or
 * arbitrary ground pin must keep its ordinary direction of travel. */
export function doorwayHeading(life:Household,pin:MapPin|null,end:Vec2){
  if(!pin)return null;
  const world=life.physics;
  const marked=(p:MapPin)=>pin.label===p.label&&distance(pin,p)<.01;
  for(const home of world.homesNear(end)){
    const door=doorPin(home);
    if(distance(door,end)>.01||!marked(door)&&!home.fixtures.some(f=>marked(fixturePin(home,f))))continue;
    const t=life.targets(end).find(t=>t.id==='door:'+home.id);
    if(!t)return null;
    const heading=headingTo(end,t.anchor),height=world.heightAt(end.x,end.z);
    return reach(t,{pos:end,heading,height},{clearLine:(a,b)=>world.clearLine(a,b),
      deepWater:p=>world.terrain.heightAt(p.x,p.z)<-.52}).ok?heading:null;
  }
  return null;
}

/** Blend just the body towards the handle over the last metre. Distance
 * rather than time prevents a turn in place while waiting for a neighbour.
 * This does not modify the orbit, the walking path or the movement budget. */
export function approachDoor(heading:number,walking:number,aim:number|null,before:number,after:number){
  if(aim===null||after>=1||after>=before||after<0)return walking;
  const ease=(u:number)=>u*u*(3-2*u);
  const start=before>=1?walking:heading;
  const k=1-ease(after)/ease(Math.min(1,before));
  return start+Math.atan2(Math.sin(aim-start),Math.cos(aim-start))*k;
}

/** An interior trip may stop short of a work surface (or at the back
 * of an open door). Only turn to a target that can actually be used. */
export function homeHeading(life:Household,pin:MapPin|null,end:Vec2,gate:number|null){
  if(!pin)return null;
  const front=doorwayHeading(life,pin,end);
  if(front!==null)return front;
  const world=life.physics,targets=life.targets(end);
  let target=gate!==null?targets.find(t=>t.id==='door:'+gate):undefined;
  if(!target&&gate===null){
    const h=world.at(end.x,end.z);
    const item=h?.fixtures.find(f=>{
      const mark=fixturePin(h,f);
      return mark.label===pin.label&&distance(pin,mark)<.01;
    });
    if(h&&item)target=targets.find(t=>t.id===item.kind+':'+h.id);
  }
  if(!target||distance(end,target.anchor)<.02)return null;
  const heading=headingTo(end,target.anchor);
  return reach(target,{pos:end,heading,height:world.heightAt(end.x,end.z)},
    {clearLine:(a,b)=>world.clearLine(a,b),deepWater:p=>world.terrain.heightAt(p.x,p.z)<-.52}).ok?heading:null;
}

/** Let automatic framing lead the last turn to the door or lamp.
 * Preserve the shortest orbit across ±π. A stall has no camera budget. */
export function homeView(yaw:number,walk:number,aim:number|null,remaining:number,seconds:number){
  if(aim===null||remaining>=5.8)return walk;
  if(seconds<=0)return yaw;
  const angle=(r:number)=>Math.atan2(Math.sin(r),Math.cos(r));
  const f=Math.max(0,Math.min(1,(5.8-remaining)/3.1));
  const u=f*f*(3-2*f),limit=2.55*Math.min(.1,seconds);
  const delta=angle(walk-yaw)*(1-u)+angle(aim-yaw)*u*(1-Math.exp(-5*seconds));
  return yaw+Math.max(-limit,Math.min(limit,delta));
}
