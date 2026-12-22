import * as THREE from 'three/webgpu';
import {fixturePoint,WORK_SECONDS,type Household} from './household.ts';
import {MILL_PIN,gripHeight,millAngle,millJoint,restingLever,type MillLever} from './domestic-pose-mill.ts';
import type {FixtureKind} from './dwelling-plan.ts';
import type {Door} from './village-physics.ts';

const {clamp,smoothstep}=THREE.MathUtils;
const up=new THREE.Vector3(0,1,0);
const vector=()=>new THREE.Vector3();
const world=(joint:THREE.Bone)=>joint.getWorldPosition(vector());
const stance=(joint:THREE.Bone)=>joint.getWorldQuaternion(new THREE.Quaternion());
const angle=(v:THREE.Vector3)=>Math.atan2(v.x,-v.z);
const heading=(root:THREE.Group)=>angle(new THREE.Vector3(0,0,-1).applyQuaternion(root.getWorldQuaternion(new THREE.Quaternion())));
const wrap=(radians:number)=>Math.atan2(Math.sin(radians),Math.cos(radians));
const plane=(v:THREE.Vector3)=>v.clone().setY(0);
// The licensed palms and phalanges are not mirror images. Grip offsets
// are in metres in each wrist's local frame; closure angles are in radians.
const fit={
  right:{height:.1232,inset:.0467,pitch:.3955,slant:.1945,thumb:[.401,-.653],
    fingers:[[1.068,.272],[.576,.263],[.212,.229],[.709,1.154]]},
  left:{height:.1251,inset:-.0458,pitch:.3782,slant:.2115,thumb:[.505,-.627],
    fingers:[[.89,.404],[.512,.28],[.861,1.012],[.611,.87]]},
} as const;
type Arm={shoulder:THREE.Bone;arm:THREE.Bone;fore:THREE.Bone;hand:THREE.Bone;side:number;
  fingers:THREE.Bone[][];thumb:THREE.Bone|undefined};
type Action=FixtureKind|'door';
type Activity={id:string;kind:Action;door:Door;point:THREE.Vector3;origin:THREE.Vector3;
  rot:number;arm:Arm;elapsed:number;duration:number;press:boolean;facing:number;distance:number};
const duration:Record<Action,number>={
  mill:WORK_SECONDS.mill,oven:1.48,grain:1.12,lamp:.95,water:1.17,door:.72,mat:.96,
};

function rotation(joint:THREE.Bone,worldRotation:THREE.Quaternion){
  const parent=joint.parent!.getWorldQuaternion(new THREE.Quaternion());
  joint.quaternion.copy(parent.invert().multiply(worldRotation).normalize());
}
function rotate(joint:THREE.Bone,axis:THREE.Vector3,radians:number){
  rotation(joint,new THREE.Quaternion().setFromAxisAngle(axis,radians).multiply(stance(joint)));
}

/** Rotate about the real joint-to-child vector. No bind-pose translation,
 * root, leg, foot placement, skin weight or bone scale is ever changed. */
function aim(bone:THREE.Bone,child:THREE.Bone,end:THREE.Vector3){
  const start=world(bone),a=world(child).sub(start).normalize(),b=end.clone().sub(start).normalize();
  rotation(bone,new THREE.Quaternion().setFromUnitVectors(a,b).multiply(stance(bone)));
}

/** The two links meet at the intersection of the shoulder and wrist spheres.
 * Retain some elbow bend and a lateral pole, including at maximum extension. */
function reach(a:Arm,wrist:THREE.Vector3,forward:THREE.Vector3,right:THREE.Vector3){
  const start=world(a.arm),elbow=world(a.fore);
  const u=elbow.distanceTo(start),v=elbow.distanceTo(world(a.hand));
  const axis=wrist.clone().sub(start);
  const length=clamp(axis.length(),Math.abs(u-v)+.04,u+v-.004);
  if(axis.lengthSq()<1e-8)axis.copy(forward);
  axis.normalize();
  const along=(u*u+length*length-v*v)/(2*length);
  const out=Math.sqrt(Math.max(0,u*u-along*along));
  const pole=right.clone().multiplyScalar(.49*a.side).addScaledVector(up,-.82).addScaledVector(forward,-.79);
  pole.addScaledVector(axis,-pole.dot(axis)).normalize();
  const target=start.clone().addScaledVector(axis,length);
  aim(a.arm,a.fore,elbow.copy(start).addScaledVector(axis,along).addScaledVector(pole,out));
  aim(a.fore,a.hand,target);
}

/** A short, reversible layer over the authored walk and standing pose.
 * Call restore before the actor mixer and update after higher-priority
 * gestures. Start only on a successful household action. */
export class DomesticPose {
  private root:THREE.Group;
  private life:Household;
  private layers:{node:THREE.Bone;rest:THREE.Quaternion;last:THREE.Quaternion}[]=[];
  private active:Activity|null=null;
  private arms:Arm[]=[];
  private core:THREE.Bone[]=[];
  private applied=false;
  private release:{elapsed:number;weight:number;shaft:MillLever|null}|null=null;
  private weight=0;
  private error:number|null=null;
  private shaft:MillLever|null=null;
  get lever(){return this.shaft;}

  constructor(root:THREE.Group,life:Household){
    this.root=root;this.life=life;
    const joint=(name:string)=>{
      const b=(root.getObjectByName('mixamorig'+name)??root.getObjectByName('mixamorig:'+name)) as THREE.Bone|undefined;
      if(!b?.isBone||!b.parent)return undefined;
      this.layers.push({node:b,rest:b.quaternion.clone(),last:b.quaternion.clone()});
      return b;
    };
    for(const name of ['Spine','Spine1','Spine2','Neck','Head']){
      const b=joint(name);
      if(!b||this.core.length&&b.parent!==this.core.at(-1))return;
      this.core.push(b);
    }
    for(const side of [-1,1]){
      const prefix=side===1?'Right':'Left';
      const shoulder=joint(prefix+'Shoulder'),arm=joint(prefix+'Arm');
      const fore=joint(prefix+'ForeArm'),hand=joint(prefix+'Hand');
      if(!shoulder||!arm||!fore||!hand||shoulder.parent!==this.core[2]||
          arm.parent!==shoulder||fore.parent!==arm||hand.parent!==fore)return;
      const upper=world(arm).distanceTo(world(fore)),lower=world(fore).distanceTo(world(hand));
      if(!(upper>.21&&upper<.34&&lower>.19&&lower<.31))return;
      const fingers=['Index','Middle','Ring','Pinky'].map(finger=>{
        const links:THREE.Bone[]=[];
        for(let j=1;j<=3;j++){
          const next=joint(prefix+'Hand'+finger+j);
          if(!next||next.parent!==(links.at(-1)??hand))break;
          links.push(next);
        }
        return links;
      });
      const thumb=joint(prefix+'HandThumb1');
      this.arms.push({arm,fore,hand,side,shoulder,fingers,thumb:thumb?.parent===hand?thumb:undefined});
    }
  }

  restore(){
    if(!this.applied)return;
    for(const {node,rest} of this.layers)node.quaternion.copy(rest);
    this.applied=false;
  }

  start(id:string){
    if(this.arms.length!==2)return;
    const [tag,home]=id.split(':'),door=this.life.physics.doors.get(Number(home));
    if(!door||!Object.hasOwn(duration,tag))return;
    const kind=tag as Action,b=door.home.plan;
    const f=door.home.fixtures.find(item=>item.kind===kind);
    const origin=this.root.getWorldPosition(vector());
    if(kind!=='door'&&(!f||this.life.physics.at(origin.x,origin.z)!==door.home))return;
    if(kind==='mill'&&(this.life.job?.kind!=='mill'||this.life.job.house!==door.home.id))return;
    const target=f?fixturePoint(door.home,f):door.leaf;
    const point=vector().set(target.x,b.y,target.z);
    const offset=plane(point.clone().sub(origin));
    const distance=offset.length();
    const facing=heading(this.root),turn=wrap(angle(offset)-facing);
    if(distance>1.9||distance<.14||Math.abs(turn)>1.42)return;
    if(kind!=='door'&&!this.life.physics.clearLine(origin,point))return;
    const arm=this.arms[turn<-.19?0:1];
    const rot=f?b.rot+Math.atan2(-f.x,-f.z):door.leaf.rot;
    const press=kind==='mill'&&distance>=.645&&distance<=1.215&&Math.abs(turn)<.72;
    const elapsed=this.active?.id===id&&!this.release?Math.min(.32,this.active.elapsed):0;
    this.active={id,door,kind,point,origin,rot,arm,elapsed,duration:duration[kind],press,facing,distance};
    this.release=null;
  }

  private grip(a:Activity,progress:number,forward:THREE.Vector3,right:THREE.Vector3){
    const socket=millJoint(a.point,millAngle(a.rot,progress),vector());
    const offset=socket.clone().sub(a.point);
    const {distance}=a;
    // A long wooden handle pivots from the rotating socket. Its upper end
    // sweeps a smaller orbit than the stone. Keep its length constant.
    const x=.157*a.arm.side+.56*offset.dot(right);
    const z=.48+.195*(distance-.66)+.51*offset.dot(forward);
    const axis=plane(a.origin.clone().sub(socket)).addScaledVector(right,x).addScaledVector(forward,z);
    const grip=gripHeight(distance);
    axis.clampLength(0,grip*.843).divideScalar(grip);
    axis.y=Math.sqrt(1-axis.lengthSq());
    const target=socket.clone().addScaledVector(axis,grip);
    const display=restingLever(a.rot,vector()).lerp(axis,this.weight).normalize();
    this.shaft={house:a.door.home.id,axis:display};
    return {target,axis,far:clamp(.5+.5*offset.dot(forward)/MILL_PIN.radius,0,1)};
  }

  private gesture(a:Activity,forward:THREE.Vector3,right:THREE.Vector3,progress:number){
    const target=a.point.clone();
    // Approach the cool rim of the oven and the side of the lamp. The
    // palm never aims into the flame. An open leaf carries its own pull.
    if(a.kind==='door'){
      const leaf=a.door.leaf;
      const x=leaf.hx*.66;
      const c=Math.cos(leaf.rot),s=Math.sin(leaf.rot);
      // Keep the original side throughout the sweep. A passer-by near
      // the tip can cross the moving door plane without crossing its leaf.
      const outside=(a.origin.x-a.point.x)*Math.sin(a.rot)+(a.origin.z-a.point.z)*Math.cos(a.rot)>0;
      const z=outside ? .19 : -.15;
      return target.set(leaf.x+x*c+z*s,target.y+1.05,leaf.z-x*s+z*c);
    }
    const lift=Math.sin(Math.PI*progress);
    if(a.kind==='oven')target.addScaledVector(forward,-.285).y+=1.22-.07*lift;
    if(a.kind==='lamp')target.addScaledVector(forward,-.218).addScaledVector(right,.094*a.arm.side).y+=.88;
    if(a.kind==='water')target.addScaledVector(forward,-.105).y+=.95-.112*lift;
    if(a.kind==='grain')target.addScaledVector(forward,-.14).y+=.835-.159*lift;
    if(a.kind==='mill')target.addScaledVector(forward,-.17).y+=1.045;
    return target;
  }

  private animate(a:Activity,progress:number){
    const forward=plane(a.point.clone().sub(a.origin)).normalize(),right=vector().crossVectors(forward,up);
    const turn=wrap(angle(forward)-a.facing);
    const grip=a.press?this.grip(a,progress,forward,right):null;
    const {arm,kind,distance}=a;
    const other=this.arms.find(b=>b!==arm)!;
    const target=grip?.target??this.gesture(a,forward,right,progress);
    const [spine,mid,chest,neck,head]=this.core;
    const lean=grip ? .147+clamp(distance-.66,0,.56)*.48+grip.far*.5 :
      ({water:.53,grain:.66,lamp:.38,oven:.25,door:.092,mill:.216,mat:.15})[kind];
    const gaze=clamp(Math.atan2(a.origin.y+1.53-(kind==='mill'?a.point.y+.69:target.y),distance),.13,.875);
    rotate(spine,up,-turn*.53);
    rotate(spine,right,-lean*.59);rotate(mid,right,-lean*.25);rotate(chest,right,-lean*.16);
    rotate(neck,up,-turn*.29);
    rotate(neck,right,(lean-gaze)*.6);rotate(head,right,(lean-gaze)*.4);
    // Let the free arm hang beside the tunic as the upper body bends.
    rotate(other.arm,right,lean*.78);
    if(kind==='mat'||Math.abs(turn)>1.06){rotate(arm.arm,right,lean*.78);return;}
    rotate(arm.shoulder,up,arm.side*(grip ? .24+.31*grip.far : .17));
    const axis=grip?.axis??up;
    const y=forward.clone();
    y.addScaledVector(axis,-axis.dot(y)).normalize();
    const z=vector().crossVectors(axis,y);
    const config=arm.side===1?fit.right:fit.left;
    const q=new THREE.Quaternion().setFromRotationMatrix(new THREE.Matrix4().makeBasis(axis,y,z));
    q.multiply(new THREE.Quaternion().setFromAxisAngle(new THREE.Vector3(0,0,1),
      grip ? config.slant : kind==='door' ? .14 : kind==='oven' ? .165 : .55));
    if(grip)q.multiply(new THREE.Quaternion().setFromAxisAngle(up,config.pitch));
    const contact=grip?new THREE.Vector3(.003,config.height,config.inset):new THREE.Vector3(0,.158,.023*arm.side);
    const wrist=target.clone().sub(contact.clone().applyQuaternion(q));
    reach(arm,wrist,forward,right);
    if(!grip){
      // Let a passing handle go instead of hyperextending the wrist.
      const hand=up.clone().applyQuaternion(q),fore=world(arm.hand).sub(world(arm.fore)).normalize();
      const bend=hand.angleTo(fore);
      if(bend>.84)q.premultiply(new THREE.Quaternion().slerp(
        new THREE.Quaternion().setFromUnitVectors(hand,fore),1-.84/bend));
    }
    rotation(arm.hand,q);
    if(grip){
      for(const [digit,finger] of arm.fingers.entries())for(const [i,joint] of finger.entries())
        rotate(joint,axis,arm.side*(config.fingers[digit][i]??.23));
      if(arm.thumb){
        rotate(arm.thumb,axis,config.thumb[0]*arm.side);
        rotate(arm.thumb,z,config.thumb[1]);
      }
      this.error=world(arm.hand).add(contact.applyQuaternion(stance(arm.hand))).distanceTo(target);
    }
  }

  private stop(){
    this.active=this.release=null;this.weight=0;this.error=this.shaft=null;
  }

  update(dt:number,speed:number,blocked:boolean){
    this.restore();
    const a=this.active;
    if(!a)return;
    if(blocked||!Number.isFinite(dt)||!Number.isFinite(speed)){this.stop();return;}
    const elapsed=clamp(dt,0,.12);
    const moved=this.root.getWorldPosition(vector()).distanceTo(a.origin);
    const turned=Math.abs(wrap(heading(this.root)-a.facing));
    if(moved>1||!this.release&&turned>1.2){this.stop();return;}
    const job=this.life.job;
    if(!this.release&&(speed>.06||moved>.05||turned>.06||a.kind==='mill'&&
        (job?.kind!=='mill'||job.house!==a.door.home.id))){
      if(this.weight===0){this.stop();return;}
      this.release={elapsed:0,weight:this.weight,shaft:this.shaft};
    }
    if(this.release&&(this.release.elapsed+=elapsed)>=.17){this.stop();return;}
    const progress=a.kind==='mill'&&job?.kind==='mill'
      ?clamp(1-job.remaining/WORK_SECONDS.mill,0,1)
      :clamp((a.elapsed+=elapsed)/a.duration,0,1);
    if(progress>=1){this.stop();return;}
    for(const {node,rest} of this.layers)rest.copy(node.quaternion);
    if(this.release){
      const {shaft,weight}=this.release;
      const t=smoothstep(this.release.elapsed,0,.17);
      for(const {node,last} of this.layers)node.quaternion.slerp(last,1-t);
      if(shaft)this.shaft={house:shaft.house,axis:shaft.axis.clone().lerp(restingLever(a.rot,vector()),t).normalize()};
      this.weight=weight*(1-t);this.error=null;
    }else{
      this.weight=smoothstep(progress,0,a.kind==='mill' ? .175 : .335)*
        (1-smoothstep(progress,a.kind==='mill' ? .825 : .616,1));
      this.shaft=null;this.error=null;
      this.animate(a,progress);
      for(const {node,rest,last} of this.layers){
        node.quaternion.slerp(rest,1-this.weight);
        last.copy(node.quaternion);
      }
    }
    this.applied=true;
    this.root.updateMatrixWorld(true);
  }

  diagnostics(){
    return {available:this.arms.length===2,action:this.active?.id??null,
      hand:this.active?(this.active.arm.side===1?'right':'left'):null,
      weight:this.weight,engaged:!!this.shaft&&this.weight===1&&!this.release,
      contactError:this.weight===1?this.error:null};
  }
}
