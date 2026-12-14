import {test} from 'node:test';
import assert from 'node:assert/strict';
import {existsSync,readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js';
import {clone as cloneSkeleton} from 'three/addons/utils/SkeletonUtils.js';
import {faunaAssetsManifest} from '../src/fauna-assets-manifest.ts';
import {donkeyPad,prepareDonkeyPad} from '../src/donkey-pad.ts';

test('only the reviewed R8 skin can be fitted',()=>{
  const root=new THREE.Group(),scene=new THREE.Group();root.add(scene);
  prepareDonkeyPad(scene);assert.equal(donkeyPad(root,scene),null);
  assert.deepEqual(root.children,[scene]);
});

// Drop only the material references of this in-memory copy. Node does not
// need DOM image loaders to measure the original skin, bones and animation.
async function readDonkey(file:URL){
  const raw=readFileSync(file),n=raw.readUInt32LE(12),doc=JSON.parse(raw.toString('utf8',20,20+n));
  for(const mesh of doc.meshes)for(const p of mesh.primitives)delete p.material;
  for(const key of ['images','textures','samplers','materials','extensionsRequired','extensionsUsed'])delete doc[key];
  raw.fill(32,20,20+n);raw.write(JSON.stringify(doc),20);
  return new GLTFLoader().parseAsync(raw.buffer.slice(raw.byteOffset,raw.byteOffset+raw.byteLength) as ArrayBuffer,'');
}

for(const mobile of [true,false]){
  const spec=faunaAssetsManifest(mobile,'/').find(a=>a.kind==='donkey')!;
  const file=new URL('../public'+spec.url,import.meta.url);
  test(`pad and handhold follow both R8 clips in the scaled actor frame (${mobile?'mobile':'desktop'})`,
    {skip:!existsSync(file)?'Prepare the native fauna GLBs first.':false},async()=>{
      const gltf=await readDonkey(file);
      prepareDonkeyPad(gltf.scene);assert.equal(gltf.scene.children.length,1);
      const root=new THREE.Group(),scene=cloneSkeleton(gltf.scene);
      root.add(scene);root.position.set(-14,3,401);root.rotation.set(.13,-.93,-.11,'YXZ');
      root.scale.setScalar(mobile ? .85 : 1.15);
      const skin=scene.getObjectByProperty('isSkinnedMesh',true) as THREE.SkinnedMesh;
      const mixer=new THREE.AnimationMixer(scene);
      const pad=donkeyPad(root,scene);assert.ok(pad);
      const cloth=pad.group.children[0] as THREE.SkinnedMesh<THREE.BufferGeometry,THREE.MeshStandardMaterial>;
      assert.equal(pad.group.children.length,1);assert.equal(cloth.skeleton,skin.skeleton);
      assert.ok(cloth.geometry.index!.count<=7000*3);
      assert.equal(cloth.material.map?.colorSpace,THREE.SRGBColorSpace);
      const down=new THREE.Vector3(0,-1,0),ray=new THREE.Raycaster();
      function above(point:THREE.Vector3){
        ray.set(root.localToWorld(point.clone().addScaledVector(down,-.06)),down.clone().transformDirection(root.matrixWorld));
        const hit=ray.intersectObject(cloth,false)[0];assert.ok(hit);
        return root.worldToLocal(hit.point).y-point.y;
      }
      for(const clip of gltf.animations){
        mixer.stopAllAction();mixer.clipAction(clip).reset().play();
        for(const lift of [0,.25,.5,.75,1]){
          mixer.setTime(.93*lift*clip.duration);pad.update(undefined,lift);
          root.updateMatrixWorld(true);
          assert.ok(Math.abs(above(pad.seat))<.002);
          for(const hand of [pad.leftHand,pad.rightHand]){
            const radius=above(hand);assert.ok(radius>.010&&radius<.018);
          }
          assert.ok(pad.leftKnee.x<-.20&&pad.rightKnee.x>.39);
          const position=cloth.geometry.getAttribute('position') as THREE.BufferAttribute;
          const revision=position.version;pad.update(undefined,lift);assert.equal(position.version,revision);
        }
      }
      const change=new THREE.Matrix4().makeRotationZ(.083).setPosition(.016,-.012,0);
      pad.update(change,1);
      assert.ok(pad.seat.distanceTo(new THREE.Vector3(.089,1.002,.08).applyMatrix4(change))<1e-6);
      const other=new THREE.Group(),copy=cloneSkeleton(gltf.scene);other.add(copy);
      const second=donkeyPad(other,copy);assert.ok(second);
      const otherMesh=second.group.children[0] as THREE.SkinnedMesh;
      assert.notEqual(otherMesh.geometry,cloth.geometry);assert.notEqual(otherMesh.skeleton,cloth.skeleton);
      let released=0;
      for(const resource of [cloth.geometry,cloth.material,cloth.material.map!])resource.addEventListener('dispose',()=>released++);
      skin.geometry.addEventListener('dispose',()=>assert.fail('body asset belongs to the fauna cache'));
      pad.dispose();pad.dispose();assert.equal(released,3);
      assert.deepEqual(root.children,[scene]);assert.equal(second.group.parent,other);
      second.dispose();
    });
}
