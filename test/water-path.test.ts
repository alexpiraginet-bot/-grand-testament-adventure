import {test} from 'node:test';
import assert from 'node:assert/strict';
import {WaterPath} from '../src/water-path.ts';
import {Traversal} from '../src/traversal.ts';

test('the wake keeps turns, counts the live leg during the return and lets the swimmer stop',()=>{
  const trail=new WaterPath(),p={x:0,z:0},m=new Traversal();
  m.reset(p,.65);
  trail.track(p,m,true,.05);
  m.reset(p,-4);
  const step=(x:number,z:number)=>{p.x=x;p.z=z;return trail.track(p,m,false,.05);};
  for(let i=1;i<=70;i++)step(i/10,0);
  for(let i=1;i<=70;i++)step(7,i/10);
  assert.equal(trail.channel,'pier');assert.ok(trail.available);
  assert.ok(trail.diagnostics().samples<=6);
  assert.ok(trail.toggle());assert.equal(trail.label,'Parar retorno');
  const grab=()=>trail.direction(p)!;
  for(let i=69;i>=41;i--){
    step(7,i/10);
    assert.ok(Math.abs(grab().x)<.15&&grab().z<-.97);
  }
  assert.ok(trail.remaining>10.8&&trail.remaining<=11.2);
  trail.cancel();assert.equal(trail.direction(p),null);
  for(let i=40;i>=38;i--)step(7,i/10);
  assert.ok(trail.toggle());
  for(let i=37;i>=0;i--)step(7,i/10);
  assert.ok(grab().x<-.98);
  for(let i=69;i>=16;i--)step(i/10,0);
  assert.ok(trail.remaining>1&&trail.remaining<2);
  m.reset(p,.59);assert.match(trail.track(p,m,true,.05),/caminhar/);
  assert.equal(trail.remaining,0);assert.equal(trail.available,false);
});

test('a boat can coast without dragging any of the swimmer’s other waypoints',()=>{
  const trail=new WaterPath(),p={x:3.8,z:0},m=new Traversal();
  trail.beginBoat({x:0,z:0});
  m.reset(p,-6);trail.track(p,m,false,.1);
  assert.equal(trail.label,'Voltar ao barco');
  assert.equal(trail.available,true);
  trail.moveAnchor({x:1.2,z:0});
  assert.ok(Math.abs(trail.remaining-2.6)<.0001);
  assert.ok(trail.toggle());
  assert.equal(trail.direction(p)?.x,-1);
  for(let i=0;i<20;i++)trail.track(p,m,false,.1);
  assert.equal(trail.active,false);assert.ok(trail.available);
  assert.ok(trail.toggle());trail.track({x:40,z:11},m,false,.1);
  assert.ok(!trail.active&&!trail.available&&trail.remaining<.01);
});

test('a long swim retains a bounded history with steering turns at the start and end',()=>{
  const t=new WaterPath(),m=new Traversal(),p={x:0,z:0};
  m.reset(p,.04);t.track(p,m,false,.03);m.reset(p,-9);
  for(let i=1;i<25000;i++){
    p.z=i*.82;p.x=i%2===0?-.31:.31;
    t.track(p,m,false,.05);
  }
  assert.ok(t.diagnostics().samples<=8192);
  assert.deepEqual(t.start,{x:0,z:0});assert.ok(t.remaining>20000);
  assert.ok(t.toggle());assert.ok(t.direction(p)!.z<0);
});

test("the return to a released boat stays selected when the swimmer reaches dive depth",()=>{
  const path=new WaterPath(),m=new Traversal(),p={x:0,z:0};
  path.beginBoat(p);
  assert.equal(path.prioritizeReturn,false);
  for(let i=0;i<65;i++){
    p.x+=.1;
    m.reset(p,i<40?-2.92:-4);
    path.track(p,m,false,.05);
    if(i>28)assert.ok(path.prioritizeReturn);
  }
  assert.equal(path.label,"Voltar ao barco");
  path.clear();
  assert.equal(path.prioritizeReturn,false);
});
