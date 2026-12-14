// Full walking/hauling loop on the real Galilee grid, without a GPU.
// Run from the project root with node tools/check_well_region.ts [--pull] [--hz=30].
// Only the hero's starting position beside each prospective guide is staged.
// Other residents move throughout the visit. Fauna is checked separately.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {world} from './region-fixture.ts';
import {roofFootprint,roofLadders,registerRoofAccess} from '../src/roof-access.ts';
import {StreetCrowd} from '../src/residents.ts';
import {StreetSpace} from '../src/street-space.ts';
import {wellWalk} from '../src/street-guide-path.ts';
import {headingTo,reach,REACH} from '../src/interactions.ts';
import {Traversal,type TravelSpace} from '../src/traversal.ts';
import {Household} from '../src/household.ts';
import {MarketPlay} from '../src/market-play.ts';
import {LocalTalk} from '../src/local-talk.ts';
import {WellVisit} from '../src/well-visit.ts';
import {WellDraw} from '../src/well-draw.ts';
import {WELL_DRAW} from '../src/well-winch.ts';
import type {Station} from '../src/market-layout.ts';
import type {Vec2} from '../src/missions.ts';

const hz=Number(process.argv.find(v=>v.startsWith('--hz='))?.slice(5)??15);
assert.ok(hz>=8&&hz<=120);
const pull=process.argv.includes('--pull'),dt=1/hz;
const {city,physics,terrain,env,outside}=world();
physics.addMarketCovers(city.market);
for(const s of city.work)physics.addBody(s.box);
const ladders=roofLadders(city.homes,physics);
registerRoofAccess(physics,ladders);
const plan={...city,obstacles:[...city.obstacles,...ladders.map(roofFootprint)]};
const models=JSON.parse(readFileSync('src/data/resident-assets.json','utf8'));
const crowd=new StreetCrowd(plan,models,false,true),space=new StreetSpace(plan);
crowd.setDensity('max');
const wells=city.market.filter(s=>s.kind==='well'),{ride}=city.harbor;
const distance=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
const pos={x:0,z:0},hero={pos,heading:0},motion=new Traversal(),guide=crowd.guide;
const talk=new LocalTalk(hero,()=>crowd);
const visit=new WellVisit({hero,talk,crowd:()=>crowd,clear:env.clearLine,
  free:p=>!env.blocked(p.x,p.z)&&!physics.at(p.x,p.z),notice:()=>{}});
const together:TravelSpace={support:physics.supportAt.bind(physics),ceiling:physics.ceilingAt.bind(physics),
  move(p,x,z,y,h){
    const room=crowd.pass(p,x,z);
    return physics.moveBody(p,room.x,room.z,y,h,(u,v)=>outside(u,v)||crowd.blocks(u,v,p));
  }};
const alone:TravelSpace={...together,move(p,x,z,y,h){
  return physics.moveBody(p,x,z,y,h,(u,v)=>outside(u,v)||crowd.occupied(u,v,.306));
}};
function clear(s:Station,p:Vec2,q:Vec2){
  const n=Math.max(1,Math.ceil(distance(p,q)/.085));
  let last=physics.heightAt(p.x,p.z);
  for(let i=0;i<=n;i++){
    const x=p.x+(q.x-p.x)*i/n,z=p.z+(q.z-p.z)*i/n,y=physics.heightAt(x,z);
    if(y<.25||Math.abs(y-last)>.032||Math.abs(y-s.y)>REACH.rise||terrain.slopeAt(x,z)>.26||
      env.blocked(x,z)||physics.at(x,z)||city.harbor.deckHeight(x,z)!==null||ride.deckHeight(x,z)!==null||
      ride.quayBlocked(x,z)||crowd.occupied(x,z,.306))return false;
    last=y;
  }
  return true;
}

// Ask for a route first. Do not prescribe which well the resident must choose.
const choices=crowd.people.filter(r=>crowd.canGuide(r)).flatMap(r=>{
  const w=wellWalk(r,city.market,space,(a,b)=>guide.avoid(a,b,r));
  return w?[{r,well:w.well,length:w.length}]:[];
}).sort((a,b)=>a.length-b.length);
function invite(s:Station){
  for(const {r,well} of choices){
    if(well!==s||!crowd.canGuide(r))continue;
    const route=wellWalk(r,city.market,space,(a,b)=>guide.avoid(a,b,r));
    if(route?.well!==s)continue;
    const h=headingTo(r,route.path[1]);
    for(const angle of [0,.5,-.5,1,-1,1.5,-1.5,2,-2,Math.PI]){
      const x=r.x-1.32*Math.sin(angle+h),z=r.z+1.32*Math.cos(angle+h);
      if(crowd.occupied(x,z,.32)||env.blocked(x,z)||physics.at(x,z)||
        space.blocked(r,{x,z},true)||!env.clearLine({x,z},r))continue;
      Object.assign(pos,{x,z});hero.heading=headingTo(pos,r);motion.reset(pos,env.heightAt(x,z),false);
      crowd.update(pos,0);
      if(visit.use(String(r.id)))return r;
    }
  }
  throw Error('no invitation for '+s.id);
}

function play(w:Station){
  const r=invite(w),origin={x:r.x,z:r.z},start={...pos};
  const life=new Household(physics),market=new MarketPlay(city.market,life);
  const previous=visit.diagnostics().refills;
  let grants=0,delay=0,ticks=0,air=0,closest=Infinity,tipped=0;
  let message='';
  const draw=new WellDraw({clear,hold:id=>visit.drawing(id),notice:s=>{message=s;},fill:s=>{
    assert.equal(s,w);assert.equal(grants,0);
    assert.ok(draw.action!.frame.t>=WELL_DRAW.filled&&draw.action!.frame.level===1);
    assert.ok(market.use(s.id,true));grants++;visit.filled(s.id);return true;
  }});
  for(;ticks<100*hz;ticks++){
    visit.prepare(dt,true,false);
    motion.update(dt,hero,visit.drive(dt),together);crowd.update(pos,dt);
    closest=Math.min(closest,distance(pos,r));
    if(guide.waitingFor==='path'&&ticks%hz===0&&process.argv.includes('--trace'))console.log('WAIT',w.id, ticks/hz,
      JSON.stringify({goals:guide.walk?.path.slice(-2),r:{x:r.x,z:r.z},hero:pos,close:crowd.near.filter(a=>a!==r&&distance(r,a)<2).map(a=>[a.id,a.x,a.z,a.speed,a.purpose])}));
    if(!visit.assisted)console.error('STOP',w.id,r.id,ticks,JSON.stringify({p:pos,r:{x:r.x,z:r.z},visit:visit.diagnostics()}));
    assert.ok(visit.active&&visit.assisted,'guide stopped at '+w.id);
    if(guide.phase==='there'&&visit.diagnostics().wellReached&&(delay+=dt)>.28)break;
  }
  assert.ok(guide.phase==='there'&&visit.diagnostics().wellReached);
  const action=visit.options(market.targets(pos),motion.y,true)[0];
  assert.equal(action.id,'station:'+w.id);
  assert.ok(reach(action,{...hero,height:motion.y},{clearLine:env.clearLine,deepWater:()=>false}).ok);
  assert.ok(draw.begin(pos,w),message);
  const side=draw.side;
  let elapsed=0;
  for(;draw.busy&&elapsed<15;elapsed+=dt){
    draw.prepare(dt,motion.standing,false);visit.prepare(dt,true,false);
    if(pull&&draw.touch&&!draw.boostedPull)assert.ok(draw.use('pull'));
    motion.update(dt,hero,draw.advance(hero,motion.y,dt),alone);draw.afterMove(motion.y,hero.pos);
    crowd.update(pos,dt);
    closest=Math.min(closest,distance(pos,r));
    if(motion.airborne)air++;
    if(draw.action?.frame.flow)tipped++;
    assert.equal(life.bag.water,grants?6:1);
    assert.equal(visit.diagnostics().refills,previous+grants);
  }
  assert.ok(closest>.61&&tipped>0&&air===0);
  assert.equal(draw.diagnostics().finished,1,message);
  assert.equal(grants,1);assert.equal(draw.diagnostics().assisted,Number(pull));
  assert.equal(visit.options(market.targets(pos),motion.y,true)[0].id,'well:thanks');
  assert.ok(visit.use('thanks'));
  for(let i=0;i<120*hz&&guide.actor;i++)crowd.update(pos,dt);
  const returned=distance(r,origin);
  assert.ok(!guide.actor&&returned<.01);
  return {well:w.id,guide:r.id,start,side,elapsed,closest,tipped,grants,returned};
}
let count=0;
for(const well of wells){
  const report=play(well);console.log(JSON.stringify(report));count++;
}
talk.dispose();
assert.equal(count,46);
console.log('PASS',count,{hz,pull,routes:choices.length,residents:crowd.people.length});
