// The delivered 7/3 s walk has two strides. Changing time alone would
// either slide at game pace or force an implausible cadence at a sprint.
// Keep the mixer clock for body and sound. Fit stance travel to the speed
// measured after the avatar's collision sweep.
export const STRIDE_SECONDS=7/6;

const clamp=(x:number,min:number,max:number)=>Math.min(max,Math.max(min,x));
function smooth(lo:number,hi:number,x:number){
  const u=clamp((x-lo)/(hi-lo),0,1);
  return u*u*(3-2*u);
}

export function cadence(speed:number,grade=0,load=0){
  if(speed<=.06)return 0;
  // At 5.2 m/s each step covers 1.64 m (190 steps/min). A two-handed
  // load shortens it to 1.57 m, keeping the same physical ground speed.
  const native=speed<=1.2?.68+.42*speed/1.2:
    speed<=2.5?1.10+.58*(speed-1.2)/1.3:1.68+(.17+.084*load)*Math.min(1,(speed-2.5)/2.7);
  return Math.min(2.24,native*(1+.32*smooth(.22,.48,Math.abs(grade))));
}

export function gaitFrame(speed:number,grade=0,load=0){
  const rate=cadence(speed,grade,load);
  const stride=rate>0?speed*STRIDE_SECONDS/rate:0;
  const run=smooth(2.5,4.3,speed);
  // Shorten the stride on stairs so the trailing leg can leave a lower tread.
  const duty=clamp((.83+(.026-.012*load)*run-.215*smooth(.22,.48,Math.abs(grade)))/Math.max(.01,stride),.22,.585);
  return {duty,run,load,travel:stride*duty,strength:smooth(.04,.7,speed)};
}
export type GaitFrame=ReturnType<typeof gaitFrame>;

// In root coordinates forward is -Z. A planted point moves back at root
// speed. Heel roll and toe-off pivot the ankle *around* that support.
export function footPath(clock:number,left:boolean,g:GaitFrame,release=1){
  const cycle=(clock-.256)/STRIDE_SECONDS+(left?.5:0);
  const phase=cycle-Math.floor(cycle);
  const {travel,run,strength}=g;
  // A slowing runner must not plant the same foot again during recovery.
  // Return to the slower gait before the next strike.
  const duty=g.duty-Math.max(0,g.duty-release-.025)*(1-smooth(.44,.8,phase));
  const stance=phase<=duty;
  const t=clamp(phase/duty,0,1);
  const swing=clamp((phase-duty)/(1-duty),0,1);
  const ease=smooth(0,1,swing);
  const toeOff=.58+.251*run;
  const heel=.247-.165*run;
  const arch=Math.sin(Math.PI*swing);
  const angle=stance ? heel*(1-smooth(0,.26,t))-toeOff*smooth(.61,1,t)
      : -toeOff+(heel+toeOff)*smooth(.23,.93,swing)-(.14+.11*run)*arch;
  const pitch=angle*strength;
  const toePitch=stance?Math.max(-.085,pitch*.84)
    :pitch*(.134+.675*smooth(0,.3,swing));
  // Match ground speed on both sides of contact. Fold the trailing leg
  // quickly after toe-off and brake the heel before the next strike.
  const travelRate=travel*(1-duty)/duty;
  const fold=1-.71*smooth(0,.045,swing)*(1-smooth(.16,.39,swing));
  const stop=1-.84*smooth(.39,.75,swing)*(1-smooth(.946,1,swing));
  const turn=Math.min(.56,travelRate)*(1-run)+run*travelRate*stop*fold;
  const back=travel*(t-.43+.038*run-ease)+turn*swing*(1-swing)*(1-2*swing);
  const pivot=pitch>0?.052:-.137;
  const roll=.102*Math.sin(pitch)+pivot*(1-Math.cos(pitch));
  const recovery=.067-.02*g.load+.275*(1-smooth(.19,.5,swing))+.043*smooth(.63,.86,swing);
  const lift=strength*arch**(1.6-.18*run)*(.073+run*recovery);
  return {phase,stance,swing,pitch,toePitch,back,roll,lift};
}
