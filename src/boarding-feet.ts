import * as THREE from 'three/webgpu';

/** Seven adjoining spans. The first three belong to the raised approach,
 * then a hinged board, a single horizontal tread, and two positions on the
 * actual duckboards. Points are in world metres. Phase counts spans,
 * settle is time in seconds after arriving at the last support. */
export type BoardingPath={
  phase:number;settle:number;backwards:boolean;steps:readonly THREE.Vector3[];
  pose:{yaw:number;roll:number;pitch:number};
};

const {smoothstep:s,lerp}=THREE.MathUtils;
const vec=()=>new THREE.Vector3();
type Leg={goal:THREE.Vector3;sign:number;gx:number;gz:number;floor:number;rough:boolean;
  pose:{lift:number;pitch:number;toe:number}};

export function boardingFeet(){
  const f=vec(),boatUp=vec(),side=vec(),deck=vec(),edge=vec(),from=vec(),to=vec(),normal=vec(),angle=new THREE.Euler();
  function along(a:THREE.Vector3,b:THREE.Vector3,out:THREE.Vector3){
    edge.subVectors(b,a);
    const k=-edge.y/Math.max(.001,edge.x*edge.x+edge.z*edge.z);
    out.set(edge.x*k,1,edge.z*k).normalize();
  }
  function fit(path:BoardingPath,leg:Leg,rear:THREE.Vector3,right:THREE.Vector3,tilt:THREE.Quaternion,weight:number){
    const {steps:p,pose:q,phase:t,backwards}=path;
    // Walk the physical steps in reverse on the way back, swapping the
    // lead foot as the actor now faces the pier.
    const front=leg.sign===(backwards?-1:1);
    angle.set(q.roll,q.yaw,q.pitch,'YXZ');
    f.set(1,0,0).applyEuler(angle);
    side.set(0,0,1).applyEuler(angle);
    boatUp.set(0,1,0).applyEuler(angle);
    along(p[4],p[3],deck);
    // The outboard foot lands on the folding tread, the other foot
    // goes from the ramp to the duckboards. Then pivot to the helm.
    let u=0,ramp=false,settle=false;
    if(front){
      from.copy(p[3]).lerp(p[4],.088).addScaledVector(f,.082);
      if(t<5){
        to.copy(p[5]).addScaledVector(f,.078).addScaledVector(side,-.043);u=s(t,3.53,4.85);
        normal.copy(deck).lerp(boatUp,u).normalize();
      }else{
        from.copy(p[5]).addScaledVector(f,.078).addScaledVector(side,-.043);
        to.copy(p[7]).addScaledVector(f,.034).addScaledVector(side,.111);
        u=s(t,5.89,6.63);normal.copy(boatUp);
      }
    }else{
      from.copy(p[4]).lerp(p[3],.216).addScaledVector(f,-.082);
      if(t<3.64){
        to.copy(from);ramp=true;
        from.copy(p[3]).lerp(p[2],.26).addScaledVector(f,-.061);
        u=s(t,2.68,3.55);along(p[2],p[3],normal);normal.lerp(deck,u).normalize();
      }else if(t<6){
        to.copy(p[6]).addScaledVector(f,-.045).addScaledVector(side,-.072);u=s(t,4.85,5.88);
        normal.copy(deck).lerp(boatUp,u).normalize();
      }else{
        settle=true;from.copy(p[6]).addScaledVector(f,-.045).addScaledVector(side,-.072);
        to.copy(p[7]).addScaledVector(f,-.017).addScaledVector(side,-.109);
        u=s(t,6.58,7);normal.copy(boatUp);
      }
    }
    const swing=Math.sin(Math.PI*u);
    const descent=!ramp&&!settle;
    // Move the heel clear of the upper lip before lowering the foot.
    const height=lerp(from.y,to.y,descent?u*u:u);
    from.lerp(to,descent?1-(1-u)**1.66:u);
    from.y=height;
    // Clear the small fasteners on the step, then roll onto the sole.
    const arch=ramp?.112:settle?.034:front&&t>5?.110:.078;
    const lift=.003+arch*swing;
    const pitch=descent?swing*(backwards?.42:-.38):0;
    const roll=.102*Math.sin(pitch)+(pitch>0?.052:-.137)*(1-Math.cos(pitch));
    // The neutral sandal is centred 66 mm ahead of the ankle.
    const dx=rear.x*(.066+roll)-right.x*.019*leg.sign,dz=rear.z*(.066+roll)-right.z*.019*leg.sign;
    const gx=-normal.x/normal.y,gz=-normal.z/normal.y;
    from.x+=dx;from.z+=dz;from.y+=dx*gx+dz*gz;
    const v=leg.pose;
    leg.goal.lerp(from,weight);
    leg.floor=lerp(leg.floor,from.y,weight);
    leg.gx=lerp(leg.gx,gx,weight);leg.gz=lerp(leg.gz,gz,weight);
    tilt.setFromUnitVectors(up,edge.set(-leg.gx,1,-leg.gz).normalize());
    v.pitch=lerp(v.pitch,pitch,weight);v.toe=lerp(v.toe,pitch*.82,weight);
    v.lift=lerp(v.lift,lift,weight);
    if(t<3.12){
      // Open the stance briefly around the dog-leg in the gangway.
      const change=Math.sin(weight*Math.PI),shift=.026*change*leg.sign;
      leg.goal.addScaledVector(right,shift);
      leg.floor+=shift*(leg.gx*right.x+leg.gz*right.z);
      v.lift+=(front?.006:.008)*change;
    }
    leg.rough=false;
  }
  const up=vec().set(0,1,0);
  function weight(p?:BoardingPath){
    if(!p||p.steps.length!==8)return 0;
    // Let the first braking step settle before giving the idle clip
    // control again. Otherwise it can pull one ankle across the other.
    const time=p.settle-(p.backwards?0:.17);
    return s(p.phase,2.51,3.12)*(1-s(time,0,.21));
  }
  return {fit,weight};
}
