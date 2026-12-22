import {test} from 'node:test';
import assert from 'node:assert/strict';
import * as THREE from 'three/webgpu';
import {diveBubbles} from '../src/dive-bubbles.ts';

type Air=ReturnType<typeof diveBubbles>;
const meshOf=(air:Air)=>air.group.children[0] as THREE.InstancedMesh<THREE.SphereGeometry,THREE.MeshBasicNodeMaterial>;
const mouth=(y:number)=>({x:-12,y,z:417});
const matrix=new THREE.Matrix4(),scale=new THREE.Vector3(),p=new THREE.Vector3();
function bubble(air:Air,index:number){
  const mesh=meshOf(air);
  mesh.getMatrixAt(index,matrix);
  assert.ok(matrix.elements.every(Number.isFinite));
  p.setFromMatrixPosition(matrix);scale.setFromMatrixScale(matrix);
  const alpha=mesh.geometry.attributes.airFade.getX(index);
  assert.ok(alpha>=0&&alpha<=1);
  const radius=Math.cbrt(matrix.determinant());
  assert.ok(radius>.0024&&radius<.016);
  assert.ok(p.y+Math.max(scale.x,scale.y,scale.z)<-.0599);
  return {x:p.x,y:p.y,z:p.z,radius,alpha};
}

test('one instanced pass follows entry through the interface at coarse and fine frame rates',()=>{
  for(const mobile of [false,true])for(const fps of [4,15,30,60,120]){
    const air=diveBubbles(mobile),m=meshOf(air);
    const step=(i:number,y:number,wet:boolean)=>air.update(1/fps,i/fps,mouth(y),wet,false);
    assert.equal(air.group.children.length,1);
    assert.ok(m.isInstancedMesh&&m.material.isMeshBasicNodeMaterial&&m.material.transparent);
    assert.ok(m.material.depthTest&&!m.material.depthWrite&&m.material.colorNode&&m.material.opacityNode);
    assert.equal(m.material.map,null);
    step(0,.26,false);step(1,.11,true);
    assert.equal(air.stats.emitted,0);assert.equal(air.group.visible,false);
    let peak=0;
    for(let i=2;i<3*fps;i++){
      step(i,-.3,true);
      assert.equal(air.stats.draws,Number(m.count>0));
      assert.equal(air.group.visible,m.count>0);
      assert.ok(air.stats.triangles<=(mobile?1450:5250));
      for(let j=0;j<m.count;j++)bubble(air,j);
      peak=Math.max(peak,m.count);
    }
    assert.ok(peak>3);
    assert.equal(air.stats.entries,1);
    assert.equal(air.stats.emitted,mobile?9:16);
    assert.equal(air.stats.puffs,0);
    assert.equal(m.count,0);
    air.dispose();
  }
});

test('a deep release ascends under drag, expands with falling pressure and keeps its world origin',()=>{
  const air=diveBubbles(false);
  let pressure=0,previousY=0,previousR=0,firstSpeed=0,lastSpeed=0,expanded=0;
  for(let i=1;i<=60*15;i++){
    const t=i/60;
    air.update(1/60,t,{...mouth(-6.8),x:-12+Math.max(0,t-1)*.7},true,false);
    if(!air.stats.visible)continue;
    assert.equal(air.stats.entries,0);
    const {x,y,z,radius}=bubble(air,0);
    assert.ok(Math.hypot(x+12,z-417)<.45);
    const pv=(10.5-y)*radius**3;
    if(!pressure)pressure=pv;
    else{
      assert.ok(Math.abs(pv/pressure-1)<1e-5);
      assert.ok(y>previousY&&radius>previousR);
      lastSpeed=(y-previousY)*60;
      firstSpeed||=lastSpeed;
      expanded+=radius-previousR;
    }
    previousY=y;previousR=radius;
  }
  assert.ok(lastSpeed>firstSpeed&&lastSpeed>.2&&lastSpeed<.39);
  assert.ok(expanded/previousR>.05);
  air.dispose();
});

test('interpolated releases and pressure are independent of frame rate',()=>{
  const sample=(fps:number)=>{
    const air=diveBubbles(true);
    for(let i=1;i<=fps*5;i++)air.update(1/fps,i/fps,mouth(-5),true,false);
    const cells=Array.from({length:air.stats.visible},(_,i)=>bubble(air,i));
    air.dispose();return cells;
  };
  const actual=sample(4),expected=sample(120);
  assert.ok(actual.length>=2);assert.deepEqual(actual,expected);
});

test('kick can advance a small release but holding it cannot supply air under water',()=>{
  const air=diveBubbles(false);
  const step=(i:number,kick:boolean)=>air.update(1/60,i/60,mouth(-.82),true,kick);
  for(let i=0;i<120;i++)step(i,false);
  assert.equal(air.stats.puffs,0);
  step(120,true);
  assert.equal(air.stats.puffs,1);
  for(let i=121;i<60*85;i++)step(i,i<60*6||i%20===0);
  assert.equal(air.stats.puffs,3);assert.equal(air.stats.remaining,0);
  assert.equal(air.stats.entries,1);assert.equal(air.stats.visible,0);
  // A one-frame change at the threshold cannot repeat the entry burst.
  air.update(1/60,86,mouth(-.1),false,false);step(86*60+1,false);
  assert.equal(air.stats.entries,1);assert.equal(air.stats.remaining,0);
  for(let i=0;i<35;i++)air.update(1/60,87+i/60,mouth(.04),false,false);
  step(88*60,false);
  assert.equal(air.stats.entries,2);assert.equal(air.stats.remaining,3);
  air.dispose();
});

test('pausing freezes transforms, resurfacing fades out and resets do not leave an air trail',()=>{
  const air=diveBubbles(true),mesh=meshOf(air);
  for(let i=1;i<=30;i++)air.update(1/60,i/60,mouth(-.68),true,false);
  const {emitted,visible}=air.stats,v=mesh.instanceMatrix.version,alpha=bubble(air,0).alpha;
  for(let i=0;i<50;i++)air.update(0,1+i,mouth(-.72),true,true);
  assert.equal(mesh.instanceMatrix.version,v);assert.equal(air.stats.visible,visible);
  air.update(.14,52,mouth(-.1),false,false);
  assert.ok(bubble(air,0).alpha<alpha);
  air.update(.15,52.15,mouth(.08),false,false);
  assert.equal(air.stats.visible,0);assert.equal(air.stats.emitted,emitted);
  const asleep=mesh.instanceMatrix.version;
  for(let i=0;i<100;i++)air.update(1/60,53+i/60,mouth(.08),false,false);
  assert.equal(mesh.instanceMatrix.version,asleep);
  air.update(.15,55,mouth(-.5),true,false);assert.ok(mesh.count);
  air.update(.1,55.1,{...mouth(-.5),x:200},true,false);
  assert.equal(mesh.count,0);
  air.update(.1,55.2,mouth(NaN),true,false);assert.equal(mesh.count,0);
  let freed=0;
  mesh.geometry.addEventListener('dispose',()=>freed++);
  mesh.material.addEventListener('dispose',()=>freed++);
  air.dispose();air.dispose();air.update(.2,56,mouth(-.5),true,false);
  assert.equal(freed,2);assert.equal(air.group.children.length,0);
  assert.equal(air.stats.draws,0);assert.ok(air.stats.disposed);
});
