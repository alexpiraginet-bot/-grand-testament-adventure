import {VISIT_BOAT} from './visit-boat.ts';
import {CARGO_SCALE,mooring,pierPoint,PORT_SITES,type Port,type PortSite} from './lake-voyage-ports.ts';
import {BOATS,type BoatPlan} from './harbor-fleet.ts';
import type {PierBoat} from './first-pier-channel.ts';
import type {Helm} from './free-boat-water.ts';

export const REGIONAL_BOATS=[41,42,43,44] as const;
export type RegionalBoat=typeof REGIONAL_BOATS[number];
export type MooringBoat=PierBoat|RegionalBoat;
export const isRegionalBoat=(id:number):id is RegionalBoat=>(REGIONAL_BOATS as readonly number[]).includes(id);

// The cargo hulls never share numeric slots with the village fleet.
export const vesselScale=(id:number)=>id===VISIT_BOAT?1:isRegionalBoat(id)?CARGO_SCALE:BOATS[id].scale;

// No array offset relative to the *enabled* ports. A failed shore check
// at one site must never change another boat's identity, dye or berth.
const registry:Record<PortSite['id'],{id:RegionalBoat;ink:number}>={
  'port-gennesaret':{id:41,ink:0x687c51},'port-magdala':{id:42,ink:0xa5482e},
  'port-tiberias':{id:43,ink:0x853e4d},'port-bethsaida':{id:44,ink:0x436b78},
};
export const regionalBoatId=(port:Port)=>registry[port.site.id].id;
export const regionalSite=(id:RegionalBoat)=>PORT_SITES.find(p=>registry[p.id].id===id)!;
export function regionalBoatPlan(port:Port):BoatPlan&{cargo:true}{
  return {...mooring(port),sail:'reefed',ink:registry[port.site.id].ink,cargo:true};
}
export const PUSH_SECONDS=1.90;
export const REGIONAL_SECONDS=PUSH_SECONDS+10.40;
export const regionalGate=(port:Port):Helm=>({...pierPoint(port,port.length+1.5,-9.5),heading:port.heading});
export const regionalBrace=(port:Port)=>({...pierPoint(port,port.length-9+.046,-.965),y:.552,nx:-port.right.x,nz:-port.right.z});
const ease=(k:number)=>k<=0?0:k>=1?1:k*k*(3-2*k);
export const regionalPush=(seconds:number)=>ease(seconds/PUSH_SECONDS);
/** Push off broadside with the pole before pointing the bow away. The
 * tangent of the 12.32 m curve is parallel to the pier at both ends.
 * The stern's sweep stays clear of piles and the home skiff's final leg. */
export function regionalPassage(port:Port,seconds:number,bob:number):Helm{
  const r=ease((seconds-PUSH_SECONDS)/(REGIONAL_SECONDS-PUSH_SECONDS));
  const u=port.length-9+10.5*r,v=-2.58-.95*regionalPush(seconds)-5.97*ease(r);
  const heading=port.heading-Math.atan2(5.97*6*r*(1-r),10.5)-bob;
  return {...pierPoint(port,u,v),heading};
}
