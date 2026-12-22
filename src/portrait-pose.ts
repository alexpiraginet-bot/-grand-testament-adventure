import type {Bone} from 'three/webgpu';

// Joint order is defined in tools/atelier/bind.py. The offline GLB exporter
// and interactive actors share this exact animation solver.
export interface BodyRig {
  height:number;
  male:boolean;
  armEase?:number;
  joints:{name:string;parent:number;pivot:number[]}[];
}
export interface BodyPose {
  stride:number; move:number; time:number; look:number;
  greeting:number; serve:number; work:number; carry:number;
  talk:number;
}
const clamp=(n:number)=>Math.max(-1,Math.min(1,n));
const smooth=(p:number)=>p*p*(3-2*p);
const TAU=Math.PI*2;

/** Contact-preserving leg in the sagittal plane, in units of body height.
 * The free foot eases forwards, passing its support with the toe raised. */
export function solveStep(phase:number,weight:number,sink:number){
  // A retreat can span more than one full stride on a shorter rig.
  const cycle=phase/TAU,u=cycle-Math.floor(cycle);
  const swing=u>.5;
  const t=swing?(u-.5)*2:u*2;
  const rise=swing?Math.sin(t*Math.PI):0;
  const roll=weight*(swing?.33*Math.sin(t*TAU)*rise:.215*Math.max(0,(t-.7)/.3)**2);
  const offset=weight*.149*(swing?(2*smooth(t)-1):1-2*t);
  const y=.471-sink-weight*.047*rise*rise-Math.max(0,roll)*.061;
  const z=offset-.002;
  const d=Math.sqrt(y*y+z*z);
  const l1=.23608,l2=.23514;
  const upper=Math.atan2(z,y)+Math.acos(clamp((l1*l1+d*d-l2*l2)/(2*l1*d)));
  const bend=Math.acos(clamp((d*d-l1*l1-l2*l2)/(2*l1*l2)));
  const thigh=Math.atan2(.006,.236)-upper;
  const knee=bend-Math.atan2(.006,.236)-Math.atan2(.008,.235);
  return {thigh,knee,ankle:roll-thigh-knee,toe:-Math.max(0,roll)*.8,offset};
}

export function poseBody(bones:Bone[],rig:BodyRig,p:BodyPose){
  const {height:h,male}=rig;
  const {stride,move,time,look,greeting,carry,serve,work,talk}=p;
  const sway=Math.sin(stride)*move,fwd=Math.cos(stride)*move;
  const reach=serve+work,handling=carry+reach;
  const wave=Math.sin(time*2*Math.PI/3.8),busy=.5-.5*Math.cos(time*2*Math.PI/2.8);
  const sink=move*(.005+.0215*Math.cos(stride)**2);
  const b=bones;
  b[0].position.set(.012*h*sway,(.525-sink+.00094*move)*h,0);
  b[0].rotation.set(0,-.067*fwd,-.019*sway);
  b[1].rotation.set(.017+.024*move+reach*(.024+.09*busy),.066*fwd+.11*look,.018*sway);
  b[2].rotation.set(-.008+.009*wave+.045*reach,.08*fwd+.12*look,.01*sway);
  b[3].rotation.set(-.006+.004*wave,.039*fwd+.11*look,-.017*sway);
  b[4].rotation.set(-.014-move*.018+.062*reach,.18*look-.047*fwd,.013*Math.sin(time*1.38));
  b[5].rotation.set(.005+.014*Math.sin(time*2.3)+.04*reach+.048*talk*Math.sin(time*4.2),
    .48*look-.067*fwd+.051*Math.sin(time*1.57),-.025*Math.cos(time*1.36));
  b[6].rotation.x=talk*(.014+.018*(1+Math.sin(time*16.1)*Math.sin(time*5.71)));
  for(const side of [1,-1]){
    const j=side>0?7:19;
    const phase=stride+(side<0?Math.PI:0);
    const step=solveStep(phase,move,sink);
    b[j].rotation.set(step.thigh,0,-.016*side*move);
    b[j+1].rotation.x=step.knee;
    b[j+2].rotation.x=step.ankle;
    b[j+3].rotation.x=step.toe;
    const hello=side<0?greeting:0;
    const turn=side*fwd;
    const sweep=side*work*Math.sin(time*TAU/2.8);
    const natural=1-Math.min(1,handling+hello);
    // The photographed A-pose is the bind pose. Rotate in Z before
    // applying the fore-aft swing so the elbow tracks past the hip.
    b[j+4].rotation.set(-.07*reach-.071*hello,side*(.048*handling+.027*wave),side*.052*hello);
    b[j+5].rotation.set(.075+.245*turn*natural-.32*carry-(.36+.07*busy)*reach-.135*sweep-.82*hello,
      -side*(.012+.103*handling+.11*hello),
      side*((-(rig.armEase??(male?.23:.166)))+.014*wave+.4*hello+.045*handling),'XYZ');
    b[j+6].rotation.set(-.227-.1*move*(1-turn)-.71*carry-reach*(.44+.29*busy)+.14*sweep-hello*(1.43+.064*Math.sin(time*5.2)),
      -side*(.055+.217*handling+.23*hello),
      side*((male?-.126:-.086)-.14*handling+.177*hello*Math.sin(time*6.7)),'XYZ');
    b[j+7].rotation.set(.05+.069*reach,side*(.06+.16*reach),side*(.039+.165*hello*Math.cos(time*8.1)));
    b[j+8].rotation.set(-.022,.032,-side*(.113+.137*handling-.14*hello));
    b[j+9].rotation.set(-.065,.05,-side*.04);
    // Front and back of a long tunic lift with the leading and trailing leg
    // and settle out of phase. Counteract the parent's rotation on the inner
    // fold instead of clamping the cloth rigidly to one knee.
    const lag=Math.sin(phase-.53)*move;
    const open=male?.29:.43;
    b[j+10].rotation.x=-step.thigh*open-.036*lag-.018*move;
    b[j+11].rotation.x=-step.thigh*(open-.13)-.048*lag+.074*move;
  }
}
