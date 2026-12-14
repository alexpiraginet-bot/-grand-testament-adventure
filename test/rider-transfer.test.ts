import {test} from 'node:test';
import assert from 'node:assert/strict';
import {existsSync,readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js';
import {requireHero} from '../src/character-quality.ts';
import {donkeyPad} from '../src/donkey-pad.ts';
import {createRiderPose,riderFrame} from '../src/rider-pose.ts';
import {RIDER_TRANSFER_SECONDS,riderApproach,riderRopeLift,riderTransfer} from '../src/rider-transfer.ts';

const v=(x=0,y=0,z=0)=>new THREE.Vector3(x,y,z);
const model=(path:string)=>new URL('../public/models/'+path+'.glb',import.meta.url);
const hero=model('tripo-r1/heroi-2fe504810710');
const desktop=model('fauna-r8/donkey-r8-walk-1024-de6552cc3150');
const mobile=model('fauna-r8/donkey-r8-walk-512-25bd1f401968');

test('street alignment, both mounting sides and a blocked exit share one reversible curve',()=>{
  const parent=new THREE.Group(),anchor=new THREE.Group();
  parent.add(anchor);parent.position.set(1410,6,-805);
  anchor.rotation.set(-.07,2.128,.046,'YXZ');
  const points={seat:v(.089,1.002,.08),leftHand:v(-.016,1.187,-.207),rightHand:v(.194,1.187,-.207),
    leftKnee:v(-.219,.80,-.156),rightKnee:v(.397,.80,-.156)};
  const saved=JSON.stringify(points);
  for(const scale of [.85,1,1.15])for(const side of [-1,1] as const){
    anchor.scale.setScalar(scale);
    const start=v(side*(.314+.78/scale),.025,-.22/scale);
    const world=anchor.localToWorld(start.clone());
    const a=riderApproach(anchor,world);
    assert.equal(a.side,side);
    assert.ok(a.origin.distanceTo(start)<1e-9&&Math.abs(a.scale-scale)<1e-9);
    const frame=(t:number)=>riderTransfer(t,a.side,a.origin,points,a.scale);
    assert.equal(frame(0).blend,0);
    assert.equal(frame(0).yaw,side*Math.PI/2);
    const pause=frame(.68);
    frame(.33);frame(.9);
    assert.deepEqual(frame(.68),pause);
    assert.deepEqual(frame(1),riderFrame(points,a.scale));
    assert.ok(frame(.9999).pelvis.distanceTo(frame(1).pelvis)<1e-5);
    assert.equal(riderRopeLift(0),0);assert.equal(riderRopeLift(1),1);
    assert.equal(JSON.stringify(points),saved);
  }
});

// Load the original geometry, skeleton and animations without decoding textures.
async function native(file:URL){
  const bytes=readFileSync(file),length=bytes.readUInt32LE(12);
  const meta=JSON.parse(bytes.toString('utf8',20,20+length));
  delete meta.images;delete meta.textures;meta.materials=[{}];
  for(const m of meta.meshes)for(const p of m.primitives)p.material=0;
  const json=JSON.stringify(meta);assert.ok(Buffer.byteLength(json)<=length);
  bytes.fill(32,20,20+length);bytes.write(json,20,'utf8');
  return new GLTFLoader().parseAsync(bytes.buffer.slice(bytes.byteOffset,bytes.byteOffset+bytes.byteLength) as ArrayBuffer,'');
}

for(const [file,side,scale] of [[desktop,1,1.15],[mobile,-1,.85]] as const){
  const skip=existsSync(hero)&&existsSync(file)?false:'Prepare the native hero and donkey GLBs first.';
  test('street support, open palms and the swinging sandal on the '+(side>0?'right':'left')+' side',{skip},async()=>{
    const actor=requireHero(await native(hero)),root=actor.root,pose=createRiderPose(root);
    const asset=await native(file),anchor=new THREE.Group();
    anchor.add(asset.scene);anchor.scale.setScalar(scale);
    const mixer=new THREE.AnimationMixer(asset.scene);
    mixer.clipAction(asset.animations.find(a=>a.name==='donkey-idle-r8')!).play();mixer.update(0);
    anchor.updateMatrixWorld(true);
    const pad=donkeyPad(anchor,asset.scene)!;assert.ok(pad&&pose.available);
    const start=v(side*(.314*scale+.78),0,.22*side),{origin}=riderApproach(anchor,start);
    root.position.copy(start);root.rotation.y=side*Math.PI/2;actor.setGround(()=>0);
    const mesh=root.getObjectByProperty('isSkinnedMesh',true) as THREE.SkinnedMesh;
    const {skinIndex}=mesh.geometry.attributes;
    const tags=Array.from({length:skinIndex.count},(_,i)=>mesh.skeleton.bones[skinIndex.getX(i)].name);
    const rear=side>0?'Left':'Right',ankle=mesh.skeleton.getBoneByName('mixamorig'+rear+'Foot')!;
    const blanket=pad.group.children[0] as THREE.SkinnedMesh;
    const p=v(),dt=RIDER_TRANSFER_SECONDS/64;
    let over=0,lowest=Infinity,highest=-Infinity,ankleRise=0;
    function apply(mount:number,step:number){
      pose.restore();actor.update(0,step);
      pad.update(undefined,riderRopeLift(mount));anchor.updateMatrixWorld(true);
      const transfer=riderTransfer(mount,side,origin,pad,scale);
      const active=pose.apply(step,{anchor,points:pad,phase:0,speed:0,turn:0,trot:0,mount,transfer});
      assert.equal(active,mount>0);
      root.updateMatrixWorld(true);
    }
    for(let j=0;j<=64;j++){
      const mount=side>0?j/64:1-j/64;
      apply(mount,dt);
      const status=pose.diagnostics();
      assert.ok(status.handError<.012&&status.footError<.012,'reachable limbs at '+mount);
      if(mount<.355){
        let support=Infinity;
        for(let i=0;i<tags.length;i++)if(/Foot|Toe/.test(tags[i])){
          mesh.getVertexPosition(i,p).applyMatrix4(mesh.matrixWorld);
          support=Math.min(support,p.y);
        }
        lowest=Math.min(lowest,support);highest=Math.max(highest,support);
      }
      if(mount===.375){
        const wool=Array.from({length:blanket.geometry.attributes.position.count},(_,i)=>
          blanket.getVertexPosition(i,v()).applyMatrix4(blanket.matrixWorld));
        for(const name of ['LeftHand','RightHand']){
          let gap=Infinity;
          for(let i=0;i<tags.length;i++)if(tags[i].includes(name)){
            mesh.getVertexPosition(i,p).applyMatrix4(mesh.matrixWorld);
            for(const q of wool)gap=Math.min(gap,p.distanceToSquared(q));
          }
          assert.ok(gap<.021**2,name+' rests on the blanket, gap '+Math.sqrt(gap));
        }
      }
      ankle.getWorldPosition(p);
      if(Math.abs(p.x-pad.seat.x*scale)<.12&&p.z>.38){
        over++;ankleRise=Math.max(ankleRise,p.y-pad.seat.y*scale);
      }
    }
    assert.ok(over>0&&ankleRise>.14,'the rear ankle passes above the croup');
    assert.ok(lowest>-.006&&highest<.007,'a sandal supports the approach '+lowest+'..'+highest);
    // The same progress must give the same bones after interrupting a transfer.
    apply(.67,0);
    const saved=mesh.skeleton.bones.map(b=>b.matrixWorld.clone());
    apply(.23,0);apply(.67,0);
    for(const [i,b] of mesh.skeleton.bones.entries()){
      assert.ok(b.matrixWorld.elements.every((x,k)=>Math.abs(x-saved[i].elements[k])<1e-7),b.name);
    }
    pose.restore();assert.ok(root.position.distanceTo(start)<1e-8);
    // Check reach at both accepted limits, even without a matching tilt.
    for(const height of [-.35,.35]){
      origin.y=height/scale;root.position.y=height;actor.setGround(()=>height);
      for(const t of [.16,.218,.286,.34,.375,.428]){
        apply(t,0);
        const status=pose.diagnostics();
        assert.ok(status.handError<.012&&status.footError<.012,'bank reach at '+height+' / '+t);
      }
      pose.restore();
    }
    pose.dispose();pad.dispose();
  });
}
