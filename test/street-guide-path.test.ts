import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {test} from 'node:test';
import {wellWalk,type WellWalk} from '../src/street-guide-path.ts';
import {StreetSpace,segmentDistance2,squared} from '../src/street-space.ts';
import {StreetNeighbours} from '../src/street-neighbours.ts';
import {StreetCrowd,type Resident} from '../src/residents.ts';
import {cargoFor} from '../src/street-cargo.ts';
import {Terrain,type WorldMeta} from '../src/terrain.ts';
import {buildingPoint,type Obstacle} from '../src/world-layout.ts';
import type {Station} from '../src/market-layout.ts';
import type {Vec2} from '../src/missions.ts';
import {headingTo,reach} from '../src/interactions.ts';
import {Household} from '../src/household.ts';
import {MarketPlay} from '../src/market-play.ts';
import {roofFootprint,roofLadders,registerRoofAccess} from '../src/roof-access.ts';
import {world} from '../tools/region-fixture.ts';

const dist=(a:Vec2,b:Vec2)=>Math.sqrt(squared(a,b));
function station(x:number,z:number,id=0,rot=0):Station{
  const base={x,z,rot};
  return {...base,id,kind:'well',name:'Poço',y:1,merchant:null,canopy:false,district:'Feira',
    approach:buildingPoint(base,0,1.54),colliders:[{...base,hx:.832,hz:.832,bottom:.91,top:1.95}]};
}
function scene(market:Station[],extra:Obstacle[]=[]){
  const meta={n:321,size:320,step:1,points:{start:[130,130],simao:[130,120],beach:[120,120]}} as WorldMeta;
  const terrain=new Terrain(meta,new Int16Array(321**2).fill(100));
  const obstacles=[...extra,...market.flatMap(s=>s.colliders)];
  const space=new StreetSpace({terrain,market,obstacles,homes:[],routes:[]});
  return {space,terrain};
}
function verify(walk:WellWalk,start:Vec2,space:StreetSpace){
  const {path,well,length}=walk;
  assert.deepEqual(path[0],{x:start.x,z:start.z});
  assert.ok(path.length>=3&&length>=4&&length<=105&&dist(start,well)<=65);
  const seat=path.at(-1)!,goal=path.at(-2)!,before=path.at(-3)!;
  assert.ok(dist(well.approach,goal)<=.531);
  assert.ok(dist(goal,seat)>=1.4&&dist(goal,seat)<=1.85&&dist(well.approach,seat)>=1.35);
  assert.ok(space.clear(seat,seat)&&space.clear(seat,well.approach,true));
  const dot=(goal.x-before.x)*(seat.x-goal.x)+(goal.z-before.z)*(seat.z-goal.z);
  assert.ok(dot>=-.5*dist(goal,before)*dist(seat,goal)-1e-8,'no U-turn into the follower');
  let sum=0;
  for(let i=1;i<path.length;i++){
    const a=path[i-1],b=path[i];
    assert.ok(space.clear(a,b,true)&&space.clear(b,a,true));
    assert.ok(dist(a,b)>0&&dist(a,b)<=5.500001);
    sum+=dist(a,b);
  }
  assert.ok(Math.abs(length-sum)<1e-7);
}

test('a moving neighbour leaves a snapshot, a side to wait on and a free point at the bucket',()=>{
  const well=station(10,5,2,.52),other=station(23,12,4),market=[other,well];
  const {space}=scene(market),start={x:-10,z:5};
  const first=wellWalk(start,market,space);
  assert.ok(first);
  verify(first,start,space);
  assert.equal(first.well,well);
  assert.deepEqual(market,[other,well]);
  assert.deepEqual(first,wellWalk(start,market,space));
  start.x++;
  assert.equal(first.path[0].x,-10);
  assert.notEqual(first.path.at(-2),well.approach);
});

test('an oblique thin barrier and a resident are avoided along the full swept path',()=>{
  const well=station(12,0),market=[well],start={x:-12,z:1.54};
  const wall={x:.2,z:0,hx:.003,hz:4,rot:.22};
  const {space}=scene(market,[wall]);
  const other={x:-3,z:4};
  const avoid=(a:Vec2,b:Vec2)=>segmentDistance2(other,a,b)<.74**2;
  assert.equal(space.clear(start,well.approach,true),false);
  const walk=wellWalk(start,market,space,avoid);
  assert.ok(walk);
  verify(walk,start,space);
  for(let i=1;i<walk.path.length;i++)assert.ok(!avoid(walk.path[i-1],walk.path[i]));
  const closed=scene(market,[{...wall,hz:57,rot:0}]);
  assert.equal(wellWalk(start,market,closed.space),null);
});

test('the nearest blocked well cannot hide a second reachable one',()=>{
  const start={x:0,z:0},near=station(8,0),far=station(-15,4,1),market=[near,far];
  const {space}=scene(market);
  const avoid=(a:Vec2,b:Vec2)=>segmentDistance2(near.approach,a,b)<.72**2;
  const walk=wellWalk(start,market,space,avoid);
  assert.ok(walk);
  verify(walk,start,space);
  assert.equal(walk.well,far);
  assert.equal(wellWalk(start,market,space,()=>true),null);
});

test('a path must work in both directions and cannot cut across water',()=>{
  const well=station(10,0),market=[well],start={x:-10,z:2};
  const {space,terrain}=scene(market);
  const clear=space.clear.bind(space);
  space.clear=(a,b,vendor)=>!(a.x>0&&b.x<=0)&&clear(a,b,vendor);
  assert.equal(wellWalk(start,market,space),null);
  space.clear=clear;
  assert.ok(wellWalk(start,market,space));
  for(let j=0;j<terrain.n;j++)terrain.h[j*terrain.n+160]=-2;
  assert.equal(wellWalk(start,market,space),null);
});

test('reject missing, near, distant, invalid and unreachable high services',()=>{
  const origin={x:0,z:0};
  for(const m of [[],[station(3.99,0)],[station(65.1,0)],[{...station(9,0),y:2}],
    [{...station(8,0),kind:'seat' as const}],[station(NaN,0)]]){
    assert.equal(wellWalk(origin,m,scene(m).space),null);
  }
  const market=[station(9,0)];
  assert.equal(wellWalk({x:NaN,z:0},market,scene(market).space),null);
});

test('the six real squares let free-handed neighbours lead to water and walk back',()=>{
  const {physics,city,outside}=world();
  physics.addMarketCovers(city.market);
  for(const work of city.work)physics.addBody(work.box);
  const ladders=roofLadders(city.homes,physics);
  registerRoofAccess(physics,ladders);
  const plan={...city,obstacles:[...city.obstacles,...ladders.map(roofFootprint)]};
  const models=JSON.parse(readFileSync('src/data/resident-assets.json','utf8'));
  const crowd=new StreetCrowd(plan,models,false,true);
  const space=new StreetSpace(plan),people=new StreetNeighbours();
  for(const a of crowd.people)people.add(a);
  const life=new Household(physics),service=new MarketPlay(city.market,life);
  // Neighbour 289 formerly doubled back into the follower. The last three
  // need longer detours when there is only one well in their neighbourhood.
  for(const [id,expected] of [[163,47],[3254,181],[247,207],[3382,246],[3416,271],
    [3461,300],[289,300],[1790,207],[1766,207],[2527,271]]){
    const r=crowd.people.find(v=>v.id===id)!;
    assert.ok(r&&!r.deck&&!r.station&&!r.loop&&r.partner===null&&!cargoFor(r));
    const nearby:Resident[]=[];
    const avoid=(a:Vec2,b:Vec2)=>{
      people.collect({x:(a.x+b.x)/2,z:(a.z+b.z)/2},dist(a,b)/2+.74,nearby);
      return nearby.some(other=>other!==r&&segmentDistance2(other,a,b)<.74**2);
    };
    const walk=wellWalk(r,city.market,space,avoid);
    assert.ok(walk);
    verify(walk,r,space);
    assert.equal(walk.well.id,expected);
    const path=walk.path,hero=path.at(-2)!,guide=path.at(-1)!;
    for(const route of [path,path.slice().reverse()]){
      for(let i=1;i<route.length;i++){
        const a=route[i-1],b=route[i],n=Math.ceil(dist(a,b)/.1);
        assert.ok(!avoid(a,b));
        let p=a;
        for(let j=1;j<=n;j++){
          const q={x:a.x+(b.x-a.x)*j/n,z:a.z+(b.z-a.z)*j/n};
          assert.ok(space.clear(p,q,true));
          p=physics.move(p,q.x-p.x,q.z-p.z,outside);
          assert.ok(dist(p,q)<.0001);
        }
      }
    }
    const t=service.targets(hero).find(v=>v.id==='station:'+expected)!;
    assert.equal(t.label,'Tirar água');
    assert.ok(reach(t,{pos:hero,heading:headingTo(hero,guide),height:physics.heightAt(hero.x,hero.z)},
      {clearLine:(a,b)=>physics.clearLine(a,b),deepWater:p=>physics.ground(p.x,p.z)<.1}).ok);
    life.bag.water=0;
    assert.ok(service.use(expected));
    assert.equal(life.bag.water,6);
    service.tick(2);
  }
});
