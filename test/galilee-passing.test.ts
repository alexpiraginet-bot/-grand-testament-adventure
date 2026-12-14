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

test('two neighbours can be passed separately when the second occupies the normal rejoin point',()=>{
  for(const fast of [true,false])for(const offset of [0,.62]){
    const path=[start,{x:2,z:0},{x:5,z:0},{x:12,z:0},{x:220,z:0}];
    const people=[{x:1,z:0},{x:5,z:offset}];
    const wall=(p:Vec2)=>p.z< -1.2||p.z>1.2;
    const c=new RoadCruise(),move=walker(people,wall);
    assert.ok(c.start(path));
    if(fast)assert.ok(c.togglePace());
    let p=start;
    for(let i=0;c.active&&i<2000;i++){
      const q=c.step(p,dt,5.2,move,people);
      assert.ok(dist(p,q)<=5.2*dt*(fast?4:1)+1e-6);
      assert.ok(!wall(q)&&!people.some(r=>dist(q,r)<gap-1e-5));
      p=q;
    }
    assert.equal(c.status,'arrived');
    assert.ok(c.passes>=1&&c.passes<=2);
    assert.ok(dist(p,path.at(-1)!)<1e-6);
  }
});

test('a shorter rejoin preserves the following bend and exact destination',()=>{
  const path=[start,{x:1,z:0},{x:2,z:1},{x:3,z:1},{x:6,z:1},{x:9,z:1}];
  const people=[{x:1,z:0},{x:4.4,z:1}],c=new RoadCruise();
  const move=walker(people),before=structuredClone(path);
  c.start(path);
  let p=start;
  for(let i=0;i<250&&c.active;i++){
    const q=c.step(p,dt,5.2,move,people);
    assert.ok(!people.some(r=>dist(q,r)<gap-1e-5));
    p=q;
  }
  assert.equal(c.status,'arrived');assert.equal(c.passes,2);
  assert.deepEqual(path,before);
  assert.ok(dist(p,path.at(-1)!)<1e-6);
});

test('a later retry can go around the end of a short wall without increasing the query budget',()=>{
  const person={x:1.06,z:0},people=[person],end={x:10,z:0};
  for(const fps of [10,15,30,60])for(const length of [2.39,2.53,2.76,3.1]){
    const wall=(p:Vec2)=>p.z<-.49||p.x>.83&&p.x<1.42&&p.z>.48&&p.z<length;
    const c=new RoadCruise(),move=walker(people,wall);
    c.start([start,end]);
    let p=start,widest=0;
    for(let i=0;i<fps*10&&c.active;i++){
      let calls=0;
      const q=c.step(p,1/fps,5.2,(a,x,z)=>{calls++;return move(a,x,z);},people);
      assert.ok(calls<=181); // One actual advance and up to 180 detour probes.
      assert.ok(dist(p,q)<=5.2/fps+1e-6);
      assert.ok(!wall(q)&&dist(q,person)>=gap);
      widest=Math.max(widest,q.z);p=q;
    }
    assert.equal(c.status,'arrived');assert.equal(c.passes,1);
    assert.ok(widest>length&&dist(p,end)<1e-6);
  }
});
