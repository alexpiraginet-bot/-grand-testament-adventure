import {after,test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {Group} from 'three/webgpu';
import {terrain,homes,stations,boxes,maps} from '../tools/quarter/fixture.ts';
import {GALILEE,GalileeField} from '../src/galilee-field.ts';
import {marketSquare,accessTrails} from '../src/galilee-access.ts';
import {GalileeJourney} from '../src/galilee-journey.ts';
import {RoadCruise} from '../src/galilee-cruise.ts';
import {RegionalGuide} from '../src/galilee-roads-guide.ts';
import {galileeRoads} from '../src/galilee-roads.ts';
import {galileeTowns} from '../src/galilee-towns.ts';
import {groveLayout} from '../src/galilee-grove-layout.ts';
import {plantVillage} from '../src/grove-layout.ts';
import {townLife} from '../src/town-life-layout.ts';
import {workSites} from '../src/handwork-layout.ts';
import {Workshop} from '../src/handwork-physics.ts';
import {harborLayout} from '../src/harbor-pier.ts';
import {harborRide} from '../src/harbor-ride.ts';
import {harborMaterials} from '../src/harbor-mesh.ts';
import {lakeSampler} from '../src/lake-surface.ts';
import {missionRoutes,buildingPoint,type Obstacle} from '../src/world-layout.ts';
import {marketLayout} from '../src/market-layout.ts';
import {STEP_RUN,STEP_WIDTH} from '../src/dwelling-plan.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {Household,LIMIT} from '../src/household.ts';
import {MarketPlay} from '../src/market-play.ts';
import {candidates,headingTo} from '../src/interactions.ts';
import type {Vec2} from '../src/missions.ts';

// Same core lots as the quarter fixture. Build the additional squares from
// the real field and roads so changes to a stall can break an order here.
terrain.extend(new GalileeField(readFileSync(new URL('../public/'+GALILEE.url,import.meta.url)),terrain));
const roads=galileeRoads(terrain),network=[...roads,...accessTrails()];
const towns=galileeTowns(terrain,roads,homes.length);
const details=boxes.slice(homes.length,boxes.length-stations.flatMap(s=>s.colliders).length);
const doors=homes.map(h=>{
  const b=h.plan,d=STEP_RUN*h.steps.length+.52;
  return {...buildingPoint(b,h.gate.x,b.d/2+d/2),rot:b.rot,hx:STEP_WIDTH/2,hz:d/2};
});
const stalls=marketLayout(terrain,homes,missionRoutes(terrain),
  [...boxes.slice(0,homes.length),...doors,...details],towns,roads);
const allHomes=[...homes,...towns.flatMap(t=>t.homes)];
const exterior=[...details,...stalls.flatMap(s=>s.colliders)];
const physics=new VillagePhysics(terrain,allHomes,exterior);
// The same static street obstacles as the whole-network trial in
// tools/galilee_roads_walk.mjs. Mobile residents are not simulated here.
const routes=missionRoutes(terrain),trails=[...network,...towns.flatMap(t=>t.streets)];
const obstacles=[...boxes.slice(0,homes.length),...towns.flatMap(t=>t.boxes),...exterior];
const local=(items:Obstacle[])=>items.filter(o=>Math.max(Math.abs(o.x),Math.abs(o.z))<terrain.size/2);
const point=([x,z]:number[])=>({x,z});
const story=townLife({terrain,plans:homes.map(h=>h.plan),routes,boxes:local(obstacles),margin:60,
  start:point(terrain.meta.points.start),beach:point(terrain.meta.points.beach)});
const keep=[...routes,...story?.keepClear??[]];
const reserve=[...obstacles,...doors,...towns.flatMap(t=>t.thresholds)];
const work=new Workshop(physics,workSites({terrain,physics,keep,homes:allHomes,stations:stalls,obstacles:reserve}));
reserve.push(...work.boxes);
const harbor=harborLayout(terrain);
const core=plantVillage(terrain,keep,[...local(reserve),...harbor.obstacles],true,trails);
const region=groveLayout(terrain,trails,reserve,core.treeBlocked);
after(()=>region.dispose());
const water=(x:number,z:number)=>harbor.deckHeight(x,z)===null&&terrain.heightAt(x,z)<-.55;
const outside=(x:number,z:number)=>!terrain.inside(x,z,60)||core.treeBlocked(x,z,.26)||region.blocked(x,z,.26)||
  harbor.blocked(x,z)||work.blocked(x,z)||water(x,z);
const env={blocked:(x:number,z:number)=>outside(x,z)||physics.blocked(x,z),homes:allHomes,
  clearLine:(a:Vec2,b:Vec2)=>physics.clearLine(a,b),heightAt:(x:number,z:number)=>harbor.deckHeight(x,z)??physics.heightAt(x,z),
  gateOpen:(id:number)=>!!physics.doors.get(id)?.open};
const distance=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
const profile='guest',key='gta.journey.r17.'+profile;
class Memory {
  data=new Map<string,string>();
  hook=(_key:string)=>{};
  getItem(k:string){return this.data.get(k)??null;}
  setItem(k:string,v:string){this.hook(k);this.data.set(k,v);}
}
function game(store:Memory|null=new Memory(),id=profile){
  const life=new Household(physics),market=new MarketPlay(stalls,life);
  const trip=new GalileeJourney(stalls,life,market);
  life.bind(id,store);trip.bind(id,store);
  return {life,market,trip};
}
type Game=ReturnType<typeof game>;
test('every market arrival has a reachable counter without exceeding arm length or seeing through a wall',()=>{
  const {market}=game();
  for(const s of stalls){
    const pos=s.approach,id='station:'+s.id;
    const target=market.targets(pos).find(t=>t.id===id)!;
    const around={clearLine:env.clearLine,deepWater:(p:Vec2)=>water(p.x,p.z)};
    const hero={pos,heading:headingTo(pos,s),height:env.heightAt(pos.x,pos.z)};
    assert.ok(!env.blocked(pos.x,pos.z),id+' occupied');
    assert.deepEqual(candidates([target],hero,around),[target],id+' occluded');
    assert.equal(candidates([target],hero,{...around,clearLine:()=>false}).length,0,id+' wall');
    const far=buildingPoint(s,0,s.colliders[0].hz+1.501);
    const edge=market.targets(far).find(t=>t.id===id)!;
    assert.equal(candidates([edge],{...hero,pos:far,height:edge.height},
      {...around,clearLine:()=>true}).length,0,id+' beyond reach');
  }
  // The newly usable well on the lower slope is closer to the square,
  // but a saved water delivery must still point to the original well.
  const store=new Memory();
  store.data.set(key,JSON.stringify({v:1,active:true,completed:6,packed:false}));
  assert.equal(game(store).trip.view()?.station.id,64);
});

function act(g:Game,p=g.trip.view()!.pin as Vec2){
  const {trip,market}=g,v=trip.view()!;
  const [target]=trip.targets(p);
  const actions=candidates([...market.targets(p),target],{pos:p,heading:headingTo(p,v.station),height:env.heightAt(p.x,p.z)},
    {clearLine:env.clearLine,deepWater:q=>water(q.x,q.z)});
  assert.equal(actions[0]?.id,target.id);
  assert.ok(actions.some(a=>a.id==='station:'+v.station.id),'ordinary action missing');
  assert.equal(trip.use(target.id,p),true,target.id);
  assert.equal(trip.use(target.id,p),false,'stale press '+target.id);
  return trip.view()!;
}
function guide(a:Vec2,b:Vec2,area=env){
  const route=new RegionalGuide(area,network);
  route.sync(a,b,0);route.advance(Infinity);
  assert.ok(route.usable&&route.gate===null);
  assert.ok(distance(route.points.at(-1)!,b)<.01);
  return route.points;
}

test('the first circuit can be walked and traded in order with no repositioning',()=>{
  const g=game(),{trip,life}=g;
  const v=trip.view()!;
  assert.equal(v.active,false);assert.equal(v.started,false);
  assert.deepEqual(trip.targets(v.pin),[]);
  assert.deepEqual(trip.start(),v.pin);
  const destinations:string[]=[],supplies:string[]=[],rewards:number[]=[];
  let p={...marketSquare},steps=0,metres=0;
  for(let i=0;i<v.total*2;i++){
    const q=trip.view()!,point=q.pin;
    assert.equal(q.leg,1+Math.floor(i/2));assert.equal(q.stage,i%2?'deliver':'pickup');
    if(distance(p,point)>.01){
      const actor=new RoadCruise();
      assert.ok(actor.start(guide(p,point)));
      metres+=actor.remaining;
      while(actor.active){
        p=actor.step(p,[1/60,1/32,.05,.04][steps++%4],5.2,(a,x,z)=>physics.move(a,x,z,outside));
        assert.ok(steps<400000);
      }
      assert.equal(actor.status,'arrived');assert.ok(distance(p,point)<.01);
    }
    if(q.stage==='deliver'){
      destinations.push(q.to);supplies.push(q.goods);rewards.push(q.reward);
    }
    act(g,p);
  }
  assert.deepEqual(destinations,['Corazim','Betsaida','Genesaré','Magdala','Tibérias','Cafarnaum']);
  assert.deepEqual(supplies,['pão','água','figos','grãos','pão','figos']);
  assert.deepEqual(rewards,[3,3,5,2,4,5]);
  assert.equal(Math.round(metres),54648);
  assert.equal(life.trade.coins,19);assert.equal(life.trade.delivered,0);
  assert.equal(trip.view()!.completed,6);assert.equal(trip.view()!.cycle,2);assert.equal(trip.view()!.active,true);
  assert.equal(trip.view()!.from,'Cafarnaum');assert.notEqual(trip.view()!.to,v.to);
});

test('the courier visits five ports and completes the same deliveries by land and lake',()=>{
  const g=game(),{trip,life}=g;
  const ride=harborRide(new Group(),harborMaterials(maps,true),true,lakeSampler(terrain,true));
  const guard=(x:number,z:number)=>outside(x,z)||ride.blocked(x,z);
  const area={...env,blocked:(x:number,z:number)=>guard(x,z)||physics.blocked(x,z),
    heightAt:(x:number,z:number)=>ride.deckHeight(x,z)??env.heightAt(x,z)};
  assert.ok(ride.useLake(terrain,area.blocked,{maps,lanes:trails}));
  const player={pos:{...marketSquare},heading:0},cam={yaw:0,pitch:.16,idle:2};
  let metres=0,steps=0,elapsed=0;
  function walk(p:Vec2){
    if(distance(player.pos,p)<.01)return;
    const actor=new RoadCruise();assert.ok(actor.start(guide(player.pos,p,area)));
    metres+=actor.remaining;
    while(actor.active&&steps<250000){
      const dt=[.04,.05,1/32,1/60][steps++%4];
      player.pos=actor.step(player.pos,dt,5.2,(p,x,z)=>physics.move(p,x,z,guard));
    }
    assert.equal(actor.status,'arrived');assert.ok(distance(player.pos,p)<.01);
  }
  function choose(id:string){
    assert.ok(ride.targets(player.pos).some(t=>t.id===id&&t.available));
    ride.use(id,player,cam,false,false);
  }
  function until(phase:string){
    const start=elapsed;
    while(ride.snapshot().phase!==phase&&elapsed<start+1100){
      const dt=ride.crossing?.05:.4,p={...player.pos};
      elapsed+=dt;
      ride.tick(player,cam,{move:{x:0,y:0},run:false},true,dt,elapsed);
      assert.ok(distance(p,player.pos)<31*dt,'spatial jump at sea');
    }
    assert.equal(ride.snapshot().phase,phase);
  }
  trip.start();
  for(let i=0;i<12;i++){
    const v=trip.view()!;
    if(v.stage==='deliver'&&v.leg>1){
      // The boat is where the player left it. After Chorazin, walk back
      // to the original dock before taking the water to Bethsaida.
      walk(ride.spot);
      choose(ride.voyage.ashore?'ride:reboard':'ride:board');until('free');
      const port=ride.ports().find(p=>p.label==='Porto de '+v.to);
      if(port){
        assert.ok(ride.setDestination(port));
        choose('ride:bound-'+port.id);until('ashore');
      }else{
        assert.equal(v.to,'Cafarnaum');
        choose('ride:home');until('moored');choose('ride:land');until('tied');
      }
      assert.ok(distance(player.pos,ride.spot)<.01);
      assert.deepEqual(trip.view(),v);
    }
    walk(v.pin);act(g,player.pos);
  }
  assert.equal(trip.view()!.completed,6);assert.equal(life.trade.coins,19);
  assert.equal(ride.voyage.landings,4);assert.equal(ride.snapshot().phase,'tied');
  assert.equal(Math.round(metres),21844);assert.equal(Math.round(ride.snapshot().travelled),41614);
});

test('all circuits reconnect the six markets and offer a way back from an empty bag',()=>{
  const g=game(null),{trip,life}=g;
  trip.start();
  const paths=new Set<string>(),sequences=new Set<string>(),orders=new Set<string>(),modes=new Set<string>();
  const stops=new Set<number>(),titles=new Set<string>();
  let last=trip.view()!;
  for(let round=1;round<=240;round++){
    const visits:string[]=[];
    for(let leg=1;leg<=last.total;leg++){
      // Complete every permutation with nothing, then with ample coins.
      // Paid pickups take a different street when no exchange is necessary.
      life.trade.coins=round<=120?0:8;
      life.bag.grain=life.bag.water=0;
      for(let step=0;step<4;step++){
        const v=trip.view()!,coins=life.trade.coins;
        assert.equal(v.cycle,round);assert.equal(v.leg,leg);
        assert.equal(stalls[v.station.id],v.station);
        assert.doesNotMatch(v.story,/[{}]/);
        if(round>1)assert.ok(v.story.includes(v.from)&&v.story.includes(v.to));
        titles.add(v.title);
        assert.notEqual(v.from,v.to);
        assert.equal(env.blocked(v.pin.x,v.pin.z),false);
        const key=last.station.id+'-'+v.station.id;
        if(last.station!==v.station&&!paths.has(key)){
          guide(last.pin,v.pin);paths.add(key);
        }
        modes.add(v.stage);stops.add(v.station.id);last=v;
        const next=act(g);
        if(v.stage==='deliver'){
          assert.equal(next.from,v.to);
          assert.equal(next.completed,v.completed+1);
          assert.equal(life.trade.coins-coins,v.reward);
          visits.push(v.to);orders.add(v.from+'-'+v.to+'-'+v.goods);
          break;
        }
      }
    }
    assert.equal(new Set(visits).size,last.total);
    assert.equal(visits.at(-1),'Cafarnaum');sequences.add(visits.join(','));
    if(round===120)assert.equal(paths.size,168);
  }
  assert.equal(sequences.size,120);assert.equal(orders.size,120);
  assert.equal(paths.size,180);assert.equal(stops.size,36);assert.equal(titles.size,18);
  assert.deepEqual([...modes].sort(),['collect','deliver','exchange','pickup']);
  assert.equal(trip.view()!.cycle,241);assert.equal(trip.view()!.completed,1440);
});

test('the grain exchange matches ordinary prices and never hands over a potter’s jar',()=>{
  const g=game(),{life,trip}=g,ordinary=game();
  life.trade.coins=life.bag.grain=ordinary.life.trade.coins=ordinary.life.bag.grain=0;
  trip.start();
  assert.equal(trip.view()!.stage,'collect');
  life.trade.destination=trip.view()!.station.id;
  assert.ok(ordinary.market.use(life.trade.destination));
  const sale=act(g);
  assert.equal(life.bag.grain,ordinary.life.bag.grain);assert.equal(sale.stage,'exchange');
  life.trade.destination=sale.station.id;
  assert.ok(ordinary.market.use(life.trade.destination));
  const purchase=act(g);
  assert.equal(purchase.stage,'pickup');assert.equal(life.trade.coins,ordinary.life.trade.coins);
  assert.equal(life.bag.grain,ordinary.life.bag.grain);
  assert.equal(life.trade.destination,sale.station.id);assert.equal(life.trade.delivered,0);
  act(g);
  assert.equal(life.trade.coins,0);
});

test('personal supplies, empty canteens, alternative actions and completed deliveries cannot double-charge',()=>{
  const g=game(),{trip,life,market}=g;
  trip.start();
  const bread=trip.view()!.pin,t=trip.targets(bread)[0];
  assert.equal(trip.use(t.id,{x:NaN,z:0}),false);
  assert.equal(trip.use(t.id,{x:bread.x+20,z:bread.z}),false);
  assert.equal(trip.use(t.id,{x:bread.x-1,z:bread.z}),false);
  life.bag.bread=1;
  assert.equal(trip.use(t.id,bread),false,'stale price label');
  act(g);
  assert.equal(life.bag.bread,0);assert.equal(life.trade.coins,1);
  assert.equal(trip.use(t.id,bread),false);
  life.bag.water=0;
  const waterStop=act(g);
  market.bucket=waterStop.station.id;
  assert.deepEqual(trip.targets(waterStop.pin),[]);
  market.tick(2);
  act(g);assert.equal(life.bag.water,LIMIT-1);
  life.trade.figs=1;
  const figs=act(g);
  assert.equal(figs.goods,'figos');
  const coins=life.trade.coins;
  act(g);assert.equal(life.trade.figs,0);assert.equal(life.trade.coins,coins);
});

test('the sealed parcel and paused state follow their local profile only',()=>{
  const store=new Memory();
  const g=game(store);
  g.trip.start();
  const packed=act(g);
  assert.equal(packed.stage,'deliver');
  assert.equal(g.trip.pause(),true);assert.deepEqual(g.trip.targets(packed.pin),[]);
  const other=game(store,'neighbour');
  assert.equal(other.trip.view()!.started,false);assert.equal(other.life.trade.coins,1);
  const restored=game(store);
  assert.equal(restored.trip.view()!.started,true);assert.equal(restored.trip.view()!.active,false);
  assert.deepEqual(restored.trip.start(),packed.pin);
  assert.equal(restored.life.trade.coins,0);
  const second=act(restored);
  assert.equal(second.leg,2);
  const again=game(store);
  assert.deepEqual(again.trip.view(),second);assert.equal(again.life.trade.coins,packed.reward);
  again.life.bind('neighbour',store);
  assert.equal(again.trip.view(),null);assert.equal(again.trip.start(),null);
});

test('closing between storage writes resumes before or after the transfer without replaying it',()=>{
  const store=new Memory(),g=game(store);g.trip.start();
  // Cover each possible transaction field, including supplies from the
  // bag, purchases, the free well and the grain reserved at the market.
  g.life.bag.water=g.life.bag.grain=0;
  g.life.trade.figs=g.life.bag.bread=1;
  g.life.persist();
  for(let i=0;i<12;i++){
    const before=g.trip.view()!,bag=g.life.snapshot();
    assert.equal(before.stage,i%2?'deliver':'pickup');
    const checkpoints:Map<string,string>[]=[];
    store.hook=()=>{checkpoints.push(new Map(store.data));};
    const after=act(g);
    assert.equal(checkpoints.length,3);
    for(const [index,data] of checkpoints.entries()){
      const stop=new Memory();stop.data=data;
      const resumed=game(stop);
      assert.deepEqual(resumed.trip.view(),index<2?before:after);
      assert.deepEqual(resumed.life.snapshot(),index<2?bag:g.life.snapshot());
      assert.equal(JSON.parse(stop.getItem(key)!).pending,undefined);
    }
    store.hook=()=>{};
  }
});

test('failed storage never charges the bag if the order cannot be saved',()=>{
  for(const failAt of ['gta.village.r17.',key]){
    const store=new Memory(),g=game(store);
    const p=g.trip.start()!,target=g.trip.targets(p)[0];
    store.hook=k=>{if(k.startsWith(failAt))throw Error('quota');};
    assert.equal(g.trip.use(target.id,p),false);
    assert.equal(g.trip.view()!.stage,'pickup');assert.equal(g.life.trade.coins,1);
    store.hook=()=>{};
    const resumed=game(store);
    assert.equal(resumed.trip.view()!.stage,'pickup');assert.equal(resumed.life.trade.coins,1);
  }
  const store=new Memory(),g=game(store);
  g.life.trade.coins=0;g.life.persist();
  const p=g.trip.start()!,t=g.trip.targets(p)[0];
  store.hook=k=>{if(k.startsWith('gta.village.'))throw Error('quota');};
  assert.equal(g.trip.use(t.id,p),false);
  assert.equal(g.life.trade.coins,0);assert.equal(g.life.bag.grain,2);
  assert.equal(g.trip.view()!.stage,'exchange');
});

test('a failed intent cleanup can be recovered and rewards never overflow the trade balance',()=>{
  const store=new Memory(),g=game(store);g.trip.start();
  let writes=0;
  store.hook=k=>{if(k===key&&++writes===2)throw Error('storage unavailable');};
  const after=act(g);
  assert.equal(g.trip.local,false);
  store.hook=()=>{};
  const resumed=game(store);
  assert.deepEqual(resumed.trip.view(),after);
  assert.equal(resumed.life.trade.coins,0);
  for(const total of [9_999_998,9_999_999]){
    const data=new Memory(),fresh=game(data);
    fresh.trip.start();fresh.life.trade.coins=total;fresh.life.bag.bread=1;
    const packed=act(fresh);
    assert.equal(packed.reward,9_999_999-total);
    act(fresh);
    const saved=game(data);
    assert.equal(saved.life.trade.coins,9_999_999);
    assert.equal(saved.trip.view()!.completed,1);
  }
});

test('the small village, missing stations and unsupported progress never create phantom orders',()=>{
  const g=game();
  assert.equal(new GalileeJourney(stations,g.life).view(),null);
  assert.equal(new GalileeJourney(stalls.filter(s=>s.kind!=='fruit'),g.life).view(),null);
  const valid={v:1,active:true,completed:2,packed:false};
  for(const raw of ['broken','x'.repeat(513),'null',...[
    {v:2},{active:1},{completed:1.2},{completed:-1},{completed:Number.MAX_SAFE_INTEGER},{packed:'true'},
    {pending:{field:'coins',before:1,after:-1}},{pending:{field:'grain',before:1,after:8}},
    {pending:{field:'grain',before:2,after:1}},{pending:{field:'coins',before:1,after:2}},
  ].map(v=>JSON.stringify({...valid,...v}))]){
    const store=new Memory();store.data.set(key,raw);
    const {trip}=game(store);
    assert.equal(trip.local,false);assert.equal(trip.start(),null);assert.equal(trip.view(),null);
    assert.equal(store.getItem(key),raw);
  }
});
