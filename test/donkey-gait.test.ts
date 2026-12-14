import {test} from 'node:test';
import assert from 'node:assert/strict';
import {existsSync,readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js';
import {faunaAssetsManifest} from '../src/fauna-assets-manifest.ts';
import {donkeyGait} from '../src/donkey-gait.ts';

const point=()=>new THREE.Vector3();
const level=()=>2;
const source=(mobile:boolean)=>new URL('../public'+faunaAssetsManifest(mobile).find(a=>a.kind==='donkey')!.url,import.meta.url);
const approved=(mobile:boolean)=>({skip:existsSync(source(mobile))?false:'Requires the approved optional R8 donkey.'});

// Decode both original skins and animation tracks in Node. Only the in-memory
// material references are omitted because CPU skinning needs no image decoder.
async function actor(mobile=false,scale=1){
  const bytes=readFileSync(source(mobile)),length=bytes.readUInt32LE(12);
  const json=JSON.parse(bytes.toString('utf8',20,20+length));
  for(const mesh of json.meshes)for(const primitive of mesh.primitives)delete primitive.material;
  delete json.materials;delete json.images;delete json.textures;
  const header=JSON.stringify(json);assert.ok(Buffer.byteLength(header)<=length);
  bytes.fill(32,20,20+length);bytes.write(header,20);
  const {scene,animations}=await new GLTFLoader().parseAsync(new Uint8Array(bytes).buffer,'');
  const root=new THREE.Group();root.add(scene);
  const mixer=new THREE.AnimationMixer(scene);
  const clip=THREE.AnimationClip.findByName(animations,'donkey-idle-r8');assert.ok(clip);
  mixer.clipAction(clip).play();
  mixer.update(0);root.updateMatrixWorld(true);
  const mesh=scene.getObjectByProperty('isSkinnedMesh',true) as THREE.SkinnedMesh;
  const trunk=scene.getObjectByName('tripoRoot')!,rest=trunk.getWorldPosition(point());
  const feet=['bone_9','tripo0_Right_Limb_2','tripo0_Left_Limb_3','tripo1_Right_Limb_3'].map(n=>scene.getObjectByName(n)!);
  const vertex=(i:number,p:THREE.Vector3)=>mesh.getVertexPosition(i,p).applyMatrix4(mesh.matrixWorld);
  // Independent masks in the actual idle mesh, including shared influences.
  const soles=feet.map(()=>[] as number[]),p=point();
  for(let i=0;i<mesh.geometry.attributes.position.count;i++){
    vertex(i,p);if(p.y<.08)soles[(p.z>0?2:0)+(p.x>.08?1:0)].push(i);
  }
  assert.ok(soles.every(indices=>indices.length>20));
  root.scale.setScalar(scale);root.position.set(-7204.12,2,3521.7);
  const gait=donkeyGait(root,scene);assert.ok(gait);
  let heading=.82;
  function frame(dt:number,speed:number,turn=0,floor:(x:number,z:number)=>number=level){
    heading+=turn*dt;
    const c=Math.cos(heading),s=Math.sin(heading);
    const x=root.position.x+s*speed*dt,z=root.position.z-c*speed*dt;
    const grade=(dx:number,dz:number)=>Math.atan2(floor(x+.43*dx,z+.43*dz)-floor(x-.43*dx,z-.43*dz),.86);
    root.position.set(x,floor(x,z),z);root.rotation.set(grade(s,-c),-heading,grade(c,s),'YXZ');
    gait!.restore();mixer.update(dt);
    const state=gait!.apply(dt,floor);
    root.updateMatrixWorld(true);
    const expected=rest.clone().applyMatrix4(state.body).applyMatrix4(root.matrixWorld);
    assert.ok(expected.distanceTo(trunk.getWorldPosition(p))<.00001,'blanket frame must follow the trunk');
    return state;
  }
  return {root,mesh,mixer,feet,soles,vertex,gait,frame};
}

test('an unrelated fauna rig is left alone',()=>{
  const root=new THREE.Group(),scene=new THREE.Group();root.add(scene);
  const b=new THREE.Bone();b.name='tripoRoot';scene.add(b);
  assert.equal(donkeyGait(root,scene),null);assert.deepEqual(b.position.toArray(),[0,0,0]);
});

for(const mobile of [false,true])test('four walking beats and two diagonal trot beats on the '+(mobile?'512':'1024')+' R8 skin',
  approved(mobile),async()=>{
    const scale=mobile?.85:1.15;
    const {frame,feet,soles,vertex}=await actor(mobile,scale);
    const dt=1/60,last=feet.map(point),contact=feet.map(point),p=point(),ankle=point();
    const beats:number[]=[],pairs:number[]=[];
    let previous=15,high=0,grounded=0;
    for(let i=0;i<468;i++){
      const t=i*dt,speed=Math.min(4,3.2*t,1.1+3.2*Math.max(0,t-3.6));
      const s=frame(dt,speed);
      assert.ok(s.phase>=0&&s.phase<1);assert.ok(Math.abs(s.speed-speed)<1e-7);
      assert.equal(s.strikes,s.contacts&~previous);
      if(t>1&&t<3.6&&s.strikes)beats.push(s.strikes);
      if(t>5.2){
        assert.ok(s.cadence>2.4&&s.cadence<2.9&&s.trot>.98);
        if(s.strikes)pairs.push(s.strikes);
      }
      for(let j=0;j<4;j++){
        const mask=1<<j;
        feet[j].getWorldPosition(ankle);
        if(i&&s.contacts&previous&mask){
          assert.ok(ankle.distanceTo(last[j])<.00001,'ankle slipped while planted');
          assert.ok(s.hooves[j].distanceTo(contact[j])<1e-9);
          grounded++;
        }
        last[j].copy(ankle);contact[j].copy(s.hooves[j]);
        let y=Infinity;
        for(const index of soles[j])y=Math.min(y,vertex(index,p).y-2);
        assert.ok(y>-.001&&y<.16,'heel penetration or excessive lift');
        if(s.contacts&mask)assert.ok(y<.002,'planted hoof floated');
        high=Math.max(high,y/scale);
      }
      previous=s.contacts;
    }
    const sequence=[1,8,2,4];
    assert.ok(beats.length>=10&&pairs.length>=10&&grounded>500);
    for(let i=0;i<beats.length;i++)assert.equal(beats[i],sequence[(i+sequence.indexOf(beats[0]))%4]);
    for(let i=0;i<pairs.length;i++){
      assert.ok(pairs[i]===6||pairs[i]===9);
      if(i)assert.notEqual(pairs[i],pairs[i-1]);
    }
    assert.ok(high>.1&&high<.14);
  });

test('slopes, rapid turns, braking, backing and recovery keep contacts in world space',approved(false),async()=>{
  const floor=(x:number,z:number)=>2+.2*Math.sin(.59*x)+.16*Math.cos(.79*z)+.025*Math.cos(1.57*x+1.12*z);
  for(const hz of [20,120]){
    const {frame,feet,vertex,gait}=await actor(false,hz===20?1.15:.85);
    const last=feet.map(point),p=point(),tips=[3141,9420,2026,10461];
    let previous=15,observedReverse=false,spin=0;
    for(let i=0;i<=7*hz;i++){
      const t=i/hz;
      const speed=t<2.3?Math.min(3.2*t,4):t<3.3?Math.max(0,4-4.8*(t-2.3)):t<5?0:t<6?-.85:0;
      const turn=t>=3.3&&t<5?2.7:t>1.2&&t<2.3?-1.3:0;
      const s=frame(1/hz,speed,turn,floor);
      if(t>3.6&&t<5&&s.strikes)spin++;
      if(s.speed<-.8)observedReverse=true;
      assert.ok(Math.abs(s.bob)<.06&&Math.abs(s.roll)<.07&&Math.abs(s.pitch)<.05);
      for(let j=0;j<4;j++){
        const mask=1<<j;
        vertex(tips[j],p);
        if(i&&s.contacts&previous&mask)assert.ok(last[j].distanceTo(p)<.0016,'skin drift');
        if(s.contacts&mask)assert.ok(Math.abs(p.y-floor(p.x,p.z))<.0025);
        last[j].copy(p);
      }
      previous=s.contacts;
    }
    assert.ok(observedReverse&&spin>4);
    assert.equal(gait.state.contacts,15);assert.equal(gait.state.strikes,0);assert.equal(gait.state.cadence,0);
  }
});

test('pausing, reapplying and releasing restore the mixer without accumulating transforms',approved(false),async()=>{
  const {gait,mesh,mixer,root,frame}=await actor();
  for(let i=0;i<65;i++)frame(.02,Math.min(i*.064,4));
  const pose=()=>mesh.skeleton.bones.flatMap(b=>[...b.position.toArray(),...b.quaternion.toArray()]);
  const moving=pose(),phase=gait.state.phase;
  gait.apply(0);gait.apply(NaN);assert.deepEqual(pose(),moving);assert.equal(gait.state.phase,phase);
  gait.restore();const idle=pose();assert.notDeepEqual(idle,moving);
  gait.restore();assert.deepEqual(pose(),idle);
  mixer.update(.01);const base=pose();
  root.position.z+=1500;const s=gait.apply(.01,level);
  assert.equal(s.contacts,15);assert.equal(s.strikes,0);assert.equal(s.speed,0);
  gait.restore();assert.deepEqual(pose(),base);
});

test('pivot and reverse steering separate opposite hooves without losing the last walking support',approved(true),async()=>{
  for(const hz of [20,60,120]){
    const scale=hz===20?.85:1.15;
    const {frame,root,feet}=await actor(true,scale);
    const p=point(),q=point(),prior=feet.map(point);
    let contacts=15;
    for(let i=0;i<6*hz;i++){
      const t=i/hz;
      const s=frame(1/hz,t<3?0:-.85,t<3?(t<1.5?2.7:-2.7):Math.sign(Math.sin(4*t))*2.35);
      assert.notEqual(s.contacts,0,'only a trot can have a suspension phase');
      assert.equal(s.strikes,s.contacts&~contacts);
      for(let j=0;j<4;j++){
        feet[j].getWorldPosition(p);
        if(i&&(s.contacts&contacts&(1<<j)))assert.ok(p.distanceTo(prior[j])<.00001);
        prior[j].copy(p);
      }
      for(const side of [0,2]){
        const left=root.worldToLocal(p.copy(s.hooves[side]));
        const right=root.worldToLocal(q.copy(s.hooves[side+1]));
        assert.ok(right.x-left.x>.13,'opposing sole tracks crossed');
      }
      contacts=s.contacts;
    }
  }
});

test('a sudden stop on a grade and an interrupted return do not snap the saddle or feet',approved(false),async()=>{
  for(const hz of [50,120]){
    const {gait,root,mixer}=await actor(false,.85);
    const dt=1/hz,prior=gait.state.hooves.map(point);
    let bob=0,heading=0;
    for(let i=0;i<=5*hz;i++){
      const t=i*dt;
      const speed=t<.2?0:t<.62?1.2:t<.82?2.8:t<2.38?4.1:t<2.55?0:t<3.1?-.8:0;
      const turn=t<.62?0:t<1.36?1.67:t<2.1?-1.68:t<3.5?0:2.7;
      const pitch=.082*Math.sin(t*2.88);
      heading+=turn*dt;
      root.position.x+=speed*dt*Math.sin(heading);root.position.z-=speed*dt*Math.cos(heading);
      root.position.y+=speed*dt*Math.sin(pitch);
      root.rotation.set(pitch,-heading,.056*Math.cos(t*2.09),'YXZ');
      gait.restore();mixer.update(dt);const s=gait.apply(dt);
      assert.ok(Math.abs(s.bob-bob)<.7*dt,'saddle height discontinuity');
      assert.ok(Math.abs(s.bob)<.04);
      for(let j=0;j<4;j++){
        if(i)assert.ok(prior[j].distanceTo(s.hooves[j])<11*dt,'hoof jumped across its swing');
        prior[j].copy(s.hooves[j]);
      }
      bob=s.bob;
    }
  }
});
