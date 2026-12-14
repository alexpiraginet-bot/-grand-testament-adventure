import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {terrain,homes,maps,stations} from '../tools/quarter/fixture.ts';
import {buildingPoint,missionRoutes,type Obstacle} from '../src/world-layout.ts';
import {STEP_RUN,STEP_WIDTH} from '../src/dwelling-plan.ts';
import {settlementDetails} from '../src/settlement-details.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {setupHarbor} from '../src/harbor.ts';
import {exploration} from '../src/traversal-scene.ts';
import {stoneAccess} from '../src/traversal-stone.ts';
import type {Vec2} from '../src/missions.ts';

const idle={x:0,z:0,run:false,jump:false};
const free=()=>false;
const plans=homes.map(h=>h.plan);
const lots=plans.map(b=>({...b,hx:b.w/2+.04,hz:b.d/2+.04}));
const thresholds=homes.map(h=>{
  const b=h.plan,d=STEP_RUN*h.steps.length+.52;
  return {...buildingPoint(b,h.gate.x,b.d/2+d/2),rot:b.rot,hx:STEP_WIDTH/2,hz:d/2};
});
// Reuse the shipped wall dimensions. Only the mesh bounds affect placement.
const assets=JSON.parse(readFileSync(new URL('../src/data/tripo-assets.json',import.meta.url),'utf8'));
const {min,max}=assets.assets['muro-pedra'].bounds;
const bounds=new THREE.Box3(new THREE.Vector3(...min),new THREE.Vector3(...max));
const model=new THREE.BoxGeometry(...bounds.getSize(new THREE.Vector3()).toArray());
model.translate(...bounds.getCenter(new THREE.Vector3()).toArray());
const layout=(wall?:THREE.Mesh)=>settlementDetails(terrain,plans,missionRoutes(terrain),[...lots,...thresholds],wall);
const {boxes,stoneWalls}=layout(new THREE.Mesh(model));
const physics=new VillagePhysics(terrain,homes,[...boxes,...stations.flatMap(s=>s.colliders)]);
physics.addMarketCovers(stations);
const harbor=setupHarbor(new THREE.Scene(),terrain,maps,true);
let resident:Vec2|null=null;
const path=exploration({physics,harbor,stones:stoneWalls,deck:harbor.deckHeight,wave:()=>0,
  crowd:()=>null,boat:()=>undefined,other:(x,z)=>!!resident&&Math.hypot(x-resident.x,z-resident.z)<.60,say:()=>{}});
const motion=path.motion;
const wall=stoneWalls.find(b=>Math.hypot(b.x-8.749,b.z-40.092)<.02)!;
const face=(b:Obstacle,side:number)=>Math.atan2(-side*Math.sin(b.rot),side*Math.cos(b.rot));

test('only actual stone walls are registered, and every one has a climbable approach',()=>{
  assert.equal(layout().stoneWalls.length,0);
  assert.equal(stoneWalls.length,50);
  assert.ok(stoneWalls.every(b=>boxes.includes(b)));
  const access=stoneAccess(physics,stoneWalls,free);
  for(const b of stoneWalls){
    const available=[-1,1].some(side=>{
      const p=buildingPoint(b,0,side*(b.hz+.39));
      return access.ledge(p,physics.heightAt(p.x,p.z),face(b,side),idle,0);
    });
    assert.ok(available,`Wall at ${b.x},${b.z}`);
  }
});

test('walk, brace, stand on the wall, step off and land on the far side at high and low frame rates',()=>{
  const heading=face(wall,-1),forward={...idle,x:Math.sin(heading),z:-Math.cos(heading)};
  for(const hz of [14,30,60]){
    const p=buildingPoint(wall,0,-wall.hz-1.73),body={pos:p,heading};
    path.carry(p,physics.heightAt(p.x,p.z));
    let clock=0;
    function tick(d=idle){
      const dt=1/hz;
      path.prepare(body,clock+=dt,heading,dt,true);
      path.manual(body,dt,d);
    }
    for(let j=0;j<hz*.93;j++)tick(forward);
    assert.equal(motion.button,'climb');
    assert.equal(motion.edgeBoat,null);
    const rise=motion.edgeStone!;
    assert.ok(rise>.60&&rise<.68);
    assert.equal(motion.diagnostics().edgeStone,rise);
    tick({...forward,jump:true});
    assert.ok(motion.grabbed&&motion.climbing&&!motion.leap);
    assert.equal(motion.pose.stone,rise);
    for(let j=0;j<hz*1.3;j++)tick();
    assert.equal(motion.y,wall.top);
    assert.equal(motion.edgeStone,null);
    assert.equal(motion.button,'jump');
    assert.ok(motion.standing);
    const target=buildingPoint(wall,0,-.03);
    assert.ok(Math.hypot(p.x-target.x,p.z-target.z)<.002);
    let falling=false,landed=false;
    for(let j=0;j<hz*.79;j++){
      tick(forward);
      falling||=motion.airborne;
      landed||=motion.landed>0;
    }
    assert.ok(falling&&landed&&motion.standing);
    assert.ok(motion.y<wall.top!-.5);
  }
});

test('fresh input and nearby people are checked again on the activation frame',()=>{
  const heading=face(wall,-1);
  for(const change of ['run','loaded','leading','resident','backward']){
    const p=buildingPoint(wall,0,-wall.hz-.39),body={pos:p,heading};
    path.carry(p,physics.heightAt(p.x,p.z));
    path.manual(body,1/60,idle);
    assert.equal(motion.button,'climb');
    if(change==='resident')resident={x:wall.x,z:wall.z};
    path.manual(body,1/60,{...idle,jump:true,run:change==='run',loaded:change==='loaded',
      walkSpeed:change==='leading'?1.6:null,x:change==='backward'?-Math.sin(heading):0,
      z:change==='backward'?Math.cos(heading):0});
    resident=null;
    assert.ok(motion.leap&&!motion.climbing,change+' preserves a normal jump');
    assert.equal(motion.edgeStone,null);
  }
});

test('reject unsupported soles, oblique approaches, high walls, ceilings and hidden obstructions',()=>{
  const p=buildingPoint(wall,0,-wall.hz-.39),y=physics.ground(p.x,p.z),angle=face(wall,-1);
  const start=(w:VillagePhysics,b:Obstacle=wall)=>stoneAccess(w,[b],free);
  const world=()=>new VillagePhysics(terrain,[],[wall]);
  const access=start(world());
  assert.ok(access.ledge(p,y,angle,idle,0));
  assert.equal(access.ledge(p,y,angle+.51,idle,0),null);
  assert.equal(access.ledge(p,y,angle,idle,1.4),null);
  assert.equal(access.ledge(p,y+.15,angle,idle,0),null);
  for(const b of [{...wall,hx:.29},{...wall,hz:.17},{...wall,top:y+.57},{...wall,top:y+1.63}]){
    assert.equal(start(world(),b).ledge(p,y,angle,idle,0),null);
  }
  assert.equal(start(new VillagePhysics(terrain,[],[])).ledge(p,y,angle,idle,0),null);
  for(const bottom of [wall.top!-.07,wall.top!+1.70,wall.top!+1.81]){
    const blocked=world();
    blocked.addBody({...wall,bottom,top:wall.top!+2});
    assert.equal(start(blocked).ledge(p,y,angle,idle,0),null);
  }
  const roof={...wall,bottom:wall.top!+1.63,top:wall.top!+1.95};
  assert.equal(start(new VillagePhysics(terrain,[],[wall,roof])).ledge(p,y,angle,idle,0),null);
});
