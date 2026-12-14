import {test} from 'node:test';
import assert from 'node:assert/strict';
import {world} from '../tools/region-fixture.ts';
import {distance,doorPin} from '../src/cartography.ts';
import {footpath} from '../src/cartography-route.ts';
import {RoadCruise} from '../src/galilee-cruise.ts';
import {Household} from '../src/household.ts';
import {headingTo,reach} from '../src/interactions.ts';
import {collide} from '../src/market-layout.ts';
import type {Vec2} from '../src/missions.ts';
import {localPoint} from '../src/dwelling-plan.ts';
import {buildingPoint} from '../src/world-layout.ts';
import {coreRoofSites,regionalRoofSites} from '../src/roof-sites.ts';
import {roofLadders,registerRoofAccess,roofFootprint,type RoofLadder} from '../src/roof-access.ts';
import {RoofAscent} from '../src/roof-ascent.ts';
import {aboveStreet} from '../src/roof-visit.ts';
import {Traversal,type TravelSpace} from '../src/traversal.ts';

const {city,physics,env,outside,bodyBlocked}=world(),{homes}=city;
physics.addMarketCovers(city.market);
for(const t of city.work)physics.addBody(t.box);
const ladders=roofLadders(homes,physics);
registerRoofAccess(physics,ladders);
const climb=new RoofAscent(ladders,physics,p=>aboveStreet(physics,p,p.y)||!bodyBlocked(p.x,p.z));
const life=new Household(physics);
const walking:TravelSpace={
  move:(p,dx,dz,y,s)=>physics.moveBody(p,dx,dz,y,s,outside),
  support:physics.supportAt.bind(physics),ceiling:physics.ceilingAt.bind(physics),
};

test('preserve the original IDs, get the same IDs with partial loading and cover each town square',()=>{
  assert.deepEqual(coreRoofSites,[
    [46,1],[7,-1],[11,1],[136,-1],[97,1],[236,1],[337,1],[338,-1],
    [64,-1],[33,1],[73,-1],[396,1],[397,-1],[40,-1],[433,-1],
  ]);
  assert.deepEqual(regionalRoofSites.slice(0,15),coreRoofSites);
  assert.equal(ladders.length,216);
  const partial=roofLadders(homes.filter(h=>h.id%2===0).reverse(),physics);
  assert.deepEqual(partial,ladders.filter(l=>l.home%2===0));
  for(const [id,l] of ladders.entries()){
    const [home,side]=regionalRoofSites[id],b=homes[home].plan;
    assert.equal(l.id,id);assert.equal(l.home,home);
    assert.equal(Math.sign(localPoint(b,l.x,l.z).x),side);
    assert.ok(ladders.every(o=>l===o||distance(l,o)>4));
  }
  for(const town of city.towns){
    const entries=ladders.filter(l=>town.homes.includes(homes[l.home]));
    assert.ok(entries.length>=town.homes.length*.1,town.name);
    assert.ok(entries.some(l=>distance(l.start,town.center)<22),town.name);
  }
});

// Follow the solver's actual legs, including the door of a neighbouring
// courtyard if a long jump landed there. No teleport or forced door state.
function walk(from:Vec2,end:Vec2){
  let p=from;
  for(let n=0;n<4;n++){
    const job=footpath(env,p,end);
    let result=job.next();
    while(!result.done)result=job.next();
    const {points,gate}=result.value;
    assert.ok(points.length);
    const cruise=new RoadCruise();
    cruise.start(points);
    for(let i=0;i<500&&cruise.active;i++){
      p=cruise.step(p,.066,5.2,(a,dx,dz)=>physics.move(a,dx,dz,outside));
    }
    assert.equal(cruise.status,'arrived');
    if(gate===null){
      assert.ok(distance(p,end)<.02);
      return p;
    }
    const t=life.targets(p).find(t=>t.id==='door:'+gate);
    assert.ok(t);
    const hero={pos:p,heading:headingTo(p,t.anchor),height:env.heightAt(p.x,p.z)};
    assert.ok(reach(t,hero,{clearLine:env.clearLine,deepWater:q=>city.terrain.heightAt(q.x,q.z)<-.52}).ok);
    assert.ok(life.use(t.id,p));
    for(let i=0;i<24;i++)physics.step(1/30,p);
  }
  assert.fail('no way out');
}

test('walk from the door, turn around, climb up, descend and walk back to the door',()=>{
  for(const l of ladders){
    const h=homes[l.home],b=h.plan,front=doorPin(h);
    if(l.id>=coreRoofSites.length){
      const foot=roofFootprint(l);
      for(const o of city.obstacles){
        if(o.x===b.x&&o.z===b.z)continue;
        assert.ok(!collide(foot,o,.91),'narrow gap at '+l.home);
      }
    }
    for(const side of [-1,1]){
      const x=l.start.x+.65*side*l.dz,z=l.start.z-.65*side*l.dx;
      assert.ok(!env.blocked(x,z));
      assert.equal(climb.near({x,z,y:env.heightAt(x,z)})?.ladder,l);
    }
    let p=walk(front,l.start);
    for(const up of [true,false]){
      const target=up?l.end:l.start;
      const y=up?env.heightAt(p.x,p.z):l.end.y;
      assert.ok(climb.start({...p,y},Math.atan2(-l.dx,l.dz),l.id));
      assert.equal(climb.up,up);
      for(let i=0;i<200&&climb.active;i++)p=climb.update(1/14)!;
      assert.ok(!climb.active&&distance(p,target)<.001);
    }
    walk(p,front);
  }
});

function recover(l:RoofLadder){
  const h=homes[l.home],b=h.plan,r=h.roofs[0];
  const pos=buildingPoint(b,0,r.z-1.05),motion=new Traversal();
  const body={pos,heading:Math.atan2(-l.dx,l.dz)};
  motion.reset(pos,l.end.y);
  // The full-speed exit can clear the alley. Retain all momentum on
  // landing, then walk back towards the gap alongside the ladder.
  for(let i=0;i<90;i++){
    const near=b.w/2-Math.abs(localPoint(b,pos.x,pos.z).x);
    motion.update(1/30,body,{x:-l.dx,z:-l.dz,run:true,jump:!motion.airborne&&near<.15},walking);
    if(motion.landed)break;
  }
  assert.equal(motion.diagnostics().jumps,1);
  assert.ok(motion.landed);
  const court=()=>{
    const home=physics.at(pos.x,pos.z);
    return home&&motion.standing&&Math.abs(motion.y-home.plan.y)<.025;
  };
  const street=()=>motion.standing&&!physics.at(pos.x,pos.z)&&!env.blocked(pos.x,pos.z)&&
    Math.abs(motion.y-physics.ground(pos.x,pos.z))<.025;
  for(let i=0;i<180;i++){
    const along=(pos.x-l.start.x)*l.dx+(pos.z-l.start.z)*l.dz;
    const speed=Math.hypot(motion.vx,motion.vz);
    if(speed<.35&&(court()||street()&&Math.abs(along)<.16))break;
    const v=court()?0:Math.max(-.59,Math.min(.59,-along*2));
    motion.update(1/30,body,{x:v*l.dx,z:v*l.dz,run:false,jump:false},walking);
  }
  assert.ok(street()||court(),'no ground after jumping off '+l.home);
  const p=walk(pos,l.start);
  assert.ok(climb.near({...p,y:env.heightAt(p.x,p.z)},l.id)?.up);
}

test('a full-speed exit over the ladder side always has a physical return to its base',()=>{
  for(const l of ladders)recover(l);
});
