import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import * as THREE from 'three/webgpu';
import {encodedImageSize} from '../src/asset-loading.ts';
import {CELESTIAL,panoramicSky,skyPhotos,skyBlend,skyPhase} from '../src/harbor-sky.ts';
import {lighting} from '../src/village-light.ts';
import {balanceHorizon} from '../src/harbor.ts';

test('photographic sky packs match the CC0 manifest and a phone receives a quarter of the pixels',()=>{
  const record=JSON.parse(readFileSync(new URL('../public/harbor/sky/LICENSE.json',import.meta.url),'utf8'));
  assert.equal(record.license,'CC0-1.0');
  assert.equal(record.sources.length,3);
  for(const key of ['mobile','desktop']){
    const item=record.maps[key],bytes=readFileSync(new URL('../'+item.path,import.meta.url));
    assert.equal(createHash('sha256').update(bytes).digest('hex'),item.sha256);
    assert.equal(bytes.length,item.bytes);
    assert.deepEqual(encodedImageSize(bytes),{width:item.width,height:item.height});
    assert.equal(item.width*3,item.height*4);
  }
  assert.equal(record.maps.mobile.width*2,record.maps.desktop.width);
});

for(const mobile of [true,false])test('missing sky pack uses a bounded panorama, mobile='+mobile,async()=>{
  const name=mobile?'clouds-environment.webp':'clouds-background.webp';
  const urls:string[]=[],old=new THREE.Texture();
  const mock={async loadAsync(url:string){
    urls.push(url);
    if(!url.endsWith(name))throw Error('offline');
    return old;
  }} as THREE.TextureLoader;
  assert.equal(await skyPhotos(mock,'/test/',mobile),old);
  assert.deepEqual(urls,['/test/harbor/sky/galilee-'+(mobile?'mobile':'desktop')+'.webp','/test/textures/sky/'+name]);
});

test('sun and moon azimuths match the highlights, blend continuously, and respect reduced motion',()=>{
  const scene=new THREE.Scene(),key=new THREE.DirectionalLight(),ambient=new THREE.HemisphereLight(),direction=new THREE.Vector3();
  const texture=new THREE.Texture(),dome=panoramicSky(new THREE.SphereGeometry(40000,16,8),texture);
  const blend=skyBlend(dome)!;
  const update=lighting(scene,key,direction,ambient,dome,false);
  update('morning',0);
  assert.deepEqual(blend.weights.toArray(),[1,0,0]);
  update('sunset',.1);
  assert.ok(blend.weights.x>0&&blend.weights.y>0);
  assert.ok(Math.abs(blend.weights.x+blend.weights.y-1)<1e-9);
  update('sunset',2.2);
  assert.deepEqual(blend.weights.toArray(),[0,1,0]);
  const instant=lighting(scene,key,direction,ambient,dome,true);
  for(const period of ['morning','sunset','night'] as const){
    instant(period,0);
    const u=.5-Math.atan2(direction.z,direction.x)/(2*Math.PI)+skyPhase(period);
    assert.ok(Math.abs(u-CELESTIAL[period].u)<1e-6);
    assert.ok(Math.abs(direction.length()-1)<1e-6);
    assert.ok(key.intensity>0&&ambient.intensity>0);
  }
  assert.deepEqual(blend.weights.toArray(),[0,0,1]);
  assert.equal(scene.children.length,0);
  dome.geometry.dispose();dome.material.dispose();
});

test('the atmospheric treatment preserves the far DEM, including repeated setup',()=>{
  const geo=new THREE.PlaneGeometry(30000,30000,3,3);
  const colors=new THREE.Float32BufferAttribute(new Float32Array(geo.attributes.position.count*3).fill(.72),3);
  geo.setAttribute('color',colors);
  const far=new THREE.Mesh(geo,new THREE.MeshStandardMaterial({vertexColors:true}));
  const heights=geo.attributes.position.array.slice(),before=colors.array.slice();
  balanceHorizon(far);
  assert.deepEqual(geo.attributes.position.array,heights);
  assert.notDeepEqual(colors.array,before);
  const after=colors.array.slice();balanceHorizon(far);
  assert.deepEqual(colors.array,after);
  geo.dispose();far.material.dispose();
});
