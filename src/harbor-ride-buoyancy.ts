import {CREW_KG} from './hull-response.ts';
import {BOAT_METRES,hull} from './harbor-fleet.ts';
import {BERTH,type SkiffPilot} from './harbor-ride-pilot.ts';

const g=9.81,density=1000,scale=BERTH.scale;
// The grating centre is .475 m forward in the unscaled model. The mass is
// a gameplay assumption for one clothed adult, independent of the hero rig.
export const ROWER=Object.freeze({station:.475,mass:CREW_KG});

/** Integrate horizontal cuts of the same tapered hull used by the renderer.
 * Floatation area and second moments are in m² and m⁴. A small-angle
 * model around the design waterline suffices for the lake's short waves. */
function hydrostatics(){
  const sections=Array.from({length:65},(_,i)=>{
    const t=i/32-1;
    return {t,keel:hull(t,0,1)[1],rail:hull(t,1,1)[1]};
  });
  const levels=20,dy=-Math.min(...sections.map(s=>s.keel))/levels;
  let volume=0,first=0,rollMoment=0,pitchMoment=0,area=0;
  // y=0 is the waterplane. Midpoints below it approximate displacement.
  for(let j=0;j<=levels;j++){
    const y=j===0?0:-(j-.5)*dy;
    let lastX=0,lastWidth=0;
    for(let i=0;i<sections.length;i++){
      const {t,keel,rail}=sections[i];
      const u=Math.max(0,(y-keel)/(rail-keel));
      const p=hull(t,u,1);
      const x=p[0]*scale,w=u>0?2*p[2]*scale:0;
      if(i>0){
        const dx=x-lastX;
        const slice=dx*(w+lastWidth)*.5;
        if(j===0){
          area+=slice;
          first+=dx*(w*x+lastWidth*lastX)*.5;
          pitchMoment+=dx*(w*x*x+lastWidth*lastX*lastX)*.5;
          rollMoment+=dx*(w**3+lastWidth**3)/24;
        }else volume+=slice*dy*scale;
      }
      lastX=x;lastWidth=w;
    }
  }
  const centre=first/area;
  pitchMoment-=area*centre*centre;
  const sink=ROWER.mass/(density*area);
  const trim=-ROWER.mass*(ROWER.station*scale-centre)/(density*pitchMoment);
  // Approximate pitch and roll inertia with the displacing mass distributed
  // across the vessel's length and beam. The damping represents water drag.
  const heaveRate=Math.sqrt(g*area/volume);
  const pitchRate=Math.sqrt(12*g*pitchMoment/volume)/(BOAT_METRES.length*scale);
  const rollRate=Math.sqrt(12*g*rollMoment/volume)/(BOAT_METRES.beam*scale);
  return {volume,area,centre,pitchMoment,rollMoment,sink,trim,heaveRate,pitchRate,rollRate};
}
export const SKIFF_FLOATATION=Object.freeze(hydrostatics());

function response(rate:number){
  let value=0,speed=0,last=0;
  return (target:number,dt:number,reset:boolean)=>{
    if(reset){last=value=target;speed=0;return value;}
    // Interpolate the moving equilibrium through a long frame. One
    // triangle edge under the bow should never snap the whole deck.
    const steps=Math.ceil(dt*120),h=dt/steps;
    for(let i=1;i<=steps;i++){
      const goal=last+(target-last)*i/steps;
      speed+=h*(rate*rate*(goal-value)-2*.72*rate*speed);
      value+=h*speed;
    }
    last=target;
    return value;
  };
}

/** Free motion in heave, pitch and roll. Horizontal travel remains under
 * the oars and the navigation solver. The four lake samples define the
 * equilibrium plane, shared with the moored fleet at the quay. */
export function skiffBuoyancy(){
  const b=SKIFF_FLOATATION;
  const heave=response(b.heaveRate),pitch=response(b.pitchRate),roll=response(b.rollRate);
  let previousSpeed=0,started=false;
  return (p:SkiffPilot,dt:number,y:number,tilt:number,bank:number,open:number)=>{
    const reset=!started||open===0||(p.phase==='launch'&&p.elapsed<=dt);
    started=true;
    const accel=reset||dt<=0?0:Math.max(-3,Math.min(3,(p.speed-previousSpeed)/dt));
    previousSpeed=p.speed;
    // Thrust and the transverse reaction below the mass centre create
    // trim and heel. A starboard turn initially lowers the port side.
    const drive=.24*b.volume*accel/(g*b.pitchMoment);
    const heel=-.064*b.volume*p.turn*p.speed/(g*b.rollMoment);
    const rocker=.003*Math.sin(p.stroke)*p.effort*(1-p.hoist);
    const deck=heave(y+b.centre*tilt-b.sink*p.deckLoad,dt,reset);
    const trim=pitch(tilt+b.trim*p.deckLoad+drive+rocker,dt,reset);
    const list=roll(bank+heel+p.windHeel,dt,reset);
    // Blend to the tied pose inside the channel. The same water plane
    // must meet the physical boarding plank and the eyes of the mooring.
    return {
      y:y+open*(deck-b.centre*trim-y),
      pitch:tilt+open*(trim-tilt),
      roll:bank+open*(list-bank),
    };
  };
}
