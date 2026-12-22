import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {readFileSync} from 'node:fs';
import {world} from '../tools/region-fixture.ts';
import {roofFootprint,roofLadders,registerRoofAccess} from '../src/roof-access.ts';
import {StreetCrowd,type Resident} from '../src/residents.ts';
import {WellVisit} from '../src/well-visit.ts';
import {LocalTalk} from '../src/local-talk.ts';
import {streetAtlas,streetScript} from '../src/street-voice-bank.ts';
import {neighbourPin,NEIGHBOUR,faceNeighbour} from '../src/neighbour-map.ts';
import {Traversal,type TravelSpace} from '../src/traversal.ts';
import {Household} from '../src/household.ts';
import {MarketPlay} from '../src/market-play.ts';
import {headingTo,reach} from '../src/interactions.ts';
import {sanitisePreferences} from '../src/preferences.ts';
import {yieldPlan,yieldStep} from '../src/share-path.ts';
import type {Vec2} from '../src/missions.ts';

test('local Portuguese bank covers every line with non-overlapping, bounded cues and a durable mute control',()=>{
  const bytes=readFileSync('public/'+streetAtlas.file);
  assert.equal(createHash('sha256').update(bytes).digest('hex'),streetAtlas.sha256);
  assert.equal(bytes.byteLength,streetAtlas.bytes);assert.ok(bytes.byteLength<1024**2);
  let until=0;
  for(const [key,[at,len,volume]] of Object.entries(streetAtlas.clips)){
    const [role,id]=key.split('.');
    assert.ok(Object.hasOwn(streetScript,id));
    if(role!=='hero')assert.ok(streetAtlas.clips['man.'+id]&&streetAtlas.clips['woman.'+id]);
    assert.ok(at>until+.08&&len>.38&&len<2.7&&volume!>0&&volume!<=1);until=at+len;
  }
  assert.equal(sanitisePreferences({voices:0}).voices,0);
  assert.equal(sanitisePreferences({voices:123}).voices,100);
  assert.equal(sanitisePreferences({voices:-4}).voices,0);
  assert.equal(sanitisePreferences({voices:'90'}).voices,75);
});

test('gestures, captions and memory are present with no audio device and stale exchanges cannot talk over a cut',()=>{
  const r={id:0,x:.2,z:-1.3} as Resident,player={pos:{x:0,z:0},heading:0};
  const talk=new LocalTalk(player,()=>({people:[r],label:()=>'Vizinha',wardrobe:()=>({female:true})} as unknown as StreetCrowd));
  const bump={id:0,line:streetScript.oops,reply:streetScript.fair,message:'',side:1 as const,strength:.6,speaker:'Vizinha'};
  talk.aside(bump,false);talk.aside(bump,false);
  assert.equal(talk.pose?.kind,'sorry');assert.equal(talk.diagnostics().lines,1);
  talk.aside(bump,true);talk.aside(bump,true);
  assert.equal(talk.diagnostics().last,'woman.fair');assert.equal(talk.diagnostics().lines,2);
  talk.ask(r);assert.equal(talk.caption?.line,'Onde fica o poço?');
  talk.tick(0,0,false);assert.equal(talk.caption?.speaker,'Você');
  talk.tick(1.15,0,false);assert.equal(talk.caption?.line,'Venha comigo.');
  talk.thank(r);talk.tick(.09,0,true);talk.tick(2,0,false);
  assert.equal(talk.caption,null);assert.equal(talk.pose,null);
  talk.tick(18,0,false);talk.visit(r,false);
  assert.equal(talk.diagnostics().last,'woman.recognise');
  talk.clear();talk.visit(r,false);assert.equal(talk.diagnostics().last,'woman.greet');
  talk.dispose();
});

test('an assisted sidestep never crosses a blocked strip and yields if the proposed space gets occupied',()=>{
  const origin={x:0,z:0},guide={x:0,z:-1.04};
  assert.equal(yieldPlan(origin,guide,()=>false),null);
  const plan=yieldPlan(origin,guide,(_,q)=>q.x<-.7);assert.ok(plan);
  assert.ok(plan.to.z>0);
  const step=yieldStep(plan,origin,guide,()=>true,1/30);
  assert.ok(step&&!step.jump&&!step.run&&step.x<0&&step.walkSpeed!<=1.35);
  assert.equal(yieldStep(plan,origin,guide,()=>false,1/30),null);
  assert.equal(yieldStep(plan,plan.to,guide,()=>true,1/30),null);
});

test('bakery to well on the actual street grid, voluntary wait, refill, thanks, and a physical walk back',()=>{
  const {city,physics,bodyBlocked,env}=world();
  physics.addMarketCovers(city.market);
  for(const s of city.work)physics.addBody(s.box);
  const ladders=roofLadders(city.homes,physics);registerRoofAccess(physics,ladders);
  const plan={...city,obstacles:[...city.obstacles,...ladders.map(roofFootprint)]};
  const models=JSON.parse(readFileSync('src/data/resident-assets.json','utf8'));
  const crowd=new StreetCrowd(plan,models,false,true);
  const life=new Household(physics),market=new MarketPlay(city.market,life);
  const hero={pos:{x:-8.86998,z:40.65647},heading:1.45};
  const talk=new LocalTalk(hero,()=>crowd),free=(p:Vec2)=>!env.blocked(p.x,p.z);
  const trip=new WellVisit({hero,talk,crowd:()=>crowd,clear:env.clearLine,free,notice:()=>{}});
  const envHero:TravelSpace={
    support:physics.supportAt.bind(physics),ceiling:physics.ceilingAt.bind(physics),
    move(p,x,z,y,standing){
      const pass=crowd.pass(p,x,z);
      return physics.moveBody(p,pass.x,pass.z,y,standing,(u,v)=>bodyBlocked(u,v)||crowd.blocks(u,v,p));
    },
  };
  const distance=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
  const m=new Traversal();
  crowd.update(hero.pos,0);
  const pin=neighbourPin(crowd,hero.pos,(p,r)=>free(p)&&env.clearLine(p,r));
  assert.equal(pin?.label,NEIGHBOUR);assert.ok(pin);
  assert.ok(faceNeighbour(crowd,pin,env.heightAt(pin.x,pin.z),env.clearLine));
  const dt=1/30,g=crowd.guide;
  for(const [n,x,z] of [[3149,-6.622953,37.340573],[164,-6.2082,43.9586]]){
    const r=crowd.people[n],origin={x:r.x,z:r.z},a=hero.pos;
    a.x=x;a.z=z;hero.heading=headingTo(a,r);
    m.reset(a,env.heightAt(x,z),false);crowd.update(a,0);
    const base={kind:'talk' as const,anchor:r,height:r.y,available:true,label:''};
    const resident={...base,id:'resident:'+n},ask={...base,id:'passage:'+n,explicit:true};
    assert.deepEqual(trip.options([resident,ask],r.y,true).map(t=>t.id),[resident.id,ask.id,'well:'+n]);
    assert.deepEqual(trip.options([resident],r.y,false),[resident]);
    assert.ok(trip.use(''+n));assert.ok(trip.assisted);
    assert.equal(neighbourPin(crowd,a,()=>true),null);
    const well=g.walk!.well.id;
    let held=false,resumed=false,arrived=false,closest=9;
    const t0={...a};
    for(let frame=0;frame<2900;frame++){
      market.tick(dt);talk.tick(dt,hero.heading,false);
      trip.prepare(dt,true,false);
      if(n===164&&!held&&distance(t0,a)>3.4){
        assert.ok(trip.use('manual'));assert.equal(trip.assisted,false);held=true;
      }
      if(held&&!resumed&&g.waitingFor==='hero'&&g.phaseTime>=1){
        assert.ok(trip.use('follow'));resumed=true;
      }
      const last={...a};m.update(dt,hero,trip.drive(dt),envHero);
      assert.ok(distance(last,a)<.10&&!m.airborne&&!m.swimming);
      g.tick(a,dt);closest=Math.min(closest,distance(a,r));
      if(!trip.active)break;
      if(g.phase==='there'&&trip.diagnostics().wellReached&&g.phaseTime>1.95){arrived=true;break;}
    }
    assert.ok(arrived,JSON.stringify(trip.diagnostics()));
    if(n===3149)assert.equal(trip.diagnostics().sideSteps,1);
    if(n===164)assert.ok(held&&resumed);
    assert.ok(closest>.74);
    const options=()=>trip.options(market.targets(a).filter(t=>t.available),m.y,true);
    const use=options()[0];
    assert.equal(use.id,'station:'+well);
    assert.ok(reach(use,{...hero,height:m.y},{clearLine:env.clearLine,deepWater:()=>false}).ok);
    life.bag.water=0;assert.ok(market.use(well));assert.equal(life.bag.water,6);
    trip.filled(well);assert.equal(options()[0].id,'well:thanks');
    assert.ok(trip.use('thanks'));assert.equal(trip.active,false);
    assert.equal(talk.caption?.line,'Muito obrigado.');
    talk.tick(1.2,0,false);assert.equal(talk.caption?.line,'Vá em paz.');
    for(let j=0;j<3000&&g.actor;j++){
      const before={x:r.x,z:r.z};g.tick(a,dt);assert.ok(distance(before,r)<.065);
    }
    assert.ok(!g.actor&&distance(r,origin)<.001);
  }
});
