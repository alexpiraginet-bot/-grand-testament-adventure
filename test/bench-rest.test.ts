import {test} from 'node:test';
import assert from 'node:assert/strict';
import {terrain,homes,stations,boxes} from '../tools/quarter/fixture.ts';
import {benchRest} from '../src/bench-rest.ts';
import {entranceNearby} from '../src/village-hud.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {Traversal,type Drive,type TravelSpace} from '../src/traversal.ts';
import {MarketPlay} from '../src/market-play.ts';
import {Household} from '../src/household.ts';
import {ContextAction} from '../src/context-action.ts';
import {candidates,receiver,switchFocus,headingTo} from '../src/interactions.ts';
import {localPoint} from '../src/dwelling-plan.ts';
import {buildingPoint} from '../src/world-layout.ts';

const idle:Drive={x:0,z:0,run:false,jump:false};
const physics=new VillagePhysics(terrain,homes,boxes.slice(homes.length));
physics.addMarketCovers(stations);
const bench=stations[65]; // next to the bakery in Cafarnaum
function run(x=0,z=.97,hz=60){
  const p=buildingPoint(bench,x,z),body={pos:p,heading:headingTo(p,bench)};
  const blocked={now:false};
  const rest=benchRest(physics,()=>blocked.now);
  const m=new Traversal();
  const dt=1/hz;
  const world:TravelSpace={support:physics.supportAt.bind(physics),ceiling:physics.ceilingAt.bind(physics),
    move:physics.moveBody.bind(physics)};
  m.reset(p,physics.heightAt(p.x,p.z));
  function tick(d=idle,step=dt){
    const before={...p};
    m.update(step,body,rest.guide(body,m,d,step),world);
    assert.ok(!physics.blocked(p.x,p.z));
    if(rest.active)assert.ok(Math.hypot(p.x-before.x,p.z-before.z)<=step*1.55+.00001);
  }
  function sit(){
    assert.ok(rest.begin(bench,body,m));
    let drop=0;
    for(let i=0;i<4*hz&&rest.pose?.weight!==1;i++){
      tick();
      assert.ok(rest.cameraDrop>=drop);
      drop=rest.cameraDrop;
    }
    assert.equal(rest.diagnostics()?.stage,'sit');
    assert.equal(rest.pose?.weight,1);
    assert.ok(drop>.12&&drop<.38);
  }
  return {p,body,m,dt,tick,rest,sit,blocked};
}

test('approach the bench from both faces and around the bakery post with the ordinary controller',()=>{
  for(const hz of [14,30,60]){
    for(const [x,z] of [[0,.97],[.32,-.97],[1.105,.487],[-1.21,0]]){
      const {p,body,m,rest,sit,tick}=run(x,z,hz);
      sit();
      const q=localPoint(bench,p.x,p.z),pose=rest.pose!;
      const outward=buildingPoint(bench,q.x,Math.sign(q.z)*2);
      assert.ok(Math.cos(headingTo(p,outward)-body.heading)>.999);
      assert.ok(Math.abs(q.x-(pose.padded?-.26:.31))<.007);
      assert.ok(Math.abs(Math.abs(q.z)-.552)<.007);
      assert.ok(Math.abs(pose.surface+m.y-bench.y-(pose.padded?.5065:.466))<1e-6);
      assert.ok(Math.abs(pose.inset-.457)<.007);
      const start={...p};
      for(let i=0;i<hz;i++)tick();
      assert.deepEqual(p,start);
      rest.leave();
      let drop=rest.cameraDrop;
      for(let i=0;i<hz;i++){tick();assert.ok(rest.cameraDrop<=drop);drop=rest.cameraDrop;}
      assert.ok(!rest.active&&m.standing&&!m.diagnostics().jumps);
      assert.equal(drop,0);
    }
  }
});

test('Descansar advances and saves once. Levantar, Q and the mission keep their own receivers',()=>{
  const {p,body,m,rest,tick}=run();
  const life=new Household(physics),shop=new MarketPlay(stations,life),input=new ContextAction();
  const saves:string[]=[];
  life.bind('bench',{getItem:()=>null,setItem:(_key,value)=>saves.push(value)});
  const list=()=>candidates(shop.targets(p),{...body,height:m.y},{clearLine:physics.clearLine.bind(physics),deepWater:()=>false});
  const choice=receiver({ongoing:null,candidates:list(),chosen:null,mission:null});
  assert.equal(choice.to,'target');
  assert.equal(choice.label,'Descansar');
  input.present(choice);
  assert.deepEqual(input.take(true,choice),choice);
  assert.ok(shop.use(bench.id)&&rest.begin(bench,body,m));
  assert.equal(life.period,'sunset');
  assert.equal(saves.length,1);
  const moving=list();rest.actions(moving,p,m.y);
  assert.equal(moving[0].label,'Parar');
  assert.ok(!moving.some(t=>t.id==='station:'+bench.id));
  for(let i=0;i<150;i++)tick();
  const actions=list();rest.actions(actions,p,m.y);
  const next={...actions[0],id:'resident:42',label:'Falar com um viajante'};
  actions.push(next);
  const situation={ongoing:null,candidates:actions,chosen:null,mission:null};
  const up=receiver(situation);
  assert.equal(up.to,'target');assert.equal(up.id,rest.leaveId);assert.equal(up.label,'Levantar');
  assert.equal(receiver({...situation,mission:{label:'Chamar'}}).to,'mission');
  assert.equal(switchFocus(actions,actions.at(-2)!.id),next.id);
  const chosen=receiver({...situation,chosen:next.id});
  assert.equal(chosen.to,'target');assert.equal(chosen.label,next.label);
  input.present(choice);
  assert.equal(input.take(true,up).to,'none'); // stale station tap cannot skip the rise
  input.present(up);assert.deepEqual(input.take(true,up),up);
  rest.leave();for(let i=0;i<90;i++)tick();
  assert.equal(rest.active,false);assert.equal(saves.length,1);
  assert.equal(life.period,'sunset');assert.deepEqual(JSON.parse(saves[0]),life.snapshot());
});

test('reserve a single jump through the rise, freeze the pose in menus, and cancel it on recovery',()=>{
  for(const hz of [14,30,60,120]){
    const {m,sit,rest,tick,dt}=run(0,.97,hz);
    sit();
    const pose=rest.pose;tick(idle,0);assert.deepEqual(rest.pose,pose);
    tick({...idle,jump:true});
    let elapsed=dt;
    while(rest.active&&elapsed<.6){tick();elapsed+=dt;}
    assert.ok(!rest.active&&elapsed<.27&&m.leap&&m.airborne);
    for(let i=0;i<hz*1.5;i++)tick();
    assert.ok(m.standing);
    assert.equal(m.diagnostics().jumps,1);
    sit();tick({...idle,jump:true});rest.reset();tick();
    assert.ok(!rest.active&&m.standing&&!m.leap);
    assert.equal(m.diagnostics().jumps,1);
  }
});

test('a pedestrian, a load, an animal or a manual direction interrupt the approach safely',()=>{
  const {rest,body,m,blocked,tick,sit}=run();
  for(const drive of [{...idle,x:1},{...idle,loaded:true},{...idle,walkSpeed:1.24}]){
    assert.ok(rest.begin(bench,body,m));
    assert.equal(rest.guide(body,m,drive,1/30),drive);
    assert.ok(!rest.active);
  }
  blocked.now=true;assert.ok(!rest.begin(bench,body,m));
  blocked.now=false;
  assert.ok(rest.begin(bench,body,m));tick();blocked.now=true;tick();assert.ok(!rest.active);
  blocked.now=false;sit();blocked.now=true;
  for(let i=0;i<18;i++)tick();
  assert.ok(!rest.active&&m.standing&&!m.diagnostics().jumps);
  assert.ok(!rest.pose);
  const far=run(0,2.4);
  assert.ok(!far.rest.begin(bench,far.body,far.m));
  assert.ok(!rest.begin(stations[0],body,m));
});

test('the orbit hits canvas before it can cut behind the counter, without closing the walk below',()=>{
  const bare=new VillagePhysics(terrain,[],[]);
  const canopy=stations.filter(s=>s.canopy);
  assert.ok(canopy.length>0);
  for(const s of canopy){
    const market=new VillagePhysics(terrain,[],[]);
    market.addMarketCovers([s]);
    for(const z of [-.94,0,.94]){
      const a={...buildingPoint(s,-1.7,z),y:s.y+1.59};
      const b={...buildingPoint(s,1.7,z),y:s.y+1.62};
      const apex={...buildingPoint(s,0,z),y:s.y+2.28-z*.12};
      assert.equal(market.ray(a,b,.16),1);
      assert.equal(bare.ray(a,apex,.16),1);
      assert.ok(market.ray(a,apex,.16)<1);
      assert.ok(market.cameraSolid(apex.x,apex.y,apex.z,.145));
      assert.ok(!market.blocked(apex.x,apex.z));
    }
  }
});

test('the introductory hint belongs at a nearby gate, never on the shore or behind a house',()=>{
  for(const h of homes){
    assert.ok(entranceNearby(buildingPoint(h.plan,h.gate.x,h.gate.z+3),[h]));
    assert.equal(entranceNearby(buildingPoint(h.plan,h.gate.x,h.gate.z+6),[h]),false);
    assert.equal(entranceNearby(buildingPoint(h.plan,h.gate.x,h.gate.z-.75),[h]),false);
  }
  const shore={x:-368,z:533.4};
  assert.equal(entranceNearby(shore,physics.homesNear(shore)),false);
});
