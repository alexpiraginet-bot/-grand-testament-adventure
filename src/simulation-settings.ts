/** Street activity only controls the set of running walkers. It does not
 * reseed the plan, adjust the skin LOD or alter the physical size of bodies. */
export const ACTIVITY={
  light:{label:'Moderada',range:38,limit:40},
  high:{label:'Alta',range:70,limit:100},
  ultra:{label:'Intensa',range:90,limit:156},
  max:{label:'Máxima',range:118,limit:240},
} as const;
export type Density='auto'|keyof typeof ACTIVITY;
export const MAX_WALKERS=ACTIVITY.max.limit;
export const activityKeys=Object.keys(ACTIVITY) as (keyof typeof ACTIVITY)[];
export function parseDensity(value:unknown):Density{
  return typeof value==='string'&&Object.hasOwn(ACTIVITY,value)?value as Density:'auto';
}
export function activityProfile(density:Density,desktop:boolean,graphics:string):Density{
  if(!desktop)return 'auto';
  if(density!=='auto')return density;
  return graphics==='ultra'?'max':'auto';
}
