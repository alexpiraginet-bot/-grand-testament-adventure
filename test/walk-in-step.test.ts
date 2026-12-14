import {test} from 'node:test';
import assert from 'node:assert/strict';
import type {Vec2} from '../src/missions.ts';
import {segmentDistance2,squared} from '../src/street-space.ts';
import {Traversal,type Walker,type TravelSpace} from '../src/traversal.ts';
import {WalkInStep} from '../src/walk-in-step.ts';

const p=(x:number,z=0):Vec2=>({x,z});
const gap=(a:Vec2,b:Vec2)=>Math.sqrt(squared(a,b));
const idle={x:0,z:0,run:false,jump:false};
type Clear=(a:Vec2,b:Vec2)=>boolean;

function street(start=p(-1.74),clear:Clear=()=>true,collision:Clear=clear){
  const hero:Walker={pos:{...start},heading:Math.PI/2},guide={x:0,z:0,heading:Math.PI/2};
  const assist=new WalkInStep(),motion=new Traversal();
  const stats={penetrations:0,probes:0,peak:0,turn:0,speed:0,minimum:Infinity};
  const world:TravelSpace={
    support:()=>2,ceiling:()=>Infinity,
    move(a,x,z){
      const b=p(a.x+x,a.z+z);
      if(!collision(a,b)||segmentDistance2(guide,a,b)<.6**2){stats.penetrations++;return a;}
      return b;
    }
  };
  motion.reset(hero.pos,2);
  assist.start(hero.pos,guide);
  const step=(dt:number,next?:Vec2,destination?:Vec2)=>{
    const before={...hero.pos},angle=hero.heading;
    if(next&&gap(next,guide)>0){
      guide.heading=Math.atan2(next.x-guide.x,guide.z-next.z);
      Object.assign(guide,next);
    }
    let n=0;
    const drive=assist.update(hero.pos,guide,dt,(a,b)=>{n++;return clear(a,b);},destination);
    assert.deepEqual(hero.pos,before);
    assert.equal(drive.jump||drive.run,false);
    assert.ok(Math.hypot(drive.x,drive.z)<=1.00001);
    motion.update(dt,hero,drive,world);
    if(dt>0){
      stats.minimum=Math.min(stats.minimum,gap(hero.pos,guide));
      stats.probes+=n;stats.peak=Math.max(stats.peak,n);
      stats.turn=Math.max(stats.turn,Math.abs(angle-hero.heading)/dt);
      stats.speed=Math.max(stats.speed,gap(before,hero.pos)/dt);
    }
    return drive;
  };
  return {hero,guide,step,assist,motion,stats};
}

test('a real Traversal eases into the walk, stays behind and stops when the guide waits',()=>{
  for(const hz of [12,30,60,120]){
    const {step,hero,guide,stats,motion,assist}=street(),h=1/hz;
    for(let i=0;i<hz;i++)assert.deepEqual(step(h),idle);
    let speed=0;
    for(let i=1;i<=12*hz;i++){
      const moving=i<=hz*5||i>hz*7;
      step(h,moving?p(guide.x+1.32*h):undefined);
      const velocity=Math.hypot(motion.vx,motion.vz);
      assert.ok(velocity-speed<=3.11*h);
      assert.ok(hero.pos.x<guide.x&&assist.gap>=1.5&&assist.gap<=2.2);
      if(i===7*hz)assert.equal(velocity,0);
      if(i>10*hz){
        assert.ok(Math.abs(velocity-1.32)<.025);
        assert.ok(Math.abs(hero.pos.z)>.24&&Math.abs(hero.pos.z)<.4);
      }
      speed=velocity;
    }
    assert.equal(assist.blocked,false);
    assert.ok(stats.peak<=3&&stats.penetrations===0&&stats.turn<4.36);
  }
});

test('a tight switchback follows swept segments around both walls, with no physical corrections',()=>{
  // The wall extends west to x=6.9. The second one extends east from .65.
  const free:Clear=(a,b)=>{
    const outside=(x:number,z:number,sign:number)=>{
      const lo=Math.min(a.z,b.z),hi=Math.max(a.z,b.z);
      if(hi<z||lo>z+2.04)return true;
      const at=(w:number)=>a.x+(b.x-a.x)*(w-a.z)/(b.z-a.z);
      const u=a.z===b.z?a.x:at(Math.max(lo,z));
      const v=a.z===b.z?b.x:at(Math.min(hi,z+2.04));
      return (u-x)*sign>0&&(v-x)*sign>0;
    };
    return outside(6.9,.18,1)&&outside(.65,2.62,-1);
  };
  for(const hz of [12,60]){
    const {step,guide,hero,stats,assist}=street(p(-1.7),free);
    for(const b of [p(7),p(7,2.44),p(.5,2.44),p(.5,4.9),p(9,4.9)]){
      while(gap(b,guide)>1e-6){
        const f=Math.min(1,1.32/hz/gap(b,guide));
        step(1/hz,p(guide.x+(b.x-guide.x)*f,guide.z+(b.z-guide.z)*f));
      }
    }
    assert.equal(stats.penetrations,0);
    assert.equal(assist.blocked,false);
    assert.ok(hero.pos.z>4.66&&hero.pos.x>6.7&&hero.pos.x<7.6);
    assert.ok(stats.speed<=2.321&&stats.minimum>1.2&&stats.turn<4.36);
  }
});

test('a new bystander on a footprint is circled and the forward trail resumes',()=>{
  let occupied=false,across=0;
  const clear:Clear=(a,b)=>!occupied||segmentDistance2(p(5),a,b)>.82**2;
  const {step,hero,guide,stats,assist}=street(p(-1.74),clear);
  for(let i=0;i<30*15;i++){
    if(guide.x>5.05)occupied=true;
    step(1/30,p(guide.x+1.32/30));
    if(Math.abs(hero.pos.x-5)<.1)across=Math.max(across,Math.abs(hero.pos.z));
  }
  assert.ok(across>.81&&hero.pos.x>17.8&&assist.gap<2.2);
  assert.equal(stats.penetrations,0);
  assert.equal(assist.blocked,false);
  assert.ok(stats.peak<=30&&stats.probes<3*30*15);
});

test('an obstructed route releases even when a physical collision was missing from the preview',()=>{
  for(const hidden of [false,true]){
    const wall:Clear=(_a,b)=>b.x<3;
    const {step,hero,guide,assist,stats}=street(p(-1.74),hidden?()=>true:wall,wall);
    for(let i=0;i<12*30&&!assist.blocked;i++){
      step(1/30,gap(guide,hero.pos)<4.5?p(guide.x+1.32/30):undefined);
      const held=assist.blockedSeconds;
      if(held>1){assert.deepEqual(step(0),idle);assert.equal(assist.blockedSeconds,held);}
    }
    assert.ok(assist.blocked&&assist.blockedSeconds>=2.7&&hero.pos.x<3);
    if(!hidden)assert.equal(stats.penetrations,0);
    assert.deepEqual(step(.05),idle);
    assist.reset();
    assert.ok(!assist.arrived&&!assist.blocked&&assist.gap===0);
    assert.deepEqual(step(.05),idle);
  }
});

test('the service approach settles only after standing still, and stays settled through a turn',()=>{
  for(const hz of [15,60,120]){
    const {step,hero,guide,motion,assist,stats}=street(),h=1/hz;
    for(let i=0;i<6*hz;i++)step(h,p(guide.x+1.32*h));
    const goal=p(guide.x-.5,1.26);
    let still=0;
    for(let i=0;i<3*hz&&!assist.arrived;i++){
      const before={...hero.pos};
      step(h,undefined,goal);
      still=gap(hero.pos,before)<.025*h?still+h:0;
    }
    assert.ok(assist.arrived&&still>=.1&&gap(hero.pos,goal)<.16);
    assert.equal(Math.hypot(motion.vx,motion.vz),0);
    assert.equal(stats.penetrations,0);
    const position={...hero.pos};
    for(let i=0;i<hz;i++)assert.deepEqual(step(h,p(guide.x+.01),p(0)),idle);
    assert.deepEqual(hero.pos,position);
  }
});

test('a discontinuity never drives the hero to a stale or invalid mark',()=>{
  const {assist,step,guide,hero}=street();
  assert.deepEqual(step(.016,p(100)),idle);
  assert.equal(assist.blocked,true);
  assist.start(hero.pos,guide);guide.heading=NaN;
  assert.deepEqual(step(.016),idle);
  assert.equal(assist.blocked,true);
  assist.start(hero.pos,p(0));
  assert.equal(assist.blocked,false);
});

test('a diagonal approach in Corazim can slip past a stationary guide at the side of the well',()=>{
  // The measured segment passes 88 cm from the guide. A radial brake at
  // 92 cm used to leave the walker nearly two metres from the bucket.
  const {step,assist,hero,stats}=street(p(1.16824,.92058));
  const goal=p(.34168,-1.78848);
  for(let i=0;i<15*5&&!assist.arrived;i++)step(1/15,undefined,goal);
  assert.ok(assist.arrived&&gap(hero.pos,goal)<.16);
  assert.ok(stats.minimum>.84&&stats.minimum<.92);
  assert.equal(stats.penetrations,0);
});

test('an occupied bucket cannot be reached by pushing past the guide',()=>{
  const {step,assist,stats}=street(p(-1.72),(_a,b)=>b.z<.41);
  const goal=p(-1.3,1.1);
  for(let i=0;i<5*30&&!assist.blocked;i++)step(1/30,undefined,goal);
  assert.ok(assist.blocked&&!assist.arrived);
  assert.ok(stats.minimum>1.2&&stats.penetrations===0);
});
