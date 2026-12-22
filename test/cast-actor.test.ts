import {test} from 'node:test';
import assert from 'node:assert/strict';
import {existsSync,readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import * as THREE from 'three/webgpu';
import type {GLTF} from 'three/addons/loaders/GLTFLoader.js';
import {castActor} from '../src/cast-actor.ts';
import {CAST_IDS,castProfile,checkCastPackage} from '../src/cast-assets.ts';
import {encodedImageSize} from '../src/asset-loading.ts';
import {characterDiagnostics} from '../src/character-quality.ts';

test('empty assets never create a visible placeholder',()=>{
  const scene=new THREE.Group();
  assert.throws(()=>castActor({scene,animations:[]},castProfile('andre',true),()=>{}),/reviewed mesh/);
  assert.equal(scene.parent,null);
});

// Exercise every *available* private GLB. A public checkout contains none.
for(const id of CAST_IDS)for(const mobile of [false,true]){
  const spec=castProfile(id,mobile);
  const file=new URL('../assets-src/installed'+spec.url,import.meta.url);
  if(!existsSync(file))continue;
  test('local '+id+' '+spec.tier+' matches its hash, pose, textures, motion and foot contacts',async()=>{
    const bytes=readFileSync(file);
    assert.equal(createHash('sha256').update(bytes).digest('hex'),spec.sha256);
    checkCastPackage(new Uint8Array(bytes).buffer,spec);
    const {unpack,readPose}=await import(new URL('../tools/npc/prepare_fishermen.mjs',import.meta.url).href);
    const asset=unpack(bytes),size=spec.textureMaxSize;
    const images=asset.json.images.map((im:{bufferView:number})=>{
      const v=asset.json.bufferViews[im.bufferView],at=v.byteOffset??0;
      const info=encodedImageSize(asset.bin.subarray(at,at+v.byteLength));
      assert.deepEqual(info,{width:size,height:size});
      return info;
    });
    // The real mesh, bind matrices and clips run on CPU. Real image decoding
    // is tested in the WebGL studio; Node only needs the measured headers.
    const pose:{object:GLTF;sample:(name:string,t:number)=>THREE.Box3;dispose:()=>void}=await readPose(asset);
    const box=pose.sample('idle',0);
    assert.ok(Math.abs(box.min.y)<1e-4&&Math.abs(box.max.y-spec.height)<1e-4);
    const textures=images.map((image:unknown)=>{
      const texture=new THREE.Texture();texture.image=image;return texture;
    });
    pose.object.scene.traverse(o=>{
      const m=o as THREE.SkinnedMesh;
      if(m.isSkinnedMesh){
        const mat=m.material as THREE.MeshStandardMaterial;
        [mat.normalMap,mat.map,mat.roughnessMap]=textures;
      }
    });
    const scene=new THREE.Scene();
    let releases=0;
    const actor=castActor(pose.object,spec,()=>{
      releases++;pose.dispose();for(const t of textures)t.dispose();
    });
    assert.throws(()=>castActor(pose.object,spec,()=>{}),/owner/);
    const skin=actor.root.getObjectByProperty('isSkinnedMesh',true) as THREE.SkinnedMesh;
    const material=skin.material as THREE.MeshStandardNodeMaterial;
    assert.ok(material.roughnessNode);
    assert.equal(material.metalness,0);
    assert.equal(material.normalMap?.anisotropy,mobile?2:4);
    scene.add(actor.root);
    actor.update(.04,1,true);
    assert.equal(characterDiagnostics(scene).npcs,0);
    actor.place({x:0,z:0},0,0);actor.update(0,0,true,true);
    assert.equal(actor.diagnostics().mixerTime,0);
    assert.ok(actor.diagnostics().feet.legs.every(l=>Math.abs(l.gap)<.01));
    for(let i=0;i<42;i++)actor.update(1/30,0,true,false,1);
    const initial=actor.diagnostics(),report=characterDiagnostics(scene);
    assert.equal(report.npcs,1);assert.equal(report.primitiveHumanMeshes,0);
    assert.equal(report.rendered[0].id,id);
    assert.equal(report.rendered[0].skinnedMeshes,1);
    assert.equal(report.rendered[0].source,'elenco-r16/'+spec.sha256);
    assert.ok(initial.gesture>.99&&initial.weight===0);
    assert.deepEqual(initial.clips,{idle:'idle',walk:'walk'});
    assert.ok(initial.feet.legs.every(l=>l.probes>=20&&Math.abs(l.gap)<.01));
    actor.update(.05,1.7,true,true);
    assert.deepEqual(actor.diagnostics(),initial);
    const surface=(x:number,z:number)=>x*.07-z*.18;
    actor.setGround(surface);
    const point=new THREE.Vector3();
    let swing=false;
    for(let tick=1;tick<=95;tick++){
      const z=-1.7*tick/30;
      actor.place({x:0,z},surface(0,z),0);
      actor.update(1/30,1.7,true);
      const {legs}=actor.diagnostics().feet;
      assert.ok(legs.every(l=>Number.isFinite(l.gap)&&l.gap>-.012));
      swing||=legs.some(l=>l.lift>.035);
      if(tick%19===0){
        // Cross-check the sole probes against every deformed vertex.
        actor.root.updateMatrixWorld(true);
        let gap=Infinity;
        for(let i=0;i<skin.geometry.attributes.position.count;i++){
          skin.getVertexPosition(i,point).applyMatrix4(skin.matrixWorld);
          gap=Math.min(gap,point.y-surface(point.x,point.z));
        }
        assert.ok(Math.abs(gap)<.012);
      }
    }
    const walking=actor.diagnostics();
    assert.ok(swing&&walking.weight>.99&&walking.gesture<.01);
    assert.notEqual(walking.walkTime,initial.walkTime);
    for(let i=0;i<40;i++)actor.update(1/30,0,true);
    assert.ok(actor.diagnostics().weight<.001);
    actor.update(.04,1,false);
    assert.equal(characterDiagnostics(scene).humans,0);
    actor.place({x:NaN,z:0},0,0);
    actor.update(.04,1,true);
    assert.equal(actor.root.visible,false);
    actor.dispose();actor.dispose();
    assert.equal(releases,1);
    assert.equal(actor.root.parent,null);
    assert.equal(scene.children.length,0);
  });
}
