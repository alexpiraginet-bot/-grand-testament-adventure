import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {GalileeField} from '../src/galilee-field.ts';
import {BOATS,boatPose} from '../src/harbor-fleet.ts';
import {FreeBoatWater,type Helm,type FloatPose} from '../src/free-boat-water.ts';
import {FreeBoatPilot} from '../src/free-boat-pilot.ts';
import {SkiffPilot,GATE} from '../src/harbor-ride-pilot.ts';
import {LakeChart} from '../src/lake-voyage-water.ts';
import {FisherBasketDrift,BASKET_MOORING} from '../src/fisher-basket.ts';
import {harborLayout} from '../src/harbor-pier.ts';
import {pierPlans} from '../src/lake-voyage-ports.ts';
import {FirstPierChannel,firstPierGate,
 firstPierCapture,isPierBoat,PIER_BOATS,type PierBoat} from '../src/first-pier-channel.ts';
import type {Vec2} from '../src/missions.ts';

const read=(file:string)=>readFileSync(new URL('../public/world/'+file,import.meta.url));
const json=(file:string)=>JSON.parse(read(file+'.json').toString());
const core=()=>new Terrain(json('cafarnaum'),decodeHeights(json('cafarnaum-heights')));
const small=core(),world=core();
world.extend(new GalileeField(read('galilee-r17.bin'),world));
const ports=pierPlans(world,(x,z)=>world.heightAt(x,z)<-.55,.475*.93);
const make=(field=world)=>new FreeBoatWater(field,harborLayout(field).solids,field.region?ports:[],
  {x:-386.5,z:551.8,yaw:-.787693});
const drive=(y=0,run=true)=>({move:{x:0,y},run});
const close=(a:number,b:number,tolerance=1e-7)=>assert.ok(Math.abs(a-b)<tolerance,a+' and '+b);
const dist=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
const same=(p:Helm,q:FloatPose)=>{
  close(dist(p,q),0);close(Math.cos(p.heading+q.yaw-Math.PI/2),1);
};
const emptyGate=(id:PierBoat)=>({...firstPierGate(id),yaw:0});
const floating=(p:Helm):FloatPose=>({x:p.x,z:p.z,yaw:Math.PI/2-p.heading});
const controller=(id:PierBoat,field=small,clock=0)=>{
  const water=make(field),pilot=new FreeBoatPilot(id,water,boatPose(BOATS[id],clock,id),clock);
  const blocks=new Map<number,FloatPose>();
  const guard=(from:Helm,to:Helm)=>water.sweep(id,from,to).hit;
  let time=clock;
  const update=()=>water.beginFrame(time,n=>n===id?pilot:blocks.get(n));
  const step=(q:FirstPierChannel,y:number,dt:number,run=true)=>{
    time+=dt;update();
    q.tick(drive(y,run),dt,time,guard);q.sync(pilot,time);water.track(id,pilot);
    assert.equal(water.inspect(id,pilot),null);
    assert.ok(Number.isFinite(pilot.x+pilot.z+pilot.heading+pilot.speed+pilot.turn));
    assert.equal(pilot.windHeel,0);assert.equal(pilot.trim,0);
  };
  update();
  return {water,pilot,guard,step,blocks,update,get t(){return time;}};
};

test('going straight astern from berth one would hit boat two and the channel avoids it',()=>{
  const c=controller(1);
  const p=c.pilot,end={x:p.x+6*Math.sin(-p.heading),z:p.z+6*Math.cos(p.heading),heading:p.heading};
  const h=c.water.sweep(1,p,end);
  assert.equal(h.hit?.id,2);assert.ok(dist(h,p)>1.7&&dist(h,p)<2.2);
  assert.equal(FirstPierChannel.launch(1,0).probe(c.guard,0),null);
});

test('manual launch, full free control, capture and return use the original berth on both maps',()=>{
  const original=JSON.stringify(BOATS);
  for(const field of [small,world])for(const id of PIER_BOATS)for(const hz of [4,17,60]){
    const c=controller(id,field,15.7),p=c.pilot,q=FirstPierChannel.launch(id,c.t),dt=1/hz;
    assert.equal(q.inputSign,id===1?-1:1);assert.equal(q.tackle.attached,true);
    for(let i=0;i<hz*20&&!q.finished;i++)c.step(q,q.inputSign,dt);
    assert.equal(q.stage,'free');assert.ok(p.distance>8);close(dist(p,firstPierGate(id)),0);
    assert.equal(q.tackle.hold,0);
    const before=p.distance;
    p.tick(drive(id===1?-1:1),.25);
    assert.ok(p.distance>before);
    p.stop();
    const home=FirstPierChannel.dock(id,p,c.t)!;
    assert.ok(home&&home.fromLake);
    assert.equal(home.inputSign,-q.inputSign);
    for(let i=0;i<hz*22&&!home.finished;i++)c.step(home,home.inputSign,dt);
    assert.equal(home.stage,'tied');same(p,boatPose(BOATS[id],c.t,id));
    assert.ok(home.tackle.attached&&home.tackle.hold===1);
    assert.equal(p.speed,0);assert.equal(p.turn,0);
  }
  assert.equal(JSON.stringify(BOATS),original);
});

test('capture accepts the opposite heading without snapping and refuses a fast or distant hull',()=>{
  for(const id of PIER_BOATS){
    const c=controller(id),gate=firstPierGate(id),p=c.pilot;
    Object.assign(p,gate);p.heading+=Math.PI;p.x+=.76;p.z+=.4;p.speed=1;
    assert.equal(firstPierCapture(id,p).ready,false);
    assert.equal(FirstPierChannel.dock(id,p,c.t),null);
    assert.equal(FirstPierChannel.dock(id,{...p,speed:0,x:gate.x+3},c.t),null);
    assert.equal(FirstPierChannel.dock(id,{...p,speed:0,heading:NaN},c.t),null);
    p.stop();
    const q=FirstPierChannel.dock(id,p,c.t)!;
    same(q.pose,p);
    for(let i=0;i<31*25&&!q.finished;i++){
      const old={...p};
      c.step(q,q.inputSign,1/31);
      assert.ok(dist(old,p)<.1);
      assert.ok(Math.cos(old.heading-p.heading)>.9994);
    }
    assert.equal(q.stage,'tied');same(p,boatPose(BOATS[id],c.t,id));
  }
});

test('a moved boat across the route keeps both ropes tied and allows resuming when clear',()=>{
  for(const id of PIER_BOATS){
    const c=controller(id),q=FirstPierChannel.launch(id,c.t);
    const b=emptyGate(id);
    c.blocks.set(12,b);c.update();
    assert.equal(c.water.inspect(12,{...b,heading:Math.PI/2}),null);
    assert.equal(q.probe(c.guard,c.t)?.id,12);
    for(let i=0;i<12;i++)c.step(q,q.inputSign,.1);
    assert.equal(q.stage,'blocked');assert.equal(q.hit?.id,12);assert.ok(q.tackle.attached);
    same(q.pose,boatPose(BOATS[id],c.t,id));
    c.blocks.clear();
    for(let i=0;i<190&&!q.finished;i++)c.step(q,q.inputSign,.1);
    assert.equal(q.stage,'free');assert.equal(q.hit,null);
  }
});

test('a new obstruction in transit brakes, allows reversing, and never displaces the obstructing boat',()=>{
  for(const id of PIER_BOATS){
    const c=controller(id),q=FirstPierChannel.launch(id,0),b=emptyGate(id);
    for(let i=0;i<20;i++)c.step(q,q.inputSign,.05);
    assert.ok(q.fraction>0&&q.fraction<.3);
    c.blocks.set(12,b);
    for(let i=0;i<420&&!q.hit;i++)c.step(q,q.inputSign,.05);
    assert.equal(q.stage,'blocked');assert.equal(q.hit?.id,12);
    assert.equal(q.speed,0);
    const pos={...q.pose};
    q.tick(drive(1),0,c.t,c.guard);q.tick(drive(1),NaN,c.t,c.guard);q.tick(drive(1),-1,c.t,c.guard);
    assert.deepEqual(q.pose,pos);
    for(let i=0;i<500&&!q.finished;i++)c.step(q,-q.inputSign,.05,false);
    assert.equal(q.stage,'tied');same(q.pose,boatPose(BOATS[id],c.t,id));
    assert.deepEqual(b,emptyGate(id));
  }
});

test('releasing the axis stops mid-channel until the player deliberately resumes',()=>{
  for(const id of PIER_BOATS){
    const c=controller(id),q=FirstPierChannel.launch(id,c.t);
    for(let i=0;i<75;i++)c.step(q,q.inputSign,1/30);
    for(let i=0;i<15;i++)c.step(q,0,1/30);
    const pos={...q.pose};assert.equal(q.stage,'stopped');
    for(let i=0;i<120;i++)c.step(q,0,1/30);
    close(dist(pos,q.pose),0);close(q.speed,0);
    for(let i=0;i<600&&!q.finished;i++)c.step(q,q.inputSign,1/30,false);
    assert.equal(q.stage,'free');
  }
});

test('relocated first-pier hulls protect the visitor skiff route, the lost basket and each original berth',()=>{
  assert.deepEqual(BOATS.map((_,i)=>i).filter(isPierBoat),[0,1,2]);
  for(const id of PIER_BOATS){
    const water=make(),home=new SkiffPilot(),boats=new Map<number,FreeBoatPilot>();
    const parked=new FreeBoatPilot(id,water,{x:GATE.x,z:365,yaw:0});
    parked.anchored=true;
    const chart=home.chart=new LakeChart(world,GATE,.475*.93,(x,z)=>world.heightAt(x,z)<-.55);
    home.bindFleet(water,boats);
    const update=()=>water.beginFrame(home.time,i=>i===4?floating(home):boats.get(i));
    const source=BOATS[id];
    assert.ok(chart.margin(source.x,source.z).margin<0);
    boats.set(id,parked);update();
    assert.equal(water.inspect(id,parked),null);
    const tick=()=>{
      update();parked.drift(.1);home.tick(drive(),.1);update();
      assert.equal(water.inspect(id,parked),null);
    };
    assert.ok(home.climbAboard());
    for(let i=0;i<240&&home.phase!=='free';i++)tick();
    assert.equal(home.phase,'free');assert.ok(parked.distance>4.5);
    assert.ok(home.returnNow());
    for(let i=0;i<300&&String(home.phase)!=='moored';i++)tick();
    assert.equal(String(home.phase),'moored');
    const basket=new FisherBasketDrift(),rest={...BASKET_MOORING,yaw:0};
    for(let i=0;i<120;i++){
      const p=basket.step(i/30,i?1/30:0,k=>k===id?rest:null);
      assert.ok(dist(rest,p)>1.5);
    }
    boats.delete(id);update();assert.ok(chart.margin(source.x,source.z).margin<0);
  }
});
