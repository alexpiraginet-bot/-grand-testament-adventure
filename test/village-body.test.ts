import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {GalileeField} from '../src/galilee-field.ts';
import {galileeRoads} from '../src/galilee-roads.ts';
import {galileeTowns} from '../src/galilee-towns.ts';
import {buildingPoint,missionRoutes,settlementLayout,type Obstacle} from '../src/world-layout.ts';
import {planDwelling,localPoint,STEP_RUN,GATE_HEIGHT} from '../src/dwelling-plan.ts';
import {districts} from '../src/districts.ts';
import {BODY_HEIGHT,BODY_RADIUS,BODY_STEP,VillagePhysics} from '../src/village-physics.ts';
import type {Vec2} from '../src/missions.ts';

const read=(file:string)=>readFileSync(new URL('../public/world/'+file,import.meta.url));
const json=(file:string)=>JSON.parse(read(file+'.json').toString());
const meta=json('cafarnaum'),flat=new Terrain(meta,new Int16Array(meta.n*meta.n));
const distance=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
const box:Obstacle={x:0,z:0,hx:.55,hz:.22,rot:0,bottom:0,top:.48};
const a={x:-1.3,z:0};

test('a bench blocks a walk, supports a jump from above and lets the walker fall off either edge',()=>{
  const world=new VillagePhysics(flat,[],[box]);
  const stopped=world.moveBody(a,2,0,0,true);
  assert.ok(Math.abs(stopped.x+box.hx+BODY_RADIUS)<.0001);
  assert.equal(world.supportAt(0,0,.4,false),0);
  assert.equal(world.supportAt(0,0,.7,false),box.top);
  assert.ok(world.moveBody(a,1.3,0,.479,false).x<-.84);
  const onTop=world.moveBody(a,1.3,0,.48,false);
  assert.ok(Math.abs(onTop.x)<1e-6);
  for(const d of [-1,1]){
    const edge=world.moveBody(onTop,1.1*d,0,.48,true);
    assert.ok(Math.abs(edge.x-1.1*d)<1e-6);
    assert.equal(world.supportAt(edge.x,edge.z,.48,false),0);
  }
  assert.ok(world.move(a,2,0).x<-.84);
});

test('only planted feet get a step allowance and the raised head still needs clearance',()=>{
  const world=new VillagePhysics(flat,[],[]);
  world.addBody({...box,top:BODY_STEP});
  assert.equal(world.supportAt(0,0,0,true),BODY_STEP);
  assert.equal(world.supportAt(0,0,0,false),0);
  assert.ok(Math.abs(world.moveBody(a,1.3,0,0,true).x)<1e-6);
  assert.ok(world.moveBody(a,1.3,0,0,false).x<-.84);
  world.addBody({...box,hx:1.5,bottom:BODY_HEIGHT+.21,top:2.1});
  assert.ok(world.moveBody(a,1.3,0,0,true).x<-.84);
  assert.equal(world.ceilingAt(0,0,0),BODY_HEIGHT+.21);
  assert.equal(world.blocked(0,0),false);
  assert.equal(world.cameraSolid(0,.15,0),false);
  assert.equal(world.diagnostics.bodies,0);
  const tall=new VillagePhysics(flat,[],[{...box,top:BODY_STEP+.001}]);
  assert.ok(tall.moveBody(a,1.3,0,0,true).x<-.84);
});

test('thin rotating walls cannot be tunnelled through, including at bucket boundaries',()=>{
  for(const rot of [0,Math.PI/3,Math.PI/2,3.45]){
    const wall={x:8.002,z:-7.991,rot,hx:.013,hz:5};
    const world=new VillagePhysics(flat,[],[wall]);
    const start=buildingPoint(wall,-2,-1),end=buildingPoint(wall,4,2);
    const p=world.moveBody(start,end.x-start.x,end.z-start.z,3,false);
    const local=localPoint(wall,p.x,p.z);
    assert.ok(Math.abs(local.x+wall.hx+BODY_RADIUS)<1e-4);
    assert.ok(Math.abs(local.z-2)<1e-4);
    assert.equal(world.ceilingAt(wall.x,wall.z,0),Infinity);
    assert.equal(world.supportAt(wall.x,wall.z,100,true),0);
  }
});

test('a new obstacle permits a gradual exit from existing overlap and cannot pull a walker through it',()=>{
  const world=new VillagePhysics(flat,[],[]);
  world.addBody(box);
  const stuck={x:-.6,z:0};
  assert.deepEqual(world.moveBody(stuck,.04,0,0,true),stuck);
  assert.ok(Math.abs(world.moveBody(stuck,-.04,0,0,true).x+.64)<1e-6);
  const out=world.moveBody(stuck,-.6,0,0,true,(x)=>x< -1.1);
  assert.ok(out.x< -1&&out.x>= -1.1);
});

test('market fabric, rails and well crossbeams limit jumps without blocking their ground-level approaches',()=>{
  const world=new VillagePhysics(flat,[],[]);
  const stall={x:5,y:.02,z:-2,rot:1.33,canopy:true,kind:'bakery' as const};
  world.addMarketCovers([stall,{...stall,x:15,canopy:false,kind:'well'},{...stall,x:25,canopy:false}]);
  const rail=buildingPoint(stall,0,.94);
  assert.equal(world.ceilingAt(rail.x,rail.z,0),stall.y+2.111);
  assert.equal(world.ceilingAt(15,-2,0),stall.y+1.959);
  assert.equal(world.ceilingAt(25,-2,0),Infinity);
  assert.equal(world.ceilingAt(rail.x,rail.z,stall.y+2.36),Infinity);
  const start=buildingPoint(stall,0,1.6);
  const at=(height:number)=>world.moveBody(start,rail.x-start.x,rail.z-start.z,height,false);
  assert.ok(distance(at(.2),rail)<1e-6);
  assert.ok(distance(at(.5),rail)>.4);
});

test('manual movement follows every Galilee stair and doorway, with solid lintels and roof undersides',()=>{
  const terrain=new Terrain(meta,decodeHeights(json('cafarnaum-heights')));
  terrain.extend(new GalileeField(read('galilee-r17.bin'),terrain));
  const routes=missionRoutes(terrain),lots=settlementLayout(terrain,routes);
  const homes=districts(terrain,lots,routes).map((b,i)=>planDwelling(terrain,b,i));
  for(const town of galileeTowns(terrain,galileeRoads(terrain),homes.length))homes.push(...town.homes);
  assert.equal(homes.length,1679);
  const world=new VillagePhysics(terrain,homes,[]);
  world.restore([]);
  const cross=(from:Vec2,to:Vec2,jump=0)=>world.moveBody(from,to.x-from.x,to.z-from.z,
    world.heightAt(from.x,from.z)+jump,!jump);
  for(const h of homes){
    const b=h.plan,gate=(d:number)=>buildingPoint(b,h.gate.x,b.d/2+d);
    const start=gate(h.steps.length*STEP_RUN+.27),inside=gate(-1.64),at=gate(-.17);
    assert.ok(distance(cross(start,inside),inside)>1,h.id+' closed door');
    assert.equal(world.toggle(h.id,start),'swing');
    world.step(1,start);
    assert.ok(distance(cross(start,inside),inside)<1e-6,h.id+' entry');
    assert.ok(distance(cross(inside,start),start)<1e-6,h.id+' exit');
    assert.equal(world.ceilingAt(at.x,at.z,b.y),b.y+GATE_HEIGHT,h.id+' lintel');
    assert.ok(distance(cross(inside,start,.51),start)>.4,h.id+' head at gate');
    const roof=h.roofs[0],room=buildingPoint(b,roof.x+.51,roof.z);
    assert.equal(world.ceilingAt(room.x,room.z,b.y),b.y+roof.bottom,h.id+' roof');
    assert.equal(world.supportAt(room.x,room.z,b.y+roof.top+.02,false),b.y+roof.top);
    for(const o of h.openings.filter(o=>o.kind==='passage')){
      const hall=buildingPoint(b,o.x,o.z+.77),end=buildingPoint(b,o.x,o.z-.81);
      assert.ok(distance(cross(hall,end),end)<1e-6,h.id+' passage');
    }
  }
});
