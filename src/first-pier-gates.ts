import type {MooringBoat} from './regional-boat.ts';
import type {PierBoat} from './first-pier-channel.ts';
import type {Point3} from './harbor-mesh.ts';

export type PierOpening<I extends MooringBoat=PierBoat>={id:I;a:Point3;b:Point3;down?:number};
// The index belongs to the far post. The eastern sailing boat is reached
// forward of its spring, not through the line from the stern to the pier.
export const gates=[
  {side:-1,post:7,z:355.04,rail:-.42,v:-1},
  {side: 1,post:4,z:348.52,rail: .84,v:-1},
  {side: 1,post:9,z:358.77,rail:-.42,v: 1},
] as const;
export function firstPierOpening(side:number,post:number):PierBoat|null{
  for(const i of [0,1,2] as const)if(side===gates[i].side&&post===gates[i].post)return i;
  return null;
}
