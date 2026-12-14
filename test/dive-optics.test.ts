import {test} from 'node:test';
import assert from 'node:assert/strict';
import * as THREE from 'three/webgpu';
import {lights} from 'three/tsl';
import {diveOptics} from '../src/dive-optics.ts';
import {atmosphereFog} from '../src/look.ts';

test('waterline blends without replacing the air fog, sun, camera or sky between frames',()=>{
  for(const atmo of [false,true]){
    const scene=new THREE.Scene(),camera=new THREE.PerspectiveCamera(),sun=new THREE.DirectionalLight();
    scene.add(sun);scene.fog=new THREE.Fog(0x9daab9,400,16000);scene.environmentIntensity=.74;
    if(atmo)scene.fogNode=atmosphereFog(sun.position);
    const fog=scene.fog,original=scene.fogNode,hadNode=Object.hasOwn(scene,'fogNode');
    const lens=diveOptics(scene,camera,false),node=scene.fogNode;
    scene.add(lens.group);camera.position.set(-18,-3,104);
    assert.ok(node&&node!==original);assert.equal(lens.group.visible,false);
    for(const value of [-2,.001,.5,1,2,.45,0]){
      lens.update(.016,24,value);
      assert.equal(lens.stats.immersion,THREE.MathUtils.clamp(value,0,1));
      assert.equal(lens.stats.draws,value>0?2:0);assert.equal(lens.group.visible,value>0);
      assert.equal(scene.fogNode,node);assert.equal(scene.fog,fog);
      assert.deepEqual(camera.position.toArray(),[-18,-3,104]);
    }
    lens.update(0,24,1);assert.equal(lens.stats.depth,3);assert.equal(lens.stats.light,1);
    fog.color.setHex(0x1b2d50);scene.environmentIntensity=.171;
    lens.update(.1,25,1);assert.ok(lens.stats.light<.05);
    lens.dispose();lens.dispose();lens.update(.1,27,1);
    assert.equal(scene.fogNode,original);assert.equal(Object.hasOwn(scene,'fogNode'),hadNode);
    assert.equal(scene.fog.color.getHex(),0x1b2d50);assert.equal(scene.environmentIntensity,.171);
    assert.equal(lens.stats.draws,0);assert.equal(lens.stats.textureBytes,0);assert.deepEqual(scene.children,[sun]);
  }
});

test('phone uses a small world-anchored cell, stable at pause and after a camera translation',()=>{
  const scene=new THREE.Scene(),camera=new THREE.PerspectiveCamera(),rig=new THREE.Group();
  rig.position.set(4072,-9,8190);rig.add(camera);
  const lens=diveOptics(scene,camera,true);scene.add(lens.group);lens.update(.1,42,1);
  const motes=lens.group.children.find(o=>o instanceof THREE.InstancedMesh);
  assert.ok(motes);assert.ok(lens.stats.textureBytes<50_000&&motes.count<=64);
  assert.ok(lens.group.position.equals(rig.position));
  const data=motes.instanceMatrix.array,before=data.slice();
  lens.update(0,42,1);assert.deepEqual(data,before);
  camera.position.set(12,.1,-.6);camera.rotation.y=1.3;lens.update(0,42,1);
  assert.ok(data.every(Number.isFinite));
  for(let i=0;i<motes.count;i++)for(let axis=0;axis<3;axis++){
    const j=i*16+12+axis,delta=data[j]-before[j]+camera.position.getComponent(axis);
    assert.ok(Math.abs(delta-10*Math.round(delta/10))<1e-5);
  }
  const replacement=atmosphereFog(new THREE.Vector3(0,1,0));scene.fogNode=replacement;
  lens.update(0,NaN,NaN);assert.equal(lens.group.visible,false);
  lens.dispose();assert.equal(scene.fogNode,replacement);
});

test('both Three backends generate finite underwater, surface and particle shaders offline',()=>{
  // No device, context, browser, render target or draw call. Only the TSL code generators run.
  const canvas={width:160,height:90,style:{},addEventListener(){},removeEventListener(){}} as unknown as HTMLCanvasElement;
  for(const Builder of [THREE.GLSLNodeBuilder,THREE.WGSLNodeBuilder])for(const mobile of [true,false]){
    const renderer=new THREE.WebGPURenderer({canvas,forceWebGL:Builder===THREE.GLSLNodeBuilder,logarithmicDepthBuffer:true});
    renderer.hasFeature=()=>false;
    const scene=new THREE.Scene(),camera=new THREE.PerspectiveCamera(52,16/9,.1,60000);
    if(mobile)scene.fog=new THREE.Fog(0x9daab9,400,16000);
    else scene.fogNode=atmosphereFog(new THREE.Vector3(.68,.86,.45));
    scene.environment=new THREE.DataTexture(new Uint8Array(16),2,2);
    scene.environment.mapping=THREE.EquirectangularReflectionMapping;
    const lens=diveOptics(scene,camera,mobile),bed=new THREE.Mesh(new THREE.PlaneGeometry(),new THREE.MeshStandardNodeMaterial());
    scene.add(lens.group,bed);camera.position.y=-2;lens.update(.02,10,1);
    for(const mesh of [bed,...lens.group.children]){
      const gen=Object.assign(new Builder(mesh,renderer),{scene,camera,fogNode:scene.fogNode,
        lightsNode:lights([]),getUniformBufferLimit:()=>16384}) as unknown as {build():void;vertexShader:string;fragmentShader:string};
      gen.build();
      assert.doesNotMatch(gen.vertexShader+gen.fragmentShader,/NaN|Infinity|undefined/);
      assert.match(gen.fragmentShader,/smoothstep/);
      if(mesh===bed)assert.match(gen.fragmentShader,/exp\(/);
      else if(!(mesh instanceof THREE.InstancedMesh))assert.match(gen.fragmentShader,/sqrt\( max\(/);
    }
    lens.dispose();bed.geometry.dispose();bed.material.dispose();scene.environment.dispose();
  }
});
