import * as THREE from 'three/webgpu';
import {BOATS,boatPose} from './harbor-fleet.ts';
import {ThreadMesh,along,type Point3} from './harbor-mesh.ts';
import type {WaveSample} from './lake-surface.ts';
import {PortraitActor} from './portrait-actor.ts';
import type {PortraitLibrary} from './portrait-geometry.ts';
import type {ResidentPose} from './resident-actor.ts';
import type {Vec2} from './missions.ts';

/** The six vessels under way and one at anchor. The launch channel,
 * the player hull and the narrative boat all stay clear. */
export const WATCH=[
  [5,'pescador',3,1.71],[7,'oleiro',5,1.67],[8,'pescador',2,1.79],
  [9,'oleiro',0,1.74],[11,'pescador',6,1.69],[14,'oleiro',7,1.77],[15,'pescador',4,1.73],
] as const;
const angle=(v:number)=>Math.atan2(Math.sin(v),Math.cos(v));
const smooth=THREE.MathUtils.smoothstep;

type Existing={portraits:Pick<PortraitLibrary,'models'>};
type Gesture=ResidentPose['gesture'];
type Sailor=ReturnType<typeof dress>;

/** The material instances own only a distance fade. The village retains
 * the geometry, textures and their lifetimes. Alpha hash preserves opaque
 * depth, including the post-processing and the reflected image. */
function dress(model:PortraitActor){
  const copies=model.meshes.map((mesh,i)=>{
    const original=model.model.surfaces[i],mat=original.clone();
    mat.alphaHash=true;
    mesh.material=mat;
    return {mat,original,version:original.version};
  });
  const frame=new THREE.Group();
  frame.name='Tripulante de pesca';
  frame.add(model.root);
  let cord:ThreadMesh|undefined;
  const v=new THREE.Vector3();
  const hand=(index:number):Point3=>{
    // The line goes through the palm, between the wrist and first knuckle.
    const a=model.bones[index].getWorldPosition(v);
    const x=a.x,y=a.y,z=a.z;
    model.bones[index+1].getWorldPosition(v);
    v.set(.35*x+.65*v.x,.35*y+.65*v.y,.35*z+.65*v.z);
    frame.worldToLocal(v);return [v.x,v.y,v.z];
  };
  function line(blend:number){
    if(blend<.03){if(cord)cord.obj.visible=false;return;}
    if(!cord){
      cord=new ThreadMesh(18,'Recolha da linha de pesca');
      frame.add(cord.obj);
    }
    frame.updateMatrixWorld(true);
    cord.obj.visible=true;
    const chain:Point3[]=[[-1.48,.759,-.991],hand(14),hand(26),[-1.12,.474,.43]];
    cord.reset();
    for(let i=0;i<3;i++){
      let prev=chain[i];
      for(let j=1;j<=6;j++){
        const u=j/6,next=along(chain[i],chain[i+1],u);
        next[1]-=(i===1?.081:.103)*4*u*(1-u);
        cord.draw(prev,next,.012*blend);prev=next;
      }
    }
    cord.upload();
  }
  function opacity(level:number){
    for(const m of copies){
      // The close-up normal maps can arrive after the street silhouette.
      if(m.version!==m.original.version){
        m.mat.copy(m.original);m.mat.alphaHash=true;m.mat.needsUpdate=true;
        m.version=m.original.version;
      }
      m.mat.opacity=level;
    }
  }
  function dispose(){
    for(const {mat} of copies)mat.dispose();
    if(cord){
      cord.obj.geometry.dispose();
      const m=cord.obj.material;
      if(Array.isArray(m))m.forEach(x=>x.dispose());else m.dispose();
    }
    model.dispose();frame.removeFromParent();
  }
  return {model,frame,line,opacity,dispose,began:0,elapsed:.14,look:0,work:0,greet:0,
    gesture:'idle' as Gesture,near:false,fade:0,range:0};
}

export function fishingCrew(group:THREE.Group,mobile:boolean,sample:WaveSample){
  let library:Existing['portraits']|null=null;
  const active=new Map<number,Sailor>();
  const horizon=mobile?78:143;
  let last=0;
  function dispose(){
    for(const actor of active.values())actor.dispose();
    active.clear();library=null;
  }
  function attach(residents:Existing,signal:AbortSignal){
    if(signal.aborted||library)return;
    library=residents.portraits;
    signal.addEventListener('abort',dispose,{once:true});
  }
  function update(time:number,p:Vec2){
    if(!library)return;
    const dt=THREE.MathUtils.clamp(time-last,0,.5);
    last=time;
    for(const [id,name,palette,height] of WATCH){
      const b=BOATS[id];
      let actor=active.get(id);
      if(Math.hypot(p.x-b.x,p.z-b.z)>horizon+(b.drift??0)){
        if(actor){actor.frame.visible=false;actor.near=false;}
        continue;
      }
      const pose=boatPose(b,time,id,sample);
      const d=Math.hypot(p.x-pose.x,p.z-pose.z);
      if(d>=horizon){
        if(actor){actor.frame.visible=false;actor.near=false;}
        continue;
      }
      if(!actor){
        const mesh=library.models.get(name);
        if(!mesh)continue;
        actor=dress(new PortraitActor(mesh,palette));
        actor.began=time;
        group.add(actor.frame);active.set(id,actor);
      }
      const {frame,model}=actor;
      actor.range=d;
      actor.fade=(1-smooth(d,horizon*.73,horizon))*smooth(time-actor.began,0,.89);
      frame.visible=actor.fade>.001;
      if(!frame.visible)continue;
      actor.opacity(actor.fade);
      // Match the hull's transform, including scale, heave and both angles.
      frame.position.set(pose.x,pose.y,pose.z);
      frame.rotation.set(pose.roll,pose.yaw,pose.pitch,'YXZ');
      frame.scale.setScalar(b.scale);
      actor.elapsed+=dt;
      if(d>22&&actor.elapsed<(d>51?.135:.072))continue;
      const step=actor.elapsed;
      actor.elapsed=0;
      const phase=id*1.986;
      actor.greet=Math.max(0,actor.greet-step);
      if(!actor.near&&d<13.4){actor.near=true;actor.greet=1.38;}
      if(d>19)actor.near=false;
      const working=Math.sin((time+phase*2)*(.47+.022*(id%5)))>-.16;
      actor.gesture=actor.greet>0?'greet':working?'work':'idle';
      const toPlayer=angle(Math.atan2(p.x-pose.x,pose.z-p.z)+pose.yaw-Math.PI/2);
      const focus=actor.near?THREE.MathUtils.clamp(toPlayer,-1,1):.17*Math.sin(phase+time*.78);
      actor.look=THREE.MathUtils.damp(actor.look,focus,4.8,step);
      const heading=Math.PI/2+.24*actor.look;
      model.update({
        // The same 176 mm duckboards are present at both hull LODs. The
        // skinned sandal minima differ from zero by at most five millimetres.
        x:-1.79,y:.174,z:0,height:height/b.scale,build:.945+(id%4)*.035,heading,
        speed:0,stride:0,time,phase,look:actor.look,gesture:actor.gesture,
        attention:actor.greet>0?3.4:0,lod:d<(mobile?7.3:10)?0:1,
      },step,d);
      actor.work=THREE.MathUtils.damp(actor.work,actor.gesture==='work'?1:0,7,step);
      actor.line(actor.work*(1-smooth(d,14,mobile?19:22)));
    }
  }
  function snapshot(){
    return {planned:WATCH.length,
      onDeck:[...active].filter(([,a])=>a.frame.visible).map(([id,a])=>({
        id,pose:a.gesture,model:a.model.model.spec.id,fade:a.fade,distance:a.range,lod:a.model.lod,
      })),
    };
  }
  return {attach,update,snapshot};
}
