import {test} from 'node:test';
import assert from 'node:assert/strict';
import {existsSync,readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js';
import {faunaAssetsManifest} from '../src/fauna-assets-manifest.ts';
import {careRig,presentFood} from '../src/fauna-gestures.ts';
import type {FaunaAgent} from '../src/fauna-simulation.ts';

/** Load the actual skin, weights, bones and motion tracks. Node has no DOM
 * image decoder, so omit the material references in this in-memory copy. */
async function skeleton(url:URL){
  const bytes=readFileSync(url),length=bytes.readUInt32LE(12);
  const json=JSON.parse(bytes.subarray(20,20+length).toString());
  for(const mesh of json.meshes)for(const p of mesh.primitives)delete p.material;
  delete json.materials;delete json.textures;delete json.images;
  const header=JSON.stringify(json);
  assert.ok(Buffer.byteLength(header)<=length);
  bytes.fill(32,20,20+length);bytes.write(header,20);
  return new GLTFLoader().parseAsync(new Uint8Array(bytes).buffer,'');
}

for(const mobile of [false,true])for(const spec of faunaAssetsManifest(mobile,'/')){
  const url=new URL('../public'+spec.url,import.meta.url);
  const hen=spec.kind==='chicken';
  const actor:FaunaAgent={id:spec.kind,kind:spec.kind,x:0,y:0,z:0,time:1.22,phase:0,scale:1,
    homeX:0,homeZ:0,seed:13,moving:false,speed:0,heading:0,...spec.body,care:{
      response:hen?'grain':'water',elapsed:1.22,duration:hen?2.65:3.55,sated:30,settled:6,attentive:true,
      leading:false,accompanied:false,approach:false,halted:0,planIn:0,path:[],offeredFrom:{x:0,z:hen?-1.27:-1.68},
    }};
  test(spec.kind+' '+(mobile?'mobile':'desktop')+' rig reaches the food and leaves foot contacts intact',
    {skip:existsSync(url)?false:'Optional R8 GLBs have not been fetched'},async()=>{
    const {scene,animations}=await skeleton(url);
    const root=new THREE.Group();root.add(scene);
    const mixer=new THREE.AnimationMixer(scene);
    const clip=THREE.AnimationClip.findByName(animations,spec.idleClip??spec.idlePose!.clip);
    assert.ok(clip);mixer.clipAction(clip).play();mixer.update(0);root.updateMatrixWorld(true);
    const rig=careRig(root,scene,actor);assert.ok(rig);
    const mesh=scene.getObjectByProperty('isSkinnedMesh',true) as THREE.SkinnedMesh;
    assert.ok(mesh?.isSkinnedMesh);
    const skin=(i:number)=>mesh.getVertexPosition(i,new THREE.Vector3()).applyMatrix4(mesh.matrixWorld);
    const neutral=Array.from({length:mesh.geometry.attributes.position.count},(_,i)=>skin(i));
    const feet:number[]=[],head:number[]=[];
    const g=mesh.geometry.attributes;
    for(let i=0;i<neutral.length;i++){
      if(neutral[i].y<.06)feet.push(i);
      let best=0;
      for(let j=1;j<4;j++)if(g.skinWeight.getComponent(i,j)>g.skinWeight.getComponent(i,best))best=j;
      const joint=mesh.skeleton.bones[g.skinIndex.getComponent(i,best)];
      if(joint.name.startsWith('tripoHead'))head.push(i);
    }
    assert.ok(feet.length>0);assert.ok(head.length>0);
    for(const elapsed of [.85,1.22,1.74,2.27]){
      actor.care!.elapsed=elapsed;
      rig.restore();mixer.update(0);rig.apply(actor,actor.care!.offeredFrom!);root.updateMatrixWorld(true);
      for(const i of feet)assert.ok(skin(i).distanceTo(neutral[i])<.001,'foot slid during feeding');
      if(elapsed<1)continue;
      const minimum=Math.min(...head.map(i=>skin(i).y));
      assert.ok(hen?minimum>=-.005&&minimum<.023:minimum>.395&&minimum<.455,'muzzle height '+minimum);
    }
    rig.restore();root.updateMatrixWorld(true);
    for(const i of head)assert.ok(skin(i).distanceTo(neutral[i])<.00001,'gesture leaked into base pose');
  });
}

test('transient grains and water appear at the handoff, hide on completion and release their own resources',()=>{
  for(const kind of ['chicken','donkey'] as const){
    const root=new THREE.Group(),hen=kind==='chicken';
    const a={kind,x:0,z:0,scale:1,care:{elapsed:0,duration:3.55,offeredFrom:{x:0,z:-1.4}}} as FaunaAgent;
    const food=presentFood(root,a),display=root.children[0];
    assert.equal(display.visible,false);
    food.update(a);assert.equal(display.visible,!hen);
    a.care!.elapsed=1;food.update(a);assert.ok(display.visible);
    if(hen){
      const grains=display.children[0] as THREE.InstancedMesh;
      assert.equal(grains.count,15);
      a.care!.elapsed=1.85;food.update(a);assert.equal(grains.count,5);
      a.care!.elapsed=2.5;food.update(a);assert.equal(display.visible,false);
    }else{
      const surface=display.children.at(-1)!,height=surface.position.y;
      a.care!.elapsed=2.4;food.update(a);assert.ok(surface.position.y<height);
    }
    a.care!.offeredFrom=null;food.update(a);assert.equal(display.visible,false);
    let disposed=0;
    display.children.forEach(o=>(o as THREE.Mesh).geometry.addEventListener('dispose',()=>disposed++));
    food.dispose();
    assert.equal(disposed,display.children.length);assert.equal(root.children.length,0);
  }
});
