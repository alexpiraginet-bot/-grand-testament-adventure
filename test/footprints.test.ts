import {test} from 'node:test';
import assert from 'node:assert/strict';
import * as THREE from 'three/webgpu';
import {footprints,printSurface} from '../src/footprints.ts';
import {imprintMaterial} from '../src/footprints-material.ts';
import {STRIDE_SECONDS} from '../src/foot-gait.ts';
import type {Dwelling} from '../src/dwelling-plan.ts';

function wear(red=127,green=0){
  const data=new Uint8Array(4*4*2);
  for(let k=0;k<data.length;k+=2){data[k]=red;data[k+1]=green;}
  return new THREE.DataTexture(data,4,4,THREE.RGFormat);
}
const dt=1/60;
const stance=(step:number)=>.336+STRIDE_SECONDS*(step%4)/2;
function rig({base=.205,grade=0,ultra=true,reduced=false,wetOnly=false,field=wear()}={}){
  const root=new THREE.Group(),camera=new THREE.PerspectiveCamera();
  const sun=new THREE.DirectionalLight(0xffe8c7,3.24),sunDir=new THREE.Vector3(.68,.86,.45).normalize();
  const ground=(x:number,z:number)=>base+grade*(x-.32*z);
  const physics={ground,heightAt:ground,at:(_x:number,_z:number):Dwelling|null=>null,cameraSolid:()=>false,ray:()=>1};
  const state={deck:false};
  for(const d of [-1,1]){
    const foot=new THREE.Bone(),toe=new THREE.Bone();
    const name=d>0?'mixamorigRight':'mixamorig:Left';
    foot.name=name+'Foot';toe.name=name+'ToeBase';
    foot.position.set(d*.086,.102,0);
    toe.position.set(d*.101,.038,-.117);
    root.add(foot,toe);
  }
  const tracks=footprints({root,ground:physics,field,deck:()=>state.deck?.75:null,sun,sunDir,ultra,reduced,wetOnly});
  function tick(clock:number,speed=2.5,time=dt,ride=false){
    root.position.z-=speed*time;root.position.y=ground(root.position.x,root.position.z);
    root.updateMatrixWorld(true);
    tracks.update(time,clock,speed,ride,camera);
  }
  tick(0,0);
  const geo=(tracks.group.children[0] as THREE.Mesh).geometry;
  return {root,camera,sun,sunDir,physics,tracks,tick,state,geo};
}

test('shore, soil and compressed road follow the same RG field as the terrain',()=>{
  const humid=printSurface(undefined,0,.17,0)!;
  const dry=printSurface(undefined,0,.49,0)!;
  const earth=printSurface(wear(),0,3,0)!;
  assert.ok(humid.damp>dry.damp&&humid.depth>dry.depth&&dry.depth>earth.depth);
  for(const y of [-.2,.045,.085,NaN,Infinity])assert.equal(printSurface(wear(),0,y,0),null);
  for(const field of [undefined,wear(0),wear(255),wear(127,220)])
    assert.equal(printSurface(field,0,3,0),null);
  assert.equal(printSurface(wear(),-900,2,400),null);
  assert.equal(printSurface(wear(255),0,.27,0),null);
});

test('the actual world pose sets direction, pressure and height on every grid point',()=>{
  const {root,tracks,geo,tick,physics}=rig({grade:.075});
  root.rotation.y=.68;
  tick(stance(0));
  const first=tracks.diagnostics().recent[0];
  assert.ok(!first.left&&first.dx<-.45&&first.dz<-.75);
  const {position,impression,uv}=geo.attributes;
  assert.equal(geo.drawRange.count,64*3);
  assert.ok(impression.getW(0)>impression.getW(44));
  const planted=position.array.slice(0,45*3);
  for(let i=0;i<45;i++){
    const measured=physics.ground(position.getX(i),position.getZ(i));
    assert.ok(Math.abs(position.getY(i)-measured-.0016)<1e-6);
  }
  for(let i=1;i<=8;i++)tick(stance(0)+i*.016);
  assert.equal(tracks.diagnostics().emitted,1);
  assert.ok(impression.getW(44)>0);
  tick(stance(1));
  assert.deepEqual(tracks.diagnostics().recent.map(v=>v.left),[false,true]);
  assert.equal(uv.getX(0),1-uv.getX(45));
  assert.deepEqual(position.array.slice(0,45*3),planted);
  assert.equal(tracks.diagnostics().batches,1);
  tracks.dispose();
});

test('reject thresholds, obstacles, stairs, decks, mounts, elevated sandals and steep ground',()=>{
  const {tracks,tick,physics,root,state}=rig();
  state.deck=true;tick(stance(0));state.deck=false;
  physics.cameraSolid=()=>true;tick(stance(1));physics.cameraSolid=()=>false;
  physics.at=()=>({} as Dwelling);tick(stance(2));physics.at=()=>null;
  physics.heightAt=(_x,z)=>z<-.32?.33:.205;tick(stance(3));physics.heightAt=physics.ground;
  tick(stance(4),2.5,dt,true);
  root.getObjectByName('mixamorig:LeftToeBase')!.position.y+=.22;tick(stance(5));
  tick(stance(6),0);
  assert.equal(tracks.diagnostics().emitted,0);
  tracks.dispose();
  const slope=rig({grade:.284});
  slope.tick(stance(0));assert.equal(slope.tracks.diagnostics().emitted,0);
  slope.tracks.dispose();
});

test('sprint dust requires dry soil, sun and unrestricted motion; pause freezes ages',()=>{
  const {tracks,tick,physics,sun}=rig({base:1.3});
  tick(stance(0),2.5);
  physics.ray=()=>.7;tick(stance(1),5.2);physics.ray=()=>1;
  sun.intensity=.62;tick(stance(2),5.2);sun.intensity=3.24;
  assert.equal(tracks.diagnostics().kicks,0);
  tick(stance(3),5.2);
  for(let i=0;i<7;i++)tick(stance(3)+.01*i,5.2);
  const active=tracks.diagnostics();
  assert.equal(active.kicks,1);assert.equal(active.batches,2);
  assert.equal(active.recent[1].shade,true);
  for(let i=0;i<20;i++)tick(stance(0),5.2,0);
  assert.deepEqual(tracks.diagnostics(),active);
  for(let i=0;i<40;i++)tick(0,0);
  assert.equal(tracks.diagnostics().batches,1);
  for(let i=0;i<300;i++)tick(0,0);
  assert.equal(tracks.diagnostics().batches,0);
  tracks.dispose();
  for(const options of [{base:.157},{base:1.3,reduced:true}]){
    const other=rig(options);
    other.tick(stance(0),5.2);
    assert.equal(other.tracks.diagnostics().emitted,1);
    assert.equal(other.tracks.diagnostics().kicks,0);
    other.tracks.dispose();
  }
});

test('bounded slots survive repeated clip loops and release resources exactly once',()=>{
  const {tracks,root,tick,geo}=rig({ultra:false});
  const scene=new THREE.Scene();scene.add(tracks.group);
  let disposed=0;geo.addEventListener('dispose',()=>{disposed++;});
  const original=geo.attributes.position.array;
  for(let i=0;i<63;i++)tick(stance(i));
  const {capacity,emitted,active}=tracks.diagnostics();
  assert.equal(capacity,17);assert.equal(emitted,63);assert.equal(active,capacity);
  assert.equal(geo.attributes.position.array,original);
  root.position.x+=4;tick(stance(63));
  assert.equal(tracks.diagnostics().batches,0);
  tick(stance(64));assert.equal(tracks.diagnostics().active,1);
  tracks.clear();assert.equal(tracks.diagnostics().recent.length,0);
  tracks.dispose();tracks.dispose();tick(stance(65));
  assert.equal(tracks.group.children.length,0);
  assert.equal(scene.children.length,0);assert.equal(disposed,1);
});

test('photo mode can change light and camera without aging the impression or the dust',()=>{
  const {tracks,tick,sun,sunDir,camera,geo,physics}=rig({base:2.16});
  tick(stance(0),5.2);
  for(let i=0;i<8;i++)tick(stance(0),0);
  const first=tracks.diagnostics().recent[0],light=geo.attributes.impression.getZ(0);
  assert.equal(tracks.diagnostics().batches,2);
  camera.rotation.y=.45;sun.intensity=.62;
  tick(stance(2),5.2,0);
  assert.equal(geo.attributes.impression.getZ(0),0);
  assert.equal(tracks.diagnostics().batches,1);
  sun.intensity=3.24;sunDir.x*=-1;physics.ray=()=>.21;
  tick(stance(2),5.2,0);
  const d=tracks.diagnostics();
  assert.equal(d.emitted,1);assert.equal(d.recent[0].age,first.age);
  assert.ok(d.recent[0].shade&&geo.attributes.impression.getZ(0)<light);
  tracks.dispose();
});

function soak({root,tracks,camera}:ReturnType<typeof rig>,y=-.08){
  root.position.y=y;root.updateMatrixWorld(true);
  for(let i=0;i<24;i++)tracks.update(dt,0,0,true,camera,0);
}

test('wet-only profile transfers water heel to toe, then dries without an idle draw',()=>{
  const r=rig({wetOnly:true,base:.063});
  const {tracks,tick,geo}=r;
  tick(stance(0));assert.equal(tracks.diagnostics().emitted,0);
  soak(r);assert.equal(tracks.diagnostics().batches,0);
  tick(stance(0));
  const {soleFilm}=geo.attributes;
  assert.ok(soleFilm.getX(2)>soleFilm.getX(42));
  for(let i=0;i<12;i++)tick(stance(0)+.02*i);
  const first=tracks.diagnostics(),peak=soleFilm.getX(17);
  assert.equal(first.batches,1);assert.equal(first.emitted,1);
  assert.ok(peak>.85);assert.equal(first.recent[0].depth,0);
  for(let i=0;i<9;i++)tick(stance(1),5.2,0);
  assert.deepEqual(tracks.diagnostics(),first);
  tick(stance(1));tick(stance(2));
  const steps=tracks.diagnostics().recent;
  assert.deepEqual(steps.map(p=>p.left),[false,true,false]);
  assert.ok(steps[2].back<steps[0].back*.65);
  for(let i=0;i<85;i++)tick(0,0);
  assert.ok(soleFilm.getX(17)>0&&soleFilm.getX(17)<peak*.6);
  for(let i=0;i<105;i++)tick(0,0);
  assert.equal(tracks.diagnostics().batches,0);
  assert.equal(tracks.diagnostics().kicks,0);
  tracks.dispose();
});

test('only submerged sandals collect water and unsupported steps leave no film',()=>{
  const r=rig({wetOnly:true}),{root,tick,tracks,physics,state}=r;
  const toe=root.getObjectByName('mixamorig:LeftToeBase')!;
  toe.position.y+=.15;soak(r,-.03);toe.position.y-=.15;
  const [right,left]=tracks.diagnostics().soles;
  assert.ok(left.back>.4&&left.back<.8&&right.front>.4);
  assert.equal(left.front,0);
  tick(stance(0),2.5,dt,true);
  state.deck=true;tick(stance(1));state.deck=false;
  physics.heightAt=()=>NaN;tick(stance(2));physics.heightAt=physics.ground;
  physics.cameraSolid=()=>true;tick(stance(3));physics.cameraSolid=()=>false;
  assert.equal(tracks.diagnostics().emitted,0);
  tick(stance(4));assert.equal(tracks.diagnostics().batches,1);
  root.position.x+=4;tick(stance(5));
  assert.equal(tracks.diagnostics().batches,0);
  assert.ok(tracks.diagnostics().soles.every(s=>!s.front&&!s.back));
  soak(r);tracks.clear();tick(stance(0));
  assert.equal(tracks.diagnostics().emitted,1);
  tracks.dispose();
  const wash=rig({wetOnly:true,base:.046});
  soak(wash);wash.tick(stance(0));assert.equal(wash.tracks.diagnostics().emitted,0);
  wash.tracks.dispose();
});

test('damp marks share the dry sand batch without dust or a rectangular border',()=>{
  const r=rig({base:.78}),{tick,tracks,geo}=r;
  soak(r);tick(stance(0),5.2);
  for(let i=0;i<6;i++)tick(stance(0),5.2);
  assert.equal(tracks.diagnostics().batches,1);
  assert.equal(tracks.diagnostics().kicks,0);
  assert.ok(geo.attributes.soleFilm.getX(21)>.8);
  assert.ok(geo.attributes.impression.getW(21)>0);
  tracks.dispose();
  for(const compact of [false,true]){
    const {map,mat}=imprintMaterial(compact),{width:w,height:h,data}=map.image;
    assert.ok(data);
    let beads=0;
    for(let i=0;i<w*h;i++){
      const k=4*i;
      if(data[k+2]&&!data[k+3])beads++;
      if(i<w||i>=w*(h-1)||i%w===0||i%w===w-1)assert.equal(data[k+2]+data[k+3],0);
    }
    assert.ok(beads>8);map.dispose();mat.dispose();
  }
});
