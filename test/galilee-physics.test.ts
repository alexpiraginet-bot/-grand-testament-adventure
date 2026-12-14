import {test} from 'node:test';
import assert from 'node:assert/strict';
import {GalileePhysics,STEP} from '../src/physics/world.ts';
import {loadRapier} from '../src/physics/engine.ts';
import {MOTION} from '../src/traversal.ts';

test('Galilee shares the bindings, isolates worlds and keeps walking time at 120 Hz',async()=>{
  assert.equal(loadRapier(),loadRapier());
  const a=await GalileePhysics.create(),b=await GalileePhysics.create();
  try{
    assert.equal(a.engine,b.engine);assert.notEqual(a.world,b.world);
    assert.equal(STEP,MOTION.step);
    for(const sim of [a,b]){
      const r=sim.engine;
      const body=sim.world.createRigidBody(r.RigidBodyDesc.dynamic().setTranslation(0,3,0));
      sim.world.createCollider(r.ColliderDesc.ball(.2),body);
    }
    for(let i=0;i<30;i++)a.advance(1/60);
    for(let i=0;i<72;i++)b.advance(1/144);
    assert.equal(a.diagnostics().ticks,60);assert.equal(b.diagnostics().ticks,60);
    assert.deepEqual(a.world.takeSnapshot(),b.world.takeSnapshot());
    for(const seconds of [0,-.01,NaN,Infinity])assert.equal(a.advance(seconds),0);
    assert.equal(a.diagnostics(true).samples,60);
    assert.equal(a.diagnostics().stepMs,null);
    assert.equal(a.advance(3600),10);
  }finally{a.dispose();b.dispose();}
  assert.equal(a.advance(STEP),0);
  a.dispose();
});

import {rng} from '../src/world-layout.ts';

test('2 · promotion and hysteresis preserve the displaced pose, sleep and seeded order',async()=>{
  async function run(){
    const sim=await GalileePhysics.create(),r=rng(502);
    try{
      sim.world.createCollider(sim.engine.ColliderDesc.cuboid(99,.5,99).setTranslation(0,-.5,0));
      const at={x:0,z:0};
      const p=sim.props.add({id:'reed',kind:'basket',center:{x:-12,y:.2,z:0},half:{x:.22,y:.2,z:.22}});
      sim.advance(STEP,{x:.01,z:0});assert.equal(sim.props.current.size,0);
      sim.advance(STEP,at);assert.equal(sim.diagnostics().sleeping,1);
      sim.advance(STEP,{x:8,z:0});assert.ok(p.body);
      p.body.setLinvel({x:r()*3+2,y:1.3,z:r()},true);
      for(let i=0;i<400;i++)sim.advance(1/60,at);
      assert.equal(sim.diagnostics().sleeping,1);
      const end={...p.position};
      assert.ok(end.x>-11.6&&end.y>0);
      sim.advance(STEP,{x:20,z:0});assert.equal(p.body,undefined);
      assert.equal(sim.world.bodies.len(),0);
      sim.advance(STEP,end);
      assert.equal(sim.diagnostics().sleeping,1);
      assert.deepEqual({...sim.props.current.get('reed')!.body!.translation()},end);
      return sim.props.nearby();
    }finally{sim.dispose();}
  }
  assert.deepEqual(await run(),await run());
});

test('2 · a simultaneous wake cannot exceed the phone or desktop ceiling',async()=>{
  for(const mobile of [false,true]){
    const sim=await GalileePhysics.create(mobile);
    try{
      for(let i=0;i<130;i++)sim.props.add({id:'pot'+i,kind:'jar',center:{x:i%13-6,y:1,z:Math.floor(i/13)-5},
        half:{x:.12,y:.2,z:.12}});
      sim.props.focus({x:0,z:0});
      for(const p of sim.props.current.values())sim.props.activate(p);
      sim.advance(STEP);
      assert.equal(sim.diagnostics().awake,mobile?32:96);
      assert.equal(sim.diagnostics().sleeping,130-(mobile?32:96));
      sim.props.focus({x:200,z:1});
      assert.equal(sim.world.bodies.len(),0);
    }finally{sim.dispose();}
  }
});
