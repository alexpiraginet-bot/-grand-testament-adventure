import {test} from 'node:test';
import assert from 'node:assert/strict';
import {AnimalCare} from '../src/animal-care.ts';
import {DonkeyBond} from '../src/donkey-bond.ts';
import {AnimalSpace,animalSweep} from '../src/animal-space.ts';
import {yardSamples,YARD_RATE} from '../src/yard-sound.ts';
import {stepFauna,type FaunaAgent} from '../src/fauna-simulation.ts';
import {Traversal,type TravelSpace} from '../src/traversal.ts';
import type {Target} from '../src/interactions.ts';
import type {Household} from '../src/household.ts';

function scenario(side=1){
  const a:FaunaAgent={id:'village:one:donkey',kind:'donkey',x:0,y:1,z:0,scale:1,radius:.91,halfHeight:.70,homeX:0,homeZ:0,
    phase:1,seed:378,time:0,heading:0,speed:0,moving:false};
  const hero={pos:{x:1.5*side,z:.25},heading:-side*Math.PI/2};
  const nav={ready:true,clear:true},floor={heightAt:()=>1,inside:()=>true};
  const agents=[a],notes:string[]=[],sounds:string[]=[];
  const care=new AnimalCare({bag:{grain:2,water:2},
    physics:{...floor,ray:()=>1,clearLine:()=>true},say:(msg:string)=>notes.push(msg)} as unknown as Household,()=>agents);
  const bond=new DonkeyBond({care,ready:b=>nav.ready&&a===b,clear:()=>nav.clear,
    tell:msg=>notes.push(msg),cue:s=>sounds.push(s)});
  const m=new Traversal(),space=new AnimalSpace();
  space.sync(agents);
  const world:TravelSpace={support:()=>1,ceiling:()=>Infinity,
    move:(p,x,z,y,standing)=>{
      const end={x:p.x+x,z:p.z+z};
      return space.blocks(end.x,end.z,p,y,standing,m.vy,Math.hypot(m.vx,m.vz))?{...p}:end;
    }};
  const mount:Target={kind:'act',label:'Montar jumento',id:'mount:ride:'+a.id,available:true,height:1,anchor:a};
  const option='bond:pat:'+a.id;
  const tick=(dt=.04)=>{
    const from={...hero.pos};
    bond.prepare(dt,true,false);
    const drive=bond.advance(hero,dt);
    m.update(dt,hero,drive,world);
    care.tick(dt,hero.pos);
    stepFauna(agents,floor,()=>false,hero.pos,dt,{hero:{...hero.pos,y:m.y,vx:m.vx,vz:m.vz,id:bond.reserved?.id}});
    assert.ok(animalSweep(a,from,hero.pos)>=-.0001);
    assert.equal(m.standing,true);
  };
  return {a,nav,agents,hero,care,bond,m,mount,option,tick,notes,sounds};
}

test('a complete stroke from each flank grants exactly one familiar donkey without replacing mount or feed',()=>{
  for(const side of [1,-1])for(const hz of [12,24,60]){
    const {a,hero,care,bond,mount,option,tick,sounds}=scenario(side);
    const list=[mount,...care.targets(hero.pos)];
    assert.deepEqual(bond.options(list,hero.pos,1,false),list);
    const offered=bond.options(list,hero.pos,1,true);
    assert.equal(offered[0],mount);assert.equal(offered[1].id,option);
    assert.equal(offered[1].explicit,true);assert.deepEqual(offered.slice(2),list.slice(1));
    assert.ok(!bond.use(option+'9',hero.pos));assert.ok(bond.use(option,hero.pos));assert.ok(!bond.use(option,hero.pos));
    let contact=0;
    for(let i=0;i<hz*12&&bond.active;i++){
      const controls=bond.options(list,hero.pos,1,true);
      assert.deepEqual(controls.map(s=>s.id),['bond:stop']);
      tick(1/hz);
      if(bond.touch){
        assert.equal(bond.touch.side,side);assert.equal(bond.touch.scale,1);
        contact+=1/hz;
      }
      assert.equal(a.x,0);assert.equal(a.z,0);assert.equal(a.heading,0);
    }
    assert.ok(Math.abs(contact-3.6)<.09);
    assert.equal(bond.known,a);assert.equal(bond.diagnostics().completed,1);
    assert.deepEqual(sounds,['rub']);assert.equal(a.care?.leading,false);
    assert.ok(care.riders(hero.pos).includes(a));
    assert.equal(bond.use('bond:call:'+a.id,hero.pos),false);
    for(let i=0;i<12;i++)tick(.05);
    hero.pos={x:0,z:6};hero.heading=Math.PI;
    const invite=bond.options([],hero.pos,1,true).find(t=>t.id==='bond:call:'+a.id);
    assert.ok(invite);assert.ok(bond.use(invite.id,hero.pos));
    assert.ok(!bond.use(invite.id,hero.pos));
    for(let i=0;i<hz*2;i++)bond.look(hero,1/hz);
    assert.ok(Math.cos(hero.heading)>.999);assert.equal(bond.seconds,-2);
    bond.prepare(.07,true,true);assert.equal(bond.waiting,null);assert.equal(care.calling,a);
    assert.ok(bond.use('bond:stop',hero.pos));assert.equal(care.calling,null);
    bond.reset();assert.equal(bond.known,null);
    assert.deepEqual(sounds,['rub','whistle','stop']);
  }
});

test('movement and the cancel button release the walker immediately, then fade the hand without gaining trust',()=>{
  for(const manual of [false,true]){
    const {hero,bond,option,tick}=scenario();
    assert.ok(bond.use(option,hero.pos));
    for(let i=0;i<220&&bond.seconds<1.23;i++)tick();
    const t=bond.seconds;assert.ok(t>=1.23);
    if(manual)bond.prepare(.03,true,true);else assert.ok(bond.use('bond:stop',hero.pos));
    assert.equal(bond.active,false);assert.equal(bond.diagnostics().phase,'release');
    let last=1;
    for(let i=0;i<14;i++){
      bond.prepare(.02,true,false);
      if(bond.touch){assert.equal(bond.touch.t,t);assert.ok(bond.touch.scale<last);last=bond.touch.scale;}
    }
    assert.equal(bond.touch,null);assert.equal(bond.reserved,null);
    assert.equal(bond.known,null);assert.equal(bond.diagnostics().cancelled,1);
  }
});

test('a wall, a paused clock or a retired mesh cannot create a new bond',()=>{
  const {a,hero,nav,bond,option,tick,sounds}=scenario();
  nav.clear=false;assert.equal(bond.use(option,hero.pos),false);
  nav.clear=true;assert.ok(bond.use(option,hero.pos));
  tick();const start=bond.diagnostics();
  bond.prepare(0,false,true);bond.advance(hero,0);
  assert.deepEqual(bond.diagnostics(),start);
  nav.clear=false;tick();
  assert.equal(bond.active,false);assert.equal(bond.diagnostics().reason,'blocked');
  nav.clear=true;for(let i=0;i<18;i++)tick();
  assert.ok(bond.use(option,hero.pos));nav.ready=false;tick();
  assert.equal(bond.active,false);assert.equal(bond.reserved,null);assert.equal(bond.known,null);
  assert.ok(!sounds.includes('rub'));assert.equal(a.care?.leading,false);
});

test('whistle and sleeve buffers are deterministic, finite, bounded and silent at both ends',()=>{
  for(const kind of ['rub','whistle'] as const){
    const v=yardSamples(kind);
    assert.ok(v.length>YARD_RATE&&v.length<3.6*YARD_RATE);
    assert.deepEqual(v,yardSamples(kind));
    let peak=0;
    for(const s of v){assert.ok(Number.isFinite(s));peak=Math.max(peak,Math.abs(s));}
    assert.ok(peak>.02&&peak<.32);assert.ok(Math.abs(v[0])+Math.abs(v.at(-1)!)<.0001);
  }
});

test('backpedalling out of a stroke keeps the full displacement and eases only the heading',()=>{
  for(const hz of [15,30,60,120])for(const side of [1,-1]){
    const {hero,bond,option,tick}=scenario(side);
    assert.ok(bond.use(option,hero.pos));
    for(let i=0;i<300&&bond.seconds<.8;i++)tick();
    const initial=hero.heading,dt=1/hz;
    const m=new Traversal(),other=new Traversal(),reference={...hero,pos:{...hero.pos}};
    const world:TravelSpace={support:()=>1,ceiling:()=>Infinity,move:(p,x,z)=>({x:p.x+x,z:p.z+z})};
    const drive={x:side,z:0,run:false,jump:false};
    for(let i=0;i<Math.ceil(.62*hz);i++){
      const previous=hero.heading;
      bond.prepare(dt,true,true);
      m.update(dt,hero,drive,world);other.update(dt,reference,drive,world);
      bond.releaseTurn(hero,previous,dt);
      assert.deepEqual(hero.pos,reference.pos);
      assert.equal(m.vx,other.vx);
      if(i===0)assert.ok(Math.abs(hero.heading-initial)<.151*dt);
      if(i*dt<.18)assert.ok(Math.abs(hero.heading-previous)<2.7*dt);
    }
    assert.equal(bond.active,false);assert.equal(bond.touch,null);
    assert.equal(bond.known,null);assert.ok(Math.cos(hero.heading-reference.heading)>.995);
  }
});

test('a retired actor cannot be called by a reused name or stale option',()=>{
  const {hero,bond,nav,a,option,tick}=scenario();
  assert.ok(bond.use(option,hero.pos));
  for(let i=0;i<220&&bond.active;i++)tick();
  assert.equal(bond.known,a);
  hero.pos={x:3,z:0};nav.ready=false;bond.prepare(.08,true,false);
  nav.ready=true;
  assert.equal(bond.known,null);
  assert.ok(!bond.use('bond:call:'+a.id,hero.pos));
});
