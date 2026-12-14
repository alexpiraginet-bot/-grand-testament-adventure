import assert from 'node:assert/strict';
import {test} from 'node:test';
import {AnimalCare,CARE} from '../src/animal-care.ts';
import {stepFauna,type FaunaAgent,type FaunaTerrain} from '../src/fauna-simulation.ts';
import type {Household} from '../src/household.ts';
import {faunaObstacles} from '../src/fauna-steering.ts';
import type {Obstacle} from '../src/world-layout.ts';

const floor:FaunaTerrain={heightAt:()=>2.5,inside:()=>true};
function yard(){
  const a:FaunaAgent={id:'fauna:1:donkey',kind:'donkey',x:0,z:0,y:2.5,scale:1,heading:0,radius:.91,halfHeight:.70,
    homeX:0,homeZ:0,moving:false,speed:0,time:0,phase:1,seed:1234};
  const p={x:0,z:10};
  const notes:string[]=[],animals=[a],work={wall:false};
  const home={bag:{grain:3,water:2},persist:()=>{throw Error('Unexpected inventory write')},say:(v:string)=>notes.push(v),
    physics:{heightAt:()=>2.5,ray:()=>1,clearLine:()=>!work.wall}};
  const care=new AnimalCare(home as unknown as Household,()=>animals);
  return {a,p,animals,care,home,notes,work};
}

test('the real donkey walks to a whistle, stops in reach, and never locks the player into walking',()=>{
  for(const fps of [12,30,90]){
    const {a,p,animals,care,home,notes}=yard(),dt=1/fps;
    assert.ok(care.call(a,p));assert.equal(care.call(a,p),false);
    assert.equal(care.calling,a);
    assert.equal(care.riders({x:0,z:1.63}).length,0);
    assert.deepEqual(care.targets({x:0,z:1.55}),[]);
    let furthest=0;
    for(let n=0;n<fps*22&&care.calling;n++){
      const {x,z}=a;
      care.tick(dt,p);
      stepFauna(animals,floor,()=>false,p,dt);
      assert.equal(care.walkSpeed,null);assert.equal(care.gesture,false);
      assert.ok(Math.hypot(a.x-x,a.z-z)<=1.14*dt);
      furthest=Math.max(furthest,a.z);
    }
    assert.ok(furthest>=8.27&&furthest<8.57);
    assert.equal(care.calling,null);assert.equal(care.diagnostics().reunions,1);
    assert.equal(care.riders(p)[0],a);
    assert.equal(a.care!.leading,false);assert.equal(a.care!.accompanied,true);
    assert.equal(care.canCall(a,p),false);
    assert.match(notes.at(-1)!,/assobio/);
    assert.deepEqual(home.bag,{grain:3,water:2});
  }
});

test('a stopped or out-of-bounds call releases the same animal and preserves subsequent controls',()=>{
  for(const reason of ['left','cancel','culled','timeout']){
    const {a,p,animals,care}=yard();
    assert.ok(care.call(a,p));
    if(reason==='left')p.z=CARE.voiceReach+3.1;
    if(reason==='cancel')care.stopCall();
    if(reason==='culled')animals.length=0;
    if(reason==='timeout')a.care!.halted=6.2;
    care.tick(.02,p);
    assert.equal(care.calling,null);
    assert.equal(care.diagnostics().reunions,0);
    assert.equal(a.care!.leading,false);
    assert.equal(a.care!.path.length,0);
    assert.equal(care.call(a,p),false);
  }
});

test('an impassable stone wall leaves the animal on its own side, without spending a provision',()=>{
  const {a,p,animals,care,home,work}=yard();
  const wall=faunaObstacles([{x:0,z:4.5,hx:70,hz:.22,rot:0} as Obstacle]);
  work.wall=true;assert.ok(care.call(a,p));
  for(let i=0;i<27*15&&care.calling;i++){
    care.tick(1/15,p);stepFauna(animals,floor,wall,p,1/15);
    assert.ok(a.z<4.5-.22-a.radius);
  }
  assert.equal(care.diagnostics().reunions,0);assert.equal(care.calling,null);
  assert.deepEqual(home.bag,{grain:3,water:2});
});

test('no phantom call, no competing claims with food, a mount or a led companion',()=>{
  const {a,p,animals,care}=yard();
  assert.equal(care.canCall({...a},p),false);
  assert.equal(care.canCall(a,{x:0,z:CARE.voiceReach+.01}),false);
  assert.equal(care.canCall(a,{x:NaN,z:5}),false);
  const bird={...a,kind:'chicken' as const,id:'hen',x:1};
  animals.push(bird);assert.equal(care.canCall(bird,p),false);
  const near={x:0,z:1.69};
  const lead=care.targets(near).find(t=>t.label==='Conduzir jumento')!;
  assert.ok(care.use(lead.id,near));
  for(let j=0;j<24;j++)care.tick(.1,near);
  assert.equal(care.canCall(a,p),false);
  care.riding(a,true);
  assert.equal(care.guiding,false);
  care.riding(a,false);
  assert.equal(care.canCall(a,p),false);
  for(let j=0;j<36;j++)care.tick(.1,near);
  assert.ok(care.canCall(a,p));
  a.care!.response='water';a.care!.duration=2;
  assert.equal(care.canCall(a,p),false);
});

test('the largest familiar animal should stop within saddle reach on the same visit',()=>{
  for(const fps of [12,15,25,30,60]){
    const {a,p,animals,care}=yard();
    const dt=1/fps;
    a.scale=1.15;a.radius=.91*a.scale;a.halfHeight=.70*a.scale;p.z=7.4;
    assert.ok(care.call(a,p));
    a.z=p.z-1.807;care.tick(.025,p);
    assert.equal(care.calling,a);assert.equal(care.diagnostics().reunions,0);
    for(let i=0;i<fps*3&&care.calling;i++){
      stepFauna(animals,floor,()=>false,p,dt,{hero:{...p,y:2.5,vx:0,vz:0,clearFor:a}});
      care.tick(dt,p);
    }
    assert.equal(care.diagnostics().reunions,1);
    assert.ok(Math.hypot(p.z-a.z,p.x-a.x,.35)<=1.8);
    assert.ok(care.riders(p).includes(a));
  }
});
