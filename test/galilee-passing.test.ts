import {test} from 'node:test';
import assert from 'node:assert/strict';
import {RoadCruise} from '../src/galilee-cruise.ts';
import type {Vec2} from '../src/missions.ts';
import {PEDESTRIAN_RADIUS} from '../src/street-space.ts';

const gap=PEDESTRIAN_RADIUS+.26,dt=1/30;
const dist=(p:Vec2,q:Vec2)=>Math.hypot(p.x-q.x,p.z-q.z);
const start={x:0,z:0};
function walker(people:Vec2[],wall:(p:Vec2)=>boolean=()=>false){
  return (p:Vec2,x:number,z:number)=>{
    const n=Math.ceil(Math.hypot(x,z)/.105);
    let at=p;
    for(let i=1;i<=n;i++){
      const q={x:p.x+x*i/n,z:p.z+z*i/n};
      if(wall(q)||people.some(r=>dist(q,r)<gap))break;
      at=q;
    }
    return at;
  };
}

test('following the delivery route can walk around pedestrians without changing the drop point',()=>{
  for(const fast of [false,true]){
    const path=[start,{x:1,z:0},{x:3,z:0},{x:7,z:0},{x:11,z:0},{x:12,z:1},{x:219,z:1}];
    const people=[{x:1,z:0},{x:2,z:-.55},{x:4,z:0},{x:7.1,z:.12}];
    const wall=(p:Vec2)=>p.z<-.88||p.z>1.88;
    const c=new RoadCruise();
    assert.ok(c.start(path));
    if(fast)assert.ok(c.togglePace());
    let p=start,side=0,furthest=0;
    for(let i=0;c.active&&i<2000;i++){
      const q=c.step(p,dt,5.2,walker(people,wall),people);
      assert.ok(dist(q,p)<=5.2*dt*(fast?4:1)+1e-6);
      assert.ok(!wall(q)&&!people.some(r=>dist(r,q)<gap-1e-5));
      if(q.x<9)side=Math.max(q.z,side);
      if(q.x>furthest)furthest=q.x;
      if(c.remaining>93)assert.equal(c.accelerated,fast);
      p=q;
    }
    assert.equal(c.status,'arrived');
    assert.ok(c.passes>0&&side>.62&&furthest>218);
    assert.ok(dist(p,path.at(-1)!)<1e-5);
    c.cancel();assert.equal(c.passes,0);assert.equal(c.waiting,false);
  }
});

test('an occupied drop point waits for the other person to leave',()=>{
  const dest={x:1.3,z:0},people=[dest],c=new RoadCruise();
  c.start([start,dest]);
  let p=start;
  for(let i=0;i<84;i++)p=c.step(p,dt,5.2,walker(people),people);
  assert.equal(c.waiting,true);assert.equal(c.passes,0);assert.equal(c.active,true);
  assert.ok(dist(p,dest)>=gap);
  people.pop();
  for(let i=0;c.active&&i<30;i++)p=c.step(p,dt,5.2,walker(people),people);
  assert.equal(c.status,'arrived');assert.equal(c.waiting,false);
  assert.ok(dist(p,dest)<1e-7);
});

test('a narrow lane never lets a bypass walk through a house or through a neighbour',()=>{
  const people=[{x:1.4,z:0}],c=new RoadCruise();
  const move=walker(people,p=>Math.abs(p.z)>.46);
  c.start([start,{x:10,z:0}]);
  let p=start;
  for(let i=0;i<215;i++)p=c.step(p,dt,5.2,move,people);
  assert.equal(c.status,'blocked');assert.equal(c.passes,0);
  assert.equal(c.waiting,false);assert.ok(p.x<.81&&p.z===0);
});

test('a stationary wall cannot trigger a detour with only distant pedestrians',()=>{
  const people=[{x:4,z:0}],c=new RoadCruise();
  const move=walker(people,p=>p.x>=1);
  c.start([start,{x:10,z:0}]);
  let p=start;
  for(let i=0;i<64;i++)p=c.step(p,dt,5.2,move,people);
  assert.equal(c.status,'blocked');assert.equal(c.passes,0);
  assert.ok(p.x<1&&p.z===0);
});
