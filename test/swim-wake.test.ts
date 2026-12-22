import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {GalileeField} from '../src/galilee-field.ts';
import {lakeContacts,lakeSampler,lakeTint,water} from '../src/lake-surface.ts';
import {createSwimWake,type SwimWakeState} from '../src/swim-wake.ts';
import {rowingRig} from '../src/harbor-ride-rig.ts';
import {SkiffPilot} from '../src/harbor-ride-pilot.ts';
import {harborMaterials} from '../src/harbor-mesh.ts';
import type {HouseMaps} from '../src/facade-materials.ts';

const read=(f:string)=>readFileSync(new URL('../public/world/'+f,import.meta.url));
const json=(f:string)=>JSON.parse(read(f+'.json').toString());
const terrain=new Terrain(json('cafarnaum'),decodeHeights(json('cafarnaum-heights')));
terrain.extend(new GalileeField(read('galilee-r17.bin'),terrain));
const tau=2*Math.PI;
function fixture(light=false,reduced=false,root?:THREE.Group){
  const scene=new THREE.Scene(),lake=water(36864,terrain,{mobile:light});
  scene.add(lake.mesh);
  const wake=createSwimWake(scene,terrain,light,reduced,root);
  const strip=scene.getObjectByName('Espuma das braçadas') as THREE.Mesh<THREE.BufferGeometry,THREE.MeshBasicMaterial>;
  const drops=scene.getObjectByName('Gotas do lago') as THREE.InstancedMesh|undefined;
  const p:SwimWakeState={x:0,z:470,heading:Math.PI/2,speed:0,depth:8,wet:true,swim:1,stroke:0,splash:0};
  let t=0;
  function tick(dt:number,values:Partial<SwimWakeState>={}){
    Object.assign(p,{splash:0,kick:false},values);
    t+=dt;lake.update(t,p,0);wake.update(dt,p);
    return wake.diagnostics();
  }
  function dispose(){wake.dispose();lake.mesh.material.dispose();lake.mesh.geometry.dispose();}
  return {scene,lake,wake,strip,drops,p,tick,dispose};
}

test('swimmer and skiff keep both sides of every wake facing up in the cinema normal pass',()=>{
  function check(mesh:THREE.Mesh<THREE.BufferGeometry,THREE.MeshBasicMaterial>){
    assert.equal(mesh.material.side,THREE.FrontSide);
    assert.ok(mesh.material.alphaTest>0&&mesh.material.transparent&&!mesh.material.depthWrite);
    const g=mesh.geometry,{position:p,normal}=g.attributes;
    assert.ok(mesh.visible&&g.drawRange.count>0);
    for(let i=0;i<g.drawRange.count;i+=3){
      const a=g.index!.getX(i),b=g.index!.getX(i+1),c=g.index!.getX(i+2);
      const x=p.getX(a),z=p.getZ(a);
      const ny=(p.getZ(b)-z)*(p.getX(c)-x)-(p.getX(b)-x)*(p.getZ(c)-z);
      assert.ok(ny>=0,'a back face inverts the normal used for ambient occlusion');
      assert.equal(normal.getY(a),1);
    }
  }
  for(const light of [true,false]){
    const {tick,strip,dispose}=fixture(light),group=new THREE.Group();
    const pilot=new SkiffPilot();pilot.phase='free';
    const rig=rowingRig(group,harborMaterials({} as HouseMaps,light),light,lakeSampler(terrain,light));
    const ribbon=group.getObjectByName('Ondas da esteira') as typeof strip;
    for(let j=0;j<42;j++){
      const t=j*.1,x=Math.sin(t)*1.85,z=470+Math.cos(t)*1.85;
      tick(.1,{x,z,speed:1.85,heading:Math.PI*.5-t,stroke:tau*t,splash:j===11?.9:0});
      pilot.speed=j<25?1.85:-1.85;pilot.distance=t*1.85;
      rig.update({x,z},1,pilot,{x,z,y:0,yaw:t,pitch:0,roll:0},t);
      if(j>4){check(strip);check(ribbon);}
    }
    dispose();
  }
});

test('one airborne entry excites the actual lake, then spray falls on the same ballistic arc at 15 and 120 Hz',()=>{
  const trajectories=[];
  for(const rate of [15,120]){
    const {tick,wake,lake,drops,p,dispose}=fixture();
    assert.equal(wake.diagnostics().triangles,0);
    const impact=tick(1/60,{splash:1});
    assert.equal(impact.splashes,1);
    assert.equal(impact.batches,2);
    assert.ok(impact.droplets>20&&impact.peak<.07);
    assert.equal(lake.mesh.userData.lakeSurface.contacts,1);
    assert.equal(lake.mesh.userData.lakeSurface.steps,0);
    for(let i=0;i<rate/5;i++)tick(1/rate);
    const top=wake.diagnostics();
    assert.ok(top.peak>.43&&top.peak<1.1);
    const matrices=drops!.instanceMatrix.array.slice(0,drops!.count*16);
    assert.ok(matrices.every(Number.isFinite));trajectories.push(matrices);
    for(let i=0;i<rate*2;i++)tick(1/rate,{wet:false});
    assert.equal(wake.diagnostics().batches,0);
    assert.equal(wake.diagnostics().contacts,1);
    assert.equal(drops!.count,0);assert.equal(p.z,470);dispose();
  }
  assert.deepEqual(trajectories[0],trajectories[1]);
});

test('the stroke samples both solved hands after rotation and keeps the kick aft',()=>{
  const root=new THREE.Group();root.position.set(0,-1.24,470);root.rotation.y=-Math.PI/2;
  for(const s of [-1,1]){
    const finger=new THREE.Bone();
    finger.name=s===1?'mixamorigRightHandMiddle1':'mixamorig:LeftHandMiddle1';
    finger.position.set(.53*s,1.15,-.61);root.add(finger);
  }
  const {tick,wake,lake,dispose}=fixture(false,false,root);
  tick(.06,{stroke:tau*.17,speed:1.81});
  root.position.x=.08;
  const s=tick(.05,{x:.08,stroke:tau*.22});
  assert.equal(s.strokes,1);assert.equal(s.contacts,2);
  assert.ok(Math.abs(s.recent[0].x-.69)<1e-6&&Math.abs(s.recent[0].z-469.47)<1e-6);
  assert.ok(Math.abs(s.recent[1].x-.69)<1e-6&&Math.abs(s.recent[1].z-470.53)<1e-6);
  tick(.2,{x:.38,stroke:tau*.57});
  const kick=tick(.2,{x:.66,stroke:tau*.8});
  assert.equal(kick.kicks,1);assert.equal(kick.contacts,4);
  assert.ok(kick.recent.slice(2).every(r=>r.x<0));
  assert.equal(kick.dropsEmitted,s.dropsEmitted,'submerged feet cannot launch air droplets');
  assert.equal(lake.mesh.userData.lakeSurface.contacts,4);
  const boost=tick(.04,{x:.74,kick:true,splash:.31});
  assert.equal(boost.kicks,2);assert.equal(boost.splashes,0);
  assert.ok(wake.diagnostics().recent.at(-1)!.x<.25);
  dispose();
});

test('a low frame rate interpolates the fingertips to the catch instead of using the later submerged pose',()=>{
  const root=new THREE.Group(),finger=new THREE.Bone();
  root.position.z=470;finger.name='mixamorigLeftHandMiddle1';
  finger.position.set(-.45,-.02,-.61);root.add(finger);
  const {tick,dispose}=fixture(false,false,root);
  tick(.08,{heading:0,stroke:tau*.18,speed:1.82});
  finger.position.set(-.63,-.47,-.22);
  root.position.z-=.18;
  const d=tick(.1,{stroke:tau*.30,z:root.position.z});
  assert.equal(d.strokes,1);
  const hand=d.recent[0];
  assert.ok(Math.abs(hand.x+.51)<1e-5);
  assert.ok(Math.abs(hand.z-469.46)<1e-5);
  assert.ok(Math.abs(hand.age-.1*2/3)<1e-5);
  assert.ok(d.droplets>8,'the catch should throw spray on both sides');
  dispose();
});

test('mixer wrap makes exactly one step per contact, and dry planks and stationary feet stay quiet',()=>{
  const {tick,wake,lake,dispose}=fixture();
  tick(.05,{x:-11,z:341,depth:.215,speed:1.8,swim:0,walkTime:0});
  for(let i=1;i<=70;i++)tick(1/30,{x:-11+1.8*i/30,walkTime:(i%70)/30});
  assert.equal(wake.diagnostics().steps,4);assert.equal(lake.mesh.userData.lakeSurface.steps,4);
  for(let i=1;i<=70;i++)tick(1/30,{speed:0,walkTime:i/30});
  for(let i=1;i<=70;i++)tick(1/30,{wet:false,speed:2,z:341+i/15,walkTime:i/30});
  const d=wake.diagnostics();
  assert.equal(d.contacts,4);assert.equal(d.batches,0);
  dispose();
});

test('small stone contacts clip at the surveyed beach even when the thrower stays dry',()=>{
  const {tick,wake,strip,lake,dispose}=fixture(true);
  const dry={x:0,z:331,wet:false,swim:0,depth:0};
  tick(.1,dry);
  assert.equal(wake.skip(0,331),false);
  assert.equal(wake.skip(Infinity,337),false);
  // The measured lake boundary here crosses z=335.2. After 0.4 seconds
  // the advancing crest should straddle that line.
  assert.equal(wake.skip(0,335.6,1,Math.PI),true);
  for(let i=0;i<5;i++)tick(.08,dry);
  const {index,attributes:{position,color}}=strip.geometry;
  let clear=0,wet=0;
  for(let i=0;i<strip.geometry.drawRange.count;i++){
    const v=index!.getX(i),x=position.getX(v),z=position.getZ(v);
    assert.ok(v<position.count&&Number.isFinite(x+z+position.getY(v)));
    if(terrain.heightAt(x,z)>0){assert.equal(color.getW(v),0);clear++;}
    if(color.getW(v)>0)wet++;
  }
  assert.ok(clear>0&&wet>0);
  assert.equal(wake.diagnostics().skips,1);
  assert.equal(lake.mesh.userData.lakeSurface.contacts,1);
  dispose();
});

test('overlapping stone splashes stay in their pools and never bridge independent impacts',()=>{
  for(const light of [true,false]){
    const {wake,strip,tick,dispose}=fixture(light);
    tick(.04,{wet:false,depth:0,swim:0});
    for(let j=0;j<32;j++)assert.ok(wake.skip(4*j,470,1,Math.PI/2));
    const full=tick(.04);
    assert.equal(full.active,full.capacity);assert.equal(full.droplets,full.dropCapacity);
    assert.equal(full.batches,2);
    const g=strip.geometry,index=g.index!,position=g.getAttribute('position');
    for(let i=0;i<g.drawRange.count;i+=3){
      const ax=position.getX(index.getX(i));
      for(let k=1;k<3;k++)assert.ok(Math.abs(position.getX(index.getX(i+k))-ax)<.5);
    }
    for(let i=0;i<17;i++)tick(.08);
    assert.equal(wake.diagnostics().batches,0);
    dispose();
  }
});

test('bounded mobile and desktop ribbons follow the water lattice across a regional shift, including at low FPS',()=>{
  for(const [light,fps] of [[true,11],[false,60]] as const){
    const {tick,wake,strip,lake,dispose}=fixture(light);
    const sample=lakeSampler(terrain,light);
    for(let i=0;i<=fps*6;i++){
      const t=i/fps;
      const d=tick(1/fps,{x:-2500+2*t,z:11760,speed:2,stroke:tau*t});
      assert.ok(d.batches<=2&&d.active<=d.capacity&&d.droplets<=d.dropCapacity);
      assert.ok(d.triangles<=(light?584:1688));
      assert.ok(d.length<=d.history);
    }
    const d=wake.diagnostics();
    assert.equal(d.strokes,6);assert.equal(d.kicks,6);assert.equal(d.contacts,24);
    assert.ok(d.batches>0);assert.equal(d.length,d.history);
    const g=strip.geometry;
    const p=g.getAttribute('position'),t=lake.mesh.userData.lakeSurface.clock;
    for(let i=0;i<g.drawRange.count;i++){
      const j=g.index!.getX(i),x=p.getX(j),z=p.getZ(j);
      assert.ok(j<p.count&&x>-2494&&x<-2485&&Math.abs(z-11760)<2.5);
      assert.ok(Math.abs(p.getY(j)-sample(x,z,t))<.056);
    }
    const cut=tick(.02,{x:0,z:470});
    assert.equal(cut.batches,0);assert.equal(cut.length,0);assert.equal(cut.active,0);
    dispose();
  }
});

test('reduced motion keeps only the water surface, relights while paused and releases owned buffers',()=>{
  const {scene,lake,tick,wake,strip,drops,dispose}=fixture(false,true);
  const d=tick(.07,{splash:1});
  assert.equal(d.batches,1);assert.equal(d.dropsEmitted,0);assert.equal(drops,undefined);
  const version=(strip.geometry.getAttribute('position') as THREE.BufferAttribute).version;
  const day=strip.material.color.clone();
  lakeTint(scene)!.setHex(0x203147);
  assert.deepEqual(tick(0,{splash:1}),d);
  assert.equal((strip.geometry.getAttribute('position') as THREE.BufferAttribute).version,version);
  assert.ok(strip.material.color.g<day.g*.3);
  let count=0;
  strip.material.map!.addEventListener('dispose',()=>count++);
  strip.material.addEventListener('dispose',()=>count++);
  strip.geometry.addEventListener('dispose',()=>count++);
  wake.dispose();dispose();
  assert.equal(count,3);assert.deepEqual(scene.children,[lake.mesh]);assert.equal(lakeContacts(scene),null);
  assert.equal(wake.skip(0,470),false);
});
