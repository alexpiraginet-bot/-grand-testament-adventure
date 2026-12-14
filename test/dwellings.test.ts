import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {buildingPoint,missionRoutes,settlementLayout} from '../src/world-layout.ts';
import {planDwelling,doorPose,localPoint,STEP_RUN,type Dwelling} from '../src/dwelling-plan.ts';
import {BODY_RADIUS,contact,impact,VillagePhysics} from '../src/village-physics.ts';
import type {Vec2} from '../src/missions.ts';

const read=(file:string)=>JSON.parse(readFileSync(new URL('../public/world/'+file+'.json',import.meta.url),'utf8'));
const terrain=new Terrain(read('cafarnaum'),decodeHeights(read('cafarnaum-heights')));
const routes=missionRoutes(terrain);
const lots=settlementLayout(terrain,routes);
const houses=lots.map((p,i)=>planDwelling(terrain,p,i));
const village=()=>new VillagePhysics(terrain,houses,[]);
const distance=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
const street=(h:Dwelling,amount:number)=>buildingPoint(h.plan,h.gate.x,h.plan.d/2+amount);
const to=(world:VillagePhysics,a:Vec2,b:Vec2)=>world.move(a,b.x-a.x,b.z-a.z);

test('the measured village keeps every lot, with one street access and clear interior passageways',()=>{
  assert.equal(houses.length,158);
  assert.equal(new Set(houses.map(h=>h.style)).size,3);
  const world=village();
  world.restore([]);
  for(const h of houses){
    const b=h.plan,lot=lots[h.id];
    assert.equal(distance(b,lot),0);
    assert.equal(h.openings.filter(o=>o.kind==='gate').length,1);
    for(const wall of [...h.walls,...h.posts,...h.roofs]){
      assert.ok(wall.w>0&&wall.d>0&&wall.top>wall.bottom);
    }
    const entrance=street(h,STEP_RUN*h.steps.length+.27),inside=street(h,-1.78);
    assert.equal(world.blocked(entrance.x,entrance.z),false,h.id+' approach');
    assert.ok(distance(to(world,entrance,inside),inside)>1,h.id+' crossed closed door');
    assert.equal(world.toggle(h.id,entrance),'swing');
    world.step(1,entrance);
    assert.ok(distance(to(world,entrance,inside),inside)<1e-5,h.id+' failed to enter');
    assert.ok(distance(to(world,inside,entrance),entrance)<1e-5,h.id+' failed to exit');
    for(const o of h.openings.filter(o=>o.kind==='passage')){
      const start=buildingPoint(b,o.x,o.z+.77),end=buildingPoint(b,o.x,o.z-.81);
      assert.ok(distance(to(world,start,end),end)<1e-5,h.id+' interior blocked');
      assert.equal(world.heightAt(end.x,end.z),b.y);
    }
    const side=buildingPoint(b,b.w/2-.65,h.partition+.72);
    const beyond=buildingPoint(b,b.w/2+2,h.partition+.72);
    assert.ok(distance(to(world,side,beyond),beyond)>1.99,h.id+' side wall tunneled');
  }
});

test('front steps follow the rendered relief without a vertical discontinuity on the walking line',()=>{
  const world=village();
  for(const h of houses){
    let last=h.plan.y;
    for(let i=0;i<=h.steps.length*STEP_RUN+.3;i+=.05){
      const p=street(h,i),y=world.heightAt(p.x,p.z);
      assert.ok(Math.abs(y-last)<.08,h.id+' step at '+i);
      last=y;
    }
  }
});

test('the pivot, rendered leaf and blocker share a pose throughout opening and closing',()=>{
  const world=village(),h=houses[5],door=world.doors.get(h.id)!;
  const initial=doorPose(h,0),hinge=buildingPoint(initial,-initial.hx,0),far=street(h,1);
  world.restore([]);
  assert.equal(world.toggle(h.id,far),'swing');
  for(let i=0;i<10;i++){
    world.step(.05,far);
    assert.ok(distance(hinge,buildingPoint(door.leaf,-door.leaf.hx,0))<1e-7);
    assert.ok(world.blocked(door.leaf.x,door.leaf.z));
    assert.deepEqual(door.leaf,doorPose(h,door.fraction));
  }
  const angle=door.fraction;
  world.step(0,far);assert.equal(door.fraction,angle);
  world.step(.8,far);
  assert.equal(door.moving,false);assert.equal(door.fraction,1);
  assert.equal(world.toggle(h.id,street(h,-.73)),'stand-clear');
  assert.equal(world.toggle(h.id,far),'swing');
  world.step(1,street(h,-.73));
  assert.equal(door.fraction,1); // Did not cut through an approaching player
  world.step(1,far);assert.equal(door.open,true);
  assert.equal(world.toggle(h.id,far),'swing');
  world.step(1,far);assert.equal(door.fraction,0);
});

test('swept sight line clears an open doorway below the header and clips the roof and closed leaf',()=>{
  const world=village(),h=houses[44],y=h.plan.y;
  const a={...street(h,.8),y:y+1.4},b={...street(h,-1.8),y:y+1.4};
  world.restore([]);assert.ok(world.ray(a,b)<1);
  assert.equal(world.clearLine(a,b),false);
  world.restore([h.id]);assert.equal(world.ray(a,b),1);assert.equal(world.clearLine(a,b),true);
  assert.ok(world.ray({...a,y:y+2.32},{...b,y:y+2.32})<1);
  const room=buildingPoint(h.plan,1,-h.plan.d/2+1);
  assert.ok(world.ray({...room,y:y+1.6},{...room,y:y+4.8})<1);
  const o=doorPose(h,.45);
  assert.equal(impact({...o,y:y+1},{...o,y:y+1},o),0);
});

test('sight filtering keeps the exact first hit at padded corners, thin leaves and vertical limits',()=>{
  for(const rot of [0,Math.PI/4,1.87,-2.33]){
    const slab={x:-12354.82,z:8945.13,rot,hx:.74,hz:.033,bottom:.6,top:2.54};
    const back={...slab,...buildingPoint(slab,0,3),rot:rot+.33,hx:2.1,hz:.19};
    const world=new VillagePhysics(terrain,[],[back,slab]);
    const p=(x:number,z:number,y=1.6)=>({...buildingPoint(slab,x,z),y});
    for(const r of [0,.015,.16,.32]){
      const x=slab.hx+r,z=slab.hz+r;
      for(const [a,b] of [
        [p(x,z,0),p(x,z,4)],[p(0,0,4),p(0,0,0)],[p(0,0),p(0,0)],
        [p(x-1e-8,z-1e-8),p(1,4)],[p(x+1e-8,z+1e-8),p(4,0)],
        [p(x+24,z-24),p(x-24,z+24)],[p(0,-78),p(0,7)],
        [p(0,8),p(0,-4)],[p(0,0),p(0,1e-11)],
        [p(0,-5,.6-r),p(0,.2,.6-r)],[p(0,-5,2.54+r),p(0,.2,2.54+r)],
      ])assert.equal(world.ray(a,b,r),Math.min(1,impact(a,b,slab,r),impact(a,b,back,r)));
    }
  }
});

test('sliding is rotation independent and a high delta cannot cross a thin wall',()=>{
  for(const rot of [0,Math.PI/3,Math.PI/2,3.45]){
    const o={x:20,z:25,rot,hx:.055,hz:4};
    const world=new VillagePhysics(terrain,[],[o]);
    const a=buildingPoint(o,-2,-1),b=buildingPoint(o,4,2);
    const q=to(world,a,b),local=localPoint(o,q.x,q.z);
    assert.ok(Math.abs(local.x+o.hx+BODY_RADIUS)<.0001);
    assert.ok(Math.abs(local.z-2)<.0001);
    assert.equal(contact(q.x,q.z,o,BODY_RADIUS),null);
  }
});
