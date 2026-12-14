import {test} from 'node:test';
import assert from 'node:assert/strict';
import {terrain,homes,boxes} from '../tools/quarter/fixture.ts';
import {Terrain} from '../src/terrain.ts';
import {missionRoutes} from '../src/world-layout.ts';
import {MOTION,Traversal,type TravelSpace} from '../src/traversal.ts';
import {BODY_HEIGHT,VillagePhysics} from '../src/village-physics.ts';

function runway(physics:VillagePhysics,pos:{x:number;z:number},x=1,z=0){
  const world:TravelSpace={move:physics.moveBody.bind(physics),support:physics.supportAt.bind(physics),
    ceiling:physics.ceilingAt.bind(physics)};
  const m=new Traversal(),body={pos,heading:Math.atan2(x,-z)};
  m.reset(pos,physics.heightAt(pos.x,pos.z));
  const tick=(dt:number,jump=false,loaded=false)=>m.update(dt,body,{x,z,run:true,jump,loaded},world);
  for(let i=0;i<30;i++)tick(1/60);
  const speed=()=>Math.hypot(m.vx,m.vz);
  assert.ok(m.standing&&Math.abs(speed()-MOTION.runSpeed)<1e-6);
  return {m,tick,speed};
}

test('up the street from the beach, neither the first nor last airborne sweep kills the sprint',()=>{
  const physics=new VillagePhysics(terrain,homes,boxes.slice(homes.length));
  const {ax,az,bx,bz}=missionRoutes(terrain)[0];
  const length=Math.hypot(ax-bx,az-bz),x=(ax-bx)/length,z=(az-bz)/length;
  for(const hz of [4,14,30,60,120,144]){
    // The latter two positions also reproduce the last few millimetres of
    // rising terrain catching the soles just before the landing at 60 Hz.
    for(const d of [6,28,42]){
      const pos={x:ax-x*(d+2.1),z:az-z*(d+2.1)};
      const {m,tick,speed}=runway(physics,pos,x,z);
      const start={...pos},floor=m.y;
      assert.ok(physics.heightAt(pos.x+x,pos.z+z)>floor+.02);
      let i=0;
      do{
        tick(1/hz,i++===0);
        assert.ok(Math.abs(speed()-MOTION.runSpeed)<1e-6,'sprint at '+hz+' Hz, '+d+' m');
        assert.ok(Math.abs((pos.x-start.x)*z-(pos.z-start.z)*x)<1e-6);
        assert.ok(m.y>=m.ground-1e-6);
      }while(m.airborne&&i<hz*1.5);
      assert.ok(m.standing&&m.y>floor&&m.diagnostics().landings===1);
      assert.ok(Math.hypot(pos.x-start.x,pos.z-start.z)>3.55);
    }
  }
});

function incline(grade:number){
  const cm=Int16Array.from({length:9},(_,i)=>1500+1200*grade*(i%3-1));
  return new VillagePhysics(new Terrain({...terrain.meta,n:3,step:12,size:24},cm),[],[]);
}

test('a loaded runner can meet a steep road before the apex without sinking or a false impact',()=>{
  const physics=incline(.58),pos={x:-2.1,z:0};
  const {m,tick,speed}=runway(physics,pos);
  const start=pos.x,time=2*(MOTION.launch*.77-.58*MOTION.runSpeed)/MOTION.gravity;
  let i=0;
  do{
    tick(1/120,i++===0,true);
    assert.ok(m.y>=m.ground-1e-6);
  }while(m.airborne&&i<120);
  assert.ok(Math.abs(pos.x-start-time*MOTION.runSpeed)<MOTION.runSpeed/120);
  assert.ok(m.standing&&m.diagnostics().landings===1&&m.y===m.ground);
  assert.ok(Math.abs(speed()-MOTION.runSpeed)<1e-6);
  assert.equal(m.land,0);
  assert.equal(m.diagnostics().recovery,0);
});

test('the uphill allowance cannot climb a solid lip or bypass a blocked destination',()=>{
  const p={x:0,z:0},plane=incline(.4),y=plane.ground(0,0);
  const step=(w:VillagePhysics)=>w.moveBody(p,.04,0,y,false);
  assert.equal(step(plane).x,.04);
  assert.deepEqual(plane.moveBody(p,.04,0,y,false,()=>true),p);
  assert.deepEqual(step(incline(.8)),p);
  const lip=incline(.4);
  lip.addBody({x:.33,z:0,hx:.01,hz:1,rot:0,bottom:y-.05,top:y+.022});
  assert.ok(step(lip).x<.021);
});

test('moving out from under a beam is blocked when the slope raises the head into it',()=>{
  const p={x:0,z:0},beam=incline(.4),y=beam.ground(0,0);
  beam.addBody({x:0,z:0,hx:1,hz:1,rot:0,bottom:y+BODY_HEIGHT+.008,top:y+2});
  for(const grounded of [true,false]){
    assert.deepEqual(beam.moveBody(p,.04,0,y,grounded),p);
    assert.equal(beam.moveBody(p,-.04,0,y,grounded).x,-.04);
  }
});
