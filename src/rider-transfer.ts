import * as THREE from 'three/webgpu';
import {riderFrame,type RiderFrame,type RiderPoints} from './rider-pose.ts';
import type {MountPosition} from './mount-controller.ts';

export const RIDER_TRANSFER_SECONDS=2.16;
const {clamp,smoothstep,lerp}=THREE.MathUtils;
const v=(x=0,y=0,z=0)=>new THREE.Vector3(x,y,z);
const X=v(1),Y=v(0,1),Z=v(0,0,1);
type V=THREE.Vector3;
type Side=1|-1;

/** Resolve the street position only once, after approach alignment. Use
 * the same origin and reverse the progress if the destination is blocked. */
export function riderApproach(anchor:THREE.Object3D,position:MountPosition){
  const origin=anchor.worldToLocal(v().copy(position));
  const side:Side=origin.x>0?1:-1;
  return {origin,side,scale:anchor.getWorldScale(v()).x};
}

export function riderRopeLift(mount:number){
  return smoothstep(mount,.46,.645);
}

/** Reversible mounting curve. The animal faces -Z. Positive side uses the
 * right foot to push off and swings the left leg over the croup. */
export function riderTransfer(mount:number,side:Side,origin:V,points:RiderPoints,scale:number):RiderFrame{
  const t=clamp(mount,0,1),s=side;
  const frame=riderFrame(points,scale);
  if(t===1)return frame;
  const ease=(a:number,b:number)=>smoothstep(t,a,b);
  const arc=(a:number,b:number)=>Math.sin(Math.PI*ease(a,b));
  // Work in metres. The rider's limb lengths stay fixed as the donkey scales.
  const start=origin.clone().multiplyScalar(scale),base=points.seat.clone().multiplyScalar(scale);
  const rest=(x:number,y:number,z:number)=>v(s*z,y,-s*x).add(start);
  const at=(x:number,y:number,z:number)=>v(s*x,y,z).add(base);
  const pace=ease(.035,.367),press=ease(.22,.375),jump=ease(.36,.60),sit=ease(.63,.91);
  const yaw=s*Math.PI*.5*(1-ease(.29,.84));
  const tall=smoothstep(scale,.99,1.15);
  const uphill=Math.max(0,-start.y);
  const lean=.34*ease(.045,.305)+.47*ease(.28,.53)-.60*ease(.56,.95)-.15*tall*arc(.18,.57)-.65*uphill*arc(.235,.575);
  const roll=s*(.065*arc(.13,.35)+.14*arc(.37,.82));
  const edge=.28*scale+.217+.026*tall;
  // The animal's local plane already includes the grade at its feet.
  // Fit the residual height to the street with zero slope at that centre.
  const ground=start.y*clamp((edge+s*base.x)/Math.max(.01,Math.abs(start.x)),0,1)**2;
  const pelvis=rest(-.024,.934,-.010).lerp(at(edge,ground+.861-base.y,.015),pace);
  pelvis.y-=(.078-.29*(scale-1)-.025*tall)*press;
  // Crouch farther on a bank. One foot stays in the street while the
  // other reaches the animal, then both hands have to meet the blanket.
  pelvis.y-=(s>0?.041:.075)*arc(.055,.315);
  pelvis.y-=.47*uphill*arc(.093,.336);
  pelvis.y-=.55*Math.max(0,start.y)*arc(.048,.399);
  pelvis.lerp(at(.285*scale,.253,.005),jump);
  pelvis.x=lerp(pelvis.x,base.x,ease(.465,.81));
  pelvis.z+=.093*arc(.414,.93);
  pelvis.y-=.038*arc(.49,.86);
  pelvis.lerp(frame.pelvis.clone().multiplyScalar(scale),sit);

  // Step closer one foot at a time, then lift the heels about the toes.
  const planted=(front:boolean)=>{
    const right=front===(s>0);
    const foot=right?rest(.074,.118,.021):rest(-.109,.127,.052);
    const dest=at(edge+(front?0:.065),ground-base.y+(right?.121:.125),front?-.13:.12);
    const a=front?.025:.20,b=front?.202:.354;
    foot.lerp(dest,ease(a,b));
    foot.y+=.071*arc(a,b);
    return foot;
  };
  const lead=planted(true),trail=planted(false);
  const nearFoot=s>0?frame.rightFoot:frame.leftFoot,farFoot=s>0?frame.leftFoot:frame.rightFoot;
  const nearKnee=s>0?frame.rightKnee:frame.leftKnee,farKnee=s>0?frame.leftKnee:frame.rightKnee;
  const toe=.53*arc(.33,.66),push=.6*arc(.30,.64);
  const rise=(angle:number)=>.168*Math.sin(angle)-.109*(1-Math.cos(angle));
  lead.y+=rise(toe);
  trail.y+=rise(push);
  lead.y=Math.max(lead.y,pelvis.y-.763);
  lead.lerp(nearFoot.clone().multiplyScalar(scale),ease(.465,.835));
  lead.y+=.032*arc(.505,.854);
  nearFoot.copy(lead).divideScalar(scale);
  const frontPole=pelvis.clone().add(v(-s*.265,-.32,-.145-.52*uphill*arc(.055,.35)))
    .lerp(at(.39*scale,-.412,-.235),ease(.168,.37)).divideScalar(scale);
  nearKnee.lerpVectors(frontPole,nearKnee,ease(.39,.84));
  const farPole=pelvis.clone().add(v(-s*.26,-.32,.105)).lerp(at(.39*scale,-.392,-.12),ease(.210,.355));

  const hinge=(s>0?v(-.103,.003,.005):v(.11,-.004,-.005)).applyAxisAngle(X,-.3*lean)
    .applyAxisAngle(Z,.35*roll).applyAxisAngle(Y,yaw).add(pelvis);
  // The thigh opens first, then the bent lower leg follows over the back.
  const femur=v(.36,-.9,-.32).lerp(v(.63,-.66,.41),ease(.446,.599))
    .lerp(v(.16,-.17,.97),ease(.56,.67)).lerp(v(-.63,-.42,.635),ease(.622,.768))
    .lerp(v(-.56,-.81,-.16),ease(.702,.923)).normalize().multiplyScalar(.414);
  const shin=v(.02,-.47,.88).lerp(v(-.18,.43,.89),ease(.438,.605))
    .lerp(v(-.49,.585,.649),ease(.534,.65)).lerp(v(.12,.488,.857),ease(.606,.748))
    .lerp(v(-.045,-.887,.47),ease(.689,.925)).normalize().multiplyScalar(.420);
  femur.x*=s;shin.x*=s;
  const sweep=ease(.338,.555);
  const knee=femur.add(hinge);
  farPole.lerp(knee,sweep).divideScalar(scale);
  trail.lerp(shin.add(knee),sweep).divideScalar(scale);
  const tuck=ease(.744,.974);
  farKnee.lerpVectors(farPole,farKnee,tuck);
  farFoot.lerpVectors(trail,farFoot,tuck);
  const heel=toe+.075*ease(.56,.89),swing=push+.37*arc(.67,.90)+.075*tuck;
  frame.heelL=s>0?swing:heel;frame.heelR=s>0?heel:swing;

  // Brace with both palms. The front hand picks up the rope while the
  // other arm opens for balance and follows after the thigh clears.
  const hands=(front:boolean)=>{
    const right=front===(s>0),hand=right?frame.rightHand:frame.leftHand;
    const reach=front?ease(.055,.305):ease(.10,.34);
    const off=front?ease(.385,.55):ease(.408,.556);
    const grip=front?off:ease(.764,.971);
    const wrist=right?rest(.262,.875,-.062):rest(-.289,.879,-.052);
    // Skin offsets differ slightly at the left and right fingertips.
    const touch=front?(right?-.021:-.013):(right?-.024:-.008);
    const bias=front?.02:(right?-.004:-.015);
    const palm=at((front?.045:.085)*scale,touch*scale+bias*(scale-1),(front?-.12:.125)*scale);
    wrist.lerp(palm,reach);wrist.y+=(.10+.12*reach+.24*uphill)*arc(front?.055:.10,front?.305:.34);
    wrist.z+=(front?-.093:.135)*arc(0,.248);
    wrist.y+=.056*arc(0,.225);
    if(!front){
      wrist.x-=s*.18*arc(.062,.308);
      const release=at(-.240,.275,.20).lerp(at(-.32,.294,-.30),ease(.537,.795));
      wrist.lerp(release,off);
    }
    wrist.y+=front?.064*arc(.385,.55):.082*arc(.405,.566);
    hand.lerpVectors(wrist.divideScalar(scale),hand,grip);
    if(right){frame.gripR=grip;frame.palmR=reach*(1-off);}
    else{frame.gripL=grip;frame.palmL=reach*(1-off);}
  };
  hands(true);hands(false);
  frame.pelvis.copy(pelvis).divideScalar(scale);
  frame.lean=lean;frame.yaw=yaw;frame.roll=roll;frame.blend=ease(0,.093);
  return frame;
}
