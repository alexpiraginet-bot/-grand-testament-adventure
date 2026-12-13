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

export function cadence(speed:number,grade=0){
  if(speed<=.06)return 0;
  const native=speed<=1.2?.68+.42*speed/1.2:
    speed<=2.5?1.10+.58*(speed-1.2)/1.3:1.68+.56*(speed-2.5)/2.7;
  return Math.min(2.24,native*(1+.32*smooth(.22,.48,Math.abs(grade))));
}

export function gaitFrame(speed:number,grade=0){
  const rate=cadence(speed,grade);
  const stride=rate>0?speed*STRIDE_SECONDS/rate:0;
  const run=smooth(2,4.9,speed);
  // Shorten the stride on stairs so the trailing leg can leave a lower tread.
  const duty=clamp((.83+.027*run-.215*smooth(.22,.48,Math.abs(grade)))/Math.max(.01,stride),.22,.585);
  return {duty,run,travel:stride*duty,strength:smooth(.04,.7,speed)};
}
export type GaitFrame=ReturnType<typeof gaitFrame>;

// In root coordinates forward is -Z. A planted point moves back at root
// speed. Heel roll and toe-off pivot the ankle *around* that support.
export function footPath(clock:number,left:boolean,g:GaitFrame){
  const cycle=(clock-.256)/STRIDE_SECONDS+(left?.5:0);
  const phase=cycle-Math.floor(cycle);
  const {duty,travel,run,strength}=g;
  const stance=phase<=duty;
  const t=clamp(phase/duty,0,1);
  const swing=clamp((phase-duty)/(1-duty),0,1);
  const ease=smooth(0,1,swing);
  const toeOff=.58+.088*run;
  const heel=.247-.153*run;
  const arch=Math.sin(Math.PI*swing);
  const angle=stance ? heel*(1-smooth(0,.26,t))-toeOff*smooth(.61,1,t)
      : -toeOff+(heel+toeOff)*smooth(.23,.93,swing)-(.14+.11*run)*arch;
  const pitch=angle*strength;
  const toePitch=stance?Math.max(-.085,pitch*.84)
    :pitch*(.134+.675*smooth(0,.3,swing));
  // Endpoints include braking at the end of swing and a folded recovery leg.
  const turn=Math.min(.56,travel*(1-duty)/duty);
  const back=travel*(t-.43-ease)+turn*swing*(1-swing)*(1-2*swing);
  const pivot=pitch>0?.052:-.137;
  const roll=.102*Math.sin(pitch)+pivot*(1-Math.cos(pitch));
  const lift=strength*arch**1.6*(.073+run*(.116+.124*(1-smooth(.12,.52,swing))));
  return {phase,stance,swing,pitch,toePitch,back,roll,lift};
}
