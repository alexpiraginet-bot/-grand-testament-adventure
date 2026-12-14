import {test} from 'node:test';
import assert from 'node:assert/strict';
import {world} from '../tools/region-fixture.ts';
import {BOATS,SKIFF,boatPose} from '../src/harbor-fleet.ts';
import {FREE_BOATS,PILOT_BOATS} from '../src/free-boat-water.ts';
import {PIER_BOATS,type PierBoat} from '../src/first-pier-channel.ts';
import {lakeSampler} from '../src/lake-surface.ts';
import {exploration} from '../src/traversal-scene.ts';

const {city,physics,bodyBlocked,terrain}=world();
const {harbor}=city,{ride}=harbor,m=ride.mooring!;
const wave=lakeSampler(terrain,false);
let allowed=true,clock=0,dt=1/30;
const deck=(x:number,z:number)=>ride.deckHeight(x,z)??harbor.deckHeight(x,z);
const ex=exploration({physics,harbor,deck,wave,crowd:()=>null,other:bodyBlocked,boat:()=>undefined,
  say:()=>{},mayBoard:()=>allowed});
const player={pos:{x:0,z:0},heading:0};
const cam={yaw:0,pitch:.2,idle:4};
function step(y=0,jump=false){
  clock+=dt;
  ex.prepare(player,clock,cam.yaw,dt,true);
  if(ride.active){
    ride.tick(player,cam,{move:{x:0,y},run:true},true,dt,clock);
    if(ride.crossing)ex.carry(player.pos,ride.floor(player.pos.x,player.pos.z)!);
    else ex.aboard(player,dt,jump&&ride.canHop);
  }else ex.manual(player,dt,{x:0,z:0,run:false,jump});
  ride.update(clock,player.pos,1);
}
function until(done:()=>boolean,limit:number,y=0){
  const end=clock+limit;
  while(!done()&&clock<end)step(y);
  assert.ok(done(),JSON.stringify({helm:ride.helm,player,fleet:ride.snapshot().fleet,edge:ex.motion.edgeBoat}));
}
function swimTo(id:number,side:number){
  const p=ride.moved(id)??boatPose(BOATS[id],clock,id,wave);
  const angle=p.yaw,s=Math.sin(angle),c=Math.cos(angle);
  const far=side*(1.08*BOATS[id].scale+1.01),u=id===SKIFF?.43:-.43;
  player.pos.x=p.x+c*u+s*far;player.pos.z=p.z-s*u+c*far;
  player.heading=Math.atan2(-s*side,c*side);
  const y=terrain.heightAt(player.pos.x,player.pos.z);
  ex.carry(player.pos,y);ex.motion.reset(player.pos,y);
  step();
}
function climb(id:number,side=1){
  swimTo(id,side);
  assert.equal(ex.motion.edgeBoat,id,JSON.stringify(ex.diagnose()));
  step(0,true);until(()=>ride.active,1.6);
  assert.equal(ride.helm,id);
}
function dismount(){
  const side=ride.clearSide(1)?1:-1;
  assert.ok(ride.clearSide(side));assert.ok(ex.dive(player,side));
  assert.ok(!ride.active);
  step();until(()=>!ex.motion.airborne,1.8);
  for(let i=0;i<2/dt;i++)step();
}
function fromPlank(id:PierBoat){
  const a=m.seat(id);
  player.pos.x=a.x;player.pos.z=a.z;ex.carry(player.pos,a.y);
  assert.ok(m.canBoard(id));assert.equal(m.blocker(id),null);
  assert.ok(m.launch(id));assert.equal(ride.helm,id);
  assert.equal(m.state(id),'channel');assert.equal(ride.manual,false);
  assert.equal(ride.canHop,false);assert.equal(ride.canSwim,false);
  assert.equal(ride.dropAnchor(1),false);assert.equal(m.complete(id),false);
}
function launch(id:PierBoat){
  fromPlank(id);until(()=>m.state(id)==='free',16,m.channel!.inputSign);
  assert.equal(ride.manual,true);assert.ok(ride.canHop);assert.ok(ride.canSwim);
  assert.equal(m.channel,null);assert.ok(m.capture()?.ready);
}
function land(id:PierBoat){
  assert.ok(m.dock());assert.equal(m.state(id),'docking');
  assert.equal(ride.canHop,false);
  until(()=>m.state(id)==='landing',18,m.channel!.inputSign);
  assert.equal(ride.helm,id);
  assert.equal(m.complete((id+1)%3 as PierBoat),false);
  assert.ok(ride.crossing);
  for(let j=0;j<.55/dt;j++){
    step();const a=m.seat(id),b=m.pose(id);
    assert.ok(Math.hypot(a.x-player.pos.x,a.z-player.pos.z)<.001);
    assert.ok(Math.abs(b.yaw-boatPose(BOATS[id],clock,id,wave).yaw)<1e-5);
  }
  until(()=>!ride.active,6);
  assert.ok(!ride.active&&ride.moved(id)===undefined);
  assert.ok(m.canBoard(id));assert.equal(ride.berth(id),null);
  assert.equal(m.state(id),'tied');assert.equal(m.complete(id),false);
}

test('a loaded first-pier location is not a swim target while still tied',()=>{
  assert.deepEqual(PILOT_BOATS,[...FREE_BOATS,0,1,2]);
  for(const id of PIER_BOATS){
    assert.equal(m.state(id),'tied');assert.equal(ride.berth(id),null);assert.equal(ride.takeHelm(id),false);
    swimTo(id,id===2?-1:1);assert.notEqual(ex.motion.edgeBoat,id);
    fromPlank(id);
    assert.equal(m.launch(id),false);assert.equal(ride.takeHelm(SKIFF),false);
    assert.ok(m.cancel());assert.equal(m.state(id),'landing');assert.ok(m.complete(id));
  }
  for(const id of [41,42,43,44]){
    assert.equal(m.state(id),'tied');assert.equal(m.swimmable(id),false);assert.equal(ride.takeHelm(id),false);
  }
  for(const id of [5,7,8,9,11,14,15,-1]){
    assert.equal(m.state(id),'protected');assert.equal(ride.takeHelm(id),false);
  }
});

test('a released hull stays available at anchor after a second helm, then returns to its own berth',()=>{
  const before=JSON.stringify(BOATS);
  for(const id of PIER_BOATS){
    dt=1/[17,30,60][id];launch(id);
    assert.ok(m.dock());assert.ok(m.cancel());assert.equal(m.state(id),'free');
    dismount();
    assert.equal(m.state(id),'anchored');assert.ok(m.swimmable(id));assert.ok(ride.berth(id));
    assert.equal(m.canBoard(id),false);
    allowed=false;swimTo(id,1);assert.notEqual(ex.motion.edgeBoat,id);allowed=true;
    const second=FREE_BOATS[id];
    climb(second);
    assert.equal(m.state(id),'anchored');assert.equal(m.swimmable(id),false);assert.equal(ride.berth(id),null);
    assert.equal(ride.takeHelm(id),false);assert.equal(m.capture(),null);
    dismount();
    assert.equal(m.state(id),'anchored');assert.equal(m.swimmable(id),true);
    climb(id);assert.equal(m.state(id),'free');
    assert.ok(m.capture()?.ready);land(id);
  }
  assert.equal(JSON.stringify(BOATS),before);
});

test('the original visitor skiff can still depart and return with a first-pier hull anchored',()=>{
  dt=1/30;launch(0);dismount();assert.equal(m.state(0),'anchored');
  climb(SKIFF);
  until(()=>ride.snapshot().phase==='free',18);
  assert.equal(ride.helm,SKIFF);assert.equal(m.state(0),'anchored');
  assert.match(ride.use('ride:home',player,cam,false,false),/Voltando/);
  until(()=>ride.snapshot().phase==='moored',28);
  ride.secure();
  assert.equal(m.state(0),'anchored');assert.ok(ride.berth(0));
  climb(0);land(0);
});

test('pause recovery restores tied status before departure, and an anchor after leaving the berth',()=>{
  fromPlank(2);ride.secure();assert.equal(m.state(2),'tied');
  launch(2);ride.secure();assert.equal(m.state(2),'anchored');
  assert.ok(m.swimmable(2));climb(2);land(2);
});

test('away from the gate, the same physical free boat remains reachable on the water after a change of helm',()=>{
  dt=1/30;launch(2);
  for(let i=0;i<90;i++)step(1);
  assert.ok(m.capture()!.range>7);assert.equal(m.dock(),false);
  dismount();assert.equal(m.state(2),'anchored');
  const anchored=ride.moved(2)!;
  assert.ok(Math.hypot(anchored.x-m.gate(2).x,anchored.z-m.gate(2).z)>8);
  climb(12);dismount();climb(2);
  assert.ok(m.capture()!.range>8);assert.equal(m.dock(),false);
  until(()=>m.capture()!.range<1.65,23,-1);
  until(()=>m.capture()!.slow,5);
  assert.ok(m.capture()!.ready);land(2);
});
