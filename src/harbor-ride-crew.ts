import * as THREE from 'three/webgpu';
import {BOATS,boatPose} from './harbor-fleet.ts';
import {ThreadMesh,along,type Point3} from './harbor-mesh.ts';
import type {WaveSample} from './lake-surface.ts';
import {PortraitActor} from './portrait-actor.ts';
import {poseBody} from './portrait-pose.ts';
import type {PortraitLibrary} from './portrait-geometry.ts';
import type {ResidentPose} from './resident-actor.ts';
import type {Vec2} from './missions.ts';
import type {Target} from './interactions.ts';

/** The six vessels under way and one at anchor. The launch channel,
 * the player hull and the narrative boat all stay clear. */
export const WATCH=[
  [5,'pescador',3,1.71],[7,'oleiro',5,1.67],[8,'pescador',2,1.79],
  [9,'oleiro',0,1.74],[11,'pescador',6,1.69],[14,'oleiro',7,1.77],[15,'pescador',4,1.73],
] as const;
const angle=(v:number)=>Math.atan2(Math.sin(v),Math.cos(v));
const smooth=THREE.MathUtils.smoothstep;
const STERN=-1.79,BOARDS=.174,CALL_RANGE=7.5;
const ANSWER=1.96,SETTLE=2.65;
const replies=[
  'Paz pra você! Boa travessia.',
  'Olá! Cuidado com a linha de pesca.',
  'Bom te ver por aqui! Vá com calma.',
  'Que o vento sopre a seu favor!',
];

type Existing={portraits:Pick<PortraitLibrary,'models'>};
type Gesture=ResidentPose['gesture'];
type Sailor=ReturnType<typeof dress>;
type Response={start:number;work:number;raised:boolean;last:THREE.Quaternion[]};

// Keep the hand on the same skeleton as the spontaneous wave. Tilt the
// gaze down towards the swimmer and soften the elbow as the hand returns.
// A close-up mesh swap can reset the library's pose weights mid-gesture.
// Filter only these upper body joints, then hand them back before settling.
const upper=[1,2,3,4,5,6,11,12,13,14,15,16,23,24,25,26,27,28];
function answer(model:PortraitActor,reply:Response,age:number,dt:number,time:number,look:number,bearing:number){
  const b=model.bones;
  if(age<ANSWER){
    // Release the fishing line before raising the hand. If an approaching
    // swimmer caught the first wave, continue it without lowering the arm.
    const delay=reply.work>.08?.16:0;
    const lift=reply.raised?1:smooth(age,delay,delay+.52);
    poseBody(b,model.model.spec.rig,{time,look:-look,stride:0,move:0,serve:0,carry:0,
      work:reply.work*(1-smooth(age,0,.29)),talk:reply.raised?1:smooth(age,0,.2),
      greeting:lift*(1-smooth(age,1.22,1.88))});
  }
  const wave=smooth(age,.16,.53)*(1-smooth(age,1.25,1.66));
  const nod=smooth(age,.04,.36)*(1-smooth(age,.42,.74));
  const focus=smooth(age,0,.43)*(1-smooth(age,1.68,2.18));
  const turn=look*focus*smooth(Math.abs(bearing),1.12,2.46);
  b[1].rotation.y-=.13*turn;
  b[2].rotation.y-=.16*turn;
  b[3].rotation.y-=.12*turn;
  b[4].rotation.y-=.09*turn;
  b[4].rotation.x+=.104*focus;
  b[5].rotation.x+=.117*focus+.112*nod;
  b[25].rotation.z+=.102*Math.sin((age-.32)*7.75)*wave;
  b[26].rotation.y+=.18*Math.sin((age-.39)*7.75)*wave;
  const a=dt>0?1-Math.exp(-17*dt)*(1-smooth(age,ANSWER,SETTLE)):0;
  for(let i=0;i<upper.length;i++){
    const q=b[upper[i]].quaternion;
    q.copy(reply.last[i].slerp(q,a));
  }
}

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
    reply:null as Response|null,ready:0,
    gesture:'idle' as Gesture,near:false,fade:0,range:0};
}

export function fishingCrew(group:THREE.Group,mobile:boolean,sample:WaveSample,moved?:(id:number)=>ReturnType<typeof boatPose>|undefined){
  let library:Existing['portraits']|null=null;
  const active=new Map<number,Sailor>();
  const horizon=mobile?78:143;
  let last=0,quietUntil=0,spoken=0;
  const feet=new THREE.Vector3(),rotation=new THREE.Euler();
  // This is the same YXZ transformation as the deck. The fisherman stands
  // well aft of the hull centre, which matters when approaching the stern.
  function atStern(pose:ReturnType<typeof boatPose>,scale:number){
    feet.set(STERN,BOARDS,0).multiplyScalar(scale)
      .applyEuler(rotation.set(pose.roll,pose.yaw,pose.pitch,'YXZ'));
    feet.x+=pose.x;feet.y+=pose.y;feet.z+=pose.z;
    return feet;
  }
  // Resolve the same feet as target(), even outside the drawing horizon.
  // Reading a chart never instantiates an actor or grants an interaction.
  function mapPoint(id:number):Vec2|null{
    const entry=WATCH.find(w=>w[0]===id);
    if(!entry||!group.visible||!library?.models.has(entry[1]))return null;
    const hull=BOATS[id];
    const {x,z}=atStern(moved?.(id)??boatPose(hull,last,id,sample),hull.scale);
    return {x,z};
  }
  function target(p:Vec2,time:number,errand?:number):Target|null{
    if(!library||!group.visible||!Number.isFinite(p.x+p.z+time)||errand===undefined&&time<quietUntil)return null;
    let nearest=CALL_RANGE,pick:Target|null=null;
    for(const [id,a] of active){
      if(errand===undefined?time<a.ready:id!==errand)continue;
      if(a.frame.parent!==group||!a.frame.visible||a.fade<.6||!a.model.root.visible||a.model.lod<0)continue;
      if(library.models.get(a.model.model.spec.id)!==a.model.model)continue;
      const boat=BOATS[id],live=moved?.(id),near=live??boat;
      if(Math.hypot(p.x-near.x,p.z-near.z)>CALL_RANGE+2+(boat.drift??0))continue;
      const {x,y,z}=atStern(live??boatPose(boat,time,id,sample),boat.scale);
      const d=Math.hypot(p.x-x,p.z-z);
      if(d>nearest)continue;
      nearest=d;
      pick={id:'crew:'+id,kind:'talk',label:'Cumprimentar',anchor:{x,z},height:y,available:true};
    }
    return pick;
  }
  function respond(id:number,p:Vec2,time:number,errand=false){
    // Revalidate the painted label. A drifting boat or a late asset must
    // never redirect a button press to a different person.
    const a=active.get(id);
    if(!a||target(p,time,errand?id:undefined)?.id!=='crew:'+id)return false;
    a.reply={start:time,work:a.work,raised:a.greet>0,last:upper.map(i=>a.model.bones[i].quaternion.clone())};
    a.near=true;a.greet=0;a.ready=time+7;
    quietUntil=time+SETTLE;
    return true;
  }
  function greet(id:number,p:Vec2,time:number){
    return respond(id,p,time)?{speaker:'Pescador',line:replies[spoken++%replies.length]}:null;
  }
  function dispose(){
    for(const actor of active.values())actor.dispose();
    active.clear();library=null;last=quietUntil=spoken=0;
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
      const b=BOATS[id],live=moved?.(id),near=live??b;
      let actor=active.get(id);
      if(Math.hypot(p.x-near.x,p.z-near.z)>horizon+(b.drift??0)){
        if(actor){actor.frame.visible=false;actor.near=false;}
        continue;
      }
      const pose=live??boatPose(b,time,id,sample);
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
      const age=actor.reply?time-actor.reply.start:Infinity;
      if(age>=SETTLE||age<0||d>16)actor.reply=null;
      const replying=!!actor.reply&&age<ANSWER;
      actor.greet=Math.max(0,actor.greet-step);
      if(!actor.near&&d<13.4){actor.near=true;actor.greet=1.38;}
      if(d>19)actor.near=false;
      const working=Math.sin((time+phase*2)*(.47+.022*(id%5)))>-.16;
      actor.gesture=replying||actor.greet>0?'greet':working?'work':'idle';
      let bearing=.17*Math.sin(phase+time*.78);
      if(actor.near){
        const at=atStern(pose,b.scale);
        bearing=angle(Math.atan2(p.x-at.x,at.z-p.z)+pose.yaw-Math.PI/2);
        // Keep looking over the same shoulder when a swimmer crosses the
        // stern. A small turn of the hull can span both sides of ±pi.
        if(Math.abs(bearing)>2.68)bearing=(actor.look<-.23?-1:1)*Math.abs(bearing);
      }
      const focus=THREE.MathUtils.clamp(bearing,-1,1);
      actor.look=THREE.MathUtils.damp(actor.look,focus,4.8,step);
      const heading=Math.PI/2+.24*actor.look;
      model.update({
        // The same 176 mm duckboards are present at both hull LODs. The
        // skinned sandal minima differ from zero by at most five millimetres.
        x:STERN,y:BOARDS,z:0,height:height/b.scale,build:.945+(id%4)*.035,heading,
        speed:0,stride:0,time,phase,look:actor.look,gesture:actor.gesture,
        attention:actor.greet>0?3.4:0,lod:d<(mobile?7.3:10)?0:1,
      },step,d);
      if(actor.reply)answer(model,actor.reply,age,step,time+phase,actor.look,bearing);
      actor.work=THREE.MathUtils.damp(actor.work,actor.gesture==='work'?1:0,7,step);
      const holding=replying?1-smooth(age,0,.15):1;
      actor.line(holding*actor.work*(1-smooth(d,14,mobile?19:22)));
    }
  }
  function eachFoot(visit:(id:number,feet:THREE.Vector3)=>void){
    for(const [id,a] of active){
      if(a.frame.parent!==group||!a.frame.visible||a.fade<.6||!a.model.root.visible||a.model.lod<0)continue;
      const b=BOATS[id];
      visit(id,atStern(moved?.(id)??boatPose(b,last,id,sample),b.scale));
    }
  }
  function snapshot(){
    return {planned:WATCH.length,spoken,
      onDeck:[...active].filter(([,a])=>a.frame.visible).map(([id,a])=>({
        id,pose:a.gesture,reply:!!a.reply&&last-a.reply.start<ANSWER,model:a.model.model.spec.id,fade:a.fade,distance:a.range,lod:a.model.lod,
      })),
    };
  }
  return {attach,update,snapshot,mapPoint,eachFoot,target,greet,acknowledge:(id:number,p:Vec2,time:number)=>respond(id,p,time,true)};
}
