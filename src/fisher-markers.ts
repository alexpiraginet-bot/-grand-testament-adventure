import {CEDRO} from './anchor-story.ts';
import {FISHER_BOATS,type FisherBoat} from './fisher-loan.ts';
import {BASKET_OWNER,type BasketStage} from './lake-basket.ts';
import {boatName,fisherNames} from './free-boat-play.ts';
import type {MapPin} from './cartography.ts';
import type {Vec2} from './missions.ts';

export type FisherMark=MapPin&{id:FisherBoat;vessel:string;role:'ask'|'return'|'aboard'|'anil'};
type Owner={mapPoint:(id:number)=>Vec2|null};
type Ride={loan?:{id:FisherBoat|null};helm:number|null};

/** Snapshot every available stern when the chart opens. While playing,
 * sample only the requested owner, at the compass drift interval. */
export function fisherMarkers(crew:Owner,ride:Ride,basket:BasketStage,label?:string,anil=false):FisherMark[]{
  if(!ride.loan)return [];
  const loan=ride.loan.id,marks:FisherMark[]=[];
  for(const id of FISHER_BOATS){
    const tell=id===CEDRO&&anil;
    if(!tell&&loan!==null&&loan!==id||id===BASKET_OWNER&&basket!=='completed')continue;
    const name='Pescador · '+fisherNames[id];
    if(label!==undefined&&name!==label)continue;
    const p=crew.mapPoint(id);
    if(!p||!Number.isFinite(p.x+p.z))continue;
    marks.push({x:p.x,z:p.z,id,label:name,vessel:boatName(id),
      role:tell?'anil':loan===null?'ask':ride.helm===id?'aboard':'return'});
  }
  return marks;
}
