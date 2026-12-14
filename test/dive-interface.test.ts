import {test} from 'node:test';
import assert from 'node:assert/strict';
import * as THREE from 'three/webgpu';
import {lights} from 'three/tsl';
import {immersionAt} from '../src/dive-camera.ts';
import {diveOptics} from '../src/dive-optics.ts';

test('crossing the lake reuses the wave map and optional sky in both motion modes',()=>{
  const canvas={width:90,height:160,style:{},addEventListener(){},removeEventListener(){}} as unknown as HTMLCanvasElement;
  const media=Object.getOwnPropertyDescriptor(globalThis,'matchMedia');
  try{
    for(const Builder of [THREE.GLSLNodeBuilder,THREE.WGSLNodeBuilder])for(const panorama of [false,true]){
      const renderer=new THREE.WebGPURenderer({canvas,forceWebGL:Builder===THREE.GLSLNodeBuilder,logarithmicDepthBuffer:true});
      renderer.hasFeature=()=>false;
      const scene=new THREE.Scene(),camera=new THREE.PerspectiveCamera(62,9/16,.1,60000);
      scene.fog=new THREE.Fog(0x9daab9,400,16000);
      if(panorama){
        scene.environment=new THREE.DataTexture(new Uint8Array(16),2,2);
        scene.environment.mapping=THREE.EquirectangularReflectionMapping;
      }
      const sail=new THREE.Mesh(new THREE.PlaneGeometry(),new THREE.MeshBasicNodeMaterial());
      const fragment=(mesh:THREE.Object3D)=>{
        const gen=Object.assign(new Builder(mesh,renderer),{scene,camera,fogNode:scene.fogNode,
          lightsNode:lights([]),getUniformBufferLimit:()=>16384}) as unknown as {build():void;fragmentShader:string};
        gen.build();return gen.fragmentShader;
      };
      for(const reduced of [false,true]){
        Object.defineProperty(globalThis,'matchMedia',{configurable:true,value:(query:string)=>({
          matches:reduced&&query==='(prefers-reduced-motion: reduce)'})});
        const lens=diveOptics(scene,camera,true);
        scene.add(lens.group,sail);camera.position.set(-5.618,.08346,397.998);
        lens.update(1/60,14.049,immersionAt(camera.position.y));
        const dome=fragment(lens.group.getObjectByName('Janela de Snell')!),dry=fragment(sail);
        const reads=/\b(?:texture|textureSample|textureLoad|textureLod|textureSampleLevel)\s*\(\s*(\w+)/g;
        const textures=Array.from(dome.matchAll(reads),match=>match[1]);
        assert.equal(textures.length,panorama?3:2);
        assert.equal(new Set(textures).size,panorama?2:1);
        assert.doesNotMatch(dry,reads);
        assert.match(dry,/smoothstep\( [^,]+, [^,]+, v_positionWorld\.y \)/);
        assert.equal(dome.includes('smoothstep( 0.38, 0.61,'),!reduced);
        assert.equal(lens.stats.draws,2);assert.equal(lens.stats.textureBytes,49144);
        lens.dispose();
      }
      sail.geometry.dispose();sail.material.dispose();scene.environment?.dispose();
    }
  }finally{
    if(media)Object.defineProperty(globalThis,'matchMedia',media);
    else Reflect.deleteProperty(globalThis,'matchMedia');
  }
});
