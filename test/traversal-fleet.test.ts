import assert from 'node:assert/strict';
import {test} from 'node:test';
import {world} from '../tools/region-fixture.ts';
import {boatPose,BOATS,SKIFF} from '../src/harbor-fleet.ts';
import {exploration} from '../src/traversal-scene.ts';
import {describeVessel,hullInset} from '../src/traversal-shore.ts';
import {FREE_BOATS} from '../src/free-boat-water.ts';
import {lakeSampler} from '../src/lake-surface.ts';

const {physics,terrain,city,bodyBlocked}=world();
const {harbor}=city,{ride}=harbor;
const wave=lakeSampler(terrain,false);
const deck=(x:number,z:number)=>ride.deckHeight(x,z)??harbor.deckHeight(x,z);
let mayBoard=true;
const ex=exploration({physics,harbor,deck,wave,crowd:()=>null,other:bodyBlocked,boat:()=>undefined,
  say:()=>{},mayBoard:()=>mayBoard});
const {motion:m}=ex;
const player={pos:{x:0,z:0},heading:0};
const cam={yaw:0,pitch:.2,idle:4};
let time=0,dt=1/30;
const step=(jump=false,x=0,z=0)=>{
  time+=dt;
  ex.prepare(player,time,cam.yaw,dt,true);
  if(ride.active){
    ride.tick(player,cam,{move:{x,y:z},run:true},true,dt,time);
    if(ride.crossing)ex.carry(player.pos,ride.floor(player.pos.x,player.pos.z)!);
    else ex.aboard(player,dt,jump);
  }else ex.manual(player,dt,{x,z,run:true,jump});
  ride.update(time,player.pos,1);
};
const until=(ready:()=>boolean,seconds:number,action=step)=>{
  const end=time+seconds;
  while(!ready()&&time<end)action();
  assert.ok(ready(),JSON.stringify({time,player,m:ex.diagnose(),helm:ride.helm,fleet:ride.snapshot().fleet}));
};
function sideOf(id:number,side:number){
  const boat=BOATS[id],f=ride.moved(id)??boatPose(boat,time,id,wave);
  const c=Math.cos(f.yaw),s=Math.sin(f.yaw);
  const d=side*(1.08*boat.scale+1.01);
  const u=id===SKIFF?.43:-.43;
  player.pos={x:f.x+c*u+s*d,z:f.z-s*u+c*d};player.heading=Math.atan2(-s*side,c*side);
  ex.carry(player.pos,terrain.heightAt(player.pos.x,player.pos.z));
  m.reset(player.pos,terrain.heightAt(player.pos.x,player.pos.z));
  step();
}
function transit(id:number,side:number){
  const {pos}=player;
  sideOf(id,side);const p=player.pos;
  assert.equal(m.edgeBoat,id,'hold '+id+' '+JSON.stringify(ex.diagnose()));
  assert.equal(m.button,'climb');
  const launch={...p};
  step(true);
  assert.ok(m.climbing);
  until(()=>ride.active,1.4);
  assert.equal(ride.helm,id);assert.ok(Math.hypot(launch.x-p.x,launch.z-p.z)<3.1);
  assert.ok(Math.hypot(ride.seat.x-p.x,ride.seat.z-p.z)<.09);
  const start={...p},jumpCount=m.diagnostics().jumps;
  for(let i=0;i<2/dt;i++)step(i===Math.floor(.85/dt),0,1);
  assert.ok(Math.hypot(start.x-p.x,start.z-p.z)>1.47);
  assert.equal(m.diagnostics().jumps,jumpCount+1);
  assert.ok(m.standing&&Math.abs(m.y-ride.seat.y)<.01);
  const exit=ride.clearSide(side)?side:-side;
  assert.ok(ride.clearSide(exit),'release '+id);
  const f=ride.helmPose;
  assert.ok(ex.dive(player,exit));
  assert.equal(ride.released,id);
  assert.equal(ride.active,false);
  step();
  assert.ok(m.airborne&&m.y>f.y);
  until(()=>!m.airborne,2);
  const q=ride.moved(id)!;
  assert.ok(hullInset({...q,scale:BOATS[id].scale},p.x,p.z)<0);
  for(let i=0;i<1/dt;i++)step(false,Math.sin(player.heading),-Math.cos(player.heading));
  const moveBack=()=>{
    if(ex.path.active){step();return;}
    const anchor=ride.anchorPoint;
    const dx=anchor.x-p.x,dz=anchor.z-p.z,d=Math.hypot(dx,dz);
    step(false,dx/d,dz/d);
  };
  ex.path.toggle();
  until(()=>m.edgeBoat===id,12,moveBack);
  step(true);until(()=>ride.active,1.5);
  assert.equal(ride.helm,id);assert.equal(ride.snapshot().fleet?.helm,id);
  ride.secure();assert.ok(!ride.active);
  assert.notDeepEqual(pos,player.pos);
}

test('all eight unoccupied craft can be boarded, steered, jumped from and boarded again',()=>{
  for(const id of FREE_BOATS){
    dt=1/[14,30,60][id%3];
    transit(id,id%2===0?1:-1);
  }
  assert.equal(ride.snapshot().fleet?.locations.length,8);
});

test('the regular skiff can be boarded from the water at the home pier without a gangway cut',()=>{
  ride.secure();
  sideOf(SKIFF,1);
  assert.equal(m.edgeBoat,SKIFF);
  step(true);until(()=>ride.active,2);
  assert.equal(ride.snapshot().phase,'launch');
  until(()=>ride.snapshot().phase==='free',22);
  assert.equal(ride.helm,SKIFF);ride.secure();
});

test('crew, working moorings and story are distinct from usable boats; story actors cannot take over a visit',()=>{
  for(const id of [0,1,2,5,7,8,9,11,14,15]){
    sideOf(id,1);
    assert.notEqual(m.edgeBoat,id);
    assert.ok(describeVessel(id,0,true).label.includes(id<3?'amarrado':'bordo'));
  }
  assert.match(describeVessel(-1,0,true).label,/Zebedeu/);
  assert.match(describeVessel(41,0,true).label,/carga/);
  mayBoard=false;
  sideOf(3,1);assert.equal(m.edgeBoat,null);assert.equal(ride.active,false);
});
