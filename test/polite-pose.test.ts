import {test} from 'node:test';
import assert from 'node:assert/strict';
import {existsSync,readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js';
import {animatedActor} from '../src/animated-actor.ts';
import {gripLayer} from '../src/handwork-pose.ts';
import {createTraversalPose} from '../src/traversal-pose.ts';
import {createPolitePose,courtesyDuration,type Courtesy} from '../src/polite-pose.ts';

const file=new URL('../public/models/tripo-r1/heroi-2fe504810710.glb',import.meta.url);
const native={skip:!existsSync(file)?'Prepare the native hero GLB to run this test.':false};
const poses={excuse:.41,sorry:.58,ask:.75,thanks:.93};
const kinds=Object.keys(poses) as Courtesy['kind'][];
const v=()=>new THREE.Vector3(),q=()=>new THREE.Quaternion();
const exchange=(kind:Courtesy['kind'],turn=.9,t=poses[kind]):Courtesy=>({kind,turn,t,strength:1});
const dt=1/60;

async function fixture(){
  // The delivered skin, inverse binds and animation are kept. Remove only
  // the images and materials in memory so the CPU test needs no DOM.
  const bytes=readFileSync(file),size=bytes.readUInt32LE(12);
  const doc=JSON.parse(bytes.toString('utf8',20,20+size));
  delete doc.images;delete doc.textures;doc.materials=[{}];
  for(const m of doc.meshes)for(const p of m.primitives)p.material=0;
  const json=JSON.stringify(doc);assert.ok(Buffer.byteLength(json)<=size);
  bytes.fill(32,20,20+size);bytes.write(json,20,'utf8');
  const buffer=bytes.buffer.slice(bytes.byteOffset,bytes.byteOffset+bytes.byteLength) as ArrayBuffer;
  const {scene,animations}=await new GLTFLoader().parseAsync(buffer,'');
  const actor=animatedActor(scene,animations),root=actor.root,trav=createTraversalPose(root);
  root.userData.character={id:'heroi',role:'hero'};
  const mesh=scene.getObjectByProperty('isSkinnedMesh',true) as THREE.SkinnedMesh;
  const bone=(name:string)=>root.getObjectByName('mixamorig'+name) as THREE.Bone;
  const at=(name:string)=>root.worldToLocal(bone(name).getWorldPosition(v()));
  const axes=(name:string)=>root.getWorldQuaternion(q()).invert().multiply(bone(name).getWorldQuaternion(q()));
  const snapshot=()=>[root,...mesh.skeleton.bones].map(b=>[...b.position.toArray(),...b.quaternion.toArray(),...b.scale.toArray()]);
  const pose=createPolitePose(root),grip=gripLayer(root);
  assert.ok(pose.available&&trav.diagnostics().available);
  actor.setGround(()=>0);
  function update(speed=0,bump=0,loaded=false){
    pose.restore();trav.restore();actor.update(speed,dt,false,loaded);
    if(loaded)grip.update('jar',dt);
    trav.apply(dt,{air:0,swim:0,speed,stroke:0,vy:0,land:0,bump,loaded});
    root.updateMatrixWorld(true);
  }
  update();
  return {actor,root,pose,mesh,bone,at,axes,snapshot,update};
}

test('courtesy only binds to the reviewed native hero',()=>{
  const layer=createPolitePose(new THREE.Group());
  assert.equal(layer.available,false);
  assert.equal(layer.apply(dt,exchange('thanks')),false);
  layer.restore();assert.equal(layer.diagnostics().active,false);
});

test('the gesture is reversible over shoulder recoil and leaves a loaded arm alone',native,async()=>{
  const {pose,root,update,snapshot,mesh}=await fixture();
  assert.equal(createPolitePose(root.children[0]).available,false);
  root.userData.character.role='npc';assert.equal(createPolitePose(root).available,false);
  root.userData.character.role='hero';
  update(1.45,-.76);
  const recoil=snapshot();
  assert.equal(pose.apply(dt,exchange('sorry',1,.08)),false);
  assert.deepEqual(snapshot(),recoil);
  const event=exchange('sorry',1,.37);
  assert.equal(pose.apply(dt,event),true);
  const apology=snapshot();
  for(const [i,b] of [root,...mesh.skeleton.bones].entries()){
    if(!/Neck|Head|RightArm|RightForeArm|RightHand/.test(b.name))assert.deepEqual(apology[i],recoil[i],b.name);
  }
  assert.notDeepEqual(apology,recoil);
  for(let i=0;i<12;i++)assert.ok(pose.apply(0,event));
  assert.deepEqual(snapshot(),apology);
  assert.equal(pose.apply(dt,null),false);assert.deepEqual(snapshot(),recoil);
  for(let n=0;n<18;n++)update(0,0,true);
  const carried=snapshot();
  assert.ok(pose.apply(dt,exchange('thanks'),true));
  assert.equal(pose.diagnostics().arm,0);
  const loaded=snapshot();
  for(const [i,b] of [root,...mesh.skeleton.bones].entries()){
    if(!/Neck|Head/.test(b.name))assert.deepEqual(loaded[i],carried[i],b.name);
  }
  assert.notDeepEqual(loaded,carried);
  pose.restore();assert.deepEqual(snapshot(),carried);
  for(const patch of [{t:NaN},{t:-.1},{turn:Infinity},{strength:0},{t:courtesyDuration('sorry')}]){
    assert.equal(pose.apply(dt,{...event,...patch}),false);
  }
  assert.equal(pose.apply(NaN,event),false);
  assert.deepEqual(snapshot(),carried);
});

test('right and left glances remain relative to the actor, with no snap across the rear seam',native,async()=>{
  const {pose,root,axes,at}=await fixture();
  const parent=new THREE.Group();parent.add(root);parent.rotation.y=.47;
  root.position.set(-38,2,71);root.rotation.y=1.81;
  const initial=axes('Head').invert();
  const face=(turn:number)=>{
    assert.ok(pose.apply(dt,exchange('thanks',turn)));
    return v().set(0,0,-1).applyQuaternion(axes('Head').multiply(initial));
  };
  const right=face(1),left=face(-1);
  assert.ok(right.x>.53&&left.x<-.53&&left.y<-.20&&right.y<-.20);
  assert.ok(face(Math.PI-.01).distanceTo(face(-Math.PI+.01))<.001);
  assert.ok(pose.apply(dt,exchange('ask',1)));
  const r=at('RightHandMiddle4');
  assert.ok(pose.apply(dt,exchange('ask',-1)));
  const l=at('RightHandMiddle4');
  assert.ok(r.x-l.x>.15&&r.z<-.46&&l.z<-.46);
});

// Classify triangles by the main joint of each corner. Check actual
// crossings between skin surfaces, not just distances between bones.
function inspectRobe(mesh:THREE.SkinnedMesh){
  const {geometry,skeleton}=mesh,skin=geometry.attributes.skinIndex,ids=geometry.index!.array;
  const points=Array.from({length:skin.count},v);
  const names=points.map((_,i)=>skeleton.bones[skin.getX(i)].name);
  function faces(re:RegExp){
    const selected:THREE.Triangle[]=[];
    for(let i=0;i<ids.length;i+=3){
      const a=ids[i],b=ids[i+1],c=ids[i+2];
      if(re.test(names[a])&&re.test(names[b])&&re.test(names[c])){
        selected.push(new THREE.Triangle(points[a],points[b],points[c]));
      }
    }
    assert.ok(selected.length>100);
    return selected;
  }
  const arm=faces(/RightHand|RightForeArm/),robe=faces(/Hips|Spine|Leg|Neck|Head|LeftArm/);
  const hand=points.filter((_,i)=>names[i].includes('RightHand'));
  const boxes=arm.map(()=>new THREE.Box3()),bounds=new THREE.Box3(),area=new THREE.Box3();
  const ray=new THREE.Ray(),hit=v();
  function cuts(a:THREE.Vector3,b:THREE.Vector3,f:THREE.Triangle){
    ray.origin.copy(a);ray.direction.subVectors(b,a).normalize();
    return ray.intersectTriangle(f.a,f.b,f.c,false,hit)&&hit.distanceToSquared(a)<=a.distanceToSquared(b);
  }
  const slices=(a:THREE.Triangle,b:THREE.Triangle)=>cuts(a.a,a.b,b)||cuts(a.b,a.c,b)||cuts(a.c,a.a,b);
  return (measure=false)=>{
    for(const [i,p] of points.entries())mesh.getVertexPosition(i,p).applyMatrix4(mesh.matrixWorld);
    bounds.makeEmpty();
    for(const [i,f] of arm.entries())bounds.union(boxes[i].setFromPoints([f.a,f.b,f.c]));
    if(measure)bounds.expandByScalar(.05);
    let nearest=Infinity;
    for(const f of robe){
      area.setFromPoints([f.a,f.b,f.c]);
      if(!area.intersectsBox(bounds))continue;
      for(let i=0;i<arm.length;i++)if(boxes[i].intersectsBox(area)){
        assert.ok(!slices(arm[i],f)&&!slices(f,arm[i]),'hand or sleeve enters the tunic');
      }
      if(measure)for(const p of hand)nearest=Math.min(nearest,f.closestPointToPoint(p,hit).distanceTo(p));
    }
    return nearest;
  };
}

test('the four exchanges have distinct hand shapes, with thanks close to the actual robe',native,async()=>{
  const {pose,at,mesh}=await fixture();
  const inspect=inspectRobe(mesh),positions=mesh.geometry.attributes.position;
  const original=positions.array.slice();
  for(const kind of kinds){
    assert.ok(pose.apply(dt,exchange(kind,1)));
    const wrist=at('RightHand'),tip=at('RightHandMiddle4');
    const [i,m,r,p]=['Index','Middle','Ring','Pinky'].map(f=>at('RightHand'+f+'1'));
    const palm=i.clone().add(m).add(r).add(p).multiplyScalar(.25).sub(wrist)
      .cross(p.clone().sub(i).add(r).sub(m)).normalize();
    const distance=inspect(kind==='thanks'||kind==='sorry');
    assert.ok(wrist.distanceTo(tip)>.20);
    if(kind==='excuse')assert.ok(wrist.y<1.14&&palm.x<-.72&&tip.z<-.32);
    if(kind==='ask')assert.ok(palm.y>.86&&tip.z<-.45&&tip.z>-.54);
    if(kind==='sorry')assert.ok(palm.z>.91&&distance>.01&&distance<.042&&Math.abs(tip.x)<.03);
    if(kind==='thanks')assert.ok(palm.z>.91&&distance>.003&&distance<.024&&tip.x<-.075);
  }
  assert.deepEqual(positions.array,original);
});

test('the right hand clears a moving tunic and blends back to the walk',native,async()=>{
  const {pose,mesh,update,bone,snapshot,actor,at}=await fixture();
  const inspect=inspectRobe(mesh);
  const joints=['RightArm','RightForeArm','RightHand','Neck','Head'].map(bone);
  for(const [i,kind] of kinds.entries()){
    const speed=[1.45,4.0,1.45,0][i],duration=courtesyDuration(kind);
    actor.update(speed,.60);
    const previous=joints.map(()=>q());
    for(let n=0;n<=Math.ceil(duration/dt);n++){
      const t=n*dt;
      update(speed,kind==='sorry'?-.7*(1-THREE.MathUtils.smoothstep(t,.05,.36)):0);
      const done=t>=duration,baseline=done?snapshot():null;
      pose.apply(dt,exchange(kind,-.8,t));
      const {arm}=pose.diagnostics();
      if(arm>.15){
        const tip=at('RightHandMiddle4');
        assert.ok(Math.hypot(tip.x,tip.z)<.56,'right hand stays close during the exchange');
        if(arm<.86&&n%6===0)inspect();
      }
      for(const [j,b] of joints.entries()){
        if(n)assert.ok(previous[j].angleTo(b.quaternion)<.23,kind+' '+b.name+' '+n);
        previous[j].copy(b.quaternion);
      }
      if(done){
        assert.equal(pose.diagnostics().active,false);
        assert.deepEqual(snapshot(),baseline);
      }
    }
  }
});
