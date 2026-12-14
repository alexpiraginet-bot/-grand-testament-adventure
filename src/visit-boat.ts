import type {EpisodeData,State} from './missions.ts';
import type {Pin} from './navigation.ts';
import type {Save} from './save.ts';

// Reuse the existing scenery mesh. Keep its slot out of the fixed BOATS
// array and the seven occupied fishing boats. Only a live anchor gets a pin.
export const VISIT_BOAT=25 as const;
export const VISIT_BOAT_LABEL='Barco de Zebedeu · a remo' as const;
export const VISIT_STATION={x:-.82,y:.28,z:0} as const;
export type StoryHull={x:number;z:number;yaw:number;scale?:number;id?:typeof VISIT_BOAT};

/** Only an independent visit can reuse the vacant hull. Neither the
 * episode's final shore scene nor its epilogue is such a visit. Check
 * both copies in case a different tab has already restarted the run. */
export function visitBoatReady(ep:EpisodeData,state:State,save:Save,local:Save|null,
  visiting:boolean,castAbsent:boolean,modelLoaded:boolean){
  if(!visiting||!castAbsent||!modelLoaded||!local||save.id!==local.id||
    ep.id!=='mc-pescadores'||ep.missoes.length!==3||state.phase!=='play'||state.mission!==0||
    state.followers.length||state.completedAt.length||state.line||state.filled)return false;
  const finished=(s:Save)=>{
    const p=s.episodes[ep.id];
    return s.current===null&&!!p&&p.missionsDone===ep.missoes.length&&Number.isSafeInteger(p.completions)&&p.completions>0&&
      p.firstCompletedAt!==null&&p.lastCompletedAt!==null&&Number.isFinite(p.firstCompletedAt)&&Number.isFinite(p.lastCompletedAt)&&
      s.createdAt<=p.firstCompletedAt&&p.firstCompletedAt<=p.lastCompletedAt&&p.lastCompletedAt<=s.updatedAt;
  };
  return finished(save)&&finished(local);
}

// A visit checkpoint can outlive the loan and even a campaign restart.
// Resolve only this dynamic destination against the newly validated fleet.
export function restoreVisitPin(mark:Pin|null,available:readonly Pin[]):Pin|null{
  if(mark?.label!==VISIT_BOAT_LABEL)return mark;
  return available.find(p=>p.label===VISIT_BOAT_LABEL)??null;
}

// Measured convex envelope of barco-galileia (local metres, bow +X).
// The broad bow and the pinched stern do not share a half-profile.
export const VISIT_RAIL=[
  [-4,.10],[-2.97,.78],[-1.4,1.02],[0,1.17],[1.4,1.15],[2.95,1.01],[3.77,.81],[4,.04],
] as const;
export const VISIT_OUTLINE=[...VISIT_RAIL.map(([x,z])=>({x,z})),...VISIT_RAIL.map(([x,z])=>({x,z:-z})).reverse(),{x:-4,z:.1}];
const sides=VISIT_RAIL.slice(1).map(([x,z],i)=>{
  const [u,v]=VISIT_RAIL[i],slope=(z-v)/(x-u);
  return {slope,w:z-slope*x,norm:1/Math.hypot(1,slope)};
});
export function visitInset(u:number,v:number){
  let d=4-Math.abs(u);
  for(const edge of sides)d=Math.min(d,(edge.w+edge.slope*u-Math.abs(v))*edge.norm);
  return d+.33;
}
