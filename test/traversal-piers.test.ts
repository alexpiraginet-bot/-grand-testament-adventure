import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {world} from '../tools/region-fixture.ts';
import {BOAT_SPOT} from '../src/harbor-ride.ts';
import {PIER_SITES} from '../src/harbor-pier.ts';
import {candidates} from '../src/interactions.ts';
import {lakeSampler} from '../src/lake-surface.ts';
import {pierPoint,PORT_SITES} from '../src/lake-voyage-ports.ts';
import type {Vec2} from '../src/missions.ts';
import {StreetCrowd} from '../src/residents.ts';
import {exploration} from '../src/traversal-scene.ts';

const {physics,terrain,city,bodyBlocked}=world();
const {harbor,market,work}=city,{ride}=harbor;
const models=JSON.parse(readFileSync(new URL('../src/data/resident-assets.json',import.meta.url),'utf8'));
const deck=(x:number,z:number)=>ride.deckHeight(x,z)??harbor.deckHeight(x,z);
const gap=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
physics.addMarketCovers(market);
for(const table of work)physics.addBody(table.box);
let crowd:StreetCrowd|null=null;
const path=exploration({physics,harbor,deck,wave:lakeSampler(terrain,false),crowd:()=>crowd,
  boat:()=>undefined,other:bodyBlocked,say:()=>{}});

/** Simulate full forward input and turn at each waypoint. No direct
 * position changes between departure and the actual boarding prompt. */
function approach(start:Vec2,points:Vec2[],hz:number,run:boolean){
  const player={pos:{...start},heading:0};
  const p=player.pos,dt=1/hz;
  path.carry(p,deck(p.x,p.z)??physics.heightAt(p.x,p.z));
  crowd?.update(p,0);
  let time=0;
  function tick(x:number,z:number){
    time+=dt;
    path.prepare(player,time,Math.atan2(x,-z),dt,true);
    path.manual(player,dt,{x,z,jump:false,run});
    crowd?.update(p,dt);
    assert.equal(path.motion.mode,'ground');
  }
  for(const target of points){
    const deadline=time+gap(p,target)/(run?5.2:2.5)+3;
    const tolerance=target===points.at(-1)&&!run ? .13 : .52;
    while(gap(p,target)>tolerance){
      assert.ok(time<deadline,`Stalled at ${p.x}, ${p.z} on the way to ${target.x}, ${target.z} (${hz} Hz)`);
      const d=gap(p,target);
      tick((target.x-p.x)/d,(target.z-p.z)/d);
    }
  }
  for(let j=0;j<.3*hz;j++)tick(0,0);
  assert.ok(gap(p,points.at(-1)!)<.30);
  assert.equal(path.motion.y,deck(p.x,p.z));
  return player;
}

function embark(hero:ReturnType<typeof approach>,hz:number,reboard:boolean){
  const available=candidates(ride.targets(hero.pos),{...hero,height:path.motion.y},{
    clearLine:(a,b)=>physics.clearLine(a,b),deepWater:p=>(deck(p.x,p.z)??terrain.heightAt(p.x,p.z))<-.52,
  });
  const id=reboard?'ride:reboard':'ride:board';
  assert.equal(available[0]?.id,id);
  const cam={yaw:hero.heading,pitch:.16,idle:0};
  ride.use(id,hero,cam,false,false);
  assert.ok(ride.crossing);
  for(let i=1;i<=4*hz&&ride.crossing;i++){
    ride.tick(hero,cam,{move:{x:0,y:0},run:false},true,1/hz,i/hz);
  }
  assert.equal(ride.snapshot().phase,reboard?'depart':'launch');
  assert.ok(gap(hero.pos,ride.seat)<.01);
  if(!reboard)roundTrip(hero,hz);
  ride.secure();
}

function roundTrip(hero:ReturnType<typeof approach>,hz:number){
  const dt=1/hz,m=path.motion,cam={yaw:hero.heading,pitch:.17,idle:2};
  let t=4;
  const helm=(forward=0,jump=false)=>{
    t+=dt;
    path.prepare(hero,t,cam.yaw,dt,false);
    ride.tick(hero,cam,{move:{x:0,y:forward},run:false},true,dt,t);
    if(ride.active&&!ride.crossing)path.aboard(hero,dt,jump);
    else path.carry(hero.pos,ride.floor(hero.pos.x,hero.pos.z)??deck(hero.pos.x,hero.pos.z)!);
    ride.update(t,hero.pos,1);
  };
  const swim=(x=0,z=0,jump=false)=>{
    t+=dt;
    path.prepare(hero,t,cam.yaw,dt,true);
    path.manual(hero,dt,{x,z,run:true,jump});
    ride.update(t,hero.pos,1);
  };
  const until=(seconds:number,condition:()=>boolean,act:()=>void)=>{
    const end=t+seconds;
    while(t<end&&!condition())act();
    assert.ok(condition(),JSON.stringify({t,hz,ship:ride.snapshot().phase,hero,walk:path.diagnose()}));
  };
  until(22,()=>ride.snapshot().phase==='free',helm);
  for(let i=0;i<hz*3;i++)helm(1);
  assert.ok(ride.snapshot().speed>2);
  const first=m.diagnostics();
  helm(1,true);assert.ok(m.airborne);
  until(1.4,()=>m.standing,()=>helm(1));
  assert.equal(m.diagnostics().landings,first.landings+1);
  assert.ok(Math.abs(m.y-ride.seat.y)<.003);
  const p={...hero.pos},side=hz===30?-1:1;
  assert.ok(ride.clearSide(side));
  assert.ok(path.dive(hero,side));assert.ok(ride.anchored&&!ride.active);
  swim();
  assert.ok(m.airborne&&m.vy>0);assert.ok(m.vz>2);
  until(2,()=>m.swimming,swim);
  assert.ok(gap(p,ride.seat)>.45&&gap(p,ride.seat)<1.8);
  assert.equal(m.diagnostics().jumps,first.jumps+2);
  assert.equal(m.diagnostics().entries,first.entries+1);
  assert.ok(m.y<-.9&&m.y> -1.5);
  for(let i=0;i<3*hz;i++)swim(-side,0,i===hz);
  assert.ok(path.path.available&&path.path.toggle());
  assert.ok(m.diagnostics().kicks>first.kicks);
  until(11,()=>m.button==='climb',swim);
  assert.equal(path.path.active,false);
  swim(0,0,true);assert.ok(m.climbing);
  until(2,()=>ride.active,swim);
  assert.equal(m.diagnostics().climbs,first.climbs+1);
  assert.equal(ride.snapshot().phase,'free');assert.ok(!ride.anchored);
  assert.ok(gap(hero.pos,ride.seat)<.025);
  assert.ok(ride.targets(hero.pos).some(a=>a.id==='ride:home'));
  ride.use('ride:home',hero,cam,false,false);
  until(48,()=>ride.snapshot().phase==='moored',helm);
  ride.use('ride:land',hero,cam,false,false);
  until(5,()=>!ride.active,helm);
  assert.equal(ride.snapshot().phase,'tied');
  assert.ok(gap(hero.pos,BOAT_SPOT)<.03);
  assert.ok(m.standing&&!m.wet);
}

test('first stall, eastern streets, pier, moving deck, swim, reboard and home at 14, 30 and 60 Hz',()=>{
  const stall=market[0],angle=-stall.rot;
  const start={x:stall.approach.x-2.9*Math.sin(angle),z:stall.approach.z+2.9*Math.cos(angle)};
  const streets=[[-6.5,50],[-5.35,51.25],[-2,51.25],[22,74],[22.75,140],[21.25,151],[24.5,169],
    [20.75,201],[17,208],[16,222],[21.75,253],[25.8,280],[26,288],[22,298],[24.48,329]];
  const route=[...streets.map(([x,z])=>({x,z})),BOAT_SPOT];
  for(const hz of [14,30,60]){
    crowd=new StreetCrowd(city,models,false,true);
    crowd.setDensity('max');
    const hero=approach(start,route,hz,true);
    embark(hero,hz,false);
  }
  crowd=null;
});

test('both other home piers and every regional pier can be entered on foot without falling or wading',()=>{
  for(const i of [0,2]){
    const p=PIER_SITES[i];
    approach({x:p.x,z:p.z-4},[{x:p.x,z:p.z+p.length-1.3}],30,false);
  }
  assert.equal(ride.piers.length,PORT_SITES.length);
  for(const port of ride.piers){
    for(const hz of [14,30,60]){
      ride.secure(port.site.id);
      const hero=approach(pierPoint(port,-4),[port.gate],hz,false);
      embark(hero,hz,true);
    }
  }
});

test('swim toward a pile or a raised gangway, then pull up in the adjacent clear span',()=>{
  ride.secure();
  const m=path.motion;
  function haul(start:Vec2,normal:Vec2,hz:number,stop:(p:Vec2)=>boolean){
    const hero={pos:{...start},heading:Math.atan2(normal.x,-normal.z)};
    const p=hero.pos,dt=1/hz;
    m.reset(p,physics.heightAt(p.x,p.z));
    let time=11;
    const tick=(x=0,z=0,jump=false)=>{
      path.prepare(hero,time+=dt,hero.heading,dt,true);
      path.manual(hero,dt,{x,z,jump,run:false});
    };
    for(let i=0;i<2.4*hz&&!stop(p);i++)tick(normal.x,normal.z);
    assert.ok(m.swimming&&m.pose.pier);
    const hold=path.shore.ledge(p,m.y,hero.heading);
    assert.ok(hold&&hold.alignment&&hold.alignment>.16);
    tick(0,0,true);
    assert.equal(m.pose.climb,0);
    const route=[{...p}];
    for(let i=0;i<2*hz&&m.climbing;i++){
      tick();route.push({...p});
    }
    assert.ok(m.standing&&!m.wet&&gap(p,hold.point)<.002);
    assert.equal(m.y,deck(p.x,p.z));
    for(let i=0;i<.22*hz;i++)tick(normal.x,normal.z);
    assert.ok(m.standing&&gap(hold.point,p)>.29);
    return {route,hold};
  }
  for(const hz of [14,30,60]){
    const row=harbor.piers[0].knots[0],post=row.at(-1)!,prior=row.at(-2)!;
    const [x,line,z]=post;
    const {route,hold}=haul({x:x-2.61,z},{x:1,z:0},hz,p=>p.x>=x-.54);
    assert.ok(hold.edge.z<z-.65&&hold.edge.z>prior[2]+.65);
    const k=(hold.edge.z-prior[2])/(z-prior[2]);
    assert.ok(Math.abs(hold.top-(prior[1]*(1-k)+line*k-.54*k*(1-k)+.022))<.001);
    for(const p of route)assert.ok(Math.hypot(p.x-x+.095,p.z-z)>.43);
    for(const port of ride.piers){
      const {gate,right:r}=port;
      const {hold,route}=haul({x:gate.x+r.x*3.46,z:gate.z+r.z*3.46},{x:-r.x,z:-r.z},hz,
        p=>(p.x-gate.x)*r.x+(p.z-gate.z)*r.z<1.40);
      assert.ok(gap(hold.edge,gate)>1.34);
      assert.equal(hold.top,hold.floor);
      for(const p of route)assert.ok(gap(p,gate)>.98);
    }
  }
});
