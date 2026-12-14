import * as THREE from 'three/webgpu';
import {PARAPET,RAIL_HALF} from './roof-access.ts';
import type {RoofContact,RoofGrip,RoofPose} from './roof-ascent.ts';

const {clamp,lerp,smoothstep,DEG2RAD}=THREE.MathUtils;
const v=()=>new THREE.Vector3(),q=()=>new THREE.Quaternion();
const x=v().set(1,0,0),y=v().set(0,1,0),z=v().set(0,0,1),front=v().set(0,0,-1);
type Joint={bone:THREE.Bone;neutral:THREE.Quaternion;axis:THREE.Vector3};
type Side={sign:number;shoulder:Joint;arm:Joint;fore:Joint;hand:Joint;thigh:Joint;calf:Joint;foot:Joint;toe:Joint};
type Rig={hips:Joint;spine:Joint;mid:Joint;chest:Joint;neck:Joint;head:Joint;sides:Side[]};

// Wrist-to-axis offsets and knuckle rotations fitted to the skinned hero.
// The two hands are asymmetric. Middle of a rung → wider upright post.
const fingers=['Index','Middle','Ring','Pinky','Thumb'];
// Each fit stores depth, palm offset, roll, then finger flexion in degrees.
const left={bar:[.116,.066,.40,48,36,30,21,54],post:[.120,.074,.32,36,24,15,6,63]};
const right={bar:[.130,.069,-.16,36,39,30,33,49],post:[.138,.076,.08,27,21,6,6,56]};
const postBasis=q().setFromRotationMatrix(new THREE.Matrix4().makeBasis(y,front,x.clone().negate()));

function valid(c:RoofContact){
  return Number.isFinite(c.x+c.y+c.z+c.weight+c.hold+(c.bar??0));
}
export function roofInfluence(p?:RoofPose){
  return p&&Number.isFinite(p.blend+p.lean+p.sway+p.handL.post+p.handR.post)&&
    valid(p.footL)&&valid(p.footR)&&valid(p.handL)&&valid(p.handR)?clamp(p.blend,0,1):0;
}

/** The traversal layer saves the main bones and the visual offset. Only
 * fingers need separate restoration. No clock here: descending and pausing
 * use the exact same contact frame, even when the game skips a rung sample. */
export function createRoofPose(root:THREE.Group,body:Rig,inv:THREE.Matrix4){
  const {hips,spine,mid,chest,neck,head}=body;
  const visual=root.children[0],rot=new THREE.Matrix4(),mat=new THREE.Matrix4();
  const a=v(),b=v(),base=v(),pivot=v(),pole=v(),dir=v(),bend=v(),wrist=v();
  const local=q(),goal=q(),turn=q(),tilt=q(),basis=q(),balance=q();
  function point(j:Joint,out:THREE.Vector3){
    j.bone.updateWorldMatrix(false,false);
    return out.setFromMatrixPosition(j.bone.matrixWorld).applyMatrix4(inv);
  }
  inv.copy(root.matrixWorld).invert();
  const sides=body.sides.map(side=>{
    const {sign:s,hand,arm,fore,thigh,calf,foot,toe}=side;
    const knuckles=fingers.map((name,i)=>{
      const bone=hand.bone.children.find(c=>c.name.endsWith('Hand'+name+'1')) as THREE.Bone|undefined;
      return bone?{bone,i,saved:q(),rest:bone.quaternion.clone()}:null;
    });
    return {...side,knuckles,fit:s>0?right:left,ankle:v(),idle:v(),shoe:q(),tip:q(),
      ball:point(toe,v()).sub(point(foot,a)),
      rungBasis:q().setFromRotationMatrix(mat.makeBasis(v().set(-s,0,0),front,v().set(0,-s,0))),
      thighLength:point(thigh,a).distanceTo(point(calf,b)),shin:point(calf,a).distanceTo(point(foot,b)),
      upper:point(arm,a).distanceTo(point(fore,b)),lower:point(fore,a).distanceTo(point(hand,b))};
  });
  type Limb=typeof sides[number];
  let active=false;
  function restore(){
    if(!active)return;
    for(const side of sides)for(const d of side.knuckles)if(d)d.bone.quaternion.copy(d.saved);
    active=false;
  }
  function orient(j:Joint,target:THREE.Quaternion,w:number){
    rot.extractRotation(mat.multiplyMatrices(inv,j.bone.parent!.matrixWorld));
    local.setFromRotationMatrix(rot).invert().multiply(target).normalize();
    j.bone.quaternion.slerp(local,w).normalize();
    j.bone.updateWorldMatrix(false,false);
  }
  function incline(j:Joint,pitch:number,yaw:number,roll:number,w:number){
    goal.setFromAxisAngle(x,pitch).multiply(j.neutral);
    goal.premultiply(turn.setFromAxisAngle(y,yaw)).premultiply(turn.setFromAxisAngle(z,roll));
    orient(j,goal,w);
    return goal;
  }
  function aim(j:Joint,target:THREE.Vector3,w:number,forearm=false){
    dir.subVectors(target,point(j,a)).normalize();
    // Pass the forearm through the forward axis to avoid an ambiguous 180°
    // twist when reaching up for the next hold.
    if(forearm)goal.setFromUnitVectors(front,dir).multiply(turn.setFromUnitVectors(j.axis,front));
    else goal.setFromUnitVectors(j.axis,dir);
    orient(j,goal.multiply(j.neutral),w);
  }
  function solve(j:Joint,k:Joint,end:THREE.Vector3,upper:number,lower:number,w:number,arm=false){
    point(j,base);dir.subVectors(end,base);
    const d=clamp(dir.length(),Math.abs(upper-lower)+.012,upper+lower-.002);
    dir.normalize();pole.addScaledVector(dir,-pole.dot(dir)).normalize();
    const u=(upper*upper-lower*lower+d*d)/(2*d);
    bend.copy(base).addScaledVector(dir,u).addScaledVector(pole,Math.sqrt(Math.max(0,upper*upper-u*u)));
    aim(j,bend,w);aim(k,end,w,arm);
  }
  function sole(side:Limb,c:RoofContact,other:RoofContact,post:number){
    const {sign:s,ankle,shoe,tip,foot,toe}=side;
    const bar=clamp(c.bar??1,0,1),flight=1-clamp(c.hold,0,1);
    // Heel rise on the parapet rolls the trailing foot over its planted
    // forefoot while the opposite leg takes the lower terrace level.
    const drop=c.y-other.y;
    const heel=(1-bar)*lerp(.63*smoothstep(drop,.015,.21),.71*smoothstep(drop,0,.215),post);
    tilt.setFromAxisAngle(x,.125-.16*bar-.16*flight);
    tilt.premultiply(turn.setFromAxisAngle(y,s*(s<0?.19:.10)));
    tip.copy(tilt).multiply(toe.neutral);
    // The toe joint is above the wood. Rotate about the actual ball of the
    // sandal so an inclined shoe continues to press on the same rung.
    a.set(s*(s<0?.038:.022),s<0?-.125+.002*bar:-.125+.007*bar,-.15-(s>0?.040:.032)*bar).applyQuaternion(tilt);
    if(heel){
      a.sub(b.copy(side.ball).applyQuaternion(tilt));
      tilt.premultiply(turn.setFromAxisAngle(x,-heel));
      a.add(b.applyQuaternion(turn));
    }
    shoe.copy(tilt).multiply(foot.neutral);
    ankle.copy(c).applyMatrix4(inv).sub(a);
  }
  function reach(side:Limb,c:RoofGrip,w:number,lean:number,release:number,sway:number){
    const {sign:s,arm,fore,hand,shoulder,fit,knuckles}=side;
    const post=clamp(c.post,0,1),hold=clamp(c.hold,0,1);
    // Both the actor and the first grip ease in from rest. Their geometric
    // mean gives the forearm time to swing out before the fingers close.
    const load=w*clamp(c.weight,0,1);
    const weight=lerp(Math.sqrt(load),load,post);
    // The first grip can be loaded while the actor is still blending
    // from idle. Bring open fingertips over the wood before curling.
    const close=hold*smoothstep(weight,.91,1);
    for(const d of knuckles)if(d){
      d.saved.copy(d.bone.quaternion);
      const curl=lerp(fit.bar[d.i+3],fit.post[d.i+3],post);
      goal.setFromAxisAngle(x,s*DEG2RAD*curl*(d.i===4?1.26-.26*close:.32+.68*close)).multiply(d.rest);
      d.bone.quaternion.slerp(goal,weight).normalize();
    }
    point(shoulder,base);
    // After the last grasp, follow the moving trunk instead of targeting
    // the wrist recorded before the pelvis was moved into the climb.
    if(release){
      const forward=smoothstep(lean,.09,.40),swing=s*sway*3.4;
      incline(arm,.15*forward+swing,0,s*(.165-.065*forward),w*release);
      incline(fore,.30+1.065*forward+swing,0,s*.165,w*release);
      balance.copy(incline(hand,.22+.87*forward+swing,0,s*.14,w*release));
      point(hand,side.idle);
    }
    if(!weight)return;
    wrist.copy(c).applyMatrix4(inv);
    wrist.z+=.034*(1-hold);
    wrist.y+=.034*(1-hold)*(1-post);
    const depth=base.z-wrist.z;
    const pitch=clamp(.48+Math.atan2(wrist.y-base.y,Math.max(.21,depth)),-.36,1.45);
    // hand() in roof-ascent draws a released grip 10.5 cm inwards.
    // Use that displacement as the phase, including on reverse playback.
    const slide=release?clamp((RAIL_HALF-s*wrist.x)/.105,0,1):0;
    const angle=lerp(clamp(.49+Math.atan2(Math.max(.1,s*(wrist.x-base.x)),depth),.68,2.36),1.84,slide);
    basis.setFromAxisAngle(x,pitch).multiply(side.rungBasis);
    basis.slerp(tilt.setFromAxisAngle(y,-s*angle).multiply(postBasis),post);
    a.set(0,lerp(fit.bar[0],fit.post[0],post),s*(lerp(fit.bar[1],fit.post[1],post)+.023*(1-hold)));
    wrist.sub(a.applyQuaternion(basis));
    basis.multiply(turn.setFromAxisAngle(y,lerp(fit.bar[2],fit.post[2],post)));
    // Let the collarbone lift and protract with the higher hand.
    const lift=clamp((wrist.y-base.y)*1.8,-.26,.65);
    incline(shoulder,-.2,s*clamp(depth*.84,-.13,.65),s*(.17+lift),weight);
    pole.set(s*.62,-.83,.65);
    if(release){
      // Lift the little finger over the cap, then let the bent elbow
      // carry the hand forward. Blend wrist rotations in actor space.
      a.set(s*.285,.18,-.31).add(point(hips,b));
      wrist.lerp(a,slide);
      wrist.y+=(.060*(1-hold)+.365*slide)*(1-slide);
      wrist.lerp(side.idle,1-weight);
      solve(arm,fore,wrist,side.upper,side.lower,smoothstep(weight,0,.7),true);
      const grip=.35*(1-slide)+.65*weight;
      orient(hand,balance.slerp(basis,grip),1);
      return;
    }
    // Arc over the rung on the way in.
    const open=4*weight*(1-weight);
    wrist.lerp(side.idle,1-weight);
    wrist.y+=(.193-.078*post)*open;
    wrist.x+=s*(.056-.193*post)*open;
    wrist.z+=.095*open*(1-post)*(1-smoothstep(weight,.84,.98));
    const influence=weight*(1.5-.5*weight);
    solve(arm,fore,wrist,side.upper,side.lower,influence,true);
    orient(hand,goal.copy(hand.neutral).slerp(basis,influence),smoothstep(weight,0,.22));
  }
  function apply(p:RoofPose,w:number){
    active=true;
    const lean=clamp(1.30*p.lean,0,.98),sway=clamp(p.sway,-.075,.075);
    const stride=clamp((p.footR.y-p.footL.y)*2.8,-1,1);
    const pull=clamp((p.handR.y-p.handL.y)*2.8,-1,1);
    for(const side of sides)point(side.hand,side.idle);
    incline(hips,-lean*.31,stride*.093,-sway,w);
    point(hips,pivot);
    // The first sandal leaves the last rung while both hands are on the
    // caps. The other sandal controls when the pelvis can move in.
    const bar=clamp(Math.max(p.footL.bar??1,p.footR.bar??1),0,1);
    const post=clamp(Math.min(p.handL.post,p.handR.post),0,1);
    const firstBar=clamp(Math.min(p.footL.bar??1,p.footR.bar??1),0,1);
    const crossing=post*(1-smoothstep(firstBar,.68,.77));
    const back=.134*bar;
    // Flex the loaded knee before the reaching foot drops. Once it lands,
    // track the actual floor offset as the physics root steps down.
    const ground=clamp(p.y-Math.min(p.footL.y,p.footR.y),0,PARAPET);
    const depth=lerp(ground,PARAPET,smoothstep(p.lean,.025,.055));
    const lower=1-smoothstep(p.lean,.065,.22);
    // A little flex at the last high step prevents a second upward kick.
    const crown=Math.max(p.handL.y,p.handR.y)-lerp(p.y,Math.max(p.footL.y,p.footR.y),.25);
    const brace=post*(1-smoothstep(crown,1.05,1.165));
    let height=.925+(.055-.087*brace)*bar-.90*crossing*lower*depth;
    for(const side of sides){
      sole(side,side.sign>0?p.footR:p.footL,side.sign>0?p.footL:p.footR,post);
      point(side.thigh,a).sub(pivot);a.x+=sway;a.z+=back;
      const horizontal=(a.x-side.ankle.x)**2+(a.z-side.ankle.z)**2;
      const limit=side.ankle.y-a.y+Math.sqrt(Math.max(.04,(side.thighLength+side.shin-.007)**2-horizontal));
      height=Math.min(height,limit)-Math.max(0,.054-Math.abs(height-limit))**2/.216;
    }
    visual.position.addScaledVector(a.set(sway,height,back).sub(pivot),w);
    root.updateMatrixWorld(true);
    incline(spine,-lean,stride*.035,sway,w);
    incline(mid,-lean*1.09,pull*.048,sway*1.5,w);
    incline(chest,-lean,pull*.095,sway,w);
    // Check the stone underfoot and raise the gaze on level ground.
    const glance=post*(1-smoothstep(firstBar,.42,1))*smoothstep(lean,0,.13);
    incline(neck,-lean*.26-.10*glance,pull*.045,0,w);
    incline(head,.15-.4*lean-.29*glance,pull*.035,0,w);
    for(const side of sides){
      const {sign:s,thigh,calf,foot,toe}=side;
      const c=s>0?p.footR:p.footL;
      const weight=w*clamp(c.weight,0,1);
      // Keep bent knees outside the next rung, then narrow the stance to
      // bring both sides of the robe between the two upright extensions.
      const flare=(c.bar??1)*smoothstep(p.lean,.30,.36);
      pole.set((.21+(s>0?.835:.43)*flare)*s,.19,-1);
      solve(thigh,calf,side.ankle,side.thighLength,side.shin,weight);
      orient(foot,side.shoe,weight);orient(toe,side.tip,weight);
      reach(side,s>0?p.handR:p.handL,w,lean,crossing,sway);
    }
    // Compensate for the heel arc when blending back to terrain IK.
    visual.position.y+=(.009+post*(.006+.010*w))*4*w*(1-w)*(1-bar);
    root.updateMatrixWorld(true);
  }
  return {restore,apply};
}
