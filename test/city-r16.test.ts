import assert from 'node:assert/strict';
import {test} from 'node:test';
import {terrain,homes,stations,boxes} from '../tools/quarter/fixture.ts';
import {Household} from '../src/household.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {MarketPlay} from '../src/market-play.ts';
import {defaults,renderRatio,sanitisePreferences} from '../src/preferences.ts';

function start(){
  const life=new Household(new VillagePhysics(terrain,homes,boxes.slice(homes.length)));
  const storage=new Map<string,string>();
  const slot={getItem:(k:string)=>storage.get(k)??null,setItem:(k:string,v:string)=>{storage.set(k,v);}};
  const market=new MarketPlay(stations,life);
  life.bind('walk',slot);
  return {market,life,slot};
}
test('the sampled city has distinct courts, porticos and twin plans with gates and windows',()=>{
  const {life}=start();
  assert.equal(homes.length,434);
  assert.equal(life.physics.doors.size,homes.length);
  assert.equal(homes.filter(h=>h.openings.some(o=>o.kind==='gate')).length,homes.length);
  assert.equal(homes.reduce((n,h)=>n+(h.style==='twin'?2:1),0),555);
  assert.equal(homes.flatMap(h=>h.openings).filter(o=>o.kind==='window').length,1011);
  assert.equal(stations.length,181);
  assert.equal(stations.filter(s=>s.merchant).length,75);
  stations.forEach((s,i)=>assert.equal(s.id,i));
});
test('all pottery orders have real destinations and only pay on delivery, even after loading another save',()=>{
  const {life,slot,market}=start();
  for(const shop of stations.filter(s=>s.kind==='potter')){
    const destinations=new Set<number>();
    for(let n=0;n<3;n++){
      const before={...life.trade};
      assert.ok(market.use(shop.id));
      const goal=market.destination!;
      assert.ok(goal?.merchant&&goal.kind!=='potter');
      assert.ok(Math.hypot(shop.x-goal.x,shop.z-goal.z)>4);
      assert.equal(market.label(goal),'Entregar jarro');
      destinations.add(goal.id);
      assert.ok(!market.use(shop.id));
      life.bind('elsewhere',slot);assert.equal(market.destination,null);
      life.bind('walk',slot);assert.equal(market.destination,goal);
      assert.ok(market.use(goal.id));
      assert.equal(life.trade.coins,before.coins+2);
      assert.equal(life.trade.delivered,before.delivered+1);
      assert.equal(market.destination,null);
    }
    assert.equal(destinations.size,3);
  }
});
test('well, bakery, grain, fish, figs and daylight interact with the same satchel',()=>{
  const {market,life,slot}=start();
  const use=(kind:string)=>market.use(stations.find(s=>s.kind===kind)!.id);
  assert.ok(use('well'));assert.equal(life.bag.water,6);
  assert.equal(use('well'),false);
  market.tick(2);assert.equal(market.bucket,null);
  assert.ok(use('bakery'));assert.equal(life.bag.bread,1);assert.equal(life.trade.coins,0);
  assert.equal(use('bakery'),false);
  assert.equal(use('fruit'),false);
  assert.ok(use('fish'));assert.equal(life.bag.grain,0);
  assert.equal(use('fish'),false);
  assert.ok(use('fruit'));assert.equal(life.trade.figs,1);
  for(let n=0;n<3;n++)assert.ok(use('grains'));
  assert.equal(use('grains'),false);
  assert.equal(life.bag.grain,6);
  market.tick(2);assert.ok(use('bakery'));assert.equal(life.bag.bread,0);
  assert.ok(use('seat'));assert.equal(life.period,'sunset');
  assert.ok(use('seat'));assert.equal(life.period,'night');
  const saved=life.snapshot();
  life.bind('walk',slot);assert.deepEqual(life.snapshot(),saved);
});
test('untrusted settings are bounded and quality controls never exceed the platform pixel budget',()=>{
  assert.deepEqual(sanitisePreferences(null),defaults);
  const p=sanitisePreferences({...defaults,quality:'extreme',scale:'4000',sensitivity:-5,
    shake:0,compact:'false',autoCamera:null,subtitles:500,fx:'invented'});
  assert.deepEqual(p,{...defaults,sensitivity:35,subtitles:150});
  for(const mobile of [false,true])for(const scale of ['75','auto','100','200'] as const){
    const dpr=renderRatio(scale,mobile,'ultra',3,3840,2160);
    assert.ok(dpr>0&&dpr*dpr*3840*2160<=(mobile?2850000:10368000)+.001);
  }
});
