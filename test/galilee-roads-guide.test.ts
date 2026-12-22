import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {RegionalGuide} from '../src/galilee-roads-guide.ts';
import {roadSection,shortestRoadPath,type GalileeRoad} from '../src/galilee-roads.ts';
import {canWalk,WalkingGuide,type WalkMesh} from '../src/cartography-route.ts';
import {distance} from '../src/cartography.ts';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {buildingPoint,missionRoutes,settlementLayout} from '../src/world-layout.ts';
import {planDwelling} from '../src/dwelling-plan.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import type {Vec2} from '../src/missions.ts';

const road=(from:string,to:string,points:Vec2[]):GalileeRoad=>({from,to,id:from+'-'+to,width:4,points});
const west={x:0,z:0},east={x:1200,z:0};
const line=road('west','east',Array.from({length:13},(_,i)=>({x:i*100,z:0})));
const open:WalkMesh={blocked:()=>false};

test('two independent approaches go around obstacles and share a bounded job',()=>{
  const env={blocked:(x:number,z:number)=>z>5&&z<7&&(Math.abs(x)<2||Math.abs(x-1200)<2)};
  const from={x:0,z:13},to={x:1200,z:14};
  const guide=new RegionalGuide(env,[line]);
  guide.sync(from,to,0);
  assert.ok(guide.pending&&!guide.usable);
  let clock=0;
  assert.equal(guide.advance(1,()=>clock++),false);
  assert.equal(guide.advance(Infinity),true);
  assert.ok(guide.usable&&!guide.pending);
  assert.deepEqual(guide.points[0],from);
  assert.deepEqual(guide.points.at(-1),to);
  assert.ok(guide.points.length>line.points.length+2);
  for(let i=1;i<guide.points.length;i++)assert.ok(canWalk(env,guide.points[i-1],guide.points[i]));
  assert.equal(guide.advance(Infinity),false);
});

test('a bearing never authorizes travel through missing roads or over open water',()=>{
  const far={x:0,z:901};
  const other=road('north','far',[{x:0,z:800},far]);
  for(const network of [[],[line],[other],[line,other]]){
    const guide=new RegionalGuide(open,network);
    assert.deepEqual(shortestRoadPath(network,west,far),[west,far]);
    assert.deepEqual(roadSection(network,west,far),[]);
    guide.sync(west,far,0);guide.advance(Infinity);
    assert.equal(guide.usable,false);
    assert.deepEqual(guide.points,[]);
  }
  // The network is dry but a channel cuts off its eastern approach.
  const guide=new RegionalGuide({blocked:(_,z)=>z>=5&&z<12},[line]);
  guide.sync(west,{x:1200,z:15},0);guide.advance(Infinity);
  assert.equal(guide.usable,false);
  assert.deepEqual(guide.points,[]);
});

test('repinning, leaving the route, progress, arrival and cancellation clear stale paths',()=>{
  const guide=new RegionalGuide(open,[line]);
  guide.sync(west,east,0);
  const near={x:3,z:7},local=new WalkingGuide(open);
  local.sync(west,near,10);local.advance(Infinity);
  guide.sync(west,near,10);guide.advance(Infinity);
  assert.deepEqual(guide.points,local.points);
  guide.sync(west,east,20);guide.advance(Infinity);
  assert.ok(guide.usable);
  guide.sync({x:4,z:0},east,250);
  assert.deepEqual(guide.points[0],{x:4,z:0});
  const outside={x:4,z:4};
  guide.sync(outside,east,500);
  assert.ok(guide.pending&&!guide.usable);
  guide.advance(Infinity);
  assert.deepEqual(guide.points[0],outside);
  guide.sync(east,east,600);
  assert.ok(!guide.pending&&!guide.usable);
  guide.sync(west,east,700);
  guide.sync(west,null,710);
  assert.equal(guide.pending,false);
  assert.deepEqual(guide.points,[]);
});

test('a closed door must be handled locally before joining a distant road',()=>{
  const read=(part:string)=>JSON.parse(readFileSync(new URL('../public/world/cafarnaum'+part+'.json',import.meta.url),'utf8'));
  const t=new Terrain(read(''),decodeHeights(read('-heights')));
  const lot=settlementLayout(t,missionRoutes(t),0,0)[0],h=planDwelling(t,lot,0),b=h.plan;
  const village=new VillagePhysics(t,[h],[]);
  const env:WalkMesh={homes:[h],blocked:(x,z)=>village.blocked(x,z),gateOpen:id=>village.doors.get(id)!.open,
    heightAt:(x,z)=>village.heightAt(x,z),clearLine:(a,b)=>village.clearLine(a,b)};
  const out=(d:number)=>buildingPoint(b,h.gate.x,b.d/2+d);
  const inside=out(-2.3),dest=out(980);
  const highway=road('gate','hill',Array.from({length:16},(_,i)=>out(3+i*977/15)));
  const guide=new RegionalGuide(env,[highway]);
  guide.sync(inside,dest,0);guide.advance(Infinity);
  assert.equal(guide.gate,h.id);
  const stop=guide.points.at(-1)!;
  assert.equal(village.at(stop.x,stop.z),h);
  guide.sync(stop,dest,200);
  assert.equal(guide.hint,'Abra a porta');
  assert.equal(guide.usable,false);
  assert.equal(village.toggle(h.id,stop),'swing');
  village.step(1,stop);
  guide.sync(stop,dest,400);guide.advance(Infinity);
  assert.equal(guide.hint,null);
  assert.ok(guide.usable);
  assert.ok(distance(guide.points.at(-1)!,dest)<1e-5);
});

test('a known market street is reused without searching the entire grid, but tiny trips remain local',()=>{
  let checks=0;
  const guide=new RegionalGuide({blocked:()=>{checks++;return false;}},[line]);
  const next={x:320,z:0};
  guide.sync(west,next,0);guide.advance(Infinity);
  assert.deepEqual(guide.points,[...line.points.slice(0,4),next]);
  assert.ok(checks<10);
  const corner={x:3,z:0};
  guide.sync(west,corner,200);guide.advance(Infinity);
  assert.deepEqual(guide.points,[west,corner]);
  assert.ok(checks>10);
});
