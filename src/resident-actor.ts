import * as THREE from 'three/webgpu';
import {dressed,type ResidentModel} from './resident-models.ts';
import type {BrushReaction} from './street-contact.ts';
import {guideGesture,type GuideMotion,type GuidePose} from './street-guide-pose.ts';
import {acknowledge} from './street-reaction-pose.ts';

// Pivots in the rest frame of tools/residents/prepare.py. Local +Z is forward.
const joints=[
  [-1,0,.93,0],[0,0,1.069,0],[1,0,1.486,.018],
  [0,.102,.91,.004],[3,.102,.503,.026],[4,.102,.073,.006],[1,.186,1.38,.009],[6,.229,1.152,.004],
  [0,-.102,.91,.004],[8,-.102,.503,.026],[9,-.102,.073,.006],[1,-.186,1.38,.009],[11,-.229,1.152,.004],
];
export type Gesture='idle'|'greet'|'serve'|'carry'|'work'|'pardon';
export type ResidentPose={
  x:number;y:number;z:number;heading:number;height:number;build:number;stride:number;speed:number;
  look:number;gesture:Gesture;time:number;phase:number;lod:number;
  reaction?:BrushReaction;guidePose?:GuidePose;
};

export class ResidentActor {
  root:THREE.Group;
  mesh:THREE.SkinnedMesh;
  bones:THREE.Bone[]=[];
  model:ResidentModel;
  palette:number;
  private lod=-1;
  private guide?:GuideMotion;
  private move=0;
  private greet=0;
  private reach=0;
  private carry=0;
  constructor(model:ResidentModel,palette:number,root=new THREE.Group()){
    this.root=root;
    this.model=model;this.palette=palette;
    this.mesh=new THREE.SkinnedMesh(dressed(model,1,palette),model.surface);
    this.mesh.name='Morador / '+model.spec.id;
    this.mesh.receiveShadow=true;
    this.mesh.boundingSphere=new THREE.Sphere(new THREE.Vector3(0,.92,0),1.25);
    this.root.add(this.mesh);
    for(const [parent,x,y,z] of joints){
      const bone=new THREE.Bone();
      if(parent<0){
        bone.position.set(x,y,z);this.mesh.add(bone);
      }else{
        const [,px,py,pz]=joints[parent];
        bone.position.set(x-px,y-py,z-pz);
        this.bones[parent].add(bone);
      }
      this.bones.push(bone);
    }
    this.mesh.updateMatrixWorld(true);
    this.mesh.bind(new THREE.Skeleton(this.bones));
  }
  update(p:ResidentPose,dt:number){
    if(this.lod!==p.lod){
      this.mesh.geometry=dressed(this.model,p.lod,this.palette);
      this.mesh.castShadow=p.lod<2;this.lod=p.lod;
    }
    const scale=p.height/1.73;
    this.root.scale.set(scale*p.build,scale,scale*p.build);
    this.root.rotation.y=Math.PI-p.heading;
    this.root.position.set(p.x,p.y,p.z);
    const {time,phase,gesture}=p,b=this.bones;
    const wave=time*1.85+phase;
    const damp=(v:number,d:number)=>THREE.MathUtils.damp(v,d,10,dt);
    this.move=damp(this.move,Math.min(1,p.speed/1.1));
    this.greet=damp(this.greet,gesture==='greet'?1:0);
    this.reach=damp(this.reach,gesture==='serve'||gesture==='work'?1:0);
    this.carry=damp(this.carry,gesture==='carry'?1:0);
    const busy=this.reach+this.carry,step=Math.sin(p.stride),swing=step*this.move;
    const work=gesture==='work'?.5+.5*Math.sin(wave*1.6):.32;
    const settle=.003*Math.cos(wave+1.35);
    b[0].position.set(.017*Math.cos(p.stride)*this.move,.93+settle-.019*this.move*swing*swing,0);
    b[0].rotation.set(.022,-.098*swing,.022*swing);
    b[1].rotation.set(.013*Math.sin(wave)+.075*this.move+.19*work*this.reach,
      .19*swing-p.look*.22,.013*Math.cos(wave*.7)-.017*swing);
    b[2].rotation.set(-.04-.06*this.move+.04*Math.cos(wave*1.34)+this.reach*.115,
      -p.look*.78-.099*swing+.09*Math.sin(wave*.74),.027*Math.sin(wave+.42));
    for(const side of [1,-1]){
      const k=side>0?3:8;
      const lift=Math.max(0,Math.cos(p.stride)*side);
      const bend=(.038+.415*lift*lift)*this.move;
      const thigh=-.269*side*swing-.56*bend;
      b[k].rotation.set(thigh,0,side*.009);
      b[k+1].rotation.x=bend;
      b[k+2].rotation.x=-thigh-bend-.025+.24*lift*this.move;
      const greet=side<0?this.greet:0;
      b[k+3].rotation.set(.086+.276*side*swing*(1-busy)-.22*this.carry-.44*this.reach-.62*greet,
        side*(.09*busy+.18*greet),side*(.023+.022*Math.cos(wave)+greet*.59));
      b[k+4].rotation.set(-.123-.77*this.carry-this.reach*(.58-.34*work)-greet*(1.24+.14*Math.sin(time*8)),
        -side*(.14+.26*busy),-side*(.05+.28*busy+.16*greet*Math.cos(time*7)));
    }
    if(p.guidePose||this.guide)this.guide=guideGesture(this.guide,this.mesh.skeleton,this.model.levels[0].base,p,dt,this.root.scale.x);
    if(p.reaction)acknowledge(b,p.reaction);
  }
  dispose(){
    this.mesh.skeleton.dispose();this.root.removeFromParent();
  }
}
