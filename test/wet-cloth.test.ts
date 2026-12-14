import {test} from 'node:test';
import assert from 'node:assert/strict';
import {existsSync,readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js';
import {requireHero} from '../src/character-quality.ts';
import {createTraversalPose} from '../src/traversal-pose.ts';
import {createWetCloth} from '../src/wet-cloth.ts';

const file=new URL('../public/models/tripo-r1/heroi-2fe504810710.glb',import.meta.url);
const real={skip:!existsSync(file)?'Requires the original animated hero.':false};

async function hero(rename=false){
  // Preserve the shipped vertices, bone indices and clips. Substitute tiny
  // textures for browser-only image decoding in this private GLB copy.
  const raw=readFileSync(file),length=raw.readUInt32LE(12);
  const model=JSON.parse(raw.toString('utf8',20,20+length));
  delete model.images;delete model.textures;model.materials=[{}];
  for(const m of model.meshes)for(const primitive of m.primitives)primitive.material=0;
  const json=JSON.stringify(model);assert.ok(Buffer.byteLength(json)<=length);
  raw.fill(32,20,20+length);raw.write(json,20,'utf8');
  const glb=await new GLTFLoader().parseAsync(raw.buffer.slice(raw.byteOffset,raw.byteOffset+raw.byteLength) as ArrayBuffer,'');
  const native=glb.scene.getObjectByProperty('isSkinnedMesh',true) as THREE.SkinnedMesh;
  const source=native.geometry;
  if(rename)native.name+='-variant';
  const actor=requireHero(glb),root=actor.root;
  const mesh=root.getObjectByProperty('isSkinnedMesh',true) as THREE.SkinnedMesh;
  const original=mesh.material as THREE.MeshStandardMaterial;
  const pixel=()=>new THREE.DataTexture(new Uint8Array([159,113,85,255]),1,1);
  original.map=pixel();original.normalMap=pixel();original.roughnessMap=original.metalnessMap=pixel();
  return {root,actor,mesh,original,source};
}

test('the actual skin keeps the face, neckline, hands, bare forearms and feet dry',real,async()=>{
  const {root,mesh}=await hero(),cloth=createWetCloth(root);
  cloth.update(1,true,3);
  const {position,skinIndex,skinWeight}=mesh.geometry.attributes,p=new THREE.Vector3();
  let excluded=0,saturated=0;
  for(let i=0;i<position.count;i++){
    const amount=cloth.amountAt(i);
    assert.ok(amount>=0&&amount<=1);
    let k=0;
    for(let j=1;j<4;j++)if(skinWeight.getComponent(i,j)>skinWeight.getComponent(i,k))k=j;
    const name=mesh.skeleton.bones[skinIndex.getComponent(i,k)].name;
    mesh.getVertexPosition(i,p).applyMatrix4(mesh.matrixWorld);
    if(/Head|Neck|Hand|Toe|Foot/.test(name)||Math.abs(p.x)<.13&&p.y>=1.417||
      name.endsWith('ForeArm')&&p.y<1.02||p.y<.12){
      assert.equal(amount,0,name+' at vertex '+i);excluded++;
    }
    if(amount>.95)saturated++;
  }
  assert.ok(excluded>3400&&saturated>8200);
  assert.equal(cloth.diagnostics().probes,120);
});

test('feet, hem, waist and sleeves respond independently to the world-space waterline',real,async()=>{
  const {root}=await hero(),cloth=createWetCloth(root);
  root.position.set(312,-.05,1210);root.rotation.y=.88;
  cloth.update(.8,true);
  assert.equal(cloth.diagnostics().peak,0);
  root.position.y=-.21;cloth.update(.6,true,.07);
  assert.ok(cloth.diagnostics().hem>.98);
  root.position.y=-.9;cloth.update(.6,true);
  const shallow=cloth.diagnostics();
  assert.deepEqual([shallow.waist,shallow.chest,shallow.left,shallow.right],[0,0,0,0]);
  const arm=root.getObjectByName('mixamorigLeftArm')!;
  arm.rotateX(2);root.position.y=-1.23;cloth.update(.6,true);
  assert.equal(cloth.diagnostics().left,0);
  assert.ok(cloth.diagnostics().right>.98);
  arm.rotateX(-2);cloth.update(.6,true);
  const deep=cloth.diagnostics();
  assert.ok(Math.min(deep.left,deep.right,deep.waist)>.98);
  assert.equal(deep.chest,0);
});

test('breaststroke wets the raised chest, then dries gradually through pause and relocation',real,async()=>{
  const {root,actor}=await hero(),cloth=createWetCloth(root),pose=createTraversalPose(root);
  root.position.set(611,-1.24,912);
  const dt=1/30;
  for(let i=0;i<48;i++){
    pose.restore();actor.update(0,dt);
    pose.apply(dt,{swim:1,speed:1.75,stroke:i*dt*4,air:0,vy:0,land:0,bump:0,depth:4});
    cloth.update(dt,true);
  }
  const soaked=cloth.diagnostics();
  assert.ok(Math.min(soaked.hem,soaked.waist,soaked.chest,soaked.left,soaked.right)>.9);
  root.position.set(0,240,-200);cloth.update(0,false);
  assert.deepEqual(cloth.diagnostics(),soaked);
  cloth.update(1,false);
  assert.ok(cloth.diagnostics().peak>.95&&cloth.diagnostics().peak<soaked.peak);
  cloth.update(20,false);
  assert.ok(cloth.diagnostics().peak>.3&&cloth.diagnostics().peak<.5);
  cloth.update(30,false);
  assert.equal(cloth.diagnostics().peak,0);
});

test('no material swaps, geometry edits or PBR map clones while wet or drying',real,async()=>{
  const {root,mesh,original}=await hero(),shared=mesh.clone();
  const npc=new THREE.Group();npc.add(shared);npc.userData.character={role:'npc'};
  assert.equal(createWetCloth(npc).diagnostics().available,false);
  const attrs={...mesh.geometry.attributes},version=original.version,color=original.color.clone();
  const cloth=createWetCloth(root),material=mesh.material as THREE.MeshStandardNodeMaterial;
  assert.notEqual(material,original);assert.ok(material.colorNode&&material.roughnessNode);
  assert.equal(createWetCloth(root).diagnostics().available,false);
  const program=material.version;
  let releases=0;
  material.addEventListener('dispose',()=>{releases++;});
  const results=[];
  for(const fps of [15,120]){
    for(let i=0;i<fps/3;i++)cloth.update(1/fps,true,1.8);
    for(let i=0;i<fps*2;i++)cloth.update(1/fps,false);
    results.push(cloth.diagnostics().peak);
    cloth.update(60,false);
  }
  assert.ok(Math.abs(results[0]-results[1])<1e-10);
  assert.equal(mesh.geometry,shared.geometry);assert.deepEqual(mesh.geometry.attributes,attrs);
  for(const key of ['map','normalMap','roughnessMap','metalnessMap'] as const)assert.equal(material[key],original[key]);
  assert.equal(material.version,program);assert.equal(mesh.material,material);
  assert.equal(shared.material,original);assert.equal(original.version,version);assert.deepEqual(original.color,color);
  cloth.dispose();cloth.dispose();
  assert.equal(mesh.material,original);assert.equal(releases,1);
});

test('unrelated meshes and equipment are ignored',()=>{
  const root=new THREE.Group(),lamp=new THREE.Mesh();
  root.add(lamp);
  const original=lamp.material,cloth=createWetCloth(root);
  cloth.update(.6,true,3);
  assert.equal(cloth.diagnostics().available,false);
  assert.equal(cloth.amountAt(0),0);
  cloth.dispose();assert.equal(lamp.material,original);
});

test('opening the left hand no longer drags the tunic off the thigh',real,async()=>{
  const {root,mesh,source}=await hero(),copy=mesh.geometry;
  const names=mesh.skeleton.bones.map(b=>b.name);
  const original=source.attributes.skinIndex,fixed=copy.attributes.skinIndex;
  assert.notEqual(source,copy,'the shared source is immutable');
  const panel:number[]=[];
  for(let i=0;i<original.count;i++){
    let moved=false;
    for(let j=0;j<4;j++){
      const a=original.getComponent(i,j),b=fixed.getComponent(i,j);
      assert.equal(copy.attributes.skinWeight.getComponent(i,j),source.attributes.skinWeight.getComponent(i,j));
      if(a===b)continue;
      assert.ok(names[a].startsWith('mixamorigLeftHand'));
      assert.equal(names[b],'mixamorigLeftUpLeg');
      assert.equal(b,original.getX(i));
      moved=true;
    }
    if(moved)panel.push(i);
  }
  assert.equal(panel.length,515);
  const point=(i:number)=>mesh.getVertexPosition(i,new THREE.Vector3());
  const rest=panel.map(point);
  root.getObjectByName('mixamorigLeftHand')!.rotateX(1.25);
  root.updateMatrixWorld(true);
  for(const [j,i] of panel.entries())assert.ok(point(i).distanceTo(rest[j])<1e-6);
  const other=await hero(true);
  assert.equal(other.mesh.geometry,other.source,'unrelated skins pass through');
});
