import {test} from 'node:test';
import assert from 'node:assert/strict';
import {existsSync,readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js';
import {animatedActor} from '../src/animated-actor.ts';
import {createRiderPose,riderFrame,type RiderState} from '../src/rider-pose.ts';

const heroFile=new URL('../public/models/tripo-r1/heroi-2fe504810710.glb',import.meta.url);
const desktop=new URL('../public/models/fauna-r8/donkey-r8-walk-1024-de6552cc3150.glb',import.meta.url);
const mobile=new URL('../public/models/fauna-r8/donkey-r8-walk-512-25bd1f401968.glb',import.meta.url);
const assets=(file=desktop)=>({skip:existsSync(heroFile)&&existsSync(file)?false:'Prepare the native hero and donkey GLBs.'});
const v=(x=0,y=0,z=0)=>new THREE.Vector3(x,y,z);
const close=(a:number,b:number,eps=.0001)=>assert.ok(Math.abs(a-b)<eps,a+' ≠ '+b);

// Keep the skin, indices, inverse binds and animation clips from the shipped
// files. Omit only the image references in the in-memory copy for Node.
async function load(file:URL){
  const bytes=readFileSync(file),length=bytes.readUInt32LE(12);
  const json=JSON.parse(bytes.toString('utf8',20,20+length));
  delete json.images;delete json.textures;json.materials=[{}];
  for(const m of json.meshes)for(const p of m.primitives)p.material=0;
  const text=JSON.stringify(json);
  assert.ok(Buffer.byteLength(text)<=length);
  bytes.fill(32,20,20+length);bytes.write(text,20,'utf8');
  const {scene,animations}=await new GLTFLoader().parseAsync(
    bytes.buffer.slice(bytes.byteOffset,bytes.byteOffset+bytes.byteLength) as ArrayBuffer,'');
  const mesh=scene.getObjectByProperty('isSkinnedMesh',true) as THREE.SkinnedMesh;
  return {scene,mesh,animations};
}

async function fixture(file=desktop){
  const person=await load(heroFile),donkey=await load(file);
  const actor=animatedActor(person.scene,person.animations),hero=actor.root;
  const anchor=new THREE.Group(),world=new THREE.Group(),street=new THREE.Group();
  world.position.set(-240.235,2.8,780.001);
  world.rotation.set(0,.27,0);
  world.add(street,hero);street.add(anchor);anchor.add(donkey.scene);
  street.position.set(1.92,-.7,3.1);street.rotation.y=-.42;
  anchor.name='fauna:fauna:123:market:donkey:2';
  anchor.position.set(-.1,.5,.8);anchor.rotation.set(.095,.72,-.045,'YXZ');
  const mixer=new THREE.AnimationMixer(donkey.scene);
  mixer.clipAction(donkey.animations.find(a=>a.name.includes('idle'))!).play();
  mixer.update(0);
  world.updateMatrixWorld(true);
  const points={seat:v(.089,1.002,.08),leftHand:v(-.016,1.187,-.207),rightHand:v(.194,1.187,-.207),
    leftKnee:v(-.219,.80,-.156),rightKnee:v(.397,.80,-.156)};
  const state:RiderState={anchor,points,mount:1,phase:0,speed:0,trot:0,turn:0};
  const pose=createRiderPose(hero);
  assert.ok(pose.available);
  actor.setGround(()=>0);
  const bone=(key:string)=>hero.getObjectByName('mixamorig'+key)!;
  const joint=(key:string)=>anchor.worldToLocal(bone(key).getWorldPosition(v()));
  const vertices=(mesh:THREE.SkinnedMesh)=>{
    world.updateMatrixWorld(true);
    const toAgent=anchor.matrixWorld.clone().invert().multiply(mesh.matrixWorld);
    return Array.from({length:mesh.geometry.attributes.position.count},(_,i)=>mesh.getVertexPosition(i,v()).applyMatrix4(toAgent));
  };
  return {actor,hero,pose,anchor,points,state,joint,vertices,mesh:person.mesh,body:donkey.mesh};
}

// X-ray against the real animal, independent of the analytic garment fit.
function insideBody(points:THREE.Vector3[],index:THREE.BufferAttribute){
  type Face=[THREE.Vector3,THREE.Vector3,THREE.Vector3];
  const bins=new Map<number,Face[]>(),bin=(x:number)=>Math.floor(x*32);
  for(let i=0;i<index.count;i+=3){
    const a=points[index.getX(i)],b=points[index.getX(i+1)],c=points[index.getX(i+2)];
    for(let y=bin(Math.min(a.y,b.y,c.y));y<=bin(Math.max(a.y,b.y,c.y));y++){
      for(let z=bin(Math.min(a.z,b.z,c.z));z<=bin(Math.max(a.z,b.z,c.z));z++){
        const id=y*100+z;
        if(!bins.has(id))bins.set(id,[]);
        bins.get(id)!.push([a,b,c]);
      }
    }
  }
  const ray=new THREE.Ray(v(),v(1)),hit=v();
  return (p:THREE.Vector3)=>{
    if(Math.abs(p.x)>.33||p.y>1.27)return false;
    const faces=bins.get(bin(p.y)*100+bin(p.z));
    if(!faces)return false;
    ray.origin.set(-1,p.y,p.z);
    let left=0,right=0;
    for(const [a,b,c] of faces){
      if(ray.intersectTriangle(a,b,c,false,hit)){
        if(hit.x<p.x)left++;else right++;
      }
    }
    return !!(left%2&&right%2);
  };
}

test('rider requires the native skeleton and a valid, uniformly scaled R8 anchor',assets(),async()=>{
  assert.equal(createRiderPose(new THREE.Group()).available,false);
  const {pose,state,anchor,hero,mesh}=await fixture();
  const source=mesh.geometry,origin=hero.position.clone();
  hero.userData.character={role:'npc'};
  assert.equal(createRiderPose(hero).available,false);
  delete hero.userData.character;
  for(const invalid of [null,{...state,mount:0},{...state,phase:NaN},{...state,anchor:new THREE.Group()},
    {...state,points:{...state.points,rightKnee:state.points.leftKnee}}]){
    assert.equal(pose.apply(.02,invalid),false);
  }
  anchor.name='fauna:fauna:123:market:sheep:2';
  assert.equal(pose.apply(.02,state),false);
  anchor.name='test';anchor.scale.set(1,1.05,1);
  assert.equal(pose.apply(.02,state),false);
  assert.ok(hero.position.equals(origin)&&mesh.geometry===source);
  assert.equal(pose.diagnostics().active,false);
});

test('the seat, rope, straddling ankles and closed hem fit the real R8 surface',assets(),async()=>{
  const {pose,state,anchor,points,joint,vertices,mesh,body}=await fixture();
  const source=mesh.geometry,ids=source.attributes.skinIndex;
  const inside=insideBody(vertices(body),body.geometry.index!);
  for(const scale of [.85,1,1.15]){
    anchor.scale.setScalar(scale);
    assert.ok(pose.apply(1/60,state));
    const frame=riderFrame(points,scale);
    close(joint('Hips').distanceTo(frame.pelvis),0);
    close(joint('LeftFoot').distanceTo(frame.leftFoot),0);
    close(joint('RightFoot').distanceTo(frame.rightFoot),0);
    assert.ok(joint('LeftLeg').x<-.18&&joint('RightLeg').x>.36);
    assert.ok(joint('Head').z<joint('Hips').z);
    const dressed=mesh.geometry;
    assert.notEqual(dressed,source);
    assert.equal(dressed.attributes.position.count,13003);
    const pts=vertices(mesh);
    assert.equal(pts.filter(inside).length,0);
    for(const [side,hand] of [['Left',points.leftHand],['Right',points.rightHand]] as const){
      let nearest=Infinity;
      for(let i=0;i<pts.length;i++){
        if(!mesh.skeleton.bones[ids.getX(i)].name.includes(side+'Hand'))continue;
        if(Math.abs(pts[i].x-hand.x)>.05)continue;
        nearest=Math.min(nearest,Math.hypot(pts[i].y-hand.y,pts[i].z-hand.z)*scale);
      }
      assert.ok(nearest>.004&&nearest<.018,side+' grip distance '+nearest);
    }
    const tri=source.index!,p=v();
    for(let i=0;i<tri.count;i+=3){
      const a=pts[tri.getX(i)],b=pts[tri.getX(i+1)],c=pts[tri.getX(i+2)];
      assert.ok(!inside(p.copy(a).add(b).add(c).multiplyScalar(1/3)),'face '+i/3);
      assert.ok(!inside(p.lerpVectors(a,b,.5))&&!inside(p.lerpVectors(b,c,.5))&&!inside(p.lerpVectors(c,a,.5)),'edge '+i/3);
    }
    if(scale===1){
      mesh.geometry=source;
      assert.ok(vertices(mesh).filter(inside).length>1000,'uncorrected baseline should penetrate');
      mesh.geometry=dressed;
    }
    pose.restore();
    assert.equal(mesh.geometry,source);
  }
  pose.dispose();
});

test('the mobile rig absorbs a trot, turns inwards and keeps both hands anchored',assets(mobile),async()=>{
  const {pose,state,anchor,joint,points}=await fixture(mobile);
  for(const scale of [.85,1.15]){
    anchor.scale.setScalar(scale);
    let low=1,high=-1,previous:number|undefined;
    const bars=[v(),v()];
    for(let frame=0;frame<=48;frame++){
      assert.ok(pose.apply(1/60,{...state,phase:frame/24,trot:1,speed:3.8,turn:1.6}));
      const d=pose.diagnostics();
      assert.ok(d.handError<.0001&&d.footError<.0001);
      const y=(joint('Hips').y-points.seat.y)*scale;
      low=Math.min(low,y);high=Math.max(high,y);
      if(previous!==undefined)assert.ok(Math.abs(previous-y)<.008);
      previous=y;
      for(const [i,key] of ['LeftHandMiddle1','RightHandMiddle1'].entries()){
        const p=joint(key);
        if(!frame)bars[i].copy(p);
        else close(p.distanceTo(bars[i]),0);
      }
      assert.ok(joint('Spine2').x>joint('Hips').x);
    }
    assert.ok(high-low>.024&&high-low<=.0251);
  }
  pose.dispose();
});

test('an open palm, interruption and disposal leave the original animation and skin intact',assets(),async()=>{
  const {pose,state,actor,hero,points,joint,mesh}=await fixture();
  actor.update(1.8,.14);
  const source=mesh.geometry,bytes=source.attributes.position.array.slice();
  const nodes=[hero,hero.children[0],...mesh.skeleton.bones];
  const snapshot=()=>nodes.flatMap(n=>[...n.position.toArray(),...n.quaternion.toArray(),...n.scale.toArray()]);
  const before=snapshot();
  const transfer=riderFrame(points,1);
  // An interrupted approach can resume or start over before all panels
  // have been indexed. The original geometry remains in use until then.
  for(const mount of [.007,.034,.08,.042,0,.075,.15]){
    pose.apply(.02,{...state,mount,transfer});
    assert.equal(mesh.geometry,source);
    assert.equal(pose.diagnostics().clothVertices,0);
  }
  pose.restore();
  assert.deepEqual(snapshot(),before);
  transfer.palmR=1;transfer.gripR=0;
  assert.ok(pose.apply(.02,{...state,mount:.8,transfer}));
  close(joint('RightHand').distanceTo(transfer.rightHand.clone().add(v(0,.052,.102))),0);
  assert.notDeepEqual(snapshot(),before);
  const corrected=mesh.geometry;
  let retired=0;
  corrected.addEventListener('dispose',()=>retired++);
  assert.equal(pose.apply(.02,null),false);
  assert.deepEqual(snapshot(),before);
  assert.equal(mesh.geometry,source);
  assert.ok(pose.apply(.02,state));
  assert.equal(mesh.geometry,corrected);
  assert.ok(pose.diagnostics().clothVertices>1000);
  const fit=corrected.getAttribute('position') as THREE.BufferAttribute;
  const version=fit.version;
  state.anchor.position.y+=.001;
  pose.restore();
  assert.ok(pose.apply(.02,state));
  assert.equal(mesh.geometry,corrected);
  assert.equal(fit.version,version,'stationary fit should reuse the buffer');
  pose.dispose();pose.dispose();
  assert.equal(retired,1);
  assert.equal(pose.apply(.02,state),false);
  assert.equal(mesh.geometry,source);
  assert.deepEqual(source.attributes.position.array,bytes);
  assert.deepEqual(snapshot(),before);
  actor.update(.8,.03);
  assert.notDeepEqual(snapshot(),before);
});

test('the hero keeps one WebGPU vertex layout on foot, in the saddle and after dismount',assets(),async()=>{
  const {mesh,actor,pose,state}=await fixture();
  actor.update(0,.016);
  const layout=()=>{
    const slots=new Map<object,number>();
    return Object.keys(mesh.geometry.attributes).sort().map(name=>{
      const a=mesh.geometry.getAttribute(name);
      const buf='data' in a?a.data:a;
      if(!slots.has(buf))slots.set(buf,slots.size);
      return [name,slots.get(buf),a.array.constructor.name,a.itemSize,a.normalized,
        ('data' in a?a.data.stride:a.itemSize)*a.array.BYTES_PER_ELEMENT,
        ('offset' in a?a.offset:0)*a.array.BYTES_PER_ELEMENT];
    });
  };
  const walking=layout(),original=mesh.geometry;
  for(const mount of [.33,.9,1,.73]){
    pose.restore();
    assert.ok(pose.apply(.016,{...state,mount}));
    assert.notEqual(mesh.geometry,original);
    assert.deepEqual(layout(),walking);
  }
  pose.restore();
  assert.deepEqual(layout(),walking);
  pose.dispose();
});
