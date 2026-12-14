import {MathUtils,Quaternion,Vector3,type Bone,type Group,type Object3D,type SkinnedMesh} from 'three/webgpu';

const {smoothstep}=MathUtils;
const pulse=(t:number,a:number,b:number,c:number)=>smoothstep(t,a,b)*(1-smoothstep(t,b,c));
const v=()=>new Vector3(),q=()=>new Quaternion();
const X=v().set(1,0,0),Y=v().set(0,1,0),Z=v().set(0,0,1);

// Both R8 profiles share the same skin. Each row marks a crossing of
// a triangle edge along the neck, measured on donkey-idle-r8 at t=0.
// [stroke fraction, vertex A, vertex B, weight of B]. The cheeks
// and mane are asymmetric. These strips sit below them on either side.
type Edge=readonly [number,number,number,number];
const left:Edge[]=[
  [-.03157,1561,1471,.47296],[.07265,1471,1458,.68605],[.14020,1322,1458,.78032],
  [.39655,1322,1276,.81541],[.42677,1243,1276,.83609],[.46589,1245,1276,.80572],
  [.82007,1245,1159,.86376],[.83997,1167,1159,.88844],
];
const right:Edge[]=[
  [-.07786,5506,5143,.41473],[.03980,5515,5506,.34235],[.09367,5515,5896,.16150],
  [.21107,5763,5896,.10402],[.28183,5935,5896,.15747],[.30186,5935,6067,.16743],
  [.32053,5935,6223,.18561],[.50187,6305,6223,.05240],[.50694,6360,6305,.91611],
  [.52165,6305,6530,.09858],[.60641,6305,6648,.42170],[.73062,6399,6648,.88043],
  [.77823,6922,6648,.85977],[.94966,6923,6928,.64871],[1.16884,7116,6928,.15871],
];

// Idle orientations in the parents' frames. Blending from the current
// care pose towards these prevents doubling a turn already in progress.
const neckIdle=new Quaternion(.16461215,-.03035824,-.22203063,.96056422).normalize();
const pollIdle=new Quaternion(.08461819,.01439429,.03497984,.99569522).normalize();

/** Restore before careRig.restore and the mixer, apply after careRig.
 * For an interrupted pat, keep t fixed and fade scale from 1 to 0.
 * The returned world-space point and outward normal are reused. */
export function createNuzzle(root:Group,scene:Object3D){
  const mesh=scene.getObjectByProperty('isSkinnedMesh',true) as SkinnedMesh|undefined;
  if(!mesh?.skeleton||mesh.geometry.attributes.position?.count!==11073||mesh.geometry.index?.count!==53064)return null;
  const joints=mesh.skeleton.bones.slice(3,7);
  if(!['tripoHead_0','tripoHead_1','tripoHead_2','bone_6'].every((name,i)=>
    joints[i]?.name.replace('::','')===name&&joints[i].parent))return null;
  const [neck,poll,muzzle,ear]=joints;
  if(poll.parent!==neck||muzzle.parent!==poll||ear.parent!==poll)return null;
  const base=joints.map(q),axis=v(),rotation=q(),rootQ=q(),inverse=q();
  const target={point:v(),normal:v()},scratch=v(),next=v(),up=v(),along=v();
  let applied=false;

  function restore(){
    if(!applied)return;
    for(let i=0;i<joints.length;i++)joints[i].quaternion.copy(base[i]);
    applied=false;
  }
  function rotate(b:Bone,dir:Vector3,radians:number){
    b.parent!.getWorldQuaternion(inverse).invert();
    axis.copy(dir).applyQuaternion(rootQ).applyQuaternion(inverse).normalize();
    b.quaternion.premultiply(rotation.setFromAxisAngle(axis,radians)).normalize();
  }
  const skin=(i:number,out:Vector3)=>mesh.getVertexPosition(i,out).applyMatrix4(mesh.matrixWorld);
  function edge(out:Vector3,e:Edge){
    return skin(e[1],out).lerp(skin(e[2],scratch),e[3]);
  }
  function apply(side:1|-1,t:number,scale=1){
    restore();
    if(!Number.isFinite(t))t=0;
    const onLeft=side<0;
    const weight=MathUtils.clamp(scale,0,1)*smoothstep(t,.025,.68)*(1-smoothstep(t,2.93,3.6));
    if(weight>0){
      for(let i=0;i<joints.length;i++)base[i].copy(joints[i].quaternion);
      applied=true;
      root.getWorldQuaternion(rootQ);
      const lean=pulse(t,.7,1.28,1.91)+.81*pulse(t,2.03,2.53,3.29);
      const nod=pulse(t,.85,1.63,2.16)+.77*pulse(t,2.31,2.86,3.45);
      // The idle clip already looks left. Turn farther for a right
      // approach, and keep the left ear above the approaching elbow.
      neck.quaternion.copy(neckIdle);
      rotate(neck,X,(onLeft?.34:.338)-.034*nod);
      rotate(neck,Y,(onLeft?.052:-.268)+(onLeft?.01:-.028)*lean);
      rotate(neck,Z,(onLeft?.089:-.04)+(onLeft?.016:-.019)*lean);
      neck.quaternion.slerp(base[0],1-weight);
      poll.quaternion.copy(pollIdle);
      rotate(poll,X,(onLeft?-.28:-.235)-.068*nod+.039*lean);
      rotate(poll,Y,(onLeft?-.275:-.19)+(onLeft?.012:-.038)*lean);
      rotate(poll,Z,onLeft?-.135+.019*lean:-.018-.069*lean);
      poll.quaternion.slerp(base[1],1-weight);
      rotate(muzzle,X,weight*((onLeft?-.104:0)+.032*lean-.036*nod));
      // The left ear shares its strongest weight with the muzzle.
      // The right can swivel independently, then settle with the nod.
      const listen=pulse(t,.10,.38,.77)+.72*pulse(t,1.74,1.96,2.27);
      rotate(ear,Z,-side*weight*.166*listen);
      rotate(ear,X,-weight*.085*listen);
    }
    scene.parent?.updateWorldMatrix(true,false);
    scene.updateMatrixWorld(true);
    // The return follows the same patch of coat, ending a little
    // short of the first pass. Leave room by the left cheek.
    const stroke=smoothstep(t,.70,1.50)-.86*smoothstep(t,1.50,2.08)+.78*smoothstep(t,2.08,2.88);
    const path=onLeft?left:right,u=onLeft?.188+.622*stroke:stroke;
    let i=1;
    while(path[i][0]<u)i++;
    const a=path[i-1],b=path[i];
    edge(target.point,a).lerp(edge(next,b),(u-a[0])/(b[0]-a[0]));
    // Fit the palm to the patch across its width. A single triangle
    // normal would twitch every time the palm crossed an edge.
    skin(onLeft?1276:5935,up).sub(skin(onLeft?1243:5896,scratch));
    edge(along,path[path.length-1]).sub(edge(next,path[0]));
    target.normal.crossVectors(up,along).normalize().multiplyScalar(side);
    return target;
  }
  return {restore,apply};
}
