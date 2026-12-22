import {MathUtils,Vector3} from 'three/webgpu';

/** All lengths in metres, positive rotation about Y. The turning stone
 * carries a socket. The wooden lever pivots inside it, at a fixed length. */
export const MILL_PIN={radius:.214,base:.445,tip:1.055,gripRadius:.019} as const;
/** Stand close and take a lower grip, or hold near the upper stop when
 * working at arm's length. The palm never slides during a turn. */
export const gripHeight=(distance:number)=>.704+.258*MathUtils.clamp((distance-.67)/.535,0,1);
export type MillLever={house:number;axis:Vector3};
type Mill={x:number;y:number;z:number};

/** First take hold, turn once and let go. The same normalised clock drives
 * both layers. Loading a saved job or pausing changes neither phase. */
export const millAngle=(rest:number,progress:number)=>
  rest+2*Math.PI*MathUtils.smoothstep(progress,.175,.825);

export function millJoint(m:Mill,angle:number,out:Vector3){
  return out.set(m.x+MILL_PIN.radius*Math.cos(angle),m.y+MILL_PIN.base,m.z-MILL_PIN.radius*Math.sin(angle));
}

/** Idle levers tilt slightly into the courtyard, inside the stone's footprint. */
export function restingLever(rot:number,out:Vector3){
  return out.set(.17*Math.sin(rot),Math.sqrt(1-.17**2),.17*Math.cos(rot));
}
