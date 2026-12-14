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

import type {Kind} from '../src/physics/props.ts';
import type {Obstacle} from '../src/world-layout.ts';
import {GOODS} from '../src/physics/materials.ts';

async function nudge(kind:Kind,speed:number,door?:'closed'|'open'){
  const sim=await GalileePhysics.create();
  try{
    const at={x:2,z:1.45};
    const h=kind==='bench'?.237:kind==='jar'?.3835:.225;
    const x=kind==='bench'?.854:kind==='jar'?.271:.31;
    const z=kind==='bench'?.232:x;
    const p=sim.props.add({id:'load',kind,center:{x:2,y:h,z:2},half:{x,y:h,z}});
    const leaf:Obstacle={x:2,z:3.14,hx:.86,hz:.028,bottom:0,top:2.2,rot:0};
    sim.terrain({ground:()=>0,replaceObstacle(){},surfaces:(_,__,out)=>{if(door)out.add(leaf);}});
    at.z=2-z-.31;
    sim.advance(1/60,at);
    assert.ok(Math.abs(p.body!.mass()-GOODS[kind].mass)<.001||p.body!.isFixed());
    sim.foot.touch(at,0,0,-speed);
    assert.equal(sim.foot.hits,0,'leaving is not pushing');
    sim.foot.touch(at,0,0,speed);
    assert.equal(sim.foot.hits,1);
    const start=p.body!.linvel().z;
    let tilt=0,farthest=2,reverse=false;
    for(let tick=0;tick<720;tick++){
      if(door==='open'&&tick===1){leaf.rot=Math.PI/2;leaf.x=1.14;leaf.z=4;}
      const before=p.position;
      sim.advance(STEP,at);
      tilt=Math.max(tilt,2*(p.rotation.x**2+p.rotation.z**2));
      farthest=Math.max(farthest,p.position.z);
      if(p.body!.linvel().z<-.2)reverse=true;
      assert.ok(p.position.y>0&&Math.hypot(p.position.x-before.x,p.position.z-before.z)<.064);
    }
    return {start,tilt,farthest,reverse,pose:{...p.position},end:p.position.z-2};
  }finally{sim.dispose();}
}

test('3 · foot speed sets the impulse, loose goods tip while fixtures rock in place',async()=>{
  for(const k of ['bench','basket','jar'] as const){
    const walk=await nudge(k,1.6),run=await nudge(k,5.2);
    assert.ok(Math.abs(run.start/walk.start-5.2/1.6)<.001);
    assert.ok(walk.end>0&&run.farthest>walk.farthest&&run.tilt>.9,k);
    assert.deepEqual(await nudge(k,5.2),run);
  }
  for(const k of ['amphora','stall'] as const){
    const run=await nudge(k,5.2);
    assert.ok(run.tilt>.0003&&run.tilt<.008);
    assert.equal(run.end,0);
  }
});

test('3 · a swept load rebounds from a thin door and goes through the same opening after the leaf swings',async()=>{
  const stop=await nudge('basket',5.2,'closed');
  const pass=await nudge('basket',5.2,'open');
  assert.ok(stop.reverse&&stop.farthest<3.1,JSON.stringify(stop));
  assert.ok(pass.farthest>4,JSON.stringify(pass));
});

test('2 · crossing the outer radius does not pin a load in mid-air or lose momentum after travel',async()=>{
  const sim=await GalileePhysics.create();
  try{
    sim.terrain({ground:()=>0,surfaces(){},replaceObstacle(){}});
    const p=sim.props.add({id:'arc',kind:'basket',center:{x:-1,y:2,z:0},half:{x:.24,y:.22,z:.24}});
    sim.advance(STEP,{x:0,z:0});sim.props.activate(p);
    p.body!.setLinvel({x:0,y:1.8,z:0},true);
    for(let i=0;i<24;i++)sim.advance(STEP,{x:20,z:0});
    assert.ok(p.body&&p.position.y>2.1);
    const position={...p.position},velocity={...p.body.linvel()};
    sim.props.focus({x:400,z:25});assert.ok(!p.body);
    sim.props.focus({x:0,z:0});
    const resumed=sim.props.current.get(p.id)!.body!;
    assert.deepEqual({...resumed.translation()},position);
    assert.deepEqual({...resumed.linvel()},velocity);
    for(let i=0;i<900;i++)sim.advance(STEP,{x:20,z:0});
    assert.ok(p.position.y>.18&&p.position.y<.31);
    assert.equal(sim.props.current.size,0);
  }finally{sim.dispose();}
});

