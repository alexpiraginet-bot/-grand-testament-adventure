import type {BoatPlan} from './harbor-fleet.ts';

/** Crew counts people working the boat, including the rower. Pass cargo
 * and non-working passengers as deadweight. BoatPlan's drift and ink
 * describe a route and paint job, neither determines a load. */
export type HullPlan=Pick<BoatPlan,'scale'|'sail'>&{crew?:number;cargoKg?:number};
export type HullResponse=Readonly<{
  scale:number;sail:BoatPlan['sail'];crew:number;cargoKg:number;
  massKg:number;sink:number;maxPayloadKg:number;
  inertia:number;drag:number;row:number;turn:number;radius:number;damping:number;wave:number;
}>;

// Calibration from the 65-section integration in harbor-ride-buoyancy.
// Keep the reference independent of the renderer and pilot import cycle.
// The tests check this against the actual hull and the rower station.
export const CREW_KG=78;
const personKg=CREW_KG,density=1000;
const referenceScale=.93,displacementKg=density*1.6892414289565783,waterplane=7.357598314560674;
const cache=new WeakMap<HullPlan,HullResponse>();
const bound=(x:number,lo:number,hi:number)=>Math.max(lo,Math.min(x,hi));
const positive=(n=0)=>Number.isFinite(n)?Math.max(0,n):0;

/** A reduced model for the family's geometrically similar fishing boats.
 * All control factors equal one for the original skiff with just its
 * rower. The nominal mass is displacement at the model waterline, plus
 * the carried weight. These are simulation assumptions, not measurements
 * of an excavated boat. Cache only the most recent load per plan. */
export function hullResponse(plan:HullPlan,extraLoadKg=0):HullResponse{
  const scale=bound(positive(plan.scale)||referenceScale,.75,1.25);
  const sail=plan.sail;
  const length=scale/referenceScale,area=length*length;
  // The bottom of the visible decking (u=.46) is just over .107 m in
  // the base mesh. Leave .045 m for the lake crest. Reserve room for
  // the first rower but don't include their weight in the extra sink,
  // as the original buoyancy solver already lowers the deck for them.
  const kgPerMetre=density*waterplane*area;
  const capacity=(.107*scale-.045)*kgPerMetre;
  const requested=plan.crew??1;
  const crew=bound(Math.floor(Number.isFinite(requested)?requested:1),0,
    Math.min(5,Math.floor(capacity/personKg)));
  const maxPayloadKg=capacity-(crew?personKg:0);
  const helpers=Math.max(0,crew-1);
  const room=maxPayloadKg-helpers*personKg;
  const cargoKg=Math.min(positive(plan.cargoKg)+positive(extraLoadKg),room);
  const old=cache.get(plan);
  if(old&&old.scale===scale&&old.sail===sail&&old.crew===crew&&old.cargoKg===cargoKg)return old;
  const sink=(helpers*personKg+cargoKg)/kgPerMetre;
  const loading=sink/(.365*scale);
  // The same mast, yard, ropes and linen stay aboard when reefed, but
  // the exposed cloth presents considerably less resistance to the air.
  const rig=sail==='bare'?0:72*area;
  const windage=sail==='full'?.086:sail==='reefed'?.022:0;
  const massKg=displacementKg*length*area+rig+crew*personKg+cargoKg;
  const inertia=massKg/(displacementKg+personKg);
  const drag=area*(1+.72*loading+windage);
  const damping=drag/inertia;
  // Two helpers at the remaining thwarts can contribute to the pull.
  // Loading shortens the effective stroke as the pins approach the water.
  const row=crew?(1+.38*Math.min(helpers,2))*Math.sqrt(length)/(1+.36*loading+.22*windage):0;
  // Yaw inertia grows with mass * length², oar leverage with beam. The
  // turning radius multiplier applies at equal forward speed and helm.
  const radius=Math.sqrt(inertia*length)*(1+.47*windage);
  const turn=1/radius;
  // Restore with waterplane area; average short wave slopes over length.
  // Scale pitch/roll only, leaving the sampled mean lake level intact.
  const wave=bound(Math.sqrt(area/inertia)/length,.62,1.28);
  const response=Object.freeze({scale,sail,crew,cargoKg,massKg,sink,maxPayloadKg,
    inertia,drag,row,turn,radius,damping,wave});
  cache.set(plan,response);
  return response;
}

/** Force and braking inputs use the reference pilot's units. The active
 * brake is oar resistance, independent of passive hull friction. */
export function hullAcceleration(h:HullResponse,speed:number,force:number,stroke:number,pull:number,brake:number){
  return (force*stroke*h.row+pull-speed*((.277+.179*Math.abs(speed))*h.drag+brake))/h.inertia;
}

export function hullTurnRate(h:HullResponse,speed:number,rudder:number){
  return (1.17-.138*Math.min(5.8,Math.abs(speed)))*rudder*h.turn;
}
