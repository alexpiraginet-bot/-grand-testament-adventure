import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {world} from '../tools/region-fixture.ts';
import {localPoint} from '../src/dwelling-plan.ts';
import {marketSquare} from '../src/galilee-access.ts';
import {coreRoofSites,regionalRoofSites} from '../src/roof-sites.ts';
import {RegionalGuide} from '../src/galilee-roads-guide.ts';
import {districtStreets} from '../src/districts.ts';
import {buildingPoint,pathIntersects} from '../src/world-layout.ts';
import {footpath} from '../src/cartography-route.ts';
import {residentPlan} from '../src/residents.ts';
import {npcCrossesBox} from '../src/npc-navigation.ts';
import {PEDESTRIAN_RADIUS} from '../src/street-space.ts';
import {roofLayout} from '../src/roof-life-layout.ts';
import {Traversal,type TravelSpace} from '../src/traversal.ts';
import {BODY_RADIUS,BODY_STEP} from '../src/village-physics.ts';
import type {Vec2} from '../src/missions.ts';
import {
  END_FORWARD,HAND_POST,LEAN,PARAPET,RAIL_BURY,RAIL_HALF,RAIL_RADIUS,RUNG_RADIUS,START_BACK,WALL_GAP,
  registerRoofAccess,roofFootprint,roofLadders,rung,type RoofLadder,
} from '../src/roof-access.ts';

const {city,physics,env,network,outside}=world(),{homes}=city;
physics.addMarketCovers(city.market);
for(const t of city.work)physics.addBody(t.box);
const ladders=roofLadders(homes,physics);
registerRoofAccess(physics,ladders);
const distance=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
const close=(a:number,b:number,tol=1e-7)=>assert.ok(Math.abs(a-b)<tol,a+' ≠ '+b);
const walking:TravelSpace={
  move:(p,dx,dz,y,standing)=>physics.moveBody(p,dx,dz,y,standing,outside),
  ceiling:(x,z,y)=>physics.ceilingAt(x,z,y),
  support:(x,z,y,grounded)=>physics.supportAt(x,z,y,grounded),
};

test('the timber rests on rendered ground and the last rung meets the real stone coping',()=>{
  assert.equal(coreRoofSites.length,15);
  assert.equal(ladders.length,regionalRoofSites.length);
  assert.equal(new Set(ladders.map(l=>l.home)).size,ladders.length);
  assert.deepEqual(roofLadders([...homes].reverse(),physics),ladders);
  assert.ok(distance(ladders[0].start,marketSquare)<15);
  assert.ok(RAIL_HALF-RAIL_RADIUS>BODY_RADIUS&&PARAPET<BODY_STEP);
  const occupied=new Set(roofLayout(homes).map(o=>o.home));
  for(const l of ladders){
    const h=homes[l.home],b=h.plan,r=h.roofs[0],head=rung(l,l.count);
    assert.ok(!occupied.has(h.id));
    close(Math.hypot(l.dx,l.dz),1);
    close(l.y,physics.ground(l.x,l.z));
    close(l.start.y,physics.heightAt(l.start.x,l.start.z));
    close(l.end.y,b.y+r.top);
    close(l.rise,l.end.y-l.y);
    close(distance(l.start,l),START_BACK);
    close(distance(head,l.end),END_FORWARD);
    close(l.run/l.count/l.step,LEAN);
    assert.ok(l.step>.285&&l.step<.31&&l.count>=11&&l.count<=15);
    const p=localPoint(b,head.x,head.z);
    close(Math.abs(p.x),b.w/2+WALL_GAP);close(p.z,r.z);
    for(const side of [-1,1]){
      const foot=buildingPoint({...roofFootprint(l),x:l.x,z:l.z},side*RAIL_HALF,0);
      const depth=physics.ground(foot.x,foot.z)-(l.y-RAIL_BURY);
      assert.ok(depth>.04&&depth<.14);
      const post=buildingPoint({...roofFootprint(l),x:head.x,z:head.z},side*RAIL_HALF,0);
      assert.ok(physics.cameraSolid(post.x,head.y+HAND_POST-.02,post.z,.01));
    }
    for(let i=1;i<=l.count;i++){
      const q=rung(l,i);
      close(q.y,l.y+l.step*i);
      close(q.x,l.x+l.dx*l.run*i/l.count);
      close(q.z,l.z+l.dz*l.run*i/l.count);
      assert.ok(physics.cameraSolid(q.x,q.y,q.z,.01));
    }
    close(head.y+RUNG_RADIUS,l.end.y+.238);
  }
});

test('reserve the angled ladder without moving a pedestrian route or blocking the guide',()=>{
  const roads=[...network,...city.towns.flatMap(t=>t.streets)].flatMap(t=>t.points.slice(1).map((p,i)=>({
    ax:t.points[i].x,az:t.points[i].z,bx:p.x,bz:p.z,r:(t.width??4)/2,
  })));
  const paths=[...roads,...city.routes,...city.story,...districtStreets];
  const models=JSON.parse(readFileSync(new URL('../src/data/resident-assets.json',import.meta.url),'utf8'));
  const people=residentPlan(city,models);
  assert.equal(people.length,5824);
  const reserved=[...city.obstacles,...ladders.map(roofFootprint)];
  assert.deepEqual(residentPlan({...city,obstacles:reserved},models),people);
  // A single caravan can assign the same loop to dozens of residents.
  const routes=new Map(people.map(p=>[p.route,p]));
  for(const l of ladders){
    const b=roofFootprint(l);
    assert.ok(!paths.some(s=>pathIntersects(s,b)));
    for(const p of routes.values())for(let i=0;i<p.route.length;i++){
      const q=p.route[i],a=p.route[i-1]??(p.loop?p.route.at(-1)!:q);
      if(npcCrossesBox(a,q,b,PEDESTRIAN_RADIUS))assert.fail('route '+p.id+' / '+l.home);
    }
    // A village footpath has a 720 m radius. For distant towns also
    // check the full road journey to and from the original market.
    const square=city.towns.find(t=>t.homes.includes(homes[l.home]))?.center??marketSquare;
    if(square!==marketSquare)for(const [a,z] of [[marketSquare,l.start],[l.start,marketSquare]]){
      const guide=new RegionalGuide(env,network);
      guide.sync(a,z,0);guide.advance(Infinity);
      assert.ok(guide.usable,'regional route '+l.home);
      assert.equal(guide.gate,null);
      close(distance(guide.points.at(-1)!,z),0);
    }
    for(const [a,z] of [[square,l.start],[l.start,square]]){
      const route=footpath(env,a,z);
      let result=route.next();
      while(!result.done)result=route.next();
      const {points,gate}=result.value;
      assert.equal(gate,null);assert.ok(points.length>1);
      close(distance(points.at(-1)!,z),0);
    }
  }
});

test('the beach and fish market terraces have a clear view over the water',()=>{
  for(const home of [40,433]){
    const l=ladders.find(l=>l.home===home)!,h=homes[home];
    const eye={...buildingPoint(h.plan,0,h.roofs[0].z),y:l.end.y+1.56};
    const lake={x:eye.x,z:eye.z+82,y:.02};
    assert.ok(city.terrain.heightAt(lake.x,lake.z)<-.1);
    assert.equal(physics.ray(eye,lake,.035),1);
    for(let i=1;i<=82;i++){
      const y=eye.y+(lake.y-eye.y)*i/82;
      assert.ok(city.terrain.heightAt(eye.x,eye.z+i)<y);
    }
  }
});

test('the foot of the ladder stops a walker and a normal jump cannot bypass the climb',()=>{
  for(const l of ladders){
    const body={pos:{x:l.start.x,z:l.start.z},heading:Math.atan2(l.dx,-l.dz)};
    const motion=new Traversal(),drive={x:l.dx,z:l.dz,run:true,jump:false};
    motion.reset(body.pos,l.start.y);
    for(let i=0;i<55;i++){
      drive.jump=i===10;
      motion.update(1/30,body,drive,walking);
      assert.ok(distance(l,body.pos)>=BODY_RADIUS+RAIL_RADIUS-1e-5);
    }
    assert.equal(motion.diagnostics().jumps,1);
    assert.ok(motion.standing);
    close(distance(l,body.pos),BODY_RADIUS+RAIL_RADIUS,2e-5);
    close(motion.y,physics.ground(body.pos.x,body.pos.z));
  }
});

test('walk the finished floor, stand on all three parapets and keep the room below usable',()=>{
  for(const l of ladders){
    const h=homes[l.home],b=h.plan,r=h.roofs[0];
    const sample=(x:number,z:number,y=l.end.y)=>{
      const p=buildingPoint(b,x,z);
      close(physics.supportAt(p.x,p.z,l.end.y,true),y);
      return p;
    };
    sample(0,r.z);
    close(physics.supportAt(l.end.x,l.end.z,l.end.y,true),l.end.y);
    for(const side of [-1,1]){
      // In a twin dwelling the dividing wall stands directly under x=0.
      const c=sample(side*b.w/4,r.z);
      assert.ok(!physics.blocked(c.x,c.z));
      close(physics.supportAt(c.x,c.z,b.y,true),b.y);
      close(physics.ceilingAt(c.x,c.z,b.y),b.y+r.bottom);
      sample(side*(b.w/2-.115),r.z,l.end.y+PARAPET);
      const p=sample(side*(b.w/2-.71),r.z);
      for(const [a,z] of [[l.end,p],[p,l.end]]){
        const moved=walking.move(a,z.x-a.x,z.z-a.z,l.end.y,true);
        close(distance(moved,z),0);
      }
    }
    sample(0,-b.d/2+.132,l.end.y+PARAPET);
    sample(0,r.z+r.d/2-.2);
  }
});

function runOff(l:RoofLadder,sign:number,lateral:number,hz:number,speed=1){
  const h=homes[l.home],b=h.plan,r=h.roofs[0];
  const pos=buildingPoint(b,0,r.z+lateral),motion=new Traversal();
  const drive={x:l.dx*sign*speed,z:l.dz*sign*speed,run:speed===1,jump:false};
  const body={pos,heading:Math.atan2(drive.x,-drive.z)};
  motion.reset(pos,l.end.y);
  for(let i=0;i<hz*(speed===1?3:6);i++){
    const near=b.w/2-Math.abs(localPoint(b,pos.x,pos.z).x);
    drive.jump=!motion.airborne&&near<.15;
    motion.update(1/hz,body,drive,walking);
    if(motion.landed){
      assert.equal(motion.diagnostics().jumps,1);
      return {pos,y:motion.y};
    }
  }
  assert.fail('no landing from house '+l.home);
}

test('jump to the street at every terrace and run across the original pairs in either direction',()=>{
  for(const l of ladders){
    // Keep the full-speed street exit on all original terraces. A
    // running jump in the new wards can clear the entire alley. Use
    // a short manual jump to reach the ground beside the ladder.
    const {pos,y}=runOff(l,-1,-1.05,30,l.id<coreRoofSites.length?1:.53);
    assert.equal(physics.at(pos.x,pos.z),null);
    close(y,physics.ground(pos.x,pos.z),.025);
  }
  for(const [a,z] of [[337,338],[338,337],[396,397],[397,396]]){
    const from=ladders.find(l=>l.home===a)!,to=ladders.find(l=>l.home===z)!;
    for(const hz of [14,30,60]){
      const {pos,y}=runOff(from,1,0,hz);
      assert.equal(physics.at(pos.x,pos.z)?.id,to.home);
      assert.ok(y>=to.end.y-1e-7&&y<=to.end.y+PARAPET+1e-7);
    }
  }
});
