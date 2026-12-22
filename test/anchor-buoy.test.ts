import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {anchorBuoy,anchorTie} from '../src/anchor-buoy.ts';
import {stoneAnchor} from '../src/stone-anchor.ts';
import {lakeSampler,lakeElevation} from '../src/lake-surface.ts';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {renderedGroundHeight} from '../src/village-house-placement.ts';
import {bufferBytes} from '../src/quarter-lod.ts';

const read=(name:string)=>JSON.parse(readFileSync(new URL('../public/world/'+name+'.json',import.meta.url),'utf8'));
const terrain=new Terrain(read('cafarnaum'),decodeHeights(read('cafarnaum-heights')));
const floor=(x:number,z:number)=>renderedGroundHeight(terrain,x,z);
const textures=()=>({map:new THREE.Texture(),normalMap:new THREE.Texture(),roughnessMap:new THREE.Texture()});
const maps={stone:textures(),earth:textures(),reed:textures(),wood:textures(),paving:textures()};
const vec=(x=0,y=0,z=0)=>new THREE.Vector3(x,y,z);
type Buoy=ReturnType<typeof anchorBuoy>;
const parts=(a:Buoy)=>a.group.children as THREE.Mesh<THREE.BufferGeometry,THREE.MeshStandardMaterial>[];
const pin=anchorTie(floor);

test('the diver touches the new hitch on the fitted stone and the bight passes through its open eye',()=>{
  for(const mobile of [true,false]){
    const a=anchorBuoy(floor,maps,mobile),stone=stoneAnchor(floor,maps,mobile);
    a.update(1,0,true,true,lakeElevation);stone.update(1,true);
    a.group.updateMatrixWorld(true);stone.group.updateMatrixWorld(true);
    const local=stone.group.matrixWorld.clone().invert(),[hitch]=parts(a);
    assert.ok(pin.clone().applyMatrix4(local).distanceTo(vec(.323,.238,.036))<1e-7);
    const q=vec(),p=hitch.geometry.attributes.position;
    let fingers=Infinity,inside=0,outside=0;
    for(let i=0;i<p.count;i++){
      q.fromBufferAttribute(p,i).applyMatrix4(hitch.matrixWorld);
      fingers=Math.min(fingers,q.distanceTo(pin));q.applyMatrix4(local);
      if(q.y<.01&&Math.hypot(q.x-.214,q.z+.028)<.07)inside++;
      if(q.y<.01&&q.x>.44)outside++;
    }
    assert.ok(fingers<.011&&inside>0&&outside>0);
    const down=vec(0,-1).transformDirection(stone.group.matrixWorld);
    const eye=vec(.214,.41,-.028).applyMatrix4(stone.group.matrixWorld);
    assert.equal(new THREE.Raycaster(eye,down,0,.42).intersectObjects([hitch,...stone.group.children],false).length,0);
    a.dispose();stone.dispose();
  }
});

test('a new placement pays out the rope over 3.6 seconds and arrives at the same pose as a restored save',()=>{
  for(const mobile of [true,false])for(const hz of [15,30,60]){
    const sample=lakeSampler(terrain,mobile),a=anchorBuoy(floor,maps,mobile);
    const loaded=anchorBuoy(floor,maps,mobile),[,line,body]=parts(a);
    a.update(8,0,false,false,sample);
    assert.equal(a.group.visible,false);
    a.update(8,0,false,true,sample);
    assert.ok(a.group.visible);
    assert.ok(a.point.distanceTo(pin.clone().add(vec(-.28,.49,1.12)))<1e-7);
    const first=body.geometry.drawRange.count,wire=line.geometry.attributes.position;
    const count=mobile?5:7,ring=(start:number)=>{
      const q=vec();
      for(let i=0;i<count;i++)q.add(vec().fromBufferAttribute(wire,start+i));
      return q.multiplyScalar(1/count);
    };
    const prior=vec().copy(a.point),steps=3.6*hz;
    for(let i=1;i<=steps;i++){
      const t=8+i/hz;
      a.update(t,1/hz,i===steps,true,sample);
      assert.ok(a.group.visible);
      assert.ok(a.point.distanceTo(prior)<1.76/hz);
      if(i<=2.1*hz)assert.ok(a.point.z>pin.z+1);
      assert.ok(pin.distanceTo(ring(0))<.00004);
      body.updateMatrixWorld(true);
      const end=body.worldToLocal(ring(wire.count-count-1));
      assert.ok(Math.abs(Math.hypot(end.x,end.z)-.076)<.00005);
      assert.ok(end.y>=-.25&&end.y<-.12);
      if(i===steps/2)assert.ok(first-body.geometry.drawRange.count>250);
      prior.copy(a.point);
    }
    assert.ok(first-body.geometry.drawRange.count>1500);
    loaded.update(11.6,0,true,true,sample);
    assert.ok(loaded.point.distanceTo(a.point)<1e-7);
    assert.equal(parts(loaded)[2].geometry.drawRange.count,body.geometry.drawRange.count);
    for(let i=0;i<120;i++){
      const t=11.6+i/15;
      a.update(t,1/15,true,true,sample);
      const {x,y,z}=a.point;
      assert.ok(Math.abs(y-sample(x,z,t))<1e-6);
    }
    a.dispose();loaded.dispose();
  }
});

test('pause, hidden saves, resetting the placement and disposal preserve the shared maps',()=>{
  let samples=0,reads=0,shared=0,released=0;
  const wave=(x:number,z:number,t:number)=>{samples++;return lakeElevation(x,z,t);};
  const a=anchorBuoy((x,z)=>{reads++;return floor(x,z);},maps,true);
  const [knot,line,body]=parts(a);
  const changed=()=>{shared++;};
  for(const map of Object.values(maps.reed))map.addEventListener('dispose',changed);
  new THREE.Scene().add(a.group);
  assert.equal(reads,5);assert.equal(a.group.visible,false);
  a.update(4,.5,false,true,wave);
  assert.equal(a.group.visible,false);assert.equal(samples,0);
  a.update(5,0,true,true,wave);
  assert.ok(Math.abs(a.point.y)<.046);assert.equal(samples,5);
  a.update(6,0,false,false,wave);
  a.update(7,.02,false,true,wave);
  a.update(8,1,false,true,wave);
  assert.ok(a.group.visible&&a.point.y< -2);
  const snapshot=()=>[...a.point.toArray(),...body.quaternion.toArray(),body.geometry.drawRange.count,
    (line.geometry.attributes.position as THREE.BufferAttribute).version,samples];
  const old=snapshot();
  for(let i=0;i<60;i++)a.update(9+i,0,true,true,wave);
  assert.deepEqual(snapshot(),old);
  a.update(11,3,false,true,wave);
  assert.equal(a.group.visible,false);assert.equal(reads,5);
  a.update(12,0,true,true,wave);
  assert.ok(a.group.visible&&Math.abs(a.point.y)<.046);
  for(const m of parts(a)){
    assert.equal(m.material,knot.material);
    m.geometry.addEventListener('dispose',()=>{released++;});
  }
  knot.material.addEventListener('dispose',()=>{released++;});
  a.dispose();a.dispose();a.update(18,3,true,true,wave);
  assert.ok(!a.group.parent&&!a.group.children.length&&!a.group.visible);
  assert.equal(released,4);assert.equal(shared,0);
  for(const map of Object.values(maps.reed))map.removeEventListener('dispose',changed);
});

test('two separate blue bands rise above a compact waterline within both geometry budgets',()=>{
  for(const mobile of [true,false]){
    const a=anchorBuoy(floor,maps,mobile),sample=lakeSampler(terrain,mobile);
    a.update(3,0,true,true,sample);a.group.updateMatrixWorld(true);
    assert.equal(a.group.children.length,3);
    assert.ok(bufferBytes(a.group)<(mobile?180000:285000));
    let faces=0;
    for(const {geometry:g} of parts(a)){
      assert.ok(g.index&&g.index.array.every(i=>i<g.attributes.position.count));
      faces+=g.index.count/3;
      for(const att of Object.values(g.attributes))assert.ok(att.array.every(Number.isFinite));
    }
    assert.ok(faces<(mobile?5100:8600));
    const body=parts(a)[2],{position:p,color}=body.geometry.attributes;
    const bands=[new THREE.Box3(),new THREE.Box3()],q=vec();
    const camera=new THREE.PerspectiveCamera(52,16/9,.1,60000);
    camera.position.copy(a.point).add(vec(0,1,-18));camera.lookAt(a.point);camera.updateMatrixWorld(true);
    const screen=new THREE.Box3();
    for(let j=0;j<p.count;j++){
      q.fromBufferAttribute(p,j);
      if(color.getZ(j)>color.getX(j)*10)bands[q.y>.095?1:0].expandByPoint(q);
      assert.ok(Math.hypot(q.x,q.z)<.24);
      q.applyMatrix4(body.matrixWorld);
      if(q.y>sample(q.x,q.z,3))screen.expandByPoint(q.project(camera));
    }
    assert.ok(bands[0].min.y>.02&&bands[0].max.y+.014<bands[1].min.y);
    for(const box of bands)assert.ok(box.getSize(q).x>.39);
    assert.ok(screen.getSize(q).x*640>15&&q.y*360>13);
    a.dispose();
  }
});
