import type {Vec2} from './missions.ts';
import type {Receiver,Target} from './interactions.ts';

/** When two heads are almost aligned, the player can completely hide the
 * person being asked. Move the eye sideways without turning the input axis.
 * Distances are in the plane at the player's depth, not fixed screen pixels. */
export function passageShoulder(hero:Vec2,yaw:number,back:number,selected:Receiver,targets:readonly Target[],
  previous:number,clear:(offset:number)=>boolean){
  if(selected.to!=='target'||back<1.7||!Number.isFinite(back))return 0;
  const id=selected.id;
  if(!id.startsWith('resident:')&&!id.startsWith('gift:')&&!id.startsWith('passage:'))return 0;
  const key='passage:'+id.slice(id.indexOf(':')+1);
  const person=targets.find(a=>a.id===key);
  if(!person?.available)return 0;
  const dx=person.anchor.x-hero.x,dz=person.anchor.z-hero.z;
  const c=Math.cos(yaw),s=Math.sin(yaw);
  const along=dx*s-dz*c,across=dx*c+dz*s;
  if(!(along>.6&&along<2&&Math.abs(across)<.48))return 0;
  const scale=back/(back+along);
  const separation=Math.abs(across)*scale;
  if(separation>.32)return 0;
  // Prefer the side already in use when the actor is dead ahead. Ignore
  // small changes of the actor's bearing near the centre of the image.
  const sign=Math.abs(across)>.075?Math.sign(across):previous>.04?1:-1;
  const limit=Math.min(1.39,.46*back);
  for(const side of [sign,-sign]){
    const desired=(.39/scale-side*across)*back/along;
    for(const amount of [Math.min(limit,desired),.68*Math.min(limit,desired)]){
      const offset=side*amount;
      if(Math.abs(across+offset*along/back)*scale>separation+.063&&clear(offset))return offset;
    }
  }
  return 0;
}
