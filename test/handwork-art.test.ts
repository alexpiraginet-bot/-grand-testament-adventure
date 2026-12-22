import {test} from 'node:test';
import assert from 'node:assert/strict';
import {existsSync,readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js';
import {animatedActor} from '../src/animated-actor.ts';
import {BOARD} from '../src/handwork-layout.ts';
import {workGeometry} from '../src/handwork-art.ts';
import {gripLayer,restoreHandling} from '../src/handwork-pose.ts';
import {TYPES,type ItemKind} from '../src/handwork-physics.ts';

const kinds:ItemKind[]=['jar','basket','bowl','yarn'];
test('both levels of detail keep the support planes, finite normals and triangle budgets',()=>{
  const budgets={jar:5000,bowl:2500,basket:33000,yarn:16000,trestle:1600};
  for(const k of ['trestle',...kinds] as const)for(const detail of [true,false]){
    const g=workGeometry(k,detail);
    g.computeBoundingBox();
    const b=g.boundingBox!;
    const n=g.getAttribute('normal'),p=g.getAttribute('position');
    const facets=(g.index?.count??p.count)/3;
    assert.ok(facets<=(detail?budgets[k]:800),k);
    assert.ok(facets>=180);
    if(k==='trestle'){
      assert.ok(Math.abs(b.max.y-BOARD.height)<.001);
      assert.ok(b.min.y<-.1);
    }else{
      assert.ok(Math.abs(b.min.y)<.00001);
      assert.ok(Math.abs(b.max.y-TYPES[k].height)<.003);
    }
    for(let i=0;i<p.count;i++){
      const r=Math.hypot(p.getX(i),p.getZ(i));
      assert.ok(Number.isFinite(r+p.getY(i)));
      assert.ok(Math.abs(Math.hypot(n.getX(i),n.getY(i),n.getZ(i))-1)<1e-4);
      if(k!=='trestle')assert.ok(r<TYPES[k].radius+.001);
    }
    g.dispose();
  }
});

test('hands follow a turning actor, ease into a cast, cede to cargo and unwind on pause',()=>{
  const root=new THREE.Group(),bones:THREE.Bone[]=[];
  for(const sign of [1,-1]){
    const joint=(name:string)=>{
      const b=new THREE.Bone();
      b.name='mixamorig:'+(sign===1?'Right':'Left')+name;
      bones.push(b);return b;
    };
    const arm=joint('Arm'),fore=joint('ForeArm'),hand=joint('Hand');
    arm.position.set(.16*sign,1.38,0);arm.rotation.x=Math.PI;
    fore.position.y=.28;hand.position.y=.24;
    root.add(arm);arm.add(fore);fore.add(hand);
  }
  const initial=bones.map(b=>[b.position.toArray(),b.quaternion.toArray(),b.scale.toArray()]);
  const layer=gripLayer(root);
  root.position.set(14,3,-37);
  for(let i=0;i<90;i++){
    root.rotation.y=i*.11;
    const point=layer.update(kinds[i%4],1/60);
    assert.ok(point.distanceTo(root.position)<1.25);
    assert.ok(layer.diagnostics().error<1e-5);
  }
  layer.update(null,.3,{reach:1,lift:.65});
  assert.ok(layer.diagnostics().casting);
  const z=root.worldToLocal(bones[2].getWorldPosition(new THREE.Vector3())).z;
  layer.update(null,.3,{reach:0,lift:.22});
  assert.ok(root.worldToLocal(bones[2].getWorldPosition(new THREE.Vector3())).z>z+.11);
  const oars={left:[-.21,1.18,-.27],right:[.26,1.22,-.39]} as const;
  layer.update(null,.3,{reach:.9,lift:.9,oars});
  assert.ok(layer.diagnostics().error<1e-5);
  for(const [side,goal] of [['Right',oars.right],['Left',oars.left]] as const){
    const joint=root.getObjectByName('mixamorig:'+side+'Hand')!;
    const wrist=root.worldToLocal(joint.getWorldPosition(new THREE.Vector3()));
    assert.ok(wrist.distanceTo(new THREE.Vector3(...goal))<1e-5);
  }
  layer.update('jar',.3,{reach:.9,lift:.9,oars});
  assert.equal(layer.diagnostics().casting,false);
  const hand=root.getObjectByName('mixamorig:RightHand')!;
  const point=()=>hand.getWorldPosition(new THREE.Vector3());
  let last=point();
  for(let i=1;i<=15;i++){
    layer.update(null,.016,undefined,i<=11?i/11:undefined);
    assert.ok(point().distanceTo(last)<.08);
    last=point();
  }
  layer.update('jar',.3);
  for(let i=0;i<120;i++)layer.update('jar',0);
  restoreHandling(root);
  assert.deepEqual(bones.map(b=>[b.position.toArray(),b.quaternion.toArray(),b.scale.toArray()]),initial);
  layer.update(null,1);
  assert.equal(layer.diagnostics().blend,0);
  assert.equal(gripLayer(new THREE.Group()).diagnostics().arms,0);
});

const file=new URL('../public/models/tripo-r1/heroi-2fe504810710.glb',import.meta.url);
test('runtime skeleton reaches both wrists during idle and walk without altering a native clip',{
  skip:!existsSync(file)?'Prepare licensed model assets to check the real skeleton.':false,
},async()=>{
  // Omit images from an in-memory copy so this test needs neither WebGL nor a DOM.
  const bytes=readFileSync(file),size=bytes.readUInt32LE(12);
  const json=JSON.parse(bytes.toString('utf8',20,20+size));
  delete json.images;delete json.textures;json.materials=[{}];
  for(const mesh of json.meshes)for(const part of mesh.primitives)part.material=0;
  bytes.fill(32,20,20+size);
  const metadata=JSON.stringify(json);
  assert.ok(Buffer.byteLength(metadata)<=size);
  bytes.write(metadata,20,'utf8');
  const data=bytes.buffer.slice(bytes.byteOffset,bytes.byteOffset+bytes.byteLength) as ArrayBuffer;
  const {scene,animations}=await new GLTFLoader().parseAsync(data,'');
  const clips=()=>JSON.stringify(animations.map(c=>THREE.AnimationClip.toJSON(c)));
  const before=clips();
  const actor=animatedActor(scene,animations),layer=gripLayer(actor.root);
  assert.equal(layer.diagnostics().arms,2);
  for(let i=0;i<240;i++){
    actor.root.rotation.y=i*.039;
    actor.update(i<60?0:2.8,1/60);
    layer.update(kinds[Math.floor(i/60)],1/60);
    assert.ok(layer.diagnostics().error<.001);
  }
  for(let i=0;i<40;i++){
    actor.update(0,1/60);
    layer.update(null,1/60);
  }
  assert.equal(layer.diagnostics().blend,0);
  assert.equal(clips(),before);
});
