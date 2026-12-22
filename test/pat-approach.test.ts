import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import type {FaunaAgent} from '../src/fauna-simulation.ts';
import type {Vec2} from '../src/missions.ts';
import {animalGap,animalSweep,AnimalSpace} from '../src/animal-space.ts';
import {patAnchor,patApproach,patStep} from '../src/pat-approach.ts';
import {Traversal,type TravelSpace} from '../src/traversal.ts';
import {segmentDistance2} from '../src/street-space.ts';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {supportIncline} from '../src/fauna-steering.ts';

const flat:TravelSpace={
  support:()=>1,ceiling:()=>Infinity,move:(p,x,z)=>({x:p.x+x,z:p.z+z}),
};
const unoccupied=()=>true;
const angle=(n:number)=>Math.abs(Math.atan2(Math.sin(n),Math.cos(n)));
const distance=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
function donkey(x=0,z=0,heading=0,scale=1):FaunaAgent{
  return {id:'donkey',kind:'donkey',x,y:1,z,heading,scale,homeX:x,homeZ:z,
    phase:0,radius:.91*scale,halfHeight:.70*scale,seed:0,time:0,moving:false,speed:0};
}
function walk(a:FaunaAgent,start:Vec2,heading:number,frames:number[],
    clear:(p:Vec2,q:Vec2)=>boolean=unoccupied,world:TravelSpace=flat){
  const hero={pos:{...start},heading},motion=new Traversal();
  const plan=patApproach(hero.pos,a,clear);
  assert.ok(plan);
  const goal=patAnchor(a,plan.side);
  assert.deepEqual(plan.path[0],start);
  assert.equal(distance(plan.path.at(-1)!,goal),0);
  for(let i=1;i<plan.path.length;i++){
    const p=plan.path[i-1],q=plan.path[i];
    assert.ok(animalSweep(a,p,q)>=-1e-7&&clear(p,q));
  }
  for(let i=0;i<1200;i++){
    const dt=frames[i%frames.length],before={...hero.pos},yaw=hero.heading;
    const drive=patStep(plan,hero,dt,clear);
    assert.equal(distance(before,hero.pos),0);
    assert.equal(hero.heading,yaw);
    if(!drive)break;
    assert.equal(drive.run||drive.jump,false);
    motion.update(dt,hero,drive,world);
    const h=Math.min(dt,.25);
    assert.ok(distance(before,hero.pos)<=1.38*h+1e-7);
    assert.ok(angle(yaw-hero.heading)<=4.6*h+1e-7);
    assert.ok(animalSweep(a,before,hero.pos)>=-1e-7&&clear(before,hero.pos));
    assert.ok(motion.standing&&!motion.wet&&!motion.leap);
  }
  assert.equal(plan.phase,'arrived');
  assert.ok(distance(hero.pos,goal)<=.0006&&angle(hero.heading-plan.heading)<=.001);
  assert.equal(Math.hypot(motion.vx,motion.vz),0);
  assert.equal(patStep(plan,hero,.05,clear),null);
  return plan;
}

test('world anchors keep a constant arm length across headings, sizes and the angle seam',()=>{
  for(const scale of [.85,1,1.15])for(const h of [0,Math.PI*.5,Math.PI-.05,-Math.PI+.1,8.3]){
    const a=donkey(153,-311,h,scale);
    for(const side of [-1,1] as const){
      const p=patAnchor(a,side),dx=p.x-a.x,dz=p.z-a.z;
      assert.ok(Math.abs(dx*Math.cos(h)+dz*Math.sin(h)-side*(.408+.24*scale))<1e-8);
      assert.ok(Math.abs(-dx*Math.sin(h)+dz*Math.cos(h)+.31*scale)<1e-8);
      assert.ok(animalGap(a,p)>.01);
      const plan=walk(a,{x:p.x,z:p.z},p.heading+Math.PI,[1/60]);
      assert.equal(plan.side,side);
    }
  }
});

test('all approach directions are continuous at 15–120 Hz and across long frames',()=>{
  const frames=[[1/15],[1/30],[1/60],[1/120],[.25],[.008,.017,.04,.01,.065,.095,.033,.013,.11,.007,.1]];
  for(const scale of [.85,1,1.15])for(let i=0;i<16;i++){
    const a=donkey(-4,12,i*.9,scale),h=a.heading+i*Math.PI/8;
    const p={x:a.x+1.75*Math.sin(h),z:a.z-1.75*Math.cos(h)};
    for(const steps of frames){
      const plan=walk(a,p,h+(i%2)*Math.PI,steps);
      assert.ok(plan.elapsed<4.5);
    }
  }
});

test('a hidden flank can be reached round the animal but never through a wall',()=>{
  const a=donkey(),p={x:1.8,z:0},post=patAnchor(a,1);
  const clear=(from:Vec2,to:Vec2)=>segmentDistance2(post,from,to)>.32**2;
  const plan=walk(a,p,Math.PI,[1/30],clear);
  assert.equal(plan.side,-1);
  assert.ok(plan.path.length>2);
  assert.equal(patApproach(p,a,(u,v)=>(u.x>1.1)===(v.x>1.1)),null);
  assert.equal(patApproach(p,a,()=>false),null);
  assert.equal(patApproach({x:0,z:0},a,unoccupied),null);
  assert.equal(patApproach({x:3,z:2},a,unoccupied),null);
  assert.equal(patApproach(p,{...a,kind:'chicken'},unoccupied),null);
  assert.equal(patApproach(p,{...a,scale:NaN},unoccupied),null);
});

test('cancel a stale path, occupied destination or physical stall without forcing progress',()=>{
  for(const reason of ['turn','walk','occupied','stall']){
    const a=donkey(),hero={pos:{x:1.8,z:0},heading:-Math.PI/2},motion=new Traversal();
    const plan=patApproach(hero.pos,a,unoccupied);
    assert.ok(plan);
    for(const dt of [0,-1,NaN]){
      patStep(plan,hero,dt,unoccupied);
      assert.equal(plan.elapsed,0);
    }
    const world=reason==='stall'?{...flat,move:(p:Vec2)=>p}:flat;
    const goal=patAnchor(a,plan.side);
    for(let i=0;i<90;i++){
      if(i===10){
        if(reason==='turn')a.heading+=.1;
        if(reason==='walk')a.x+=.08;
      }
      const clear=(p:Vec2,q:Vec2)=>reason!=='occupied'||i<10||segmentDistance2(goal,p,q)>.32**2;
      const drive=patStep(plan,hero,1/60,clear);
      if(!drive)break;
      motion.update(1/60,hero,drive,world);
    }
    assert.equal(plan.phase,'blocked');
    assert.ok(distance(hero.pos,goal)>.8);
    assert.equal(patStep(plan,hero,1/60,unoccupied),null);
  }
});

test('braking a running start replans from the actual resting place',()=>{
  const a=donkey(),hero={pos:{x:1.8,z:.35},heading:-Math.PI/2},motion=new Traversal();
  motion.update(.21,hero,{x:0,z:-1,run:true,jump:false},flat);
  const start={...hero.pos},plan=patApproach(start,a,unoccupied);
  assert.ok(plan&&Math.hypot(motion.vx,motion.vz)>4.9);
  for(let i=0;i<360;i++){
    const drive=patStep(plan,hero,1/60,unoccupied);
    if(!drive)break;
    motion.update(1/60,hero,drive,flat);
  }
  assert.equal(plan.phase,'arrived');
  assert.ok(distance(start,plan.path[0])>.30);
  assert.ok(distance(hero.pos,patAnchor(a,plan.side))<.001);
});

test('the four market donkeys have two usable flanks on the rendered Cafarnaum ground',()=>{
  const load=(file:string)=>JSON.parse(readFileSync(new URL('../public/world/'+file,import.meta.url),'utf8'));
  const terrain=new Terrain(load('cafarnaum.json'),decodeHeights(load('cafarnaum-heights.json')));
  const physics=new VillagePhysics(terrain,[],[]),actors=new AnimalSpace();
  const world:TravelSpace={
    support:(x,z,y,standing)=>physics.supportAt(x,z,y,standing),
    ceiling:(x,z,y)=>physics.ceilingAt(x,z,y),
    move:(p,dx,dz,y,s)=>physics.moveBody(p,dx,dz,y,s,(x,z)=>actors.blocks(x,z,p,y,s)),
  };
  // Seed 92471, approved R8 mesh. Replay the exact spawn positions, without
  // simulating the regional crowd and villages again on each test run.
  const herd=[donkey(-13.4,45,.82,.9930496083),donkey(-40.452996,65.924664,3.623014,1.0218401),
    donkey(29.963473,26.05521,5.72294,.89013258),donkey(-38.88674,-29.77468,3.41731,1.0523301)];
  actors.sync(herd);
  for(const a of herd){
    a.y=physics.ground(a.x,a.z);
    supportIncline(a,{inside:terrain.inside.bind(terrain),heightAt:(x,z)=>physics.ground(x,z)});
    const sides=new Set<number>();
    for(let i=0;i<16;i++){
      const t=a.heading+i*Math.PI/8;
      const p={x:a.x+1.75*Math.sin(t),z:a.z-1.75*Math.cos(t)};
      const plan=walk(a,p,t+(i%2)*Math.PI,[1/15,1/60],unoccupied,world);
      sides.add(plan.side);
    }
    assert.equal(sides.size,2);
  }
});

test('mixed frame durations preserve braking room while turning round a tilted shoulder',()=>{
  const a=donkey(80,-10,.309895,.8837377);
  a.incline={pitch:.08220265,roll:.04773534};
  const p={x:80.6152064,z:-9.53630945};
  const plan=walk(a,p,2.19633443,[.008,.017,.04,.01,.065,.095,.033,.013,.11,.007,.1]);
  assert.equal(plan.side,1);
  assert.ok(plan.elapsed<3);
});

test('the uphill hoof cannot be traded for an unsafe shortcut on a steep Bethsaida lane',()=>{
  const a=donkey(5236.92218,-3208.05697,.81481625,1.12015983);
  a.incline={pitch:-.09894235,roll:-.16630102};
  const p={x:a.x-Math.cos(a.heading)*1.75,z:a.z-Math.sin(a.heading)*1.75};
  const plan=walk(a,p,a.heading,[1/15]);
  assert.equal(plan.side,1);
  assert.ok(animalGap(a,plan.path.at(-1)!)>.005);
  assert.ok(plan.path.length>2);
});

test('a low pot between walker and flank leaves a wider walking arc available',()=>{
  const a=donkey(),p={x:1.8,z:0},pot={x:1.3,z:0};
  const clear=(u:Vec2,v:Vec2)=>segmentDistance2(pot,u,v)>=.36**2;
  assert.ok(!clear(p,patAnchor(a,1)));
  const plan=walk(a,p,0,[1/30],clear);
  assert.equal(plan.side,1);
  assert.ok(plan.path.length>2);
});

test('a grazing leg remains walkable after a 7 ms frame followed by a 100 ms frame',()=>{
  const a=donkey(80,-10,.93002018,1.11154046);
  a.incline={pitch:.06456841,roll:.10834182};
  const p={x:81.58984776,z:-9.16697422};
  const plan=walk(a,p,3.8181739,[.008,.017,.04,.01,.065,.095,.033,.013,.11,.007,.1]);
  assert.equal(plan.side,-1);
  assert.ok(plan.elapsed<5);
});
