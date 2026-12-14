import * as THREE from 'three/webgpu';
import type {Portrait} from './portrait-geometry.ts';
import type {ResidentPose} from './resident-actor.ts';
import {poseBody} from './portrait-pose.ts';
import {guideGesture,type GuideMotion} from './street-guide-pose.ts';
import {acknowledge} from './street-reaction-pose.ts';

export class PortraitActor {
  root:THREE.Group;
  model:Portrait;
  palette:number;
  bones:THREE.Bone[]=[];
  meshes:THREE.SkinnedMesh[]=[];
  skeleton:THREE.Skeleton;
  lod=-1;
  private guide?:GuideMotion;
  private move=0;
  private hello=0;
  private serve=0;
  private work=0;
  private carry=0;
  private talk=0;
  private elapsed=0;
  constructor(model:Portrait,palette:number,root=new THREE.Group()){
    this.root=root;
    this.model=model;this.palette=palette;
    const rig=model.spec.rig;
    for(const j of rig.joints){
      const b=new THREE.Bone();
      b.name=j.name;b.position.fromArray(j.pivot);
      if(j.parent<0)this.root.add(b);
      else{
        b.position.sub(new THREE.Vector3().fromArray(rig.joints[j.parent].pivot));
        this.bones[j.parent].add(b);
      }
      this.bones.push(b);
    }
    this.root.updateMatrixWorld(true);
    this.skeleton=new THREE.Skeleton(this.bones);
    this.root.name=model.spec.id;
    this.meshes=model.surfaces.map((m,index)=>{
      const mesh=new THREE.SkinnedMesh(model.levels[2][index],m);
      mesh.name=model.spec.id+(index?' / rosto':' / corpo');
      mesh.receiveShadow=true;
      mesh.boundingSphere=new THREE.Sphere(new THREE.Vector3(0,.90,0),1.28);
      mesh.bind(this.skeleton,new THREE.Matrix4());this.root.add(mesh);return mesh;
    });
  }
  update(p:ResidentPose&{attention:number},dt:number,distance=5){
    const {model,bones}=this;
    const rig=model.spec.rig;
    const portrait=distance<(this.lod===0?5.4:4.7)&&model.levels[0]!==model.levels[1];
    const lod=portrait?0:p.lod===0?1:distance<17?2:3;
    const changed=lod!==this.lod;
    if(changed){
      this.meshes[0].geometry=model.dressed(lod,this.palette);
      this.meshes[1].geometry=model.levels[lod][1];
      for(const mesh of this.meshes)mesh.castShadow=lod<3;
      this.lod=lod;
    }
    const scale=p.height/rig.height;
    this.root.scale.set(scale*p.build,scale,scale*p.build);
    this.root.position.set(p.x,p.y,p.z);this.root.rotation.y=Math.PI-p.heading;
    // Keep navigation at the same rate for all. Only the remote animation is
    // decimated and its phase is sampled from the actual travelled distance.
    this.elapsed+=dt;
    if(!changed&&lod===3&&this.elapsed<1/18)return;
    const damp=(v:number,t:number)=>changed?t:THREE.MathUtils.damp(v,t,8,this.elapsed);
    this.move=damp(this.move,Math.min(1,p.speed/.73));
    this.work=damp(this.work,p.gesture==='work'?1:0);
    this.serve=damp(this.serve,p.gesture==='serve'?1:0);
    this.carry=damp(this.carry,p.gesture==='carry'?1:0);
    this.talk=damp(this.talk,p.gesture==='greet'?1:0);
    this.hello=damp(this.hello,p.gesture==='greet'&&p.attention>2.65?1:0);
    poseBody(bones,rig,{stride:p.stride,time:p.time+p.phase,look:-p.look,move:this.move,
      work:this.work,serve:this.serve,talk:this.talk,carry:this.carry,greeting:this.hello});
    if(p.guidePose||this.guide)this.guide=guideGesture(this.guide,this.skeleton,model.levels[0][0],p,this.elapsed,this.root.scale.x);
    if(p.reaction)acknowledge(bones,p.reaction);
    this.elapsed=0;
  }
  dispose(){
    this.skeleton.dispose();this.root.removeFromParent();
  }
}
