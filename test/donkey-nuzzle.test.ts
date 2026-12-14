import {test} from 'node:test';
import assert from 'node:assert/strict';
import {existsSync,readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js';
import {faunaAssetsManifest} from '../src/fauna-assets-manifest.ts';
import {careRig} from '../src/fauna-gestures.ts';
import type {FaunaAgent} from '../src/fauna-simulation.ts';
import {createNuzzle} from '../src/donkey-nuzzle.ts';

const v=()=>new THREE.Vector3();
const file=(mobile:boolean)=>new URL('../public'+faunaAssetsManifest(mobile).find(a=>a.kind==='donkey')!.url,import.meta.url);
const required=(mobile:boolean)=>({skip:existsSync(file(mobile))?false:'Requires the optional R8 donkey GLB'});

// Keep the actual animation and skin. Omit the image references in the
// in-memory copy so CPU tests do not require a DOM image loader.
async function animal(mobile:boolean){
  const bytes=readFileSync(file(mobile)),length=bytes.readUInt32LE(12);
  const gltf=JSON.parse(bytes.toString('utf8',20,20+length));
  for(const shape of gltf.meshes)for(const face of shape.primitives)delete face.material;
  delete gltf.images;delete gltf.textures;delete gltf.materials;
  const header=JSON.stringify(gltf);assert.ok(Buffer.byteLength(header)<=length);
  bytes.fill(32,20,20+length);bytes.write(header,20);
  const {scene,animations}=await new GLTFLoader().parseAsync(new Uint8Array(bytes).buffer,'');
  const root=new THREE.Group(),offset=new THREE.Group();
  root.add(offset);offset.add(scene);
  const mixer=new THREE.AnimationMixer(scene),mesh=scene.getObjectByProperty('isSkinnedMesh',true) as THREE.SkinnedMesh;
  mixer.clipAction(THREE.AnimationClip.findByName(animations,'donkey-idle-r8')!).play();
  mixer.update(0);root.updateMatrixWorld(true);
  const nuzzle=createNuzzle(root,scene);assert.ok(nuzzle);
  const vertex=(i:number,p=v())=>mesh.getVertexPosition(i,p).applyMatrix4(mesh.matrixWorld);
  const rest=Array.from({length:mesh.geometry.attributes.position.count},(_,i)=>vertex(i));
  const feet=rest.flatMap((p,i)=>p.y<.065?[i]:[]);
  const triangles:number[][]=[],index=mesh.geometry.index!;
  for(let j=0;j<index.count;j+=3){
    const face=[index.getX(j),index.getX(j+1),index.getX(j+2)];
    if(face.every(i=>rest[i].y>.82&&rest[i].y<1.12&&rest[i].z<-.29))triangles.push(face);
  }
  const p=v(),normal=v(),f=new THREE.Triangle();
  function coat(point:THREE.Vector3,outward:THREE.Vector3){
    let nearest=Infinity,alignment=0;
    for(const face of triangles){
      vertex(face[0],f.a);vertex(face[1],f.b);vertex(face[2],f.c);
      const d=f.closestPointToPoint(point,p).distanceTo(point);
      if(d<nearest){nearest=d;alignment=f.getNormal(normal).dot(outward);}
    }
    assert.ok(nearest<.00001,'distance to skin '+nearest);
    assert.ok(alignment>.92,'outward normal '+alignment);
  }
  return {root,scene,mixer,mesh,nuzzle,vertex,feet,coat};
}

test('unrelated meshes are not modified when a nuzzle cannot be resolved',()=>{
  const root=new THREE.Group();
  const mesh=new THREE.SkinnedMesh(new THREE.BoxGeometry());
  root.add(mesh);
  assert.equal(createNuzzle(root,mesh),null);
  assert.deepEqual(root.children,[mesh]);
});

for(const mobile of [false,true]){
  test('two strokes on both sides track the moving R8 neck in world space '+(mobile?'512':'1024'),required(mobile),async()=>{
    const {root,scene,mixer,mesh,nuzzle,feet,coat,vertex}=await animal(mobile);
    const bones=mesh.skeleton.bones;
    assert.ok(feet.length>80);
    const scale=mobile?.85:1.15,heading=mobile?-2.03:.82;
    const agent={kind:'donkey',x:-1037.79,y:264.62,z:-3309.59,scale,heading,seed:75,
      time:1,care:{attentive:true,response:'quiet',elapsed:0}} as FaunaAgent;
    root.scale.setScalar(scale);root.position.set(agent.x,agent.y,agent.z);
    root.rotation.set(.056,-heading,-.034,'YXZ');
    const rig=careRig(root,scene,agent);assert.ok(rig);
    const foot=feet.map(v),p=v(),previous=v(),lastNormal=v();
    for(const side of [-1,1] as const){
      const hero=root.localToWorld(v().set(side*.68,0,-.31));
      rig.restore();rig.apply(agent,hero,1); // Already facing the caller after the approach.
      let distance=0,ear=0,turn=0;
      const heights:number[]=[];
      for(let i=0;i<=216;i++){
        const t=i/60;
        nuzzle.restore();rig.restore();mixer.update(1/60);
        agent.time+=1/60;rig.apply(agent,hero,1/60);
        const base=bones.map(b=>b.quaternion.clone());
        if(i%30===0){
          root.updateMatrixWorld(true);
          feet.forEach((j,k)=>vertex(j,foot[k]));
        }
        const {point,normal}=nuzzle.apply(side,t);
        if(i%30===0)feet.forEach((j,k)=>assert.ok(vertex(j,p).distanceTo(foot[k])<1e-6));
        assert.ok(Math.abs(normal.length()-1)<1e-7);
        if(i>=42&&i<=172){
          if(i%6===0)coat(point,normal);
          assert.ok(normal.dot(p.set(side,0,0).transformDirection(root.matrixWorld))>.88);
          if(i>42){
            distance+=point.distanceTo(previous)/scale;
            assert.ok(normal.angleTo(lastNormal)<.006);
          }
          if([42,90,125,172].includes(i))heights.push(root.worldToLocal(point.clone()).y);
        }
        if(i>0)assert.ok(point.distanceTo(previous)<.009*scale,'delta '+[point.distanceTo(previous),side,i]);
        previous.copy(point);lastNormal.copy(normal);
        ear=Math.max(ear,bones[6].quaternion.angleTo(base[6]));
        turn=Math.max(turn,bones[3].quaternion.angleTo(base[3]));
        for(let j=0;j<bones.length;j++){
          if(j<3||j>6||i===0||i===216)assert.ok(bones[j].quaternion.equals(base[j]));
        }
        nuzzle.restore();
        bones.forEach((b,k)=>assert.ok(b.quaternion.equals(base[k]),'restore '+b.name));
      }
      const [a,b,c,d]=heights;
      assert.ok(a-b>.034&&c-b>.03&&c-d>.026);
      assert.ok(distance>.14&&distance<.36);
      assert.ok(ear>.09&&turn>.18);
    }
  });
}

test('an interrupted stroke eases back to the attentive pose at the same instant',required(true),async()=>{
  const {root,scene,nuzzle,mesh,vertex}=await animal(true);
  const agent={kind:'donkey',x:0,y:0,z:0,time:1.3,seed:15,heading:0,care:{attentive:true,response:'quiet',elapsed:0}} as FaunaAgent;
  const care=careRig(root,scene,agent);assert.ok(care);
  for(const side of [-1,1] as const){
    care.restore();care.apply(agent,{x:.65*side,z:-.31},1);
    const base=mesh.skeleton.bones.map(b=>b.quaternion.clone());
    for(const t of [.7,1.7,2.4]){
      const last=v(),tip=v();
      for(let i=0;i<=15;i++){
        const gain=1-THREE.MathUtils.smoothstep(i/60,0,.24);
        nuzzle.apply(side,t,gain);
        vertex(4571,tip);
        if(i>0)assert.ok(tip.distanceTo(last)<.019,'muzzle step at '+t);
        last.copy(tip);
      }
      mesh.skeleton.bones.forEach((b,i)=>assert.ok(b.quaternion.equals(base[i])));
    }
  }
});
