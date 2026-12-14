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

test('a short running jump keeps its momentum over the real courtyard wall in both directions',()=>{
  for(const hz of [14,30,60])for(const side of [-1,1]){
    const heading=face(wall,side),p=buildingPoint(wall,0,side*(wall.hz+1.51));
    const body={pos:p,heading},run={jump:false,run:true,x:Math.sin(heading),z:-Math.cos(heading)};
    const tick=(jump=false)=>path.manual(body,1/hz,{...run,jump});
    path.carry(p,physics.heightAt(p.x,p.z));
    for(let j=0;j<Math.round(hz*.215);j++)tick();
    const start={...p},count=motion.diagnostics(),eye=motion.followY;
    tick(true);
    assert.ok(motion.leap&&motion.vaulting&&motion.airborne&&!motion.climbing);
    const still={...p},phase=motion.pose.vault!.phase;
    path.manual(body,0,idle);
    assert.deepEqual({...p},still);assert.equal(motion.pose.vault!.phase,phase);
    let loaded=false,crest=false,previous=eye;
    for(let i=0;i<hz&&motion.vaulting;i++){
      const va=motion.pose.vault!;
      if(va.weight===1)loaded=true;
      const along=(p.x-wall.x)*run.x+(p.z-wall.z)*run.z;
      if(Math.abs(along)<wall.hz+.30){
        assert.ok(motion.y>=wall.top!+.03);
        assert.ok(motion.followY<motion.y-.30);
        crest=true;
      }
      assert.ok(Math.abs(motion.followY-previous)*hz<1.5);
      previous=motion.followY;
      assert.ok(!physics.at(p.x,p.z));
      const q={...p};
      tick();
      assert.ok(Math.hypot(q.x-p.x,q.z-p.z)<5.21/hz);
    }
    const report=motion.diagnostics();
    assert.ok(loaded&&crest&&motion.standing);
    assert.equal(motion.followY,motion.y);
    assert.equal(report.jumps,count.jumps+1);
    assert.equal(report.vaults,count.vaults+1);
    assert.equal(report.landings,count.landings+1);
    assert.ok(!physics.blocked(p.x,p.z));
    assert.ok(Math.hypot(p.x-start.x,p.z-start.z)>2.1);
    assert.ok(Math.hypot(motion.vx,motion.vz)>3.95);
    assert.ok(Math.abs(physics.heightAt(p.x,p.z)-motion.y)<.002);
  }
});

test('a normal jump keeps full control if the free arc clears, the run is oblique, or the lane is occupied',()=>{
  const heading=face(wall,1);
  const run={x:Math.sin(heading),z:-Math.cos(heading),run:true,jump:true};
  const start=(gap:number)=>buildingPoint(wall,0,wall.hz+gap);
  const approach=start(.91),y=physics.ground(approach.x,approach.z);
  const pitch=(space:VillagePhysics,busy=free)=>stoneAccess(space,[wall],busy).vault;
  const course=pitch(physics),vx=run.x*5.2,vz=run.z*5.2;
  assert.ok(course(approach,y,heading,run,vx,vz));
  for(const drive of [{...run,jump:false},{...run,run:false},{...run,loaded:true},{...run,walkSpeed:1.4},
    {...run,x:-run.x,z:-run.z}])assert.equal(course(approach,y,heading,drive,vx,vz),null);
  assert.equal(course(approach,y,heading+.38,run,vx,vz),null);
  assert.equal(course(approach,y,heading,run,vx*.5,vz*.5),null);
  assert.equal(course({...approach,x:NaN},y,heading,run,vx,vz),null);
  assert.equal(course(approach,y+.04,heading,run,vx,vz),null);
  const pick=(space:VillagePhysics)=>pitch(space)(approach,y,heading,run,vx,vz);
  assert.equal(pick(new VillagePhysics(terrain,[],[{...wall}])),null,'same dimensions, wrong object');
  const landing=buildingPoint(wall,0,-wall.hz-.94);
  for(const place of [landing,wall,approach]){
    for(const bottom of [y-.05,y+2.07]){
      const w=new VillagePhysics(terrain,[],[wall]);
      w.addBody({x:place.x,z:place.z,hx:.08,hz:.025,rot:heading,bottom,top:bottom+.25});
      assert.equal(pick(w),null,'manual furniture and overhead members block the lane');
    }
  }
  for(const gap of [.41,.91,1.44,2.05]){
    const p=start(gap);
    if(gap===.91)resident=landing;
    path.carry(p,physics.heightAt(p.x,p.z));
    motion.vx=vx;motion.vz=vz;
    path.manual({pos:p,heading},1/60,run);
    resident=null;
    assert.ok(motion.leap&&!motion.vaulting&&!motion.grabbed,`gap ${gap}`);
    assert.ok(motion.vy>4.5);
  }
});

test('a person who enters mid-flight stops the crossing without a teleport or an extra landing',()=>{
  const heading=face(wall,1),s=Math.sin(heading),c=-Math.cos(heading);
  const p=buildingPoint(wall,0,wall.hz+.91),body={pos:p,heading};
  const count=motion.diagnostics();
  path.carry(p,physics.heightAt(p.x,p.z));motion.vx=s*5.2;motion.vz=c*5.2;
  path.manual(body,.20,{run:true,jump:true,x:s,z:c});
  assert.ok(motion.vaulting);
  const before={...p};
  resident=buildingPoint(wall,0,-wall.hz-.89);
  try{
    for(let i=0;i<70;i++){
      path.manual(body,1/60,idle);
      assert.ok(Math.hypot(p.x-resident.x,p.z-resident.z)>.59);
      assert.ok(!motion.vaulting);
    }
    assert.ok(Math.hypot(p.x-before.x,p.z-before.z)<.001&&motion.standing);
    assert.equal(motion.diagnostics().vaults,count.vaults);
    assert.equal(motion.diagnostics().landings,count.landings+1);
    assert.ok(Math.abs(motion.y-wall.top!)<.001);
  }finally{resident=null;}
});

test('easing an analogue stick gives the ordinary parabola time to clear the lip',()=>{
  const b={x:0,z:0,rot:0,hx:1.3,hz:.20,top:1.66,bottom:1};
  const w=new VillagePhysics(terrain,[],[b]);
  w.ground=()=>1;
  const tryRun=stoneAccess(w,[b],free).vault;
  const p={x:0,z:1.32},drive={x:0,z:-1,run:true,jump:true};
  assert.ok(tryRun(p,1,0,drive,0,-5.2));
  assert.equal(tryRun(p,1,0,{...drive,z:-.79},0,-5.2),null);
  assert.equal(tryRun(p,1,0,{...drive,x:.37,z:-.93},.87,-5.1),null);
});

test('the tucked sandal and the balancing arm have room on each side of the lane',()=>{
  const b={x:0,z:0,rot:0,hx:1.3,hz:.20,top:1.66,bottom:1};
  const p={x:0,z:1.16},drive={x:0,z:-1,run:true,jump:true};
  for(const side of [-1,1]){
    const w=new VillagePhysics(terrain,[],[b]);
    w.ground=()=>1;
    const jump=(busy:(x:number,z:number)=>boolean)=>stoneAccess(w,[b],busy).vault(p,1,0,drive,0,-5.2);
    assert.ok(jump(free));
    assert.equal(jump((x,z)=>Math.hypot(x-.89*side,z+.33)<.60),null);
    w.addBody({x:.65*side,z:-.33,hx:.015,hz:.035,rot:0,bottom:1,top:2.45});
    assert.equal(jump(free),null);
  }
});
