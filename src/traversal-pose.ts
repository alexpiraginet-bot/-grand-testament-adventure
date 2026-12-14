import * as THREE from 'three/webgpu';
import type {RoofPose} from './roof-ascent.ts';
import {createRoofPose,roofInfluence} from './roof-pose.ts';
import type {FishingGesture} from './handwork-pose.ts';
import {MOTION} from './traversal.ts';
import type {VaultPose} from './traversal-vault.ts';

/** Pose weights come from the physical controller so pausing or dropping frames
 * doesn't desynchronise the hands, splashes and return to the floor. */
export type TraversalPoseState={
  swim:number; speed:number; stroke:number;
  air:number; vy:number; land:number; bump:number; stumble?:number; depth?:number; loaded?:boolean;
  // Lean relative to the water plane in radians, positive on descent.
  dive?:{blend:number;pitch:number};
  // World position of the knot and reversible reach from free swimming.
  anchor?:{x:number;y:number;z:number;weight:number};
  oars?:FishingGesture['oars'];
  // Ground clearance in metres, then seconds since contact and normalised load.
  clearance?:number;impactAge?:number;impactPower?:number;
  // Normalised reach → pull → plant → stand. Ledge offsets are measured
  // from the current root up and forward, positive on approach.
  vault?:VaultPose;
  roof?:RoofPose;
  // Height of the bench above the feet and hip target behind the root, in metres.
  seat?:{weight:number;surface:number;inset:number;padded?:boolean};
  pier?:boolean;climb?:number; ledgeY?:number; ledgeZ?:number; stone?:number;
};

const {clamp,lerp,smoothstep,DEG2RAD}=THREE.MathUtils;
const vec=()=>new THREE.Vector3(),quat=()=>new THREE.Quaternion();
const xAxis=vec().set(1,0,0),yAxis=vec().set(0,1,0),zAxis=vec().set(0,0,1);
const cycle=Math.PI*2;
type Joint={
  bone:THREE.Bone;parent?:Joint;neutral:THREE.Quaternion;goal:THREE.Quaternion;
  saved:THREE.Quaternion;axis:THREE.Vector3;
};

// One head-up breaststroke. Each row is an eighth turn of the continuous
// stroke clock. Keys describe segment directions in the player's frame
// (+X right, +Y up, -Z forward), then thigh / calf / foot pitch in degrees.
// Reach → catch → pull with elbows wide → recover → kick → glide.
const strokes=[
  // upper arm         forearm            hand               thigh, leg, foot
  [ .15, .06,-1,      -.52, .09,-1,      -.28,-.06,-1,        76, 83,115],
  [ .47, .05,-1,       .13, .03,-1,       .27,-.32,-1,        74, 82,113],
  [ .96,-.11,-.48,     .84,-.49,-.63,     .72,-.57,-.19,      70, 80,108],
  [ .98,-.33, .12,    -.08,-.94,-.57,    -.28,-.89, .14,      60, 86, 98],
  [ .52,-.55, .69,    -.79,-.74,-.08,    -.56,-.38,-.68,      44, 99, 81],
  [ .18,-.76, .55,    -.56, .04,-.84,    -.22, .46,-.96,      41,116, 76],
  [ .22,-.82,-.65,    -.52, .55,-.97,    -.17, .31,-.95,      54,108, 92],
  [ .17,-.23,-1,      -.54, .31,-1,      -.20, .06,-1,        71, 89,112],
] as const;

// Submerged breaststroke in a level swimming frame. Stay long through
// the glide, open the forearms, draw in the elbows, recover under the
// chest, then extend the legs as the fingertips shoot forwards.
const submerged=[
  // upper arm         forearm            hand               thigh, leg, foot
  [ .05, .01,-1,      -.35, .02,-1,      -.16,-.03,-1,        87, 92,127],
  [ .22, .02,-1,       .09,-.02,-1,       .15,-.08,-1,        86, 91,126],
  [ .86,-.13,-.60,     .56,-.47,-.64,     .32,-.72,-.50,      84, 94,125],
  [ .93,-.25, .21,     .06,-.86,-.49,    -.36,-.79,-.32,      77,104,120],
  [ .74,-.55, .68,    -.54,-.58,-.29,    -.33,-.35,-.77,      66,123,104],
  [ .35,-.66, .74,    -.44,-.10,-.83,    -.15, .08,-.97,      56,131, 93],
  [ .16,-.81,-.49,    -.34, .50,-.83,    -.19, .31,-.96,      61,117,105],
  [ .08,-.22,-1,      -.33, .16,-.98,    -.17, .18,-1,        80, 98,124],
] as const;

function sampleStroke(phase:number,out:Float64Array,keys:readonly (readonly number[])[]=strokes){
  const t=phase*8/cycle,i=Math.floor(t),u=t-i;
  const a=keys[(i+7)&7],b=keys[i&7],c=keys[(i+1)&7],d=keys[(i+2)&7];
  // Periodic cubic interpolation keeps the wrist velocity continuous across
  // the end of the glide and through the quick inward recovery.
  for(let j=0;j<out.length;j++){
    const m=(c[j]-a[j])*.5,n=(d[j]-b[j])*.5;
    out[j]=b[j]+u*(m+u*(3*(c[j]-b[j])-2*m-n+u*(2*(b[j]-c[j])+m+n)));
  }
}

/** Calibrate against the supplied neutral pose before the first mixer step.
 * The root remains the physics origin. All displacements are on its visual
 * child, so the same solver also works for the scaled, rotated GLB. */
export function createTraversalPose(root:THREE.Group){
  const joints:Joint[]=[];
  const visual=root.children[0];
  const missing={
    restore(){},apply(_dt:number,_state:TraversalPoseState){},
    diagnostics:()=>({available:false,swim:0,air:0,land:0,bump:0,stroke:0,lead:0,climb:0,seated:0,roof:0}),
  };
  root.updateMatrixWorld(true);
  const invRoot=root.getWorldQuaternion(quat()).invert();
  function find(name:string,parent?:Joint){
    const bone=(root.getObjectByName('mixamorig'+name)??root.getObjectByName('mixamorig:'+name)) as THREE.Bone|undefined;
    if(!bone?.isBone||!bone.parent||parent&&bone.parent!==parent.bone)return;
    const neutral=bone.getWorldQuaternion(quat()).premultiply(invRoot).normalize();
    const joint={bone,parent,neutral,goal:neutral.clone(),saved:bone.quaternion.clone(),axis:vec()};
    joints.push(joint);
    return joint;
  }
  const hips=find('Hips'),spine=find('Spine',hips),mid=find('Spine1',spine);
  const chest=find('Spine2',mid),neck=find('Neck',chest),head=find('Head',neck);
  if(!visual||!hips||!spine||!mid||!chest||!neck||!head||!visual.getObjectById(hips.bone.id))return missing;
  function side(sign:number){
    const prefix=sign>0?'Right':'Left';
    const shoulder=find(prefix+'Shoulder',chest),arm=find(prefix+'Arm',shoulder);
    const fore=find(prefix+'ForeArm',arm),hand=find(prefix+'Hand',fore);
    const thigh=find(prefix+'UpLeg',hips),calf=find(prefix+'Leg',thigh),foot=find(prefix+'Foot',calf),toe=find(prefix+'ToeBase',foot);
    const finger=hand?.bone.children.find(n=>n.name.endsWith('HandMiddle1'));
    if(!shoulder||!arm||!fore||!hand||!finger||!thigh||!calf||!foot||!toe)return;
    arm.axis.copy(fore.bone.position);fore.axis.copy(hand.bone.position);hand.axis.copy(finger.position);
    thigh.axis.copy(calf.bone.position);calf.axis.copy(foot.bone.position);
    for(const j of [arm,fore,hand,thigh,calf])j.axis.applyQuaternion(j.neutral).normalize();
    const hold={start:vec(),middle:vec(),end:vec(),upper:quat(),lower:quat(),palm:quat()};
    return {sign,shoulder,arm,fore,hand,middle:finger,thigh,calf,foot,toe,tip:toe.bone.children[0],brace:[arm,fore,hand],legs:[thigh,calf,foot,toe],hold};
  }
  const left=side(-1),right=side(1);
  if(!left||!right)return missing;
  const sides=[left,right];
  const contactMatrix=new THREE.Matrix4();
  const pelvisBase=hips.bone.parent!.getWorldQuaternion(quat()).premultiply(invRoot).invert();
  const origin=vec(),worldToRoot=new THREE.Matrix4(),rotation=new THREE.Matrix4();
  const local=quat(),q=quat(),frame=quat(),a=vec(),b=vec();
  const strokeData=new Float64Array(strokes[0].length);
  const ladder=createRoofPose(root,{hips,spine,mid,chest,neck,head,sides},worldToRoot);
  // The resting GLB curls each finger differently. For an open palm,
  // align the phalanges with the palm's middle ray, retaining their bind
  // twist. The thumb keeps its natural opposition.
  const fingers:{bone:THREE.Object3D;open:THREE.Quaternion;saved:THREE.Quaternion}[]=[];
  for(const {hand,middle} of sides){
    for(const digit of hand.bone.children){
      if(!/Hand(Index|Middle|Ring|Pinky)1$/.test(digit.name))continue;
      let bone=digit;
      for(let i=0;i<3&&bone.children[0];i++){
        const tip=bone.children[0];
        a.copy(tip.position).applyQuaternion(bone.quaternion).normalize();
        b.copy(i?bone.position:middle.position).normalize();
        const open=quat().setFromUnitVectors(a,b).multiply(bone.quaternion);
        fingers.push({bone,open,saved:quat()});
        bone=tip;
      }
    }
  }
  let spreading=false;
  let roof=0,approaching=0,bracing=0;
  let active=false,swim=0,air=0,land=0,bump=0,stroke=0,lead=0,drive=0,climb=0,seated=0,restTime=0;
  let tripSide=0,catchSide=1,descending=false,airSpeed=0,plunging=false,glance=0;
  function restore(){
    if(!active)return;
    ladder.restore();
    if(spreading){
      for(const f of fingers)f.bone.quaternion.copy(f.saved);
      spreading=false;
    }
    if(tying){
      for(const f of tieFingers)if(f)f.bone.quaternion.copy(f.saved);
      tying=false;
    }
    visual.position.copy(origin);
    for(const j of joints)j.bone.quaternion.copy(j.saved);
    active=false;
  }
  // Goals are in player-local space. Convert to joint-local space only
  // after all parents have been solved, then crossfade with the live pose.
  function pitch(j:Joint,degrees:number,roll=0,yaw=0){
    j.goal.setFromAxisAngle(xAxis,degrees*DEG2RAD).multiply(j.neutral);
    if(yaw)j.goal.premultiply(q.setFromAxisAngle(yAxis,yaw*DEG2RAD));
    if(roll)j.goal.premultiply(q.setFromAxisAngle(zAxis,roll*DEG2RAD));
  }
  function aim(j:Joint,x:number,y:number,z:number,roll=0){
    j.goal.setFromUnitVectors(j.axis,a.set(x,y,z).normalize()).multiply(j.neutral);
    if(roll)j.goal.premultiply(q.setFromAxisAngle(a,roll));
  }
  function blend(weight:number){
    for(const j of joints){
      if(j.parent)local.copy(j.parent.goal).invert();
      else local.copy(pelvisBase);
      j.bone.quaternion.slerp(local.multiply(j.goal).normalize(),weight).normalize();
    }
  }
  function point(j:Joint,out:THREE.Vector3){
    return out.setFromMatrixPosition(j.bone.matrixWorld).applyMatrix4(worldToRoot);
  }
  function orientation(j:Joint,out:THREE.Quaternion){
    rotation.extractRotation(contactMatrix.multiplyMatrices(worldToRoot,j.bone.matrixWorld));
    return out.setFromRotationMatrix(rotation).normalize();
  }
  function torso(tilt:number,turn:number){
    pitch(hips!, -tilt-6,0,turn);
    pitch(spine!,-tilt-3,0,turn*.6);
    pitch(mid!, -tilt,0,-turn*.5);
    pitch(chest!, -tilt+3,0,-turn);
  }
  function soleClearance(){
    let gap=Infinity;
    for(const {foot,toe,tip} of sides){
      const end=tip?a.setFromMatrixPosition(tip.matrixWorld).applyMatrix4(worldToRoot).y:Infinity;
      gap=Math.min(gap,point(foot,a).y-.11,point(toe,b).y-.053,end-.05);
    }
    return gap;
  }
  // Express the stroke in the same actor space as the surface pose. Blend
  // before pitching the whole swimmer so a steep descent cannot reverse
  // the bend of a knee or send an arm through the other side of the body.
  const surface=joints.map(j=>({goal:quat(),arm:sides.some(side=>side.brace.some(b=>b===j))}));
  function underwater(weight:number,angle:number,pull:number){
    for(let i=0;i<joints.length;i++)surface[i].goal.copy(joints[i].goal);
    const t=strokeData;
    sampleStroke(stroke,t,submerged);
    // A vertical dive still propels the swimmer at zero horizontal speed.
    const effort=lerp(drive,1,.65*smoothstep(Math.abs(angle),.08,.7));
    const reach=1-pull,press=Math.sin(stroke);
    const tilt=lerp(75,89,effort)-effort*6*pull+1.7*press;
    torso(tilt,2.5*press);
    pitch(neck!,-.68*tilt);
    // Lift the eyes towards the surface during the upward glide.
    pitch(head!,-.47*tilt+.26*angle*angle/DEG2RAD,0,-2*press);
    const kick=smoothstep(Math.sin(stroke-2.25),-.15,1);
    for(const {sign:s,shoulder,arm,fore,hand,thigh,calf,foot,toe} of sides){
      pitch(shoulder,-tilt+4,s*effort*(4+9*reach),s*effort*(3+10*reach));
      const scull=s*Math.sin(stroke-.35);
      aim(arm,s*lerp(.64+.12*press,t[0],effort),lerp(-.44,t[1],effort),lerp(-.52,t[2],effort),-s*(.18+.78*reach)*effort);
      // Rotate the forearm with the palm so the wrist stays relaxed.
      const roll=-s*(s>0?1.53:1.08)*(.38+.62*reach);
      aim(fore,s*lerp(-.25+.35*press,t[3],effort),lerp(.19,t[4],effort),lerp(-.81,t[5],effort),roll*.84);
      aim(hand,s*lerp(-.18+.38*press,t[6],effort),lerp(.13*scull,t[7],effort),lerp(-.86,t[8],effort),roll);
      const hip=lerp(65+10*scull,t[9],effort)*DEG2RAD;
      const knee=lerp(111+12*scull,t[10],effort)*DEG2RAD;
      aim(thigh,s*lerp(.16,.02+.13*kick,effort),-Math.cos(hip),Math.sin(hip));
      aim(calf,s*lerp(.13,-.015+.235*kick,effort),-Math.cos(knee),Math.sin(knee));
      const ankle=lerp(118+13*scull,t[11],effort),turn=s*kick*effort*15;
      pitch(foot,-ankle,0,turn);pitch(toe,-ankle-8,0,turn);
    }
    frame.setFromAxisAngle(xAxis,-angle*weight);
    for(let i=0;i<joints.length;i++){
      const target=surface[i],remain=1-weight;
      // The hands start their deeper sweep just ahead of the trunk.
      joints[i].goal.slerp(target.goal,target.arm?remain*remain:remain).premultiply(frame);
    }
  }
  const tieTarget=vec(),tiePalm=quat().setFromAxisAngle(xAxis,.78).multiply(quat().setFromAxisAngle(zAxis,Math.PI));
  const tieFingers=['Index','Middle','Ring','Pinky','Thumb'].map((name,i)=>{
    const bone=right.hand.bone.children.find(b=>b.name.endsWith('Hand'+name+'1'));
    if(!bone)return;
    const grip=quat().setFromAxisAngle(xAxis,[38,32,29,27,7][i]*DEG2RAD).multiply(bone.quaternion);
    return {bone,grip,saved:quat()};
  });
  let tying=false;
  // The diver rolls forward in the water while the root stays under
  // controller ownership. The left hand and legs continue to scull.
  function tipDown(t:number){
    const weight=smoothstep(t,0,.9),scull=Math.sin(stroke);
    for(let i=0;i<joints.length;i++)surface[i].goal.copy(joints[i].goal);
    torso(149,0);
    pitch(neck!,-119,8);pitch(head!,-92,17);
    for(const {sign:s,shoulder,thigh,calf,foot,toe} of sides){
      pitch(shoulder,-142,s*8,s*9);
      const curl=s*Math.sin(stroke-.4);
      aim(thigh,s*.11,.56+.065*curl,.82);
      aim(calf,s*.14,.92,.35+.09*curl);
      pitch(foot,-169-6*curl,0,s*7);pitch(toe,-173-6*curl,0,s*7);
    }
    aim(right!.arm,.58,-.62,-.45,-.72);
    aim(right!.fore,-.37,-.86,-.36,-1.38);
    aim(right!.hand,-.23,-.84,-.55,-1.32);
    aim(left!.arm,-.85,.12+.1*scull,-.16,1.35);
    aim(left!.fore,-.54,-.57,-.82,1.18);
    aim(left!.hand,.08+.27*scull,-.46,-.97,1.32);
    for(let i=0;i<joints.length;i++)joints[i].goal.slerp(surface[i].goal,1-weight);
    return weight;
  }
  function tieLine(t:number){
    const side=right!,{shoulder,arm,fore,hand}=side;
    const w=smoothstep(t,.26,.88),close=smoothstep(t,.67,.985);
    tying=true;
    for(const finger of tieFingers)if(finger){
      finger.saved.copy(finger.bone.quaternion);
      finger.bone.quaternion.slerp(finger.grip,close);
    }
    root.updateMatrixWorld(true);
    point(arm,p);point(fore,k);point(hand,f);
    const upper=p.distanceTo(k),lower=k.distanceTo(f);
    // Local vector from the right wrist to the closed index pad.
    wrist.copy(tieTarget).sub(a.set(-.002,.197,.071).applyQuaternion(tiePalm));
    // Keep a loose elbow on approach and finish with the fingertips.
    const free=1-smoothstep(t,.66,1);
    wrist.y=lerp(wrist.y,p.y-(upper+lower)*.72,free);
    wrist.z+=.04*free;
    dir.subVectors(wrist,p);
    const d=clamp(dir.length(),Math.abs(upper-lower)+.02,upper+lower-.004);
    dir.normalize();wrist.copy(p).addScaledVector(dir,d);
    pole.set(.87,.1,.46);
    bendJoint(upper,lower,d,elbow);
    b.subVectors(elbow,p);aim(arm,b.x,b.y,b.z,-.91);
    b.subVectors(wrist,elbow);aim(fore,b.x,b.y,b.z,-1.59);
    hand.goal.copy(tiePalm);
    orientation(shoulder,shoulder.goal);
    for(const j of side.brace)j.goal.slerp(orientation(j,q),1-w);
    setArm(side,1);
  }
  function water(depth:number,state:TraversalPoseState){
    sampleStroke(stroke,strokeData);
    const free=!(state.pier||climb||air||state.loaded);
    const dive=free?state.dive:undefined;
    if(free&&!state.oars){
      // Give the fingers room in the inward pull and at full extension.
      // Only widen the forearm and hand vectors, away from the wake contact.
      const gather=smoothstep(-Math.cos(stroke-.33),.76,1);
      const glide=smoothstep(Math.cos(stroke+.22),.8,1);
      const spread=.28*gather+.10*glide;
      strokeData[3]+=spread;strokeData[6]+=spread;
    }
    const pull=(1-Math.cos(stroke))*.5;
    const shallow=1-smoothstep(depth,.87,1.48);
    const tilt=lerp(lerp(12+4*pull+24*shallow,74-16*pull,drive),13,approaching);
    torso(tilt,.9*Math.sin(stroke));
    pitch(neck!,15-.475*tilt);
    pitch(head!,lerp(9,1,drive)+5*pull);
    // At rest each hand sculls outwards while the opposite leg curls.
    // In motion both arms drive together and the heels recover late.
    const out=Math.sin(stroke),press=Math.cos(stroke);
    const kick=smoothstep(-Math.sin(stroke),0,1);
    // Glide just under the surface. Share pronation across the arm so
    // the palm presses aft during the pull and turns in for recovery.
    // The dip ends before the hand wake at 22% of the stroke.
    const sweep=free&&!state.oars?drive*(1-approaching):0;
    const dip=sweep*smoothstep(Math.cos(stroke-.04),.34,.95);
    const turn=sweep*(.21+1.12*smoothstep(Math.cos(stroke-.77),-.95,.42));
    // Near a landing, scull with elbows in and tuck the knees below the
    // hips. A full breaststroke would thread an arm through the piles.
    const strokePart=(i:number,rest:number,tuck:number)=>lerp(lerp(rest,strokeData[i],drive),tuck,approaching);
    for(const {sign:s,shoulder,arm,fore,hand,thigh,calf,foot,toe} of sides){
      pitch(shoulder,-tilt+4,s*drive*(8-7*pull),s*drive*(9-7*pull));
      const k=s*Math.sin(stroke-.52);
      aim(arm,s*strokePart(0,.82+.26*out,.12),strokePart(1,-.13+.06*press,-.95)-dip*.14,strokePart(2,-.57+.24*out,.17),-s*.63*dip);
      aim(fore,s*strokePart(3,.13+.85*out,-.56),strokePart(4,.5-.14*press,-.78)-dip*.235,strokePart(5,-.78,-.61),-s*.91*turn);
      aim(hand,s*strokePart(6,.02+.69*out,.05),strokePart(7,-.07-.23*press,-.86),strokePart(8,-1,-.34),-s*turn);
      const hip=strokePart(9,lerp(-34+16*k,-56+4*k,shallow),-12+5*k)*DEG2RAD;
      const bend=strokePart(10,lerp(51+12*k,83+3*k,shallow),68+6*k);
      // The recovering leg must flex further as it swings through vertical
      // in the shallows, otherwise a straight shin lifts the whole head.
      const knee=lerp(bend,Math.max(bend,103),shallow*4*drive*(1-drive))*DEG2RAD;
      aim(thigh,s*lerp(.13+.08*k,.05+.17*kick,drive),-Math.cos(hip),Math.sin(hip));
      aim(calf,s*lerp(.07-.17*k,-.035+.24*kick,drive),-Math.cos(knee),Math.sin(knee));
      const ankle=lerp(lerp(60+18*k,2+5*k,shallow),strokeData[11],drive);
      pitch(foot,-ankle,0,s*kick*drive*13);
      pitch(toe,-ankle+5,0,s*kick*drive*13);
    }
    const w=dive&&Number.isFinite(dive.blend)&&Number.isFinite(dive.pitch)?clamp(dive.blend,0,1):0;
    if(dive&&w)underwater(w,clamp(dive.pitch,-.65,.75),pull);
    const contact=state.anchor;
    let t=0;
    if(contact&&w&&swim===1&&!state.oars&&Number.isFinite(contact.x+contact.y+contact.z+contact.weight)){
      tieTarget.copy(contact).applyMatrix4(worldToRoot);
      const {x,y,z}=tieTarget;
      // Only commit within reach. Leave room for swell and steering error.
      const near=1-smoothstep(Math.hypot(x-.2,z+.37),.05,.22);
      const level=1-smoothstep(Math.abs(y+1.12),.16,.36);
      t=clamp(contact.weight,0,1)*smoothstep(w,.9,1)*near*level;
    }
    // Leave a slight cup in the catch. Release the fingers before the
    // diver grips the knot, and restore them before the next mixer tick.
    const extend=sweep*swim*(.91-.24*pull)*(1-smoothstep(t,0,.26));
    if(extend>0){
      spreading=true;
      for(const f of fingers){
        f.saved.copy(f.bone.quaternion);
        f.bone.quaternion.slerp(f.open,extend);
      }
    }
    const reach=t?tipDown(t):0;
    blend(swim);
    // The physics origin submerges by 1.24 m. Compensate for the actual
    // neck height as the trunk pitches, without scaling or moving a joint.
    root.updateMatrixWorld(true);
    // As the walk returns in shallow water, the inward pull can
    // carry the fingers through the tunic. Guide only a wrist passing
    // its own thigh, then let the live swing take over.
    if(sweep&&swim<1&&!w){
      const pass=sweep*smoothstep(swim,0,.24)*(1-smoothstep(swim,.38,.82));
      for(const {arm,hand,thigh,sign} of sides){
        const gap=point(hand,a).sub(point(thigh,b));
        const near=1-smoothstep(Math.abs(gap.z),.16,.33);
        const angle=clamp((.226-sign*gap.x)*108,0,10);
        if(near*angle)offset(arm,zAxis,sign*angle*pass*near);
      }
    }
    const height=point(head!,a).y;
    let drop=(Math.min(MOTION.waterline,depth)+.05+drive*.034+.044*pull+(.085-.048*drive)*shallow-height)*swim;
    if(w){
      // Release the surface head lock as the body tips around the hips.
      // The controller has already lowered the physics root.
      const target=.79-.06*pull*drive;
      drop=lerp(drop,(target-point(hips!,a).y)*swim,w);
    }
    if(reach)drop=lerp(drop,tieTarget.y+1.04-point(hips!,a).y,reach);
    // As the feet leave the ground, keep a conservative bound on the sole.
    // A shallow-water tread draws the heels up instead of submerging a boot.
    if(depth<1.57)drop=Math.max(drop,-depth-root.position.y-soleClearance());
    visual.position.y+=drop;
    visual.position.z+=lerp(lerp(.12*drive,.085,w)*swim,.027,reach);
    if(t>.26)tieLine(t);
  }
  function flight(vy:number,speed:number,depth:number,brace:number,low:number,travel:number){
    const run=smoothstep(speed,.2,4.5),rise=smoothstep(vy,-.85,4.5);
    const tuck=1-smoothstep(Math.abs(vy),.4,4.8);
    const drop=smoothstep(-vy,1.5,7);
    // Reach out for balance over land. Over the lake point the toes and
    // sweep the arms down for a feet-first entry as the legs come together.
    const deep=smoothstep(depth,.78,1.42);
    const enter=deep*smoothstep(-vy,.26,4.9);
    const tilt=7+8*tuck+4*rise+run*(5*tuck+7*rise+3*drop)+brace*11;
    torso(tilt,lead*run*(8*rise+6*tuck+drop));
    pitch(neck!,8-6*tuck-4*drop-4*run-6*brace);pitch(head!,3-8*drop-5*deep-5*brace);
    const step=brace*brace;
    if(step)hips!.goal.slerp(orientation(hips!,q),step);
    const stride=run*(1-low)*smoothstep(-vy,1.24,3.76)*(1-smoothstep(depth,.35,.8));
    for(const {sign:s,shoulder,arm,fore,hand,thigh,calf,foot,toe,legs} of sides){
      const leadLeg=s===lead?1:-1;
      const split=leadLeg*(.25+.75*run)*(rise+.72*tuck+.11*drop);
      const hip=(12+18*tuck+7*rise+split*27-6*enter+leadLeg*13*stride)*DEG2RAD;
      const knee=(18+31*tuck+15*rise-split*21-6*enter-leadLeg*14*stride)*DEG2RAD;
      aim(thigh,s*(.04+.045*tuck),-Math.cos(hip),-Math.sin(hip));
      aim(calf,-s*.04,-Math.cos(knee),Math.sin(knee));
      const ankle=4-13*tuck-16*rise+split*8-15*enter+leadLeg*9*stride;
      pitch(foot,ankle);pitch(toe,ankle+3);
      pitch(shoulder,4-.67*tilt,s*(4+4*drop),-s*split*10);
      // Lower the soles to their existing IK targets before the upper
      // body finishes reacting. No change to the root or stance clock.
      if(step){
        // On a short drop the rear heel can still be above the take-off
        // lip when the leading sole is already reaching for the next tread.
        const z=point(foot,a).z;
        const hold=1-smoothstep(travel-z,-.055,.193);
        const place=step*(1-low*smoothstep(z,.065,.19)*hold);
        for(const j of legs)j.goal.slerp(orientation(j,q),place);
        // A long backswing would cut through the ground if only the
        // end rotations were blended. Fold up to 7.7° more in mid-swing.
        const heel=.54*step*low*hold*(1-hold)*smoothstep(z,.325,.395);
        if(heel){
          thigh.goal.premultiply(q.setFromAxisAngle(xAxis,heel));
          calf.goal.premultiply(q.setFromAxisAngle(xAxis,-heel));
        }
      }
      const side=.32+.38*tuck+.74*drop+.15*run-.1*enter+.24*brace;
      aim(arm,s*side,-.82+.26*Math.max(0,-split),.64*split-.05+.14*drop+brace*(.22+.38*leadLeg));
      aim(fore,s*(.14+.22*tuck+.37*drop),-.32-.66*split-.21*enter-.15*brace,-.71+.54*split+.35*leadLeg*brace);
      aim(hand,s*(.04+.23*drop),-.53-.61*split-.14*enter,-.73+.57*split);
    }
    blend(air);
  }

  const p=vec(),k=vec(),f=vec(),dir=vec(),pole=vec(),newKnee=vec(),delta=vec(),shin=vec();
  function rotateTo(j:Joint,from:THREE.Vector3,to:THREE.Vector3){
    j.goal.premultiply(q.setFromUnitVectors(from.normalize(),to.normalize())).normalize();
  }
  // Two rigid segments with the bend plane given by a pole vector.
  // The caller sets p (origin), dir (unit axis), and pole in actor space.
  function bendJoint(upper:number,lower:number,d:number,out:THREE.Vector3){
    pole.addScaledVector(dir,-pole.dot(dir)).normalize();
    const along=(upper*upper-lower*lower+d*d)/(2*d);
    out.copy(p).addScaledVector(dir,along).addScaledVector(pole,Math.sqrt(Math.max(0,upper*upper-along*along)));
  }
  /** Shorten the vertical hip-to-ankle distance under load. Keep the
   * skinned support where foot-placement put it, including slope / toe pitch. */
  function compress(drop:number,back=.35*drop,sit=0,heel=0){
    delta.set(0,-drop,back);
    visual.position.add(delta);
    for(const j of joints)orientation(j,j.goal);
    for(const {sign,thigh,calf,foot,toe} of sides){
      point(thigh,p);point(calf,k);point(foot,f);
      const upper=k.distanceTo(p),lower=k.distanceTo(f);
      shin.subVectors(f,k);
      // Use the existing knee plane to avoid a lateral snap on sloping ground.
      dir.subVectors(f,p).normalize();
      pole.subVectors(k,p);pole.addScaledVector(dir,-pole.dot(dir));
      if(pole.lengthSq()<.00001)pole.set(.14*sign,0,-1);
      if(sit)pole.normalize().lerp(a.set(.18*sign,.15,-1),sit);
      if(heel&&sign<0){
        // Shift the load to the right sole on high seats. The left
        // heel can rise around the stationary ball of that foot.
        point(toe,a);q.setFromAxisAngle(xAxis,-heel*DEG2RAD);
        f.sub(a).applyQuaternion(q).add(a);
        foot.goal.premultiply(q);
      }
      p.add(delta);dir.subVectors(f,p);
      const d=Math.max(.001,dir.length());dir.normalize();
      bendJoint(upper,lower,d,newKnee);
      rotateTo(thigh,a.subVectors(k,p).add(delta),b.subVectors(newKnee,p));
      rotateTo(calf,shin,b.subVectors(f,newKnee));
    }
    blend(1);
  }
  // Shorten the leading step in the shallows. Keep the sole height and
  // pitch from foot placement as the toes clear the submerged pile.
  function gatherFeet(weight:number){
    let changed=false;
    for(const {sign,thigh,calf,foot,toe} of sides){
      const shift=(-point(toe,a).z-.172)*weight;
      if(shift<=0)continue;
      if(!changed)for(const j of joints)orientation(j,j.goal);
      changed=true;
      point(thigh,p);point(calf,k);point(foot,f);
      const upper=k.distanceTo(p),lower=k.distanceTo(f);
      dir.subVectors(f,p).normalize();
      pole.subVectors(k,p);pole.addScaledVector(dir,-pole.dot(dir));
      if(pole.lengthSq()<.00001)pole.set(sign*.16,0,-1);
      delta.copy(f);delta.z+=shift;
      dir.subVectors(delta,p);
      const d=dir.length();dir.normalize();
      bendJoint(upper,lower,d,newKnee);
      rotateTo(thigh,a.subVectors(k,p),b.subVectors(newKnee,p));
      rotateTo(calf,a.subVectors(f,k),b.subVectors(delta,newKnee));
    }
    if(changed)blend(1);
  }
  /** The palms bear the weight during the haul. Solve each arm from
   * its own measured segment lengths and the moving lip (dock or boat).
   * Elbows remain outside the tunic, even when flexed against the chest. */
  const wrist=vec(),elbow=vec(),ahead=vec().set(0,0,-1);
  // When hauling up to a high rail the forearm can point almost opposite
  // its neutral direction. Use a forward intermediate axis to avoid the
  // ambiguous 180° rotation (and sudden sleeve twist) at that pole.
  function reach(j:Joint,start:THREE.Vector3,end:THREE.Vector3){
    a.subVectors(end,start).normalize();
    j.goal.setFromUnitVectors(ahead,a).multiply(q.setFromUnitVectors(j.axis,ahead)).multiply(j.neutral);
  }
  function plant(side:typeof sides[number],ledgeY:number,ledgeZ:number,weight:number,reachOut=0){
    const {arm,fore,hand,sign}=side;
    point(arm,p);point(fore,k);point(hand,f);
    const upper=p.distanceTo(k),lower=k.distanceTo(f);
    const gather=1-smoothstep(climb,.115,.185);
    const lift=.172*smoothstep(climb,.639,.73);
    wrist.set(sign*(.256+.24*reachOut),ledgeY+.046+.076*gather-.47*(1-smoothstep(climb,.02,.138))+lift,-ledgeZ+.014+.224*gather);
    dir.subVectors(wrist,p);
    // Ease into the reach limit. The elbow angle changes extremely fast
    // near full extension on high rails if the distance is hard-clamped.
    const range=Math.max(dir.length(),Math.abs(upper-lower)+.073);
    const limit=upper+lower-.012,slack=.067,start=limit-slack;
    const length=range<=start?range:limit-slack*Math.exp((start-range)/slack);
    dir.normalize();wrist.copy(p).addScaledVector(dir,length);
    pole.set(sign*.86,-.53,.62);
    bendJoint(upper,lower,length,elbow);
    b.subVectors(elbow,p);aim(arm,b.x,b.y,b.z);reach(fore,elbow,wrist);
    aim(hand,sign*.07,-.04,-1);
    hand.goal.premultiply(q.setFromAxisAngle(zAxis,sign*1.42));
    setArm(side,weight);
  }
  function setArm(side:typeof sides[number],weight:number){
    for(const joint of side.brace){
      local.copy(joint.parent!.goal).invert().multiply(joint.goal);
      joint.bone.quaternion.slerp(local,weight).normalize();
    }
  }
  // Handwork owns the object and fingers. Remember its actual wrist poses
  // (including the pickup blend), then keep those contacts as the torso
  // shifts through lift-off, a shoulder brush and the landing crouch.
  function rememberGrip(){
    for(const {arm,fore,hand,hold} of sides){
      point(arm,hold.start);point(fore,hold.middle);point(hand,hold.end);
      orientation(arm,hold.upper);orientation(fore,hold.lower);orientation(hand,hold.palm);
    }
  }
  function maintainGrip(weight:number,width=Infinity){
    root.updateMatrixWorld(true);
    for(const side of sides){
      const {sign,shoulder,arm,fore,hand,hold:h}=side;
      const upper=h.start.distanceTo(h.middle),lower=h.middle.distanceTo(h.end);
      point(arm,p);orientation(shoulder,shoulder.goal);
      wrist.copy(h.end);wrist.x=clamp(wrist.x,-width,width);
      dir.subVectors(wrist,p);
      const d=clamp(dir.length(),Math.abs(upper-lower)+.001,upper+lower-.001);
      dir.normalize();wrist.copy(p).addScaledVector(dir,d);
      // Transport the existing elbow plane, including partially released
      // grips where the arm hasn't reached the full handwork pose yet.
      a.subVectors(h.end,h.start).normalize();
      pole.subVectors(h.middle,h.start);pole.addScaledVector(a,-pole.dot(a));
      if(pole.lengthSq()<.000001)pole.set(.29*sign,-.61,.72);
      else pole.applyQuaternion(q.setFromUnitVectors(a,dir));
      bendJoint(upper,lower,d,elbow);
      arm.goal.copy(h.upper);fore.goal.copy(h.lower);hand.goal.copy(h.palm);
      rotateTo(arm,a.subVectors(h.middle,h.start),b.subVectors(elbow,p));
      rotateTo(fore,a.subVectors(h.end,h.middle),b.subVectors(wrist,elbow));
      setArm(side,weight);
    }
  }
  function mantle(ledgeY:number,ledgeZ:number,stone=0,depth=0){
    const t=climb;
    const pull=smoothstep(t,.13,.46),press=smoothstep(t,.38,.62);
    const kneeUp=smoothstep(t,.49,.62),transfer=smoothstep(t,.6,.84);
    const rail=stone?0:smoothstep(root.position.y+ledgeY,.71,1.16);
    // On land both feet push against the ground. Keep the rear heel down
    // a little longer before the weight moves onto the leading knee.
    const dry=stone?1:0;
    const plantFront=dry*(1-smoothstep(t,.375,.63));
    const plantRear=dry*(1-smoothstep(t,.46,.67));
    const stoop=stone?(1-smoothstep(stone,.75,1.37))*(1-smoothstep(t,.395,.68)):0;
    const weight=smoothstep(t,0,.18+.103*rail)*(1-smoothstep(t,.83,1));
    const lock=smoothstep(t,0,.142+.04*rail)*(1-smoothstep(t,.641,.792));
    const rise=smoothstep(t,.8,1);
    // A swimmer has no foothold. Let the hands take the load before
    // pressing up and trailing the legs in the water.
    const wet=stone?0:smoothstep(depth,MOTION.swimEnd,MOTION.waterline);
    const haul=smoothstep(t,.27,.65);
    const kick=wet*smoothstep(t,.155,.387)*(1-smoothstep(t,.425,.712));
    // Keep the chin clear of the cap as the shoulders come forward.
    const back=wet*smoothstep(t,.294,.414)*(1-smoothstep(t,.465,.652));
    const crest=wet*smoothstep(t,.415,.575)*(1-smoothstep(t,.635,.77));
    // Leave room for the shin outside the lip until the leading knee has
    // cleared it. The trailing leg comes aboard as the planted foot loads.
    const height=lerp(-.704+.58*pull+.375*press,-.704+.955*haul*(.58+.42*haul),wet);
    const py=Math.max(height+.375*transfer+.293*rise,Math.min(.23,.81+.008*dry-.48*wet-ledgeY));
    const pz=lerp(.432+.076*kick+.136*back-.064*plantFront-.244*smoothstep(t,.558,.735)-.274*smoothstep(t,.68,.85),ledgeZ,rise);
    const lean=14+3*kick+7*back+24*stoop+17*pull+34*press+7*kneeUp-25*transfer-43*rise;
    root.updateMatrixWorld(true);
    point(hips!,a);
    const lift=ledgeY+py-a.y;
    const clearKnee=.022*dry*smoothstep(t,.61,.69)*(1-smoothstep(t,.724,.82));
    const clearLip=.066*wet*smoothstep(t,.605,.70)*(1-smoothstep(t,.816,.865));
    visual.position.y+=lift*(stone&&lift<0?weight*weight:weight)+clearKnee+clearLip;
    visual.position.z+=(pz-ledgeZ-a.z)*weight;
    torso(lean,4*press-5*transfer+7*crest);
    pitch(neck!,9-.63*lean);
    pitch(head!,6-.43*lean-12*press+13*transfer);
    // Once the right knee clears the lip, move the hand around the
    // outside of the tunic while the opposite hand supports the body.
    const release=wet*smoothstep(t,.63,.701)*(1-smoothstep(t,.715,.829));
    for(const {sign:s,shoulder,arm,fore,hand,thigh,calf,foot,toe} of sides){
      const first=s>0,out=first?release:0;
      pitch(shoulder,-lean,s*(17-12*pull),s*8);
      aim(arm,s*(.5+.67*out),-.82,.25-.55*rise);
      aim(fore,s*(.25+.7*out),-.75,-.56);
      aim(hand,s*.11,-.81,-.48);
      const push=first?plantFront:plantRear;
      const hip=first?9+14*kick+15*crest+8*push+17*pull+48*kneeUp-22*transfer-41*rise:
        -8-12*kick+12*push-15*pull+14*transfer+18*rise;
      const angle=hip*DEG2RAD;
      const kneeY=py-.41*Math.cos(angle);
      const flex=Math.acos(clamp((kneeY-(first?.109+.022*smoothstep(t,.83,.875):.222))/.42,.04,.97));
      const knee=first?lerp((38+7*kick+12*push+24*press)*DEG2RAD,flex,smoothstep(t,.5,.68)):
        lerp((32+17*kick+16*push+15*press+9*transfer)*DEG2RAD,flex,smoothstep(t,.64,.8));
      const spread=.07+(first?.23:.08)*press*(1-rise)+(first?.41*crest:.06*kick);
      aim(thigh,s*spread,-Math.cos(angle),-Math.sin(angle));
      aim(calf,-s*.07,-Math.cos(knee),Math.sin(knee));
      const ankle=first?-28-12*kick+27*push+33*smoothstep(t,.575,.744):-32-17*kick+29*push+39*smoothstep(t,.72,.86);
      pitch(foot,ankle);pitch(toe,ankle+3);
    }
    blend(weight);
    if(lock>0){
      root.updateMatrixWorld(true);
      for(const side of sides)plant(side,ledgeY,ledgeZ,lock,side.sign>0?release:0);
    }
  }

  /** A speed vault is fired from a running stride. Fold both legs away
   * from the supporting side and keep the wrist fixed in world space. */
  function vault(v:VaultPose){
    const s=v.side,t=v.phase;
    const load=smoothstep(t,0,.185)*(1-smoothstep(t,.54,.925));
    const tuck=smoothstep(t,0,.245)*(1-smoothstep(t,.64,.945));
    const turn=smoothstep(t,.24,.68);
    root.updateMatrixWorld(true);point(hips!,a);
    const crest=v.point.y+.44+.041*smoothstep(v.offset,-.55,-.175)+.15*smoothstep(v.offset,-.24,.39);
    visual.position.y+=lerp(v.hip-.925,crest-root.position.y-a.y,load);
    visual.position.x-=s*.071*load;
    visual.position.z+=.045*load;
    pitch(hips!,-25,-s*33,-s*7);
    pitch(spine!,-47,-s*49,-s*7);
    pitch(mid!,-67,-s*58,-s*4);
    pitch(chest!,-72,-s*66,s*4);
    pitch(neck!,-37,-s*32,s*4);pitch(head!,-12,-s*17,s*2);
    for(const {sign:h,shoulder,arm,fore,hand,thigh,calf,foot,toe} of sides){
      const brace=h===s;
      pitch(shoulder,-73,-s*66,0);
      aim(arm,h*(brace?.53:.76),brace?-.81:.08,brace?-.33:-.39);
      aim(fore,h*.24,brace?.26:-.22,-.78);
      aim(hand,h*.09,brace?.25:-.45,-.67);
      const first=brace?0:1;
      const hip=(49+first*26+tuck*17-turn*10)*DEG2RAD;
      const knee=(88-first*20+tuck*12-turn*15)*DEG2RAD;
      aim(thigh,-s*(.35+first*.24),-Math.cos(hip),-Math.sin(hip));
      aim(calf,-s*(.32+first*.16),-Math.cos(knee),Math.sin(knee));
      pitch(foot,-25+first*14,0,-s*12);pitch(toe,-21+first*14,0,-s*12);
    }
    blend(Math.max(tuck,load));
    if(!v.weight)return;
    const side=s===1?right!:left!;
    const {arm,fore,hand,shoulder}=side;
    root.updateMatrixWorld(true);orientation(shoulder,shoulder.goal);
    point(arm,p);point(fore,k);point(hand,f);
    const upper=p.distanceTo(k),lower=k.distanceTo(f);
    wrist.copy(v.point).applyMatrix4(worldToRoot);
    wrist.y+=.065+.16*(1-v.weight)**2;wrist.z+=.012;
    dir.subVectors(wrist,p);
    const range=clamp(dir.length(),Math.abs(upper-lower)+.04,upper+lower-.006);
    dir.normalize();wrist.copy(p).addScaledVector(dir,range);
    pole.set(s*.92,-.12,.52);
    bendJoint(upper,lower,range,elbow);
    b.subVectors(elbow,p);aim(arm,b.x,b.y,b.z);reach(fore,elbow,wrist);
    aim(hand,s*.04,-.035,-1);
    hand.goal.premultiply(q.setFromAxisAngle(zAxis,s*1.42));
    setArm(side,v.weight);
  }

  // Add a small balance reaction above the hips. Preserve any ongoing
  // gait and facial orientation rather than replacing them with an idle.
  function offset(j:Joint,axis:THREE.Vector3,degrees:number){
    frame.setFromRotationMatrix(rotation.extractRotation(j.bone.parent!.matrixWorld)).invert();
    a.copy(axis).transformDirection(root.matrixWorld).applyQuaternion(frame);
    j.bone.quaternion.premultiply(q.setFromAxisAngle(a,degrees*DEG2RAD)).normalize();
  }
  function balance(react:number,age:number,power:number){
    if(land>0){
      compress((.134+.069*react)*land);
      offset(spine!,xAxis,-(13+23*react)*land);offset(chest!,xAxis,-(5+6*react)*land);
      offset(neck!,xAxis,(10+14*react)*land);
      for(const side of sides){
        const {sign,shoulder,arm,fore,hand}=side;
        if(!react){
          offset(arm,zAxis,sign*18*land);offset(fore,xAxis,17*land);
          continue;
        }
        // Counter the landing leg with the opposite forearm. Re-aim from
        // the current shoulder so a running arm swing cannot double up.
        shoulder.bone.updateWorldMatrix(true,false);orientation(shoulder,shoulder.goal);
        const d=sign*catchSide,pull=smoothstep(age,.018,.19);
        const spread=smoothstep(power,.45,.87)*(1-pull);
        aim(arm,sign*(1-.39*pull+.39*spread),-.82,.25+.4*d+.25*pull);
        aim(fore,sign*(.38-.19*pull+.13*spread),-.47-.29*pull,-.71+.36*d+.19*pull);
        aim(hand,sign*(.17-.1*pull),-.53-.19*pull,-.73+.13*d+.22*pull);
        setArm(side,Math.min(1,air*smoothstep(power,.16,.36)+land*1.61));
      }
    }
    if(bump){
      offset(spine!,zAxis,-7*bump);offset(chest!,yAxis,-10*bump);
      offset(bump>0?left!.shoulder:right!.shoulder,zAxis,-bump*8);
      // The shoulder gives way first. Glance back towards the passer-by
      // and nod as the torso returns to its previous heading.
      offset(neck!,zAxis,5*bump);offset(neck!,yAxis,7*glance);
      offset(head!,yAxis,10*bump+17*glance);offset(head!,xAxis,-8*Math.abs(glance));
    }
  }
  // The deck station is standing. The mean sweep loads the legs and
  // leans the torso. The difference between the oars turns the shoulders
  // during a pivot. A separate oscillator here would drift out of phase.
  let kneeLoad=0,lean=0,twist=0,roll=0;
  function row(dt:number,oars:TraversalPoseState['oars']){
    if(!oars&&kneeLoad===0)return;
    const l=oars?.left,r=oars?.right;
    const sweep=l&&r?clamp((-.67-l[2]-r[2])/.23,-1,1):0;
    const pull=l&&r?clamp((l[1]+r[1]-2.188)/.454,0,1):0;
    const k=1-Math.exp(-16*Math.max(0,dt));
    kneeLoad=lerp(kneeLoad,oars ? .015+.007*sweep+.008*pull : 0,k);
    lean=lerp(lean,oars?-2.3-8*sweep:0,k);
    twist=lerp(twist,l&&r?(l[2]-r[2])*35:0,k);
    roll=lerp(roll,l&&r?(r[1]-l[1])*16:0,k);
    if(!oars&&kneeLoad<.00008)kneeLoad=lean=twist=roll=0;
  }
  function braceDeck(){
    compress(kneeLoad*(1-air));
    offset(spine!,xAxis,lean);offset(chest!,yAxis,twist);
    offset(chest!,zAxis,roll);offset(neck!,xAxis,-.76*lean);
    offset(head!,yAxis,-.65*twist);offset(head!,zAxis,-.64*roll);
  }
  // Drive the pelvis towards the board keeping both foot contacts on
  // their original supports. Reach over the knees
  // before settling. Reversing the same curve puts weight over the feet.
  function sit(seat:NonNullable<TraversalPoseState['seat']>,w:number){
    const lean=4*w*(1-w);
    point(hips!,a);
    const tall=clamp((seat.surface-.45)/.19,0,1);
    // The folded cushion ends a little earlier than the plank. On higher
    // seats shift the weight towards the lip to preserve both contacts.
    const pivot=smoothstep(tall,.12,1);
    const height=seat.padded ? .176 : .194;
    const depth=(seat.padded ? .066+.094*tall : .077+.11*tall)-.014*pivot;
    const down=(a.y-seat.surface-height-.007*lean)*w;
    compress(down,(seat.inset-a.z-depth)*w,w,17*pivot*smoothstep(w,.15,.90));
    // A quiet breath continues at rest. The same clock stops on pause.
    const tilt=(14+1.25*Math.sin(restTime*1.58))*w+31*lean;
    offset(spine!,xAxis,-.78*tilt);offset(chest!,xAxis,-.22*tilt);
    offset(neck!,xAxis,.66*tilt);
    offset(head!,yAxis,5*w*Math.sin(restTime*.91)*smoothstep(restTime,1.1,3.2));
    root.updateMatrixWorld(true);
    for(const side of sides){
      const {sign,shoulder,arm,fore,hand,thigh,calf}=side;
      point(arm,p);point(fore,k);point(hand,f);
      const upper=p.distanceTo(k),lower=k.distanceTo(f);
      // Sweep clear of the robe first, then rest along the thigh's slope.
      point(calf,wrist);
      const support=point(thigh,a);
      const length=Math.max(.001,support.distanceTo(wrist));
      const y=(wrist.y-support.y)/length,z=(wrist.z-support.z)/length;
      wrist.lerp(support,.475+sign*.037);
      wrist.x+=sign*(.034+.080*lean);
      wrist.y-=z*.157;
      wrist.z+=y*.157;
      dir.subVectors(wrist,p);
      const d=clamp(dir.length(),Math.abs(upper-lower)+.003,upper+lower-.007);
      dir.normalize();wrist.copy(p).addScaledVector(dir,d);
      pole.set(sign*.65,-.38,.85);
      bendJoint(upper,lower,d,elbow);
      orientation(shoulder,shoulder.goal);
      b.subVectors(elbow,p);aim(arm,b.x,b.y,b.z);
      reach(fore,elbow,wrist);
      dir.set(-sign*.16,y,z).normalize();
      aim(hand,dir.x,dir.y,dir.z);
      hand.goal.premultiply(q.setFromAxisAngle(dir,-sign*1.12));
      setArm(side,smoothstep(w,0,.67));
    }
  }
  function apply(dt:number,s:TraversalPoseState){
    restore();
    const lastAir=air;
    swim=clamp(s.swim,0,1);air=clamp(s.air,0,1);
    climb=clamp(s.climb??0,0,1);
    if(dt>0||air&&!lead)airSpeed=s.speed;
    const age=s.impactAge??0,power=clamp(s.impactPower??0,0,1);
    const impact=s.impactAge!==undefined&&s.impactPower!==undefined;
    const react=impact&&!s.loaded?1-.22*smoothstep(airSpeed,2.5,5.2):0;
    land=s.clearance===undefined?clamp(s.land,0,1)*(1-swim)*(1-air*.35):0;
    if(impact){
      // Fold quickly as the feet load and extend over the following step.
      // The held pose and the contact impulse have different durations.
      const peak=power*(1.74-.74*power);
      const sink=.073+.041*peak,end=.257+.202*peak;
      const flex=1-(1-clamp(age/sink,0,1))**2.5;
      land=peak*flex*(1-smoothstep(age,sink,end))*(1-swim)*(1-smoothstep(s.depth??0,.15,.61));
    }
    const catchFoot=clamp(s.stumble??0,0,1)*(1-swim)*(1-air);
    if(!catchFoot)tripSide=0;
    land=Math.max(land,.41*catchFoot);
    bump=clamp(s.bump,-1,1)*(1-swim)*(1-air);
    if(!bump||glance*bump<0)glance=0;
    if(bump)glance=clamp(THREE.MathUtils.damp(glance,bump,11.5,Math.max(0,dt)),-1.75*Math.abs(bump),1.75*Math.abs(bump));
    stroke=s.stroke;
    // The feet break the surface well before the chest floats. Carry the
    // airborne pose through that gap so the walk cycle cannot reappear
    // briefly underwater. The next breaststroke clock starts at phase zero.
    const depth=s.depth??0;
    if(s.loaded||climb||depth<MOTION.swimStart||root.position.y>=0||swim===1||s.vy>=0&&!swim)plunging=false;
    else if(air>0||lastAir>0)plunging=true;
    if(plunging){
      if(!swim)stroke=0;
      air=Math.max(air,Math.min(1-swim,lastAir+Math.max(0,dt)*9.5));
      swim=lerp(.81*smoothstep(-root.position.y,.13,Math.min(MOTION.waterline,depth)),1,swim);
    }
    if(air===0){lead=0;descending=false;}
    // On contact the controller zeroes vertical velocity before it finishes
    // fading the airborne pose. Avoid replaying the apex tuck on touchdown.
    if(air>0&&air<lastAir)descending=true;
    if(s.vy>0)descending=false;
    approaching=swim?THREE.MathUtils.damp(approaching,s.pier?1:0,17,Math.max(0,dt)):0;
    const target=climb||s.pier?0:smoothstep(s.speed,.1,1.44);
    drive=swim?THREE.MathUtils.damp(drive,target,5.7,Math.max(0,dt)):target;
    row(dt,s.oars);
    const rowing=kneeLoad>0&&!s.loaded&&!swim&&!climb&&!bump&&air<1;
    seated=s.seat&&!s.loaded&&!s.vault&&!air&&!swim&&!climb&&!rowing&&
      Number.isFinite(s.seat.weight)&&s.seat.surface>=.4&&s.seat.surface<=.66&&
      s.seat.inset>=.42&&s.seat.inset<=.49?clamp(s.seat.weight,0,1):0;
    restTime=seated?restTime+Math.max(0,dt):0;
    // A wader shortens the stride and sets the hips back, leaving a
    // hand's breadth for the forward knee while the feet come together.
    bracing=climb>=.18?0:THREE.MathUtils.damp(bracing,s.pier?1-swim:0,22,Math.max(0,dt));
    const gather=bracing>.001?bracing*(1-smoothstep(climb,.06,.18)):0;
    roof=s.loaded||s.vault||air||swim||climb||rowing||seated?0:roofInfluence(s.roof);
    if(!(air||swim||land||bump||climb||rowing||seated||gather||roof))return;
    active=true;
    origin.copy(visual.position);
    for(const j of joints)j.saved.copy(j.bone.quaternion);
    root.updateMatrixWorld(true);worldToRoot.copy(root.matrixWorld).invert();
    if(roof){ladder.apply(s.roof!,roof);return;}
    if(seated){sit(s.seat!,seated);root.updateMatrixWorld(true);return;}
    // A deck jump lets go of the oars and eases back into the moving grips.
    // Carried items instead follow the jumper for the whole airborne arc.
    const hold=swim||climb ? 0 : s.loaded ? 1 : rowing ? 1-smoothstep(air,0,.62) : 0;
    if(hold)rememberGrip();
    if(rowing)braceDeck();
    if(air){
      if(!lead)lead=point(right!.calf,a).z<point(left!.calf,b).z?1:-1;
      catchSide=lead;
      const down=impact?1.2+6.6*power:5;
      const vy=plunging?Math.min(s.vy,-5*smoothstep(-root.position.y,.015,.52)):descending?-down:s.vy;
      // With downward speed v, h = v*t + g*t²/2. Use the remaining
      // flight time to prepare for the actual surface below the feet.
      const h=s.clearance;
      const time=h===undefined||!Number.isFinite(h)||vy>=0?Infinity:2*h/(Math.sqrt(vy*vy+2*MOTION.gravity*h)-vy);
      const brace=impact?1:(1-smoothstep(depth,.3,.61))*(1-smoothstep(time,.009,.148));
      const low=h===undefined&&!impact?1:1-smoothstep((h??0)+vy*vy/(2*MOTION.gravity),.23,.55);
      // Estimate travel since the step edge for a short unpowered fall.
      flight(vy,airSpeed,depth,brace,low,airSpeed*(age-vy/MOTION.gravity));
    }
    if(s.vault)vault(s.vault);
    if(gather){
      gatherFeet(gather);
      visual.position.z+=.102*gather;
    }
    if(swim)water(s.depth??Infinity,s);
    if(climb>0&&climb<1){
      mantle(s.ledgeY??1.8*(1-climb),s.ledgeZ??.42-climb*climb,s.stone,depth);
      // As the arms lift out of the water, route each hand in front of
      // its shoulder. A direct rotational blend sweeps the fingers wide.
      if(s.pier&&climb<.20){
        root.updateMatrixWorld(true);rememberGrip();
        if(sides.some(side=>Math.abs(side.hold.end.x)>.27))maintainGrip(1,.27);
      }
    }else if(land||bump){
      if(air||swim||rowing)root.updateMatrixWorld(true);
      // Settle the leading sandal while the rear heel is still unloading.
      if(air&&impact&&!hold&&!swim&&!rowing&&power<.3){
        visual.position.y-=clamp(soleClearance(),0,.05)*(1-smoothstep(power,.22,.3));
      }
      balance(react,age,power);
      if(catchFoot){
        // Recover balance over the planted leg. Keep both soles attached
        // and let the grip solver restore any work in the hands below.
        if(!tripSide)tripSide=point(right!.calf,a).z<point(left!.calf,b).z?1:-1;
        offset(spine!,xAxis,-8*catchFoot);
        offset(chest!,yAxis,tripSide*6*catchFoot);
        offset(neck!,xAxis,5*catchFoot);
        if(!hold)for(const side of sides)offset(side.arm,xAxis,(side.sign===tripSide?19:9)*catchFoot);
      }
    }
    if(hold)maintainGrip(hold);
    root.updateMatrixWorld(true);
  }
  return {restore,apply,diagnostics:()=>({available:true,swim,air,stroke,land,bump,lead,climb,seated,roof})};
}
