import {MathUtils,Quaternion,Vector3,type Bone,type BufferGeometry,type Skeleton} from 'three/webgpu';
import type {Vec2} from './missions.ts';
import type {ResidentPose} from './resident-actor.ts';

export type GuidePose={phase:'greet'|'out'|'wait'|'there';t:number;target:Vec2;hero:Vec2};

const {smoothstep,clamp,lerp}=MathUtils;
const X=new Vector3(1,0,0),Y=new Vector3(0,1,0),down=new Vector3(0,-1,0);
const bearing=(p:ResidentPose,to:Vec2)=>{
  const a=p.heading-Math.atan2(to.x-p.x,p.z-to.z);
  return Math.atan2(Math.sin(a),Math.cos(a));
};
const pulse=(t:number,a:number,b:number,c:number,d:number)=>smoothstep(t,a,b)*(1-smoothstep(t,c,d));

// Each detailed body has a different A-pose. The small rig ends at the
// elbow, with the entire hand weighted to that forearm. Measure a common
// fingertip axis once when a resident starts guiding.
function arm(skeleton:Skeleton,body:BufferGeometry,side:number){
  const hd=skeleton.bones.length===31;
  const k=hd?(side>0?12:24):(side>0?6:11);
  const elbow=new Vector3().setFromMatrixPosition(skeleton.boneInverses[k+1]).negate();
  const {skinIndex,position}=body.attributes;
  const tip=new Vector3(),point=new Vector3();
  let best=0;
  for(let i=0;i<position.count;i++){
    const j=skinIndex.getX(i);
    if(j<k+1||j>k+(hd?4:1))continue;
    point.fromBufferAttribute(position,i).sub(elbow);
    const d=point.lengthSq();
    if(d>best&&point.y<-.18){tip.copy(point);best=d;}
  }
  return {side,k,tip,align:new Quaternion().setFromUnitVectors(tip.clone().normalize(),down)};
}
type Arm=ReturnType<typeof arm>;
const shapes=new WeakMap<BufferGeometry,{left:Arm;right:Arm}>();
function arms(skeleton:Skeleton,body:BufferGeometry){
  let pair=shapes.get(body);
  if(!pair){
    pair={left:arm(skeleton,body,1),right:arm(skeleton,body,-1)};
    shapes.set(body,pair);
  }
  return pair;
}

// All chains below are in the model frame (+Z forward, +X left).
// Translate only the virtual endpoint, keeping joint lengths unchanged.
function liftArm(b:Bone[],a:Arm,m:GuideMotion,scale:number){
  const {k,side,tip,align}=a;
  const shoulder=new Vector3(),torso=new Quaternion();
  for(let i:Bone=b[k];i.isBone;i=i.parent as Bone){
    shoulder.applyQuaternion(i.quaternion).add(i.position);
    if(i!==b[k])torso.premultiply(i.quaternion);
  }
  const local=torso.clone().invert(),rest=b[k+1].position;
  const across=Math.abs(Math.sin(m.aim));
  const tuck=.065*smoothstep(tip.length()*scale,.394,.511);
  const z=lerp(.091,Math.max(shoulder.z-.164,.022-.22*across-tuck),m.point*smoothstep(m.weight,.20,.90));
  const x=side*(.222-.037*across*m.point)-shoulder.x;
  const axis=new Vector3(x,0,z-shoulder.z);
  axis.y=-Math.sqrt(Math.max(.015,rest.lengthSq()-axis.lengthSq()));
  const goal=new Quaternion().setFromUnitVectors(rest.clone().normalize(),axis.normalize().applyQuaternion(local));
  b[k].quaternion.slerp(goal,m.weight);
  // Sweep around the loose hem before bending the elbow.
  b[k].rotation.z+=side*.224*pulse(m.weight,0,.13,.4,.91);
  const upper=torso.clone().multiply(b[k].quaternion);
  const elbow=rest.clone().applyQuaternion(upper).add(shoulder);
  const aim=Math.atan2(Math.sin(m.aim)*m.distance-elbow.x*scale,Math.cos(m.aim)*m.distance-elbow.z*scale);
  const yaw=lerp(side*(-.17-.20*m.curl),aim,m.point);
  // Aim through the elbow. On a broad frame the reach is limited by
  // lowering the hand a little, preserving its bearing to the well.
  const r=.510/scale,d=elbow.x*Math.sin(aim)+elbow.z*Math.cos(aim);
  const room=Math.sqrt(Math.max(0,d*d+r*r-elbow.x**2-elbow.z**2))-d;
  const pointPitch=Math.asin(clamp(room/tip.length(),.4,Math.sin(1.43+.06*m.curl)));
  const pitch=lerp(1.87+.61*m.curl,pointPitch,m.point);
  const roll=side*(.80+.25*m.curl);
  const fore=new Quaternion().setFromAxisAngle(Y,yaw)
    .multiply(goal.setFromAxisAngle(X,-pitch)).multiply(goal.setFromAxisAngle(Y,roll)).multiply(align);
  b[k+1].quaternion.slerp(upper.clone().invert().multiply(fore),m.weight);
  if(b.length===31){
    b[k+2].rotation.z-=side*.20*m.curl*m.weight*(1-m.point);
    b[k+3].rotation.z-=side*.29*m.curl*m.weight*(1-m.point);
  }
  // Keep the hand inside the walkway while it rises through horizontal.
  // Rotate the entire arm about the shoulder, never shorten a limb.
  const offset=tip.clone().applyQuaternion(b[k+1].quaternion).add(rest).applyQuaternion(upper);
  const radial=new Vector3(shoulder.x+offset.x,0,shoulder.z+offset.z);
  const excess=radial.length()-.512/scale;
  if(excess>0){
    axis.crossVectors(offset,radial.normalize());
    const angle=Math.min(.5,excess/Math.max(.1,axis.length()));
    goal.setFromAxisAngle(axis.normalize(),-angle);
    b[k].quaternion.copy(local.multiply(goal).multiply(upper));
  }
}

export class GuideMotion {
  owner:ResidentPose;
  left:Arm;
  right:Arm;
  phase?:GuidePose['phase'];
  side=-1;
  glance=-1;
  weight=0;
  gaze=0;
  nod=0;
  voice=0;
  point=0;
  curl=0;
  aim=0;
  distance=2;
  firstWait=true;
  constructor(p:ResidentPose,skeleton:Skeleton,body:BufferGeometry){
    this.owner=p;
    const pair=arms(skeleton,body);
    this.left=pair.left;this.right=pair.right;
  }
}

/** Layer on the fresh walking pose. A released guide eases back to the
 * walk. Pooled actors must never finish somebody else's gesture. */
export function guideGesture(state:GuideMotion|undefined,skeleton:Skeleton,body:BufferGeometry,p:ResidentPose,dt:number,scale:number){
  if(state?.owner!==p)state=undefined;
  const g=p.guidePose,b=skeleton.bones,hd=b.length===31;
  if(p.reaction||p.gesture!=='idle'||(!g&&!state))return;
  if(g&&!Number.isFinite(g.t+g.target.x+g.target.z+g.hero.x+g.hero.z))return;
  const m=state??new GuideMotion(p,skeleton,body);
  const blend=state?1-Math.exp(-17*dt):1;
  // A cancellation can interrupt a full reach. Keep its return as slow
  // as the planned release, even when walking resumes immediately.
  const follow=(a:number,x:number,speed:number)=>state?a+clamp((x-a)*blend,-speed*dt,speed*dt):x;
  let lift=0,nod=0,voice=0,gaze=0;
  if(g){
    const {t,phase}=g;
    const target=bearing(p,g.target),hero=bearing(p,g.hero);
    const aim=clamp(target,-1.04,1.04);
    const entered=m.phase!==phase;
    if(entered&&m.phase==='wait')m.firstWait=false;
    if(entered&&phase==='greet')m.firstWait=true;
    if(m.weight<.035&&phase!=='out'){
      const dir=phase==='wait'?hero:Math.atan2(Math.sin(target-hero),Math.cos(target-hero));
      m.side=Math.abs(dir)>.09?Math.sign(dir):Math.abs(target)>.08?Math.sign(target):-1;
    }
    // A follower immediately behind can cross the +/- PI seam each step.
    if(Math.abs(hero)>.12&&Math.abs(hero)<2.16)m.glance=Math.sign(hero);
    const glanceYaw=Math.abs(hero)>2.39?m.glance*1.22:clamp(hero,-1.22,1.22);
    let point=0,curl=0;
    gaze=glanceYaw;
    if(phase==='greet'){
      nod=.145*pulse(t,.61,.96,1.01,1.3);
      voice=pulse(t,1.13,1.23,1.93,2.05);
      lift=pulse(t,.61,1.08,1.67,2.08);
      curl=pulse(t,.76,1.06,1.14,1.62);
      point=.78*smoothstep(t,1.09,1.67);
      gaze=lerp(glanceYaw,aim,smoothstep(t,1.25,1.91))*smoothstep(t,0,.39);
    }else if(phase==='wait'){
      const u=t%4.25;
      lift=pulse(u,.086,.48,1.58,2.08);
      curl=pulse(u,.41,.68,.71,.97)+pulse(u,.98,1.24,1.30,1.58);
      nod=.073*pulse(u,.41,.71,.74,1.11);
      if(m.firstWait)voice=pulse(t,.5,.62,1.54,1.7);
    }else if(phase==='there'){
      lift=pulse(t,.22,.82,2.11,2.89)+.91*pulse(t,5.48,6.12,6.76,7.6);
      lift*=smoothstep(target*m.side,-.42,-.05)*(1-smoothstep(Math.abs(target),1,1.73));
      point=1;
      curl=pulse(t,.34,.73,1.07,1.68);
      voice=pulse(t,.15,.29,1.36,1.53);
      nod=.092*pulse(t,.62,.94,1.08,1.57)+.081*pulse(t,2.49,2.78,2.82,3.15);
      gaze=lerp(glanceYaw,aim,pulse(t,.06,.57,1.64,2.30)+pulse(t,5.26,5.82,6.87,7.77));
    }else{
      const glance=pulse(t%5.26,.4,.96,1.24,1.91);
      gaze=lerp(.32*aim,glanceYaw,glance);
    }
    m.phase=phase;
    if(lift>0||m.weight<.035){
      m.curl=follow(m.curl,curl,4.5);
      m.point=follow(m.point,point,3.4);
      m.aim=follow(m.aim,aim,3.8);
      m.distance=clamp(Math.hypot(g.target.x-p.x,g.target.z-p.z),1.18,7);
    }
    voice*=.034+.018*Math.sin(23*t)*Math.cos(6.1*t);
  }
  m.weight=follow(m.weight,lift,!g||g.phase==='out'?1.78:2.55);
  m.nod=lerp(m.nod,nod,blend);
  m.gaze=follow(m.gaze,gaze,3.8);
  m.voice=lerp(m.voice,voice,blend);
  if(!g&&Math.abs(m.gaze)+m.weight+m.nod+m.voice<.001)return;
  b[1].rotation.y+=m.gaze*(hd?.09:.26);
  b[1].rotation.x+=.22*m.nod;
  if(hd){
    b[2].rotation.y+=.10*m.gaze;
    b[3].rotation.y+=.12*m.gaze;
    b[4].rotation.y+=.18*m.gaze;
    b[6].rotation.x+=m.voice;
  }
  const head=b[hd?5:2].rotation;
  head.y+=m.gaze*(hd?.51:.74);
  head.x+=m.nod+.038*m.point*m.weight;
  if(m.weight>.001)liftArm(b,m.side>0?m.left:m.right,m,scale);
  return m;
}
