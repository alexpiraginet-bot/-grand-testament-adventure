import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {GalileeField} from '../src/galilee-field.ts';
import {BOATS,SKIFF,boatPose} from '../src/harbor-fleet.ts';
import {FreeBoatWater,PILOT_BOATS,type Helm,type FloatPose} from '../src/free-boat-water.ts';
import {FreeBoatPilot} from '../src/free-boat-pilot.ts';
import {freeBoatPlay} from '../src/free-boat-play.ts';
import {SkiffPilot,GATE} from '../src/harbor-ride-pilot.ts';
import {LakeChart} from '../src/lake-voyage-water.ts';
import {pierPoint,mooring,PORT_SITES,type Port} from '../src/lake-voyage-ports.ts';
import {regionalBoatId,regionalBoatPlan,regionalGate,REGIONAL_BOATS,isRegionalBoat} from '../src/regional-boat.ts';
import {RegionalChannel,regionalCapture} from '../src/first-pier-channel.ts';
import {harborLayout} from '../src/harbor-pier.ts';
import {lakeElevation} from '../src/lake-surface.ts';
import type {Vec2} from '../src/missions.ts';

const read=(file:string)=>readFileSync(new URL('../public/world/'+file,import.meta.url));
const json=(file:string)=>JSON.parse(read(file+'.json').toString());
const core=()=>new Terrain(json('cafarnaum'),decodeHeights(json('cafarnaum-heights')));
const terrain=core();
terrain.extend(new GalileeField(read('galilee-r17.bin'),terrain));
const chart=(omit=-1)=>new LakeChart(terrain,GATE,.475*.93,(x,z)=>
  terrain.heightAt(x,z)<-.55||x===PORT_SITES[omit]?.x&&z===PORT_SITES[omit]?.z);
const ports=chart().ports;
const solids=harborLayout(terrain).solids;
const local=(p:Port,u:number,v:number)=>pierPoint(p,p.length+u,v);
const helm=(p:Port,u:number,v:number,a=0)=>({...local(p,u,v),yaw:Math.PI/2-p.heading+a});
const float=(p:Helm)=>({x:p.x,z:p.z,yaw:Math.PI/2-p.heading});
const input=(y=0,x=0,run=true)=>({move:{x,y},run});
const distance=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
const close=(a:number,b=0,eps=1e-6)=>assert.ok(Math.abs(a-b)<eps,a+' / '+b);
const make=(p=ports)=>new FreeBoatWater(terrain,solids,p);
const frozen=JSON.stringify(BOATS);

test('a filtered port cannot renumber the next hull or enable loans in a local map',()=>{
  const village=new SkiffPilot(),local=freeBoatPlay(core(),[],lakeElevation,village);
  assert.equal(ports.length,4);assert.deepEqual(ports.map(regionalBoatId),REGIONAL_BOATS);
  for(const id of REGIONAL_BOATS){
    assert.equal(local.mooring.state(id),'protected');assert.equal(local.mooring.canBoard(id),false);
    assert.equal(local.mooring.launch(id),false);assert.equal(local.take(id),false);
  }
  for(const [i,id] of REGIONAL_BOATS.entries()){
    const home=new SkiffPilot();home.chart=chart(i);
    const group=freeBoatPlay(terrain,solids,lakeElevation,home),w=make(home.chart.ports),m=group.mooring;
    const ids=REGIONAL_BOATS.filter(n=>n!==id);
    assert.deepEqual(w.ids,[...PILOT_BOATS,...ids]);assert.equal(m.port(id),undefined);
    assert.equal(m.state(id),'protected');assert.equal(m.launch(id),false);
    for(const n of ids){
      const p=m.port(n)!;assert.equal(w.port(n),p);assert.equal(regionalBoatId(p),n);
      assert.equal(m.state(n),'tied');assert.ok(m.canBoard(n));assert.equal(m.swimmable(n),false);
      assert.equal(group.take(n),false);assert.equal(w.plan(n).sail,'reefed');assert.equal(w.plan(n).scale,.79);
      assert.equal(m.blocker(n),null);
    }
  }
  assert.equal(isRegionalBoat(41.1),false);assert.equal(isRegionalBoat(45),false);
  assert.equal(JSON.stringify(BOATS),frozen);
});

test('both directions of every regional channel clear the occupied skiff berth and the real lakebed',()=>{
  for(const p of ports)for(const hz of [12,30,60]){
    const id=regionalBoatId(p),w=make(),plan=w.plan(id);
    let t=23.57+hz;
    const pilot=new FreeBoatPilot(id,w,boatPose(plan,t,id),t);
    const guard=(a:Helm,b:Helm)=>w.sweep(id,a,b).hit;
    const update=()=>w.beginFrame(t,n=>n===SKIFF?helm(p,0,2.35):n===id?pilot:null);
    const dt=1/hz;
    update();
    const start=RegionalChannel.launch(p,t);assert.equal(start.probe(guard,t),null);
    assert.equal(start.id,id);assert.equal(start.port,p);assert.equal(start.tackle.poleSide,1);
    assert.ok(start.brace);assert.equal(start.push,0);assert.equal(start.stowed,0);
    assert.ok(distance(start.pose,plan)<1e-6);assert.equal(w.inspect(id,pilot),null);
    function drive(q:RegionalChannel){
      for(let n=0;n<hz*24&&!q.finished;n++){
        t+=dt;update();
        q.tick(input(q.inputSign,0,hz!==30),dt,t,guard);
        q.sync(pilot,t);w.track(id,pilot);
        assert.equal(w.inspect(id,pilot),null);assert.equal(q.hit,null);assert.equal(q.tackle.oars,0);
        assert.ok(Math.abs(q.speed)<2.25&&Math.abs(q.turn)<.58);
        assert.ok(Math.abs(q.sway)<.8);
        if(q.push>0&&q.push<1)close(distance(pilot,plan),q.push*.95);
      }
    }
    drive(start);
    assert.equal(start.stage,'free');assert.equal(start.stowed,1);
    close(distance(pilot,regionalGate(p)));close(pilot.heading,p.heading);
    close(pilot.distance,13.267,.004);assert.ok(regionalCapture(p,pilot).ready);
    assert.equal(RegionalChannel.dock(p,{...pilot,speed:.62},t),null);
    assert.equal(RegionalChannel.dock(p,{...pilot,x:pilot.x+3},t),null);
    assert.equal(RegionalChannel.dock(p,{...pilot,heading:NaN},t),null);
    const dock=RegionalChannel.dock(p,pilot,t)!;drive(dock);assert.equal(dock.stage,'tied');
    close(distance(pilot,plan));close(pilot.yaw,boatPose(plan,t,id).yaw);
  }
});

test('an obstruction prevents leaving and a moving obstacle can interrupt a passage without a jump',()=>{
  for(const p of ports){
    const id=regionalBoatId(p),w=make(),q=RegionalChannel.launch(p,0),gate=regionalGate(p);
    const guard=(a:Helm,b:Helm)=>w.sweep(id,a,b).hit;
    let t=0,obstacle:FloatPose|null=float(gate);
    function step(y:number){
      t+=.05;w.beginFrame(t,n=>n===id?float(q.pose):n===12?obstacle:null);
      const before=q.pose;
      q.tick(input(y),.05,t,guard);
      assert.ok(distance(before,q.pose)<.12);
      assert.equal(w.inspect(id,q.pose),null);
    }
    step(1);assert.equal(q.hit?.id,12);assert.ok(q.atStart);
    assert.equal(q.stage,'blocked');close(distance(mooring(p),q.pose));
    obstacle=null;
    for(let n=0;n<55;n++)step(1);
    assert.ok(q.fraction>.12);assert.equal(q.cancel(),false);
    obstacle=float(gate);
    for(let n=0;n<260&&!q.hit;n++)step(1);
    assert.equal(q.stage,'blocked');assert.equal(q.hit?.id,12);
    const stop=q.pose;for(let n=0;n<12;n++)step(0);close(distance(stop,q.pose));
    for(let n=0;n<300&&!q.finished;n++)step(-1);
    assert.equal(q.stage,'tied');close(distance(mooring(p),q.pose));
  }
});

test('regional loan and swim recovery keep the travel skiff ashore until its pilot takes the helm',()=>{
  for(const p of ports){
    const id=regionalBoatId(p),home=new SkiffPilot();home.chart=chart();
    assert.ok(home.restorePort(p.site.id));
    const group=freeBoatPlay(terrain,solids,lakeElevation,home),m=group.mooring;
    const body={pos:{x:0,z:0},heading:0},cam={yaw:0,idle:1};
    const dt=.05;let t=83.59;
    function step(y=0){
      t+=dt;group.prepare(t,dt,undefined,boatPose({...BOATS[SKIFF],...p.berth,rot:Math.PI/2-p.heading},t,SKIFF));
      group.tick(body,cam,input(y),false,dt,t);
      assert.equal(home.phase,'ashore');close(distance(home,p.berth));
    }
    step();
    assert.equal(m.state(id),'tied');assert.equal(m.blocker(id),null);
    assert.ok(m.launch(id));assert.ok(m.channel?.atStart);assert.ok(m.cancel());assert.ok(m.complete(id));
    assert.ok(m.launch(id));assert.equal(group.release(1),false);
    for(let n=0;n<280&&m.channel;n++)step(1);
    assert.equal(m.channel,null);assert.equal(m.state(id),'free');
    assert.ok(m.capture()?.ready);assert.ok(m.dock());assert.ok(m.cancel());
    assert.ok(group.release(-1)||group.release(1));assert.equal(m.state(id),'anchored');
    const at=group.read(id)!;assert.ok(m.swimmable(id));assert.equal(m.canBoard(id),false);
    assert.ok(group.markers().some(q=>distance(q,at)<.02));
    assert.ok(group.take(12));assert.equal(m.swimmable(id),false);group.secure();
    assert.ok(group.take(id));assert.ok(m.capture()?.ready);assert.ok(m.dock());
    for(let n=0;n<280&&m.state(id)!=='landing';n++)step(-1);
    assert.equal(m.state(id),'landing');assert.equal(m.swimmable(id),false);
    assert.ok(m.complete(id));assert.equal(m.state(id),'tied');assert.equal(group.read(id),undefined);
    assert.ok(home.climbAboard());assert.equal(m.canBoard(id),false);
  }
  assert.equal(JSON.stringify(BOATS),frozen);
});

function approach(port:Port,u:number,v:number){
  const w=make(),pilot=new SkiffPilot(),boats=new Map<number,FreeBoatPilot>();
  pilot.chart=chart();
  const dest=pilot.chart.ports.find(q=>q.site.id===port.site.id)!;
  pilot.bindFleet(w,boats);
  Object.assign(pilot,local(port,u,v),{phase:'free',heading:port.heading+Math.PI});
  const update=()=>w.beginFrame(pilot.time,n=>n===SKIFF?float(pilot):boats.get(n));
  function park(id:FreeBoatPilot['id'],spot:FloatPose){
    const p=new FreeBoatPilot(id,w,spot);
    p.anchored=true;boats.set(id,p);update();
    assert.equal(w.inspect(id,p),null);
    return p;
  }
  function run(){
    assert.ok(pilot.headTo(dest));
    const dt=.1;
    function frame(){
      update();
      const locations=[...boats.values()].map(b=>({x:b.x,z:b.z}));
      pilot.tick(input(),dt);update();
      let j=0;
      for(const b of boats.values()){
        assert.equal(w.inspect(b.id,b),null);
        assert.ok(distance(b,locations[j++])<=2.16*dt+1e-6);
      }
    }
    for(let i=0;i<1200&&pilot.phase!=='ashore';i++)frame();
    assert.equal(pilot.phase,'ashore');close(distance(pilot,dest.berth));
    assert.ok(pilot.climbAboard());
    for(let i=0;i<180&&String(pilot.phase)!=='free';i++)frame();
    assert.equal(pilot.phase,'free');close(distance(pilot,dest.approach));
  }
  return {w,pilot,boats,dest,park,run,update};
}

test('a vacated cargo berth releases only its own lane, without a phantom collider or empty pier',()=>{
  for(const p of ports){
    const a=approach(p,40,2.35),id=regionalBoatId(p),m=mooring(p);
    const spot=local(p,-9,-6.46),measure=()=>a.pilot.chart!.margin(spot.x,spot.z).margin;
    const before=measure(),near={x:m.x,z:m.z,heading:p.heading};
    assert.equal(a.w.inspect(3,near)?.id,id);
    const loan=a.park(id,float(regionalGate(p)));
    assert.ok(measure()>before+.3);assert.equal(a.w.inspect(3,near),null);
    assert.equal(a.w.inspect(3,loan)?.id,id);
    assert.equal(a.w.inspect(3,{...local(p,-9,0),heading:p.heading})?.kind,'pier');
    a.boats.delete(id);a.update();
    close(measure(),before);assert.equal(a.w.inspect(3,near)?.id,id);
  }
});

test('an approach from behind the quay chooses a clear charted corner without displacing a resting cargo boat',()=>{
  for(const port of ports){
    // These direct lines pass within 13 cm of the resting boat. A trail
    // pointing back to the approach must not shortcut a cleared detour.
    const a=approach(port,-4.0591345526,-15.4854758115);
    const gate=regionalGate(port),p=a.park(regionalBoatId(port),float(gate));
    const route=a.pilot.chart!.course(a.pilot,a.dest,[port.approach]);
    assert.ok(route.length>=2);a.run();
    close(distance(gate,p));close(p.distance);
  }
});

test('skiff pressure displaces empty hulls in the final channel including IDs with identical low five bits',()=>{
  for(const [i,p] of ports.entries()){
    const id=regionalBoatId(p),other=i===1?10:12;
    for(const u of [0,6,12]){
      const a=approach(p,40,2.35);
      const b=a.park(id,helm(p,u,2.35)),c=a.park(other,helm(p,u,4.88));
      a.run();assert.ok(b.distance>1);assert.ok(c.distance>0||u>=6);
    }
  }
  assert.equal(JSON.stringify(BOATS),frozen);
});

test('the regional helm works under its own sail response outside the channel and can recover from a turn',()=>{
  for(const p of ports){
    const w=make(),id=regionalBoatId(p),plan=regionalBoatPlan(p);
    const h=new FreeBoatPilot(id,w,float(regionalGate(p)));
    assert.deepEqual(h.plan,plan);assert.equal(h.response.crew,1);assert.ok(h.response.massKg>1100);
    for(let i=0;i<60;i++){
      w.beginFrame(h.time,n=>n===id?h:null);h.tick(input(1),.1);
    }
    assert.ok(h.trim>.14&&h.trim<=.155);assert.ok(h.speed>2);assert.ok(h.distance>10);assert.equal(h.hit,null);
    const heading=h.heading;
    for(let i=0;i<30;i++)h.tick(input(0,1),.1);
    assert.ok(Math.cos(h.heading-heading)<.2);assert.ok(Math.abs(h.trim)<.01);
    h.stop();assert.equal(h.speed,0);assert.ok(Number.isFinite(h.pose(h.time,lakeElevation).pitch));
  }
});

test('only the actual starboard steering blade catches the end piling, and it can reverse free',()=>{
  const w=make();
  for(const p of ports){
    const id=regionalBoatId(p);
    const spot=(u:number,v:number)=>({...local(p,u,v),heading:p.heading});
    const clear=spot(5.4,-1.6),closeToPile=spot(4.85,-1.6);
    assert.equal(w.inspect(id,clear),null);
    assert.equal(w.inspect(id,closeToPile)?.kind,'pier');
    assert.equal(w.inspect(id,spot(4.85,1.6)),null);
    const clipped=w.sweep(id,clear,closeToPile);
    assert.equal(clipped.hit?.kind,'pier');assert.equal(w.inspect(id,clipped),null);
    assert.equal(w.sweep(id,clipped,clear).hit,null);
  }
});
