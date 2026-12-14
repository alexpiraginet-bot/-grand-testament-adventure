import {test} from 'node:test';
import assert from 'node:assert/strict';
import {VillageTasks,ACTIVITIES} from '../src/oficios.ts';
import {Household,LIMIT,WORK_SECONDS} from '../src/household.ts';
import {AnimalCare} from '../src/animal-care.ts';
import {Fishing,NET_TIMING} from '../src/harbor-fishing.ts';
import {FISHING_SPOT} from '../src/harbor-pier.ts';
import {headingTo} from '../src/interactions.ts';
import {Workshop} from '../src/handwork-physics.ts';
import {worktop} from '../src/handwork-layout.ts';
import {MarketPlay} from '../src/market-play.ts';
import {planDwelling} from '../src/dwelling-plan.ts';
import {Terrain,type WorldMeta} from '../src/terrain.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import type {Station} from '../src/market-layout.ts';
import type {Resident,StreetCrowd} from '../src/residents.ts';
import type {FaunaAgent} from '../src/fauna-simulation.ts';

const ground=new Terrain({n:33,size:320,step:10} as WorldMeta,new Int16Array(33*33).fill(100));
const homes=[0,1].map(id=>planDwelling(ground,{x:20+11*id,z:30,y:1,w:6,d:6,h:3,foundation:.1,rot:0,variant:0},id));
const stations:Station[]=(['potter','fruit','bakery','well'] as const).map((kind,id)=>({
  id,kind,name:kind,x:id*5,y:1,z:0,rot:0,canopy:true,colliders:[],district:'feira',
  approach:{x:id*5,z:1.5},merchant:kind==='well'?null:{x:id*5,z:-1},
}));
const profile='test-a',key='gta.oficios.r16.'+profile;
const fixture=(raw?:string)=>{
  const data=new Map<string,string>();
  if(raw!==undefined)data.set(key,raw);
  const store={getItem:(k:string)=>data.get(k)??null,setItem:(k:string,v:string)=>{data.set(k,v);}};
  const home=new Household(new VillagePhysics(ground,homes,[]));
  const bench=worktop(0,0,0,1.017,0),shop=new Workshop(home.physics,[bench]);
  const market=new MarketPlay(stations,home);
  home.bind(profile,store);
  const tasks=new VillageTasks(home,()=>!!shop.held||!!market.destination,store);
  const card=(id:typeof ACTIVITIES[number]['id'])=>tasks.snapshot().cards.find(c=>c.id===id)!;
  const position={x:0,z:-1};
  function use(id:string){
    const success=home.use(id,position);
    if(success)tasks.action(id);
    return success;
  }
  function trade(id:number){
    const coins=home.trade.coins;
    const success=market.use(id);
    if(success)tasks.action('station:'+id,stations[id].kind,home.trade.coins-coins);
    return success;
  }
  function tick(dt:number){home.tick(dt,position);tasks.tick();market.tick(dt);}
  return {home,tasks,card,data,store,use,trade,tick,market,shop,bench};
};

test('milling and baking require the timer to finish, even across an explicit save and reload',()=>{
  const {home,tasks,store,use,tick,trade,card}=fixture();
  const bread=()=>card('bread');
  assert.equal(bread().next!.place,'mill');
  assert.equal(trade(2),true); // purchase, not baking
  assert.equal(bread().count,0);
  assert.equal(use('oven:1'),false);
  assert.equal(use('mill:0'),true);
  tick(0);assert.equal(bread().count,0);
  assert.equal(bread().next!.place,null);
  tick(WORK_SECONDS.mill-.05);home.persist();
  home.bind(profile,store);tasks.bind();
  tick(.06);assert.equal(bread().count,1);
  assert.equal(bread().next!.place,'oven');
  assert.equal(use('oven:1'),true);
  assert.equal(trade(2),true); // sell the old loaf before this one is done
  assert.equal(home.bag.bread,0);
  tick(WORK_SECONDS.oven);
  assert.equal(home.bag.bread,1);assert.equal(bread().next,null);
  assert.match(home.notice,/Pão pronto.*Ofício concluído/);
  assert.equal(new VillageTasks(home,undefined,store).snapshot().complete,1);
  tick(10);assert.equal(home.notice,'');
});

test('supply and capacity detours do not count as completed work',()=>{
  const {home,card,tasks}=fixture();
  home.bag.grain=0;home.bag.water=0;
  const hint=()=>card('bread').next!.place;
  assert.equal(hint(),'grains');assert.equal(card('yard').next!.place,'grains');
  home.bag.flour=LIMIT;assert.equal(hint(),'well');
  home.bag.water=1;assert.equal(hint(),'oven');
  home.bag.bread=LIMIT;assert.equal(hint(),'mat');
  assert.equal(tasks.snapshot().complete,0);
});

test('a delivery to the fruit stall does not double as buying figs, and a second gift grants nothing',()=>{
  const {home,market,tasks,trade,card,store}=fixture();
  const hint=()=>card('market').next?.place;
  assert.equal(hint(),'potter');
  assert.equal(trade(0),true);assert.equal(hint(),'delivery');
  assert.equal(card('table').next!.place,'delivery');
  assert.equal(card('lake').next!.place,'delivery');
  assert.equal(trade(0),false);
  assert.equal(trade(1),true);assert.equal(hint(),'fruit');
  assert.equal(home.trade.figs,0);
  home.bind(profile,store);tasks.bind();
  assert.equal(trade(1),true);assert.equal(hint(),'bakery');
  const give=()=>{
    const ok=market.offer({} as Resident,{label:()=>'Padeira'} as unknown as StreetCrowd);
    if(ok)tasks.action('gift:4');
    return ok;
  };
  const coins=home.trade.coins;
  assert.equal(give(),true);assert.equal(give(),false);
  assert.equal(home.trade.figs,0);assert.equal(home.trade.coins,coins);
  assert.equal(hint(),undefined);
  assert.match(home.notice,/Agradeço os figos.*Ofício concluído/);
  assert.equal(tasks.snapshot().complete,1);
});

test('another accepted order keeps the route on that errand until the jar is delivered',()=>{
  const {trade,card,market}=fixture();
  assert.ok(trade(0)&&trade(1)); // First payment is available to buy a fig.
  assert.equal(card('market').next?.place,'fruit');
  assert.ok(trade(0));
  assert.equal(card('market').next?.place,'delivery');
  assert.ok(trade(market.destination!.id));
  assert.equal(card('market').count,2);
  assert.equal(card('market').next?.place,'fruit');
});

test('both animals need actual supplies and can be cared for in either order',()=>{
  for(const first of ['chicken','donkey'] as const){
    const {home,tasks,card}=fixture();
    const give=(kind:'donkey'|'chicken')=>{
      const animal:FaunaAgent={id:'test:'+kind,kind,x:0,y:1,z:0,heading:0,homeX:0,homeZ:0,
        radius:kind==='donkey'?.53:.2,scale:1,halfHeight:.4,moving:false,speed:0,seed:3,time:0,phase:0};
      const care=new AnimalCare(home,()=>[animal]),p={x:0,z:-1};
      const id=care.targets(p)[0].id;
      assert.equal(care.use(id,p),true);tasks.action(id);
      assert.equal(care.use(id,p),false);
    };
    give(first);
    const second=first==='chicken'?'donkey':'chicken';
    assert.equal(card('yard').next!.place,second);
    give(second);
    assert.equal(card('yard').next,null);
    assert.equal(home.bag.water,0);assert.equal(home.bag.grain,1);
  }
});

test('a table needs a successful placement, and a carried item redirects fishing to a worktop',()=>{
  const {shop,bench,tasks,card}=fixture();
  const p={pos:bench.approach,heading:headingTo(bench.approach,shop.items[0])};
  const act=(id:string)=>{
    assert.ok(shop.use(id,p).ok);tasks.action(id);
  };
  act('work:take-0');
  assert.equal(card('lake').next!.place,'worktable');
  assert.equal(card('market').next!.place,'worktable');
  assert.equal(card('table').count,1);
  p.heading=headingTo(bench.approach,bench);act('work:table-0');
  assert.equal(card('table').next,null);assert.equal(card('lake').next!.place,'pier');
});

test('casting, waiting and empty nets grant nothing; the bonus counts once',()=>{
  const {tasks,card}=fixture();
  const fish=new Fishing();
  const pull=()=>tasks.action('harbor:net',undefined,fish.use(FISHING_SPOT).coins);
  fish.update(0,FISHING_SPOT);pull();pull();
  assert.equal(card('lake').count,0);
  fish.update(fish.biteAt+.05,FISHING_SPOT);pull();
  assert.equal(card('lake').count,1);
  fish.update(fish.biteAt+NET_TIMING.haul+.1,FISHING_SPOT);
  const start=15;
  fish.update(start,FISHING_SPOT);pull();
  fish.update(start+fish.biteAt+1,FISHING_SPOT);pull();pull();
  assert.equal(card('lake').next,null);
  assert.equal(tasks.snapshot().complete,1);
});

test('light requires a lit lamp at night, and does not alter the stored time or home flags',()=>{
  const {home,use,card}=fixture();
  use('lamp:0');assert.equal(card('evening').count,0);
  use('mat:0');assert.equal(card('evening').next!.place,'mat');
  use('mat:0');assert.equal(card('evening').next!.place,'lamp');
  use('lamp:0');assert.equal(card('evening').count,1);
  use('lamp:0');assert.equal(card('evening').next,null);
  assert.equal(home.period,'night');assert.equal(home.lamps.has(0),true);
});

test('profile isolation, slot-specific clear, admissible old deliveries and late unrelated writes',()=>{
  const {tasks,trade,store,home,data,card}=fixture();
  const before='unchanged';data.set('gta:save',before);
  trade(0);trade(1);
  const old=new VillageTasks(home,undefined,store);
  old.action('harbor:net',undefined,2);
  tasks.action('work:take-1');
  assert.equal(card('lake').next,null);
  home.bind('other',store);assert.equal(tasks.snapshot().complete,0);
  tasks.action('animal:0grain:chick');
  home.bind(profile,store);assert.equal(card('table').count,1);
  assert.equal(tasks.clear(),true);assert.equal(tasks.snapshot().complete,0);
  home.bind('other',store);assert.equal(card('yard').count,1);
  home.bind(profile,store);assert.equal(card('market').count,0);
  assert.equal(home.trade.delivered,1);assert.equal(data.get('gta:save'),before);
  data.delete(key);
  assert.equal(new VillageTasks(home,undefined,store).snapshot().cards.find(t=>t.id==='market')!.count,2);
});

test('invalid, newer and unavailable task slots remain untouched, including on explicit clear',()=>{
  for(const raw of ['{','null','{"v":3,"done":[]}','{"v":1,"done":["perfect"]}','{"v":1,"done":["fed","fed"]}',
    '{"v":1,"done":["<svg>"]}','{"v":1,"done":[],"new":true}',' '.repeat(1040)]){
    const {tasks,data}=fixture(raw);
    tasks.action('harbor:net',undefined,2);
    assert.equal(tasks.snapshot().local,false);
    assert.equal(tasks.snapshot().complete,1);
    assert.equal(tasks.clear(),false);
    assert.equal(data.get(key),raw);
  }
  const {home,tasks,data}=fixture();
  const newer='{"v":2}';data.set(key,newer);
  tasks.action('work:take-3');assert.equal(data.get(key),newer);
  const unavailable=new VillageTasks(home,undefined,{getItem:()=>null,setItem:()=>{throw Error('quota');}});
  unavailable.action('work:take-8');assert.equal(unavailable.snapshot().local,false);
});

test('only actionable activities render destination buttons and the panel uses no save-provided markup',()=>{
  const {tasks,use,home}=fixture();
  const html=()=>tasks.render(glyph=>'<svg id="'+glyph+'"></svg>');
  const count=()=>html().match(/<button /g)?.length??0;
  home.notice='<script>malicious</script>';
  assert.doesNotMatch(html(),/malicious/);
  assert.equal(count(),ACTIVITIES.length);
  use('mill:0');assert.equal(count(),ACTIVITIES.length-1);
  assert.match(html(),/Em preparo/);
  tasks.action('harbor:net',undefined,2);
  assert.equal(count(),ACTIVITIES.length-2);
  assert.match(html(),/Concluído/);
});


test('a completed village restores every milestone, renders a summary and offers no empty route',()=>{
  const done=ACTIVITIES.flatMap(a=>a.steps);
  assert.equal(new Set(done).size,14);
  const {tasks,data,home}=fixture(JSON.stringify({v:1,done}));
  const sheet=tasks.snapshot();
  assert.equal(sheet.complete,sheet.total);
  assert.ok(sheet.cards.every(c=>c.count===c.total&&c.next===null));
  const html=tasks.render(()=>'<svg></svg>');
  assert.match(html,/Você concluiu todos os ofícios de Cafarnaum/);
  assert.doesNotMatch(html,/data-place=|<button/);
  const stamp=data.get(key);
  tasks.action('harbor:net',undefined,3);
  assert.equal(data.get(key),stamp);
  assert.equal(home.notice,''); // no duplicate fanfare on replay
  assert.equal(tasks.clear(),true);
  assert.equal(tasks.snapshot().complete,0);
  assert.equal(tasks.snapshot().cards.filter(c=>c.next?.place).length,sheet.total);
});

test('a blocked storage read also leaves task goals playable for the current visit',()=>{
  const {home}=fixture();
  let writes=0;
  const tasks=new VillageTasks(home,undefined,{getItem:()=>{throw Error('blocked');},setItem:()=>{writes++;}});
  tasks.action('animal:0water:donkey');
  assert.equal(tasks.snapshot().local,false);
  assert.equal(writes,0);
  assert.match(tasks.render(()=>''),/só na memória do jogo/);
  assert.equal(tasks.snapshot().cards.find(c=>c.id==='yard')?.next?.place,'chicken');
});
