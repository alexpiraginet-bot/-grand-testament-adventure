import {test} from 'node:test';
import assert from 'node:assert/strict';
import {Traversal,type TravelSpace} from '../src/traversal.ts';
import {buildingPoint} from '../src/world-layout.ts';
import {WellDraw} from '../src/well-draw.ts';
import {WELL_DRAW as D,releaseWell} from '../src/well-winch.ts';
import type {Station} from '../src/market-layout.ts';

const s={x:12,z:-77,rot:.46};
const well:Station={...s,id:7,name:'Poço',y:2,kind:'well',district:'Praça',merchant:null,canopy:false,
  approach:buildingPoint(s,0,1.54),colliders:[{...s,hx:.832,hz:.832,bottom:1.91,top:2.94},
    ...[-1,1].map(side=>({...buildingPoint(s,.823*side,0),rot:s.rot,hx:.094,hz:.094,bottom:1.91,top:4.29}))]};
const ground:TravelSpace={support:()=>2,ceiling:()=>Infinity,move:(p,x,z)=>({x:p.x+x,z:p.z+z})};

function setup(z=1.6,x=.22){
  const hero={pos:buildingPoint(s,x,z),heading:1.2};
  const physics=new Traversal();
  const stats={allowed:true,clear:true,trade:true,holds:0,tries:0,credits:0,message:''};
  const d=new WellDraw({
    clear:w=>{assert.equal(w,well);return stats.clear;},
    hold:id=>{assert.equal(id,7);stats.holds++;},
    notice:m=>{stats.message=m;},
    fill:w=>{assert.equal(w,well);stats.tries++;if(stats.trade)stats.credits++;return stats.trade;},
  });
  const tick=(dt:number,input:'jump'|'walk'|''='')=>{
    const heading=hero.heading;
    d.prepare(dt,stats.allowed,!!input,input==='jump');
    const drive=d.advance(hero,physics.y,dt);
    if(dt>0){
      physics.update(dt,hero,input?{x:+(input==='walk'),z:0,jump:input==='jump',run:false}:drive,ground);
      d.releaseTurn(hero,heading,dt);
      d.afterMove(physics.y,hero.pos);
    }
  };
  tick(.016);
  const begin=()=>{
    assert.ok(d.begin(hero.pos,well));
    assert.ok(!d.begin(hero.pos,well));
    for(let i=0;i<205&&!d.touch;i++)tick(.03);
    assert.equal(d.touch?.frame.t,0);assert.ok(stats.holds>1);
    assert.equal(d.side,Math.sign(z));
  };
  const step=(to:number,dt=.02)=>{
    for(let i=0;i<800&&d.active&&(d.touch?.frame.t??0)<to-1e-9;i++)
      tick(Math.min(dt,to-(d.touch?.frame.t??0)));
  };
  return {hero,d,begin,stats,step,tick,physics};
}
test('Front and rear approaches end on foot and only the last drop grants water',()=>{
  for(const sign of [-1,1])for(const dt of [.007,.025,.091,.164]){
    const {d,begin,stats,step,tick,physics,hero}=setup(1.68*sign);
    begin();step(D.filled-.0001,dt);
    assert.equal(stats.tries,0);assert.equal(d.phase,'pour');
    assert.ok(d.touch!.frame.level<1);assert.equal(d.diagnostics().water,false);
    const f=d.diagnostics(),p={...hero.pos};
    for(let i=0;i<30;i++)tick(0,'jump');
    assert.deepEqual(f,d.diagnostics());assert.deepEqual(hero.pos,p);
    tick(.0002);assert.equal(stats.credits,1);assert.equal(d.phase,'lower');
    assert.equal(d.controls(p,2).at(-1)?.label,'Soltar a corda');
    step(D.duration+.1,dt);tick(.01);
    assert.equal(stats.tries,1);assert.equal(d.diagnostics().finished,1);
    assert.ok(!d.busy&&!d.touch&&!d.action&&physics.standing);
    assert.ok(!d.use('drop'));
  }
});
test('One optional pull accelerates just the haul, independent of the frame rate',()=>{
  for(const dt of [.011,.083,.15,.164]){
    const {d,begin,step,tick,hero}=setup();begin();
    assert.deepEqual(d.controls(hero.pos,2).map(c=>c.id),['rope:pull','rope:drop']);
    assert.ok(d.use('pull'));assert.ok(!d.use('pull'));
    assert.deepEqual(d.controls(hero.pos,2).map(c=>c.id),['rope:drop']);
    let time=0;while(time<3.05){const delta=Math.min(dt,3.05-time);tick(delta);time+=delta;}
    assert.ok(Math.abs(d.action!.frame.t-3.05-1.59*(1-1/1.15))<1e-8);
    step(7,dt);
    assert.deepEqual([d.diagnostics().assisted,d.diagnostics().finished,d.diagnostics().refills],[1,1,1]);
  }
});
test('Release, movement and jumping free the walker without manufacturing or undoing a refill',()=>{
  for(const at of [.04,.58,1.223,2.16,3.95,4.639,4.641,5.34,6.35])for(const k of ['drop','walk','jump'] as const){
    const {d,begin,stats,step,tick,hero,physics}=setup();begin();step(at);
    const original=d.touch!.frame,px=hero.pos.x,pz=hero.pos.z;
    if(k==='drop'){assert.ok(d.use('drop'));tick(.022);}
    else tick(.022,k);
    assert.ok(!d.active);assert.equal(d.diagnostics().cancelled,1);
    assert.equal(d.touch!.frame,original);
    const sideStep=k==='jump'?undefined:buildingPoint({x:0,z:0,rot:-s.rot},hero.pos.x-px,hero.pos.z-pz);
    assert.deepEqual(d.action?.frame??null,releaseWell(original,.022,Math.max(0,physics.y-2-original.floor),sideStep));
    if(k==='jump')assert.ok(physics.airborne&&d.guard);
    if(k==='walk')assert.notEqual(hero.pos.x,px);
    assert.ok(!d.begin(hero.pos,well));
    for(let i=0;i<120;i++)tick(.02);
    assert.equal(stats.credits,Number(at>=D.filled));
    assert.equal(d.diagnostics().refills,stats.credits);
    assert.ok(!d.busy&&!d.action&&!d.touch&&!d.guard&&physics.standing);
    assert.equal(d.diagnostics().finished,0);
    if(k==='drop'){begin();step(7);assert.equal(stats.credits,Number(at>=D.filled)+1);}
  }
});
test('Blocked paths, a changed trade and departure cannot leave the well occupied',()=>{
  for(const reason of ['blocked','lost','forbidden','trade','reset'] as const){
    const {hero,d,stats,begin,step,tick}=setup();
    if(reason==='blocked'){
      stats.clear=false;assert.ok(!d.begin(hero.pos,well));assert.ok(stats.message.includes('borda'));
    }else{
      begin();step(4.6);
      if(reason==='lost')stats.clear=false;
      if(reason==='forbidden')stats.allowed=false;
      if(reason==='trade')stats.trade=false;
      if(reason==='reset')d.reset();
    }
    for(let i=0;i<70;i++)tick(.032);
    assert.equal(stats.tries,Number(reason==='trade'));assert.equal(stats.credits,0);
    assert.ok(!d.busy&&!d.action&&!d.touch);
  }
});

test('Leaping sideways delays shoulder yaw but never limits the player stride',()=>{
  const {hero,d,begin,step,physics}=setup();
  begin();step(3.82);
  const compare={pos:{...hero.pos},heading:hero.heading},ref=new Traversal(),h=1/60,base=hero.heading;
  ref.update(h,compare,{x:0,z:0,jump:false,run:false},ground);
  for(let i=0;i<45;i++){
    const jump=i===0,heading=hero.heading;
    const drive={x:1,z:0,jump,run:false};
    d.prepare(h,true,true,jump);
    physics.update(h,hero,drive,ground);ref.update(h,compare,drive,ground);
    d.releaseTurn(hero,heading,h);d.afterMove(physics.y,hero.pos);
    assert.deepEqual(hero.pos,compare.pos);
    assert.equal(physics.y,ref.y);
    if(i<=7)assert.ok(Math.abs(hero.heading-base)<.014);
    if(i===5)assert.ok(physics.airborne);
  }
  assert.ok(Math.abs(Math.sin(hero.heading-compare.heading))<.03);
  assert.equal(d.diagnostics().refills,0);
});

test('Leaving either side of a well clears the jar without delaying a step or a jump',()=>{
  for(const side of [-1,1])for(const dx of [-1,1])for(const leap of [false,true]){
    const {hero,d,begin,step,physics,stats}=setup(1.65*side);
    begin();step(3.93);
    const ref=new Traversal(),h=1/60,origin={...hero.pos},frame=d.touch!.frame;
    const other={pos:{...origin},heading:hero.heading};
    ref.update(h,other,{x:0,z:0,jump:false,run:false},ground);
    for(let i=0;i<100;i++){
      const jump=leap&&i===4,heading=hero.heading;
      const drive={x:dx,z:0,jump,run:false};
      d.prepare(h,true,true,jump);
      physics.update(h,hero,drive,ground);ref.update(h,other,drive,ground);
      d.releaseTurn(hero,heading,h);d.afterMove(physics.y,hero.pos);
      assert.deepEqual(hero.pos,other.pos);assert.equal(physics.y,ref.y);
      if(i===0){
        const p=buildingPoint({x:0,z:0,rot:-s.rot},hero.pos.x-origin.x,hero.pos.z-origin.z);
        assert.deepEqual(d.action?.frame,releaseWell(frame,h,0,{x:side*p.x,z:side*p.z}));
        assert.ok(d.walkingGuard);
      }
      if(jump)assert.ok(d.guard&&physics.airborne);
    }
    assert.ok(!d.busy&&!d.action&&!d.touch&&!d.guard&&physics.standing);
    assert.equal(stats.credits,0);assert.equal(d.diagnostics().cancelled,1);
  }
});
test('a retreat tracks the actual sidestep, pauses in place and keeps its last offset into a jump',()=>{
  for(const side of [-1,1]){
    const {hero,physics,d,begin,step,tick}=setup(1.6*side);
    begin();step(.65);
    const f=d.touch!.frame,origin={...hero.pos},dt=1/60;
    const c=side*Math.cos(well.rot),s=side*Math.sin(well.rot);
    let last={x:0,z:0},elapsed=0;
    for(let i=1;i<=5;i++){
      const heading=hero.heading,jump=i===5;
      d.prepare(dt,true,true,jump);
      physics.update(dt,hero,{x:-c,z:s,jump,run:false},ground);
      d.releaseTurn(hero,heading,dt);d.afterMove(physics.y,hero.pos);
      elapsed+=dt;
      if(!jump){
        const dx=hero.pos.x-origin.x,dz=hero.pos.z-origin.z;
        last={x:dx*c-dz*s,z:dz*c+dx*s};
        assert.ok(d.walkingGuard&&d.guard&&last.x<0&&Math.abs(last.z)<.001);
      }
      const lift=jump?Math.max(0,physics.y-well.y-f.floor):0;
      assert.deepEqual(d.action!.frame,releaseWell(f,elapsed,lift,last));
      const before=d.guard!.left;
      tick(0,'jump');
      assert.equal(d.guard!.left,before);
    }
    assert.ok(physics.airborne&&d.guard!.left>1);
    d.reset();assert.ok(!d.guard&&!d.walkingGuard&&!d.touch);
  }
  const {d,begin,step,tick}=setup();
  begin();step(3.2);tick(.02,'walk');
  for(let i=0;i<18;i++)tick(.02);
  assert.ok(!d.touch&&d.walkingGuard&&d.guard);
  for(let i=0;i<10;i++)tick(.02);
  assert.ok(!d.walkingGuard&&!d.guard);
});
