import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import type {Vec2} from '../src/missions.ts';
import type {Station} from '../src/market-layout.ts';
import {buildingPoint} from '../src/world-layout.ts';
import {BODY_RADIUS,contact} from '../src/village-physics.ts';
import {headingTo,reach,REACH} from '../src/interactions.ts';
import {wellEdge,wellStep} from '../src/well-edge.ts';
import {Traversal,type TravelSpace} from '../src/traversal.ts';
import {segmentDistance2} from '../src/street-space.ts';
import {roofFootprint,roofLadders,registerRoofAccess} from '../src/roof-access.ts';
import {StreetCrowd} from '../src/residents.ts';
import {LocalTalk} from '../src/local-talk.ts';
import {WellVisit} from '../src/well-visit.ts';
import {MarketPlay} from '../src/market-play.ts';
import {Household} from '../src/household.ts';
import {world} from '../tools/region-fixture.ts';

type Clear=(a:Vec2,b:Vec2)=>boolean;
const distance=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
const angle=(n:number)=>Math.abs(Math.atan2(Math.sin(n),Math.cos(n)));
const clear:Clear=()=>true;
const variable=[.008,.017,.04,.01,.065,.095,.033,.013,.11,.007,.1];
const flat:TravelSpace={
  support:()=>2,ceiling:()=>Infinity,move:(p,x,z)=>({x:p.x+x,z:p.z+z}),
};

function well(rot=0):Station{
  const s={x:12,z:-77,rot};
  return {...s,id:1,name:'Poço',y:2,kind:'well',district:'Praça',merchant:null,canopy:false,
    approach:buildingPoint(s,0,1.54),colliders:[{...s,hx:.832,hz:.832,bottom:1.91,top:2.94},
      ...[-1,1].map(side=>({...buildingPoint(s,.823*side,0),rot,hx:.094,hz:.094,bottom:1.91,top:4.29}))]};
}

function walk(s:Station,start:Vec2,frames:number[],free:Clear=clear,space:TravelSpace=flat){
  const hero={pos:{...start},heading:headingTo(start,s)},motion=new Traversal();
  const plan=wellEdge(start,s,free);
  assert.ok(plan,'no path for '+s.id+' from '+JSON.stringify(start));
  assert.deepEqual(plan.path[0],start);
  assert.deepEqual(plan.goal,buildingPoint(s,0,1.185*plan.side));
  assert.ok(angle(plan.heading-headingTo(plan.goal,s))<1e-8);
  for(let j=1;j<plan.path.length;j++)assert.ok(free(plan.path[j-1],plan.path[j]));
  for(let i=0;i<1300;i++){
    const dt=frames[i%frames.length],p={...hero.pos},yaw=hero.heading;
    const drive=wellStep(plan,hero,dt,free);
    assert.equal(distance(p,hero.pos),0);assert.equal(hero.heading,yaw);
    if(!drive)break;
    assert.ok(!drive.jump&&!drive.run);
    motion.update(dt,hero,drive,space);
    assert.ok(distance(p,hero.pos)<=1.38*dt+1e-7);
    assert.ok(angle(yaw-hero.heading)<=4.6*dt+1e-7);
    assert.ok(motion.standing&&!motion.wet&&!motion.leap);
    assert.ok(free(p,hero.pos));
    // Test the whole chord independently from the route planner.
    const count=Math.max(1,Math.ceil(distance(p,hero.pos)/.007));
    for(let n=1;n<=count;n++)for(const b of s.colliders)
      assert.ok(!contact(p.x+(hero.pos.x-p.x)*n/count,p.z+(hero.pos.z-p.z)*n/count,b,BODY_RADIUS));
  }
  assert.equal(plan.phase,'arrived','well '+s.id+' from '+JSON.stringify(start));
  assert.ok(distance(hero.pos,plan.goal)<=.0006&&angle(hero.heading-plan.heading)<=.001);
  assert.equal(Math.hypot(motion.vx,motion.vz),0);
  assert.equal(wellStep(plan,hero,.04,clear),null);
  return plan;
}

test('both sides, rounded corners and posts use a continuous dry walk at variable frame rates',()=>{
  for(const yaw of [0,Math.PI/2,-Math.PI+.02,4.8])for(const side of [1,-1]){
    const s=well(yaw);
    for(const frames of [[1/15],[1/30],[1/60],[1/120],[.25],variable]){
      for(const [x,z] of [[0,1.185],[0,2.32],[1.06,1.06],[-1.06,1.06],[1.33,.11],[-1.33,.11]]){
        const plan=walk(s,buildingPoint(s,x,side*z),frames);
        assert.equal(plan.side,side);
        if(z<1.15)assert.ok(plan.path.length>2);
      }
    }
  }
});

test('a blocked near edge allows the longer walk behind the well, never a shortcut through stone',()=>{
  const s=well(.64),guard=buildingPoint(s,0,1.185);
  const clearSide:Clear=(a,b)=>segmentDistance2(guard,a,b)>.65**2;
  const start=buildingPoint(s,0,2.16),plan=walk(s,start,variable,clearSide);
  assert.equal(plan.side,-1);
  assert.ok(plan.path.length>=4);
  const back=buildingPoint(s,0,-1.185);
  assert.equal(wellEdge(start,s,(p,q)=>clearSide(p,q)&&segmentDistance2(back,p,q)>.65**2),null);
  assert.equal(wellEdge(s,s,clear),null);
  assert.equal(wellEdge(buildingPoint(s,1.02,0),s,clear),null);
  assert.equal(wellEdge(buildingPoint(s,0,.832+REACH.act+.01),s,clear),null);
  assert.equal(wellEdge(start,{...s,kind:'seat'},clear),null);
  assert.equal(wellEdge({x:Infinity,z:2},s,clear),null);
});

test('paused frames hold; a moving witness, invalid well or stalled feet prevent the draw',()=>{
  for(const reason of ['person','moved','stall']){
    const s=well(),hero={pos:buildingPoint(s,0,2.18),heading:0},motion=new Traversal();
    const plan=wellEdge(hero.pos,s,clear);assert.ok(plan);
    for(const dt of [0,-1,NaN]){
      assert.ok(wellStep(plan,hero,dt,clear));
      assert.equal(plan.elapsed,0);
    }
    const space=reason==='stall'?{...flat,move:(p:Vec2)=>p}:flat;
    for(let i=0;i<90;i++){
      if(i===8&&reason==='moved')s.rot+=.1;
      const drive=wellStep(plan,hero,1/60,(a,b)=>reason!=='person'||i<8||segmentDistance2(plan.goal,a,b)>.64**2);
      if(!drive)break;
      motion.update(1/60,hero,drive,space);
    }
    assert.equal(plan.phase,'blocked');
    assert.ok(distance(hero.pos,plan.goal)>.65);
  }
});

test('a request made in stride brakes before the route is rebuilt at the actual feet',()=>{
  const s=well(),hero={pos:buildingPoint(s,-.92,1.88),heading:Math.PI/2},motion=new Traversal();
  motion.reset(hero.pos,2,false);motion.vx=2.5;
  const start={...hero.pos},plan=wellEdge(hero.pos,s,clear);assert.ok(plan);
  for(let i=0;i<320;i++){
    const dt=1/60,p={...hero.pos},drive=wellStep(plan,hero,dt,clear);
    if(!drive)break;
    motion.update(dt,hero,drive,flat);
    assert.ok(distance(hero.pos,p)<=2.5*dt+1e-7);
  }
  assert.ok(distance(plan.path[0],start)>.06);
  assert.equal(plan.phase,'arrived');
  assert.ok(distance(hero.pos,plan.goal)<=.0006);
});

test('all 46 wells, every available corner, both edges and two bakery guides in the Galilee scene',()=>{
  const {city,physics,terrain,env,outside}=world();
  physics.addMarketCovers(city.market);
  for(const s of city.work)physics.addBody(s.box);
  const ladders=roofLadders(city.homes,physics);registerRoofAccess(physics,ladders);
  const models=JSON.parse(readFileSync('src/data/resident-assets.json','utf8'));
  const crowd=new StreetCrowd({...city,obstacles:[...city.obstacles,...ladders.map(roofFootprint)]},models,false,true);
  crowd.setDensity('max');
  const market=new MarketPlay(city.market,new Household(physics));
  const {ride}=city.harbor;
  const walkable=(s:Station,people:boolean):Clear=>(a,b)=>{
    const n=Math.max(1,Math.ceil(distance(a,b)/.085));
    let last=physics.heightAt(a.x,a.z);
    for(let j=0;j<=n;j++){
      const x=a.x+(b.x-a.x)*j/n,z=a.z+(b.z-a.z)*j/n,y=physics.heightAt(x,z);
      if(y<.25||Math.abs(y-last)>.032||Math.abs(y-s.y)>REACH.rise||terrain.slopeAt(x,z)>.26||
        env.blocked(x,z)||physics.at(x,z)||city.harbor.deckHeight(x,z)!==null||ride.deckHeight(x,z)!==null||
        ride.quayBlocked(x,z)||people&&crowd.occupied(x,z,.306))return false;
      last=y;
    }
    return true;
  };
  const space:TravelSpace={
    support:physics.supportAt.bind(physics),ceiling:physics.ceilingAt.bind(physics),
    move:(p,dx,dz,y,g)=>physics.moveBody(p,dx,dz,y,g,outside),
  };
  const wells=city.market.filter(w=>w.kind==='well');
  assert.equal(wells.length,46);
  let free=0,live=0,otherSide=0;
  for(const s of wells)for(const side of [-1,1]){
    const solo=walkable(s,false),withPeople=walkable(s,true);
    const plan=walk(s,buildingPoint(s,0,side*1.54),[1/30],solo,space);
    assert.equal(plan.side,side);
    const floor=physics.heightAt(plan.goal.x,plan.goal.z)-s.y;
    assert.ok(floor>=-.317&&floor<=.001);
    for(const x of [-1.06,1.06]){
      const p=buildingPoint(s,x,side*1.06);
      if(!solo(p,p))continue;
      free++;
      assert.equal(walk(s,p,variable,solo,space).side,side);
      if(!withPeople(p,p))continue;
      live++;
      if(walk(s,p,variable,withPeople,space).side!==side)otherSide++;
    }
  }
  assert.equal(free,183);assert.equal(live,181);assert.equal(otherSide,1);

  // A two-centimetre corridor between an outer wall and the post at
  // 108 and 206, and a witness competing with the same corner at 64.
  for(const [id,x,z] of [[108,1.15,.308],[206,1.15,-.664],[64,-1.857,0]]){
    const s=city.market[id];
    const path=walk(s,buildingPoint(s,x,z),variable,walkable(s,true),space).path;
    assert.ok(path.length>2);
  }

  // Use the actual assistance to get to the square, hand its *current*
  // pose and velocity to the well controller, then dismiss the guide.
  const hero={pos:{x:-8.86998,z:40.65647},heading:1.45},motion=new Traversal(),dt=1/30;
  const talk=new LocalTalk(hero,()=>crowd),g=crowd.guide;
  const trip=new WellVisit({hero,talk,crowd:()=>crowd,clear:env.clearLine,
    free:p=>!env.blocked(p.x,p.z),notice:()=>{}});
  const together:TravelSpace={...space,move(p,x,z,y,standing){
    const pass=crowd.pass(p,x,z);
    return physics.moveBody(p,pass.x,pass.z,y,standing,(u,v)=>outside(u,v)||crowd.blocks(u,v,p));
  }};
  for(const [id,x,z] of [[3149,-6.622953,37.340573],[164,-6.2082,43.9586]]){
    const r=crowd.people[id],origin={x:r.x,z:r.z},p=hero.pos;
    p.x=x;p.z=z;hero.heading=headingTo(p,r);
    motion.reset(p,env.heightAt(x,z),false);crowd.update(p,0);
    assert.ok(trip.use(String(id)));
    for(let i=0;i<3000&&!trip.diagnostics().wellReached;i++){
      trip.prepare(dt,true,false);
      motion.update(dt,hero,trip.drive(dt),together);
      g.tick(p,dt);
    }
    assert.equal(g.phase,'there');assert.ok(trip.diagnostics().wellReached);
    const s=g.walk!.well;
    const use=trip.options(market.targets(p),motion.y,true)[0];
    assert.equal(use.id,'station:'+s.id);
    assert.ok(reach(use,{...hero,height:motion.y},{clearLine:env.clearLine,deepWater:()=>false}).ok);
    const freePath=walkable(s,true),plan=wellEdge(p,s,freePath);assert.ok(plan);
    for(let i=0;i<200;i++){
      trip.prepare(dt,true,false);
      const drive=wellStep(plan,hero,dt,freePath);
      if(!drive)break;
      motion.update(dt,hero,drive,space);g.tick(p,dt);
      assert.ok(distance(p,r)>.74);
    }
    assert.equal(plan.phase,'arrived');assert.equal(plan.side,1);
    for(let i=0;i<192;i++){
      trip.prepare(dt,true,false);g.tick(p,dt);
      if(i===140)trip.filled(s.id);
    }
    assert.equal(trip.options(market.targets(p),motion.y,true)[0].id,'well:thanks');
    assert.ok(trip.use('thanks'));
    for(let i=0;i<3000&&g.actor;i++)g.tick(p,dt);
    assert.ok(!g.actor&&distance(r,origin)<.001);
  }
  talk.dispose();
});
