import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import type {HouseMaps} from '../src/facade-materials.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {setupHarbor} from '../src/harbor.ts';
import {bankRocks} from '../src/harbor-strand.ts';
import {exploration} from '../src/traversal-scene.ts';

const read=(name:string)=>JSON.parse(readFileSync(new URL('../public/world/'+name+'.json',import.meta.url),'utf8'));
const terrain=new Terrain(read('cafarnaum'),decodeHeights(read('cafarnaum-heights')));
const rocks=bankRocks(terrain);
function fixture(mobile:boolean){
  const scene=new THREE.Scene(),harbor=setupHarbor(scene,terrain,{} as HouseMaps,mobile);
  const physics=new VillagePhysics(terrain,[],[]);
  const path=exploration({physics,harbor,deck:harbor.deckHeight,wave:()=>0,crowd:()=>null,
    boat:()=>undefined,other:()=>false,say:()=>{}});
  const body={pos:{x:0,z:0},heading:0},motion=path.motion;
  let time=0;
  function start(x:number,z:number){
    body.pos.x=x;body.pos.z=z;
    const h=harbor.deckHeight(x,z)??physics.ground(x,z);
    path.carry(body.pos,h);motion.reset(body.pos,h,true);
  }
  function tick(x:number,jump=false,dt=1/30){
    path.prepare(body,time+=dt,0,dt,true);
    path.manual(body,dt,{x,z:0,run:false,jump});
  }
  return {scene,physics,path,harbor,motion,body,start,tick};
}

for(const mobile of [false,true]){
  const budget=mobile?'mobile':'desktop';
  test('shore rocks carry feet on the rendered stone and leave real gaps free · '+budget,()=>{
    const {scene,harbor,physics,path}=fixture(mobile);
    scene.updateMatrixWorld(true);
    const rock=scene.getObjectByName('Blocos da margem')!;
    const ray=new THREE.Raycaster(new THREE.Vector3(),new THREE.Vector3(0,-1,0));
    for(const b of rocks){
      ray.ray.origin.set(b.x,3,b.z);
      const centre=ray.intersectObject(rock,false)[0].point.y;
      const support=path.world.support(b.x,b.z,2,true);
      assert.ok(support>=centre-1e-5&&support<centre+.125);
      assert.ok(harbor.blocked(b.x,b.z)); // guided walking keeps the original reserve
    }
    const x=42.7861,z=341.4;
    assert.equal(path.world.support(x,z,2,true),physics.ground(x,z));
    assert.ok(harbor.solids.some(b=>b.x===rocks[14].x&&b.z===rocks[14].z));
  });
  test('a high boulder stops walking, leaves a way back and can be jumped onto · '+budget,()=>{
    const {body,motion,physics,start,tick}=fixture(mobile);
    const b=rocks[14];
    start(b.x-2.2,b.z);
    for(let j=0;j<42;j++)tick(1);
    assert.ok(body.pos.x<b.x-.65);
    const stopped=body.pos.x;
    for(let j=0;j<10;j++)tick(-1);
    assert.ok(body.pos.x<stopped-.35);
    let onStone=false;
    for(let j=0;j<52;j++){
      tick(1,j===5);
      if(motion.standing&&motion.y>physics.ground(body.pos.x,b.z)+.39)onStone=true;
    }
    assert.ok(onStone);
  });
  test('leave and re-enter each low curb without crossing a high quay or timber rail · '+budget,()=>{
    const {body,motion,harbor,start,tick}=fixture(mobile);
    for(const p of harbor.piers)for(const side of [-1,1]){
      const offset=()=>side*(body.pos.x-p.x)-p.half;
      const walk=(d:number)=>{for(let j=0;j<37;j++)tick(d);};
      start(p.x,p.z+.95);
      walk(side);
      assert.ok(offset()>.5);
      walk(-side);
      assert.ok(offset()<-.5&&motion.standing);
      const z=p.z+p.masonry-1;
      start(p.x+side*(p.half+.86),z);
      walk(-side);
      assert.ok(offset()>0); // a steep rise needs a jump or a handhold
      start(p.x,p.z+p.masonry+1.5);
      walk(side);
      assert.ok(offset()<-.19); // rope on the timber section
    }
  });
  test('a step off the high masonry falls onto the shore and can be climbed back · '+budget,()=>{
    const {body,motion,harbor,start,tick,path}=fixture(mobile);
    const p=harbor.piers[1],z=p.z+p.masonry-1.2;
    for(const hz of [15,60]){
      start(p.x,z);
      let fell=false;
      for(let j=0;j<hz*2&&body.pos.x<p.x+p.half+.75;j++){
        tick(1,false,1/hz);fell||=motion.airborne;
      }
      for(let j=0;j<hz*.65;j++)tick(0,false,1/hz);
      assert.ok(fell&&motion.standing&&motion.wet);
      for(let j=0;j<hz*2&&motion.button!=='climb';j++)tick(-1,false,1/hz);
      assert.equal(motion.button,'climb');
      const grip=path.world.ledge!(body.pos,motion.y,body.heading,{x:-1,z:0,run:false,jump:false},0)!;
      assert.ok(grip.top-grip.floor>.08&&grip.top-grip.floor<.17);
      tick(-1,true,1/hz);
      assert.ok(motion.climbing);
      for(let j=0;j<hz*1.3;j++)tick(0,false,1/hz);
      assert.ok(motion.standing&&Math.abs(body.pos.x-p.x)<p.half-.5);
    }
  });
}
