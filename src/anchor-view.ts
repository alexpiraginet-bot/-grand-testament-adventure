import {Euler,Matrix4,Quaternion,Vector3,type PerspectiveCamera} from 'three/webgpu';
import type {AnchorVisit} from './anchor-visit.ts';

export function anchorLens(point:{x:number;y:number;z:number}){
  const eye=new Vector3(),aim=new Vector3(),basis=new Matrix4(),orientation=new Quaternion();
  return (camera:PerspectiveCamera,visit:AnchorVisit,reduced:boolean)=>{
    if(!visit.blend)return false;
    // A deliberate close look. Keep the player's lens and orbit untouched
    // so releasing or pausing never needs to restore old viewport values.
    const w=reduced?Number(visit.blend>=.75):visit.blend;
    const narrow=camera.aspect<1;
    aim.copy(point);
    if(visit.tying){
      aim.x+=.315;aim.z+=narrow?.04:.15;aim.y+=narrow?.97:.75;
      eye.set(narrow?-2.96:-3.14,narrow?.79:.98,narrow?2.78:1.24).add(aim);
    }else{
      aim.x+=.115;aim.z-=.035;aim.y+=.04;
      if(narrow)eye.set(-.79,1.05,.01);
      else eye.set(-.12,.81,-.6);
      eye.add(aim);
    }
    basis.lookAt(eye,aim,camera.up);
    orientation.setFromRotationMatrix(basis);
    camera.position.lerp(eye,w);
    camera.quaternion.slerp(orientation,w);
    // The stone inspection takes the swimmer's point of view. For the
    // separate knot animation both the avatar and hand must stay in shot.
    return !visit.tying&&w>.34;
  };
}

type Pose={x:number;y:number;z:number;roll:number;yaw:number;pitch:number};
/** A short detail shot during the fisherman's reply. Cut directly on the
 * gesture so that the camera can never traverse the hull. Only offered to
 * a stationary player using auto framing. Any input gives the camera back. */
export function sternLens(){
  const eye=new Vector3(),aim=new Vector3(),turn=new Euler();
  let start:number|null=null,detail=false;
  return {
    begin(t:number){start=t;detail=false;},
    reset(){start=null;detail=false;},
    get visible(){return detail;},
    draw(camera:PerspectiveCamera,t:number,read:()=>Pose,scale:number,allowed:boolean){
      detail=false;
      if(start===null)return false;
      const age=t-start;
      if(!allowed||age<0||age>3.68){start=null;return false;}
      if(age<1.32)return false;
      const pose=read(),narrow=camera.aspect<1;
      turn.set(pose.roll,pose.yaw,pose.pitch,'YXZ');
      aim.set(-4.17,1.062,0).multiplyScalar(scale).applyEuler(turn).add(pose);
      eye.set(narrow?-5.36:-5.16,1.33,narrow?-.7:-.57).multiplyScalar(scale).applyEuler(turn).add(pose);
      if(eye.y<.34){start=null;return false;}
      camera.position.copy(eye);camera.lookAt(aim);
      detail=true;
      return true;
    },
  };
}
