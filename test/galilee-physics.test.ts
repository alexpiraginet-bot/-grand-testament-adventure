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
