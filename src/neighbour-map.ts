import type {Vec2} from './missions.ts';
import type {Resident,StreetCrowd} from './residents.ts';
import type {MapPin} from './cartography.ts';
import {headingTo} from './interactions.ts';

export const NEIGHBOUR='Pedir o caminho do poço';
export type NeighbourPin=MapPin&{note:string};
const distance=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);

/** The map is a snapshot of someone nearby. A mark never pins an actor in
 * place. Prefer people likely still to be there when the player arrives. */
export function neighbourPin(c:StreetCrowd|null,p:Vec2,
    free:(at:Vec2,r:Resident)=>boolean):NeighbourPin|null{
  if(!c||c.guide.actor)return null;
  const score=(r:Resident)=>distance(p,r)+(r.speed>.09?9:r.wait<1&&r.route.length>1?5:0);
  const people=c.near.filter(r=>distance(r,p)<=30&&c.canGuide(r)).sort((a,b)=>score(a)-score(b)||a.id-b.id);
  for(const r of people.slice(0,14)){
    if(!Number.isFinite(r.x+r.z+r.y))continue;
    const towards=headingTo(r,p);
    for(const radial of [1.43,1.18,1.71]){
      for(const bias of [0,.62,-.62,1.12,-1.12,1.74,-1.74,2.5,-2.5,Math.PI]){
        const a=towards+bias;
        const at={x:r.x+Math.sin(a)*radial,z:r.z-Math.cos(a)*radial};
        if(distance(p,at)<1.28||c.occupied(at.x,at.z,.365)||!free(at,r))continue;
        return {...at,label:NEIGHBOUR,note:c.label(r)+' por perto. Use Trocar ação para pedir ajuda.'};
      }
    }
  }
  return null;
}

/** Resolve the current, real addressee again at the end of the walk. */
export function faceNeighbour(c:StreetCrowd|null,p:Vec2,h:number,clear:(a:Vec2,b:Vec2)=>boolean){
  if(!c)return null;
  let best=2.41,actor:Resident|null=null;
  for(const r of c.near){
    const d=distance(p,r);
    if(d<.43||d>=best||Math.abs(r.y-h)>.46||!c.canGuide(r)||!clear(p,r))continue;
    actor=r;best=d;
  }
  return actor;
}
