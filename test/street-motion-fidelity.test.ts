import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {Scene} from 'three/webgpu';
import {terrain,homes,stations,boxes,maps} from '../tools/quarter/fixture.ts';
import {missionRoutes,buildingPoint} from '../src/world-layout.ts';
import {yards} from '../src/districts.ts';
import {STEP_RUN,STEP_WIDTH} from '../src/dwelling-plan.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {plantVillage} from '../src/grove-layout.ts';
import {townLife} from '../src/town-life-layout.ts';
import {workSites} from '../src/handwork-layout.ts';
import {setupHarbor} from '../src/harbor.ts';
import {StreetCrowd,type Resident,type Wardrobe} from '../src/residents.ts';
import {StreetMotion} from '../src/street-motion.ts';
import {StreetNeighbours} from '../src/street-neighbours.ts';
import {StreetSpace,squared,segmentDistance2} from '../src/street-space.ts';
import type {Vec2} from '../src/missions.ts';

const empty=new StreetSpace({terrain,routes:[],homes:[],market:[],obstacles:[]});
function walker(id:number,...positions:[number,number][]):Resident{
  const route=positions.map(([x,z])=>({x:x+10,z:z-25}));
  return {...route[0],id,y:empty.height(route[0]),model:0,palette:0,occupation:0,
    height:1.73,build:1,heading:Math.PI/2,look:0,gesture:'idle',phase:1.3,
    time:0,lod:0,station:null,purpose:'neighbour',deck:false,pace:1,route,
    next:route.length>1?1:0,partner:null,watch:null,attention:0,greeted:false,
    stride:0,speed:0,stuck:0,wait:0,direction:1,detour:null,retry:0};
}

function lane(a:Resident,b:Resident){
  const index=new StreetNeighbours();
  index.add(a);index.add(b);
  const sim=new StreetMotion(empty,index,[a,b],undefined);
  return (dt:number,p:Vec2={x:2,z:-27},eye?:Vec2)=>{
    sim.frame(p,dt,[],eye);
    for(const r of [a,b]){
      const last={x:r.x,z:r.z};
      sim.update(r,dt,squared(p,r));
      assert.ok(squared(r,last)<=(1.57*dt)**2+1e-9);
      assert.ok(squared(a,b)>.74**2);
      assert.ok(index.blocked(r.x,r.z,.05));
    }
  };
}

test('a blocked short errand approaches, waits and returns without orbiting its occupied stop',()=>{
  for(const dt of [.1,1/24,1/60]){
    const a=walker(0,[0,0],[2.35,0]),b=walker(1,[1.82,0]);
    const tick=lane(a,b);
    let approach=0,returned=false;
    for(let i=0;i<20/dt;i++){
      tick(dt);
      approach=Math.max(approach,a.x-a.route[0].x);
      assert.equal(a.z,a.route[0].z);
      if(approach>.9&&squared(a,a.route[0])<.01)returned=true;
    }
    assert.ok(approach>.9&&approach<1.09&&returned);
    assert.equal(squared(b,b.route[0]),0);
  }
});

test('a walker completes the last steps beside a partner at a reachable stop',()=>{
  // Just outside the occupied-stop radius, but inside the predictive pass radius.
  const a=walker(0,[0,0],[2.35,0]),b=walker(1,[1.72,.55]);
  a.partner=b.id;b.partner=a.id;
  const tick=lane(a,b);
  let reached=false,returned=false;
  for(let i=0;i<600;i++){
    tick(.05);
    if(squared(a,a.route[1])<.01)reached=true;
    if(reached&&squared(a,a.route[0])<.01)returned=true;
  }
  assert.ok(reached&&returned);
});

test('approaching pedestrians can pass each other and finish both walks',()=>{
  for(const dt of [.1,1/24,1/60]){
    const a=walker(0,[0,0],[6,0]),b=walker(1,[6,0],[0,0]);
    b.heading=-Math.PI/2;
    const tick=lane(a,b);
    let first=false,second=false;
    for(let i=0;i<15/dt;i++){
      tick(dt);
      first||=squared(a,a.route[1])<.01;
      second||=squared(b,b.route[1])<.01;
    }
    assert.ok(first&&second);
  }
});

test('a crossing walker leaves the camera clear, goes back and resumes after a camera turn',()=>{
  for(const dt of [.1,1/24,1/60]){
    const a=walker(0,[0,0],[4,0],[7.1,0]);
    const tick=lane(a,walker(1,[0,-3]));
    const player={x:15.1,z:-22.5},eye={x:15.1,z:-27.5};
    let gotClose=false,returned=false,passed=false;
    for(let i=0;i<18/dt;i++){
      tick(dt,player,eye);
      assert.ok(segmentDistance2(a,player,eye)>.49**2);
      if(a.x>14)gotClose=true;
      if(gotClose&&a.x<10.2)returned=true;
    }
    for(let i=0;i<22/dt;i++){
      tick(dt,player,{x:15.1,z:-18.1});
      if(a.x>17)passed=true;
    }
    assert.ok(returned&&passed);
  }
});

// Include the actual door approaches, workshop tables, trees and protected
// quest paths. Omitting any of them changes the deterministic street plan.
function district(){
  const physics=new VillagePhysics(terrain,homes,boxes.slice(homes.length));
  const routes=missionRoutes(terrain),point=([x,z]:number[])=>({x,z});
  const life=townLife({terrain,start:point(terrain.meta.points.start),beach:point(terrain.meta.points.beach),
    routes,plans:homes.map(h=>h.plan),boxes,margin:60});
  const story=life?.keepClear??[],keep=[...routes,...story];
  const physical=[...boxes,...homes.map(h=>{
    const b=h.plan,d=STEP_RUN*h.steps.length+.52;
    return {...buildingPoint(b,h.gate.x,b.d/2+d/2),rot:b.rot,hx:STEP_WIDTH/2,hz:d/2};
  })];
  const harbor=setupHarbor(new Scene(),terrain,maps,true);
  const work=workSites({terrain,physics,homes,stations,keep,obstacles:physical});
  const blocked=[...physical,...work.map(t=>t.box),...harbor.obstacles];
  const obstacles=[...blocked,...plantVillage(terrain,keep,blocked,true).trunks];
  return {terrain,routes,homes,work,story,obstacles,market:stations,harbor};
}

test('maximum activity keeps short errands moving around the well and wheat yard without clipping',()=>{
  const city=district(),space=new StreetSpace(city);
  const models:Wardrobe[]=JSON.parse(readFileSync(new URL('../src/data/resident-assets.json',import.meta.url),'utf8'));
  for(const p of [yards[1],yards[3]]){
    const crowd=new StreetCrowd(city,models,false,true),eye={x:p.x,z:p.z-4.4};
    crowd.setDensity('max');crowd.update(p,0,[],eye);
    assert.equal(crowd.limit,240);assert.equal(crowd.range,118);
    assert.equal(crowd.near.length,240);
    // Mirror all bodies in a separate grid, including people outside the
    // simulation budget. Test both the path of each step and final spacing.
    const grid=new StreetNeighbours(),touching:Resident[]=[];
    const traces=crowd.people.map(r=>{
      const last={...r};grid.add(last);
      return {last,walk:0,still:0,turns:0,direction:r.direction};
    });
    const dt=.05,seconds=50;
    for(let i=0;i<seconds/dt;i++){
      crowd.update(p,dt,[],eye);
      for(const r of crowd.near){
        const t=traces[r.id],distance=Math.sqrt(squared(t.last,r));
        if(!r.deck&&!r.station)assert.ok(!space.blocked(t.last,r));
        t.walk+=distance;
        if(t.direction!==r.direction)t.turns++;
        t.direction=r.direction;
        t.still=distance<1e-5?t.still+dt:0;
        if(r.route.length>1)assert.ok(t.still<18,'blocked pedestrian '+r.id);
        grid.move(t.last,r);
      }
      for(const r of crowd.near)assert.equal(grid.collect(traces[r.id].last,.74,touching).length,0);
    }
    const walkers=crowd.people.filter(r=>r.route.length>1&&r.time>=seconds-.1);
    assert.ok(walkers.length>100);
    for(const r of walkers){
      const t=traces[r.id];
      assert.ok(t.walk>1,'inactive pedestrian '+r.id);
      if(r.route.length===2)assert.ok(t.turns>0,'repeatedly sidestepping pedestrian '+r.id);
    }
  }
});
