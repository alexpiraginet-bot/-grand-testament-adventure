import {buildingPoint} from './world-layout.ts';
import {localPoint} from './dwelling-plan.ts';
import type {VillagePhysics} from './village-physics.ts';
import type {Vec2} from './missions.ts';
import type {Target} from './interactions.ts';

export function householdTargets(physics:VillagePhysics,p:Vec2){
  const result:Target[]=[];
  for(const h of physics.homesNear(p)){
    const b=h.plan,door=physics.doors.get(h.id)!;
    const local=localPoint(b,p.x,p.z);
    if(!door.moving&&Math.abs(local.z-b.d/2)<2.2&&Math.abs(local.x-h.gate.x)<1.99){
      // Aim at the free edge of the opening, on the player's side. The leaf
      // must not block its own handle, yet the adjacent jamb still occludes it.
      const depth=h.gate.z-.15;
      const anchor=buildingPoint(b,h.gate.x+.07,depth+(local.z>=depth?.092:-.092));
      result.push({id:'door:'+h.id,kind:'act',label:door.open?'Fechar porta':'Abrir porta',anchor,
        height:Math.min(b.y,physics.heightAt(p.x,p.z)+.41),available:true});
    }
  }
  return result;
}
