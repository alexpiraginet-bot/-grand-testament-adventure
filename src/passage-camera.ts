import type {Vec2} from './missions.ts';
import type {Receiver,Target} from './interactions.ts';

/** When two heads are almost aligned, the player can completely hide the
 * person being asked. Move the eye sideways without turning the input axis.
 * Distances are in the plane at the player's depth, not fixed screen pixels. */
export function passageShoulder(hero:Vec2,yaw:number,back:number,selected:Receiver,targets:readonly Target[],
  previous:number,clear:(offset:number)=>boolean,donkeys?:readonly (Vec2&{kind:string;id:string;heading:number;scale:number})[]){
  if(selected.to!=='target'||back<1.7||!Number.isFinite(back))return 0;
  const id=selected.id;
  const mount=id.startsWith('mount:ride:')||id.startsWith('animal:');
  if(!mount&&!id.startsWith('resident:')&&!id.startsWith('gift:')&&!id.startsWith('passage:'))return 0;
  const key=mount?id:'passage:'+id.slice(id.indexOf(':')+1);
  const target=targets.find(a=>a.id===key);
  if(!target?.available)return 0;
  let {x,z}=target.anchor;
  if(mount){
    // The interaction marker is on the near flank. Frame the neck itself,
    // otherwise the hero hides the head, especially in portrait view.
    const a=donkeys?.find(d=>d.kind==='donkey'&&id.endsWith(':'+d.id));
    if(!a)return 0;
    x=a.x+.42*a.scale*Math.sin(a.heading);
    z=a.z-.42*a.scale*Math.cos(a.heading);
  }
  const dx=x-hero.x,dz=z-hero.z;
  const c=Math.cos(yaw),s=Math.sin(yaw);
  const along=dx*s-dz*c,across=dx*c+dz*s;
  if(!(along>.6&&along<(mount?2.45:2)&&Math.abs(across)<.48))return 0;
  const scale=back/(back+along);
  const separation=Math.abs(across)*scale;
  if(separation>.32)return 0;
  // Prefer the side already in use when the actor is dead ahead. Ignore
  // small changes of the actor's bearing near the centre of the image.
  const sign=Math.abs(across)>.075?Math.sign(across):previous>.04?1:-1;
  const limit=Math.min(mount?1.86:1.39,.46*back);
  for(const side of [sign,-sign]){
    const desired=((mount?.51:.39)/scale-side*across)*back/along;
    for(const amount of [Math.min(limit,desired),.68*Math.min(limit,desired)]){
      const offset=side*amount;
      if(Math.abs(across+offset*along/back)*scale>separation+.063&&clear(offset))return offset;
    }
  }
  return 0;
}
