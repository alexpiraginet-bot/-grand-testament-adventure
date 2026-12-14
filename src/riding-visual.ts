import type {Object3D} from 'three/webgpu';
import type {FaunaScene} from './fauna-renderer.ts';
import type {RidingTrip} from './riding-trip.ts';
import {createRiderPose} from './rider-pose.ts';
import {riderApproach,riderTransfer} from './rider-transfer.ts';

/** The avatar stays in the main scene. The saddle and gait own the anchor,
 * including its slope and body sway. Never copy scale into the human. */
export function ridingVisual(root:Object3D){
  const rig=createRiderPose(root);
  let landing:RidingTrip['spot']=null;
  let approach:ReturnType<typeof riderApproach>|null=null;
  let contacts=0,phase=0,trot=0,beats=0;
  const diagnostics=()=>({...rig.diagnostics(),contacts,phase,trot,beats});
  function apply(dt:number,trip:RidingTrip,scene:FaunaScene|null){
    const gear=trip.animal&&scene?.saddle(trip.animal);
    if(!gear){approach=landing=null;contacts=phase=trot=0;return}
    const {anchor,pad,gait:{state}}=gear,mount=trip.mount,spot=trip.spot;
    if(landing!==spot){
      landing=spot;approach=spot?riderApproach(anchor,spot.position):null;
    }
    contacts=state.contacts;phase=state.phase;trot=state.trot;
    if(mount<=0)return;
    const transfer=spot&&approach?riderTransfer(mount,spot.side,approach.origin,pad,approach.scale):undefined;
    rig.apply(dt,{points:pad,anchor,mount,phase,speed:state.speed,turn:state.turn,trot,transfer});
    if(dt<=0||!trip.seated||!state.strikes)return;
    for(let bit=1;bit<=8;bit*=2)if(state.strikes&bit)beats++;
    return {strikes:state.strikes,trot};
  }
  return {apply,restore:rig.restore,dispose:rig.dispose,available:rig.available,diagnostics};
}
