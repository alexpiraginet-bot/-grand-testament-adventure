import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import type {HouseMaps} from '../src/facade-materials.ts';
import type {Vec2} from '../src/missions.ts';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {buildingPoint,missionRoutes,settlementLayout} from '../src/world-layout.ts';
import {districts,districtStreets,yards} from '../src/districts.ts';
import {planDwelling,STEP_RUN,STEP_WIDTH} from '../src/dwelling-plan.ts';
import {settlementDetails} from '../src/settlement-details.ts';
import {marketLayout} from '../src/market-layout.ts';
import {townLife} from '../src/town-life-layout.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {plantVillage} from '../src/grove-layout.ts';
import {workSites} from '../src/handwork-layout.ts';
import {setupHarbor} from '../src/harbor.ts';
import {npcCrossesBox} from '../src/npc-navigation.ts';
import {renderedGroundHeight} from '../src/village-house-placement.ts';
import {StreetCrowd,RESIDENT_RADIUS,residentPlan,type Wardrobe,type Resident} from '../src/residents.ts';
import {StreetSpace,segmentDistance2,squared} from '../src/street-space.ts';
import {StreetNeighbours} from '../src/street-neighbours.ts';
import {StreetMotion} from '../src/street-motion.ts';
import {CrowdScene} from '../src/crowd-scene.ts';
import {animalYards} from '../src/animal-care.ts';
import {faunaAssetsManifest} from '../src/fauna-assets-manifest.ts';
import {createFaunaPopulation} from '../src/fauna-population.ts';
import {faunaObstacles} from '../src/fauna-steering.ts';
import {stepFauna} from '../src/fauna-simulation.ts';

const read=(file:string)=>JSON.parse(readFileSync(new URL('../'+file,import.meta.url),'utf8'));
const models:Wardrobe[]=read('src/data/resident-assets.json');
function streets(){
  const terrain=new Terrain(read('public/world/cafarnaum.json'),decodeHeights(read('public/world/cafarnaum-heights.json')));
  const routes=missionRoutes(terrain),center=terrain.meta.places.find(p=>p.id==='Capernaum')!;
  const lots=settlementLayout(terrain,routes,center.x,center.z);
  const homes=districts(terrain,lots,routes).map((b,i)=>planDwelling(terrain,b,i)),plans=homes.map(h=>h.plan);
  const boxes=plans.map(b=>({...b,hx:b.w/2+.04,hz:b.d/2+.04}));
  const thresholds=homes.map(h=>{
    const b=h.plan,d=STEP_RUN*h.steps.length+.52;
    return {...buildingPoint(b,h.gate.x,b.d/2+d/2),rot:b.rot,hx:STEP_WIDTH/2,hz:d/2};
  });
  // Bounds used by the real placement pass, without downloading a model.
  const {max,min}=read('src/data/tripo-assets.json').assets['muro-pedra'].bounds;
  const box=new THREE.Box3(new THREE.Vector3(...min),new THREE.Vector3(...max));
  const wall=new THREE.BoxGeometry(...box.getSize(new THREE.Vector3()).toArray());
  wall.translate(...box.getCenter(new THREE.Vector3()).toArray());
  const details=settlementDetails(terrain,plans,routes,[...boxes,...thresholds],new THREE.Mesh(wall));
  const market=marketLayout(terrain,homes,routes,[...boxes,...thresholds,...details.boxes]);
  const exterior=[...details.boxes,...market.flatMap(s=>s.colliders)];
  const physics=new VillagePhysics(terrain,homes,exterior),point=([x,z]:number[])=>({x,z});
  const start=point(terrain.meta.points.start),beach=point(terrain.meta.points.beach);
  const life=townLife({terrain,start,beach,routes,plans,boxes:[...boxes,...exterior],margin:60});
  const story=life?.keepClear??[],keep=[...routes,...story];
  const physical=[...boxes,...thresholds,...exterior];
  const work=workSites({terrain,physics,homes,stations:market,keep,obstacles:physical});
  const harbor=setupHarbor(new THREE.Scene(),terrain,{} as HouseMaps,true);
  const blocked=[...physical,...work.map(t=>t.box),...harbor.obstacles];
  const grove=plantVillage(terrain,keep,blocked,true),obstacles=[...blocked,...grove.trunks];
  return {terrain,routes,homes,work,story,obstacles,market,harbor,start,physics,blocked,plans,treeBlocked:grove.treeBlocked};
}
const city=streets();
const {market,start,terrain,harbor}=city;
const visit=buildingPoint(market[0],0,4.12);
const crowd=new StreetCrowd(city,models,false);

test('Cafarnaum keeps the same inhabitants across budgets, including vendors and social groups',()=>{
  const people=crowd.people,light=new StreetCrowd(city,models,true);
  assert.deepEqual(people,light.people);
  assert.deepEqual(residentPlan(city,[]),[]);
  // Census for the shipped terrain and obstacle set. Keep the R16 guide
  // synchronized when changing the street or harbor layout.
  assert.equal(people.length,1193);
  assert.equal(people.filter(p=>p.route.length>1).length,965);
  assert.equal(people.filter(p=>p.route.length>2).length,567);
  assert.equal(people.filter(p=>p.partner!==null).length,196);
  const count=(kind:Resident['purpose'])=>people.filter(p=>p.purpose===kind).length;
  assert.deepEqual([count('vendor'),count('shopper'),count('traveller'),count('conversation'),count('shore'),count('neighbour')],
    [75,76,259,196,27,560]);
  assert.ok(people.filter(p=>squared(p,visit)<13**2).length>=8);
  assert.ok(people.filter(p=>squared(p,market[2])<13**2).length>=18);
  const sellers=people.filter(p=>p.station);
  assert.equal(sellers.length,market.filter(s=>s.merchant).length);
  for(const p of sellers)if(p.station?.kind==='fruit')assert.equal(p.model,3);
  for(const p of people)if(p.partner!==null){
    const other=people[p.partner];
    assert.equal(other.partner,p.id);
    assert.notEqual(other.model,p.model);
    assert.ok(squared(p,other)>1.22**2&&squared(p,other)<1.85**2);
  }
  light.update(market[2].approach,.016);
  assert.equal(light.near.length,40);
  assert.ok(light.near.every(p=>light.occupied(p.x,p.z,.01)));
});

test('Ultra expands participation up to 156 within 90 m without changing the local cast or the mobile limit',()=>{
  const scene=new CrowdScene(),ultra=new StreetCrowd(city,models,false,true);
  const compatible=new StreetCrowd(city,models,true,true);
  assert.deepEqual(ultra.people,crowd.people);
  assert.ok(ultra.people.length<=1300);
  assert.deepEqual([compatible.tier,compatible.range,compatible.limit],['light',38,40]);
  assert.deepEqual([crowd.tier,crowd.range,crowd.limit],['high',70,100]);
  assert.equal(ultra.tier,'ultra');
  scene.crowd=ultra;
  for(const here of [start,visit,...yards]){
    ultra.update(here,0);
    const snapshot=scene.diagnostics();
    assert.deepEqual([snapshot.radius,snapshot.limit,snapshot.active],[90,156,156]);
    assert.equal(snapshot.total,ultra.people.length);
    assert.equal(new Set(snapshot.agents.map(a=>a.id)).size,156);
    assert.ok(snapshot.agents.every(a=>squared(a,here)<90**2));
    for(let i=0;i<90;i++)ultra.update(here,1/60);
    assert.ok(ultra.moving>25);
    assert.ok(ultra.near.filter(r=>r.lod===0).length<=12);
    assert.ok(ultra.near.filter(r=>r.lod<2).length<=40);
    assert.ok(ultra.near.every(r=>Number.isFinite(r.y+r.stride+r.heading)));
  }
  const end={x:harbor.piers[0].x,z:354};
  ultra.update(end,0);
  assert.ok(ultra.near.length<156&&ultra.near.some(r=>squared(end,r)>85**2));
  scene.dispose();
});

test('Full pedestrian links clear walls, thresholds, tables, trees, shop approaches and quay furniture',()=>{
  const piers=new Set<number>();
  const doors=city.homes.map(h=>buildingPoint(h.plan,h.gate.x,h.plan.d/2+1.06));
  const lanes=districtStreets.filter(s=>s.ax!==s.bx||s.az!==s.bz).map(({ax,az,bx,bz})=>({
    x:(ax+bx)/2,z:(az+bz)/2,rot:Math.atan2(az-bz,bx-ax),hx:Math.hypot(bx-ax,bz-az)/2,hz:.4,
  }));
  for(const p of crowd.people){
    const boxes=p.deck?harbor.barriers:city.obstacles;
    for(const [i,b] of p.route.entries()){
      const a=p.route[Math.max(0,i-1)],length=Math.hypot(b.x-a.x,b.z-a.z);
      for(const box of boxes){
        if(Math.abs(a.x-box.x)+Math.abs(a.z-box.z)>1.42*(length+box.hx+box.hz+1))continue;
        assert.ok(!npcCrossesBox(a,b,box,RESIDENT_RADIUS),'route '+p.id);
      }
      for(const door of doors)assert.ok(segmentDistance2(door,a,b)>.82**2);
      if(p.station)continue;
      for(const lane of lanes)assert.ok(!npcCrossesBox(a,b,lane,RESIDENT_RADIUS));
      for(const s of market)assert.ok(segmentDistance2(s.approach,a,b)>(s.merchant?1.65:1)**2);
      for(const t of city.work)assert.ok(segmentDistance2(t.approach,a,b)>1.07**2);
      if(!p.deck)continue;
      const pier=harbor.piers.find(q=>Math.abs(q.x-b.x)<q.half)!;
      piers.add(pier.x);
      assert.ok(Math.abs(pier.x-b.x)>RESIDENT_RADIUS+.55);
      assert.ok(b.z<=pier.z+pier.length-5.5);
      assert.ok(harbor.lamps.every(l=>segmentDistance2(l,a,b)>.59**2));
      assert.equal(p.y,harbor.deckHeight(p.x,p.z));
    }
  }
  assert.equal(piers.size,2);
});


test('Near the opening, stalls and pier, agents leave the player, camera and trades clear',()=>{
  const active=new StreetCrowd(city,models,false),space=new StreetSpace(city);
  const views:[Vec2,Vec2][]=[
    [visit,buildingPoint(market[0],0,8.5)],
    [start,{x:start.x,z:start.z-4.4}],
    ...market.slice(0,8).filter(s=>s.merchant).map((s):[Vec2,Vec2]=>[s.approach,buildingPoint(s,1,5.52)]),
    [{x:-3.65,z:354},{x:-3.65,z:349.9}],
  ];
  for(const [p,eye] of views)for(let frame=0;frame<115;frame++){
    active.update(p,.09,[],eye);
    if(frame%6)continue;
    assert.ok(active.moving>0&&active.near.length<=100);
    for(const [i,r] of active.near.entries()){
      assert.ok(squared(p,r)>.78**2);
      assert.ok(Number.isFinite(r.heading+r.speed+r.y+r.stride));
      if(!r.station){
        assert.ok(segmentDistance2(r,p,eye)>.49**2);
        if(!r.deck)assert.ok(!space.blocked(r,r));
      }
      assert.equal(r.y,r.deck?harbor.deckHeight(r.x,r.z):renderedGroundHeight(terrain,r.x,r.z));
      for(let j=i+1;j<active.near.length;j++)assert.ok(squared(r,active.near[j])>.74**2);
    }
  }
  const p=market[0].approach;
  active.update(p,0);
  const seller=active.near.find(r=>r.station?.id===0)!;
  assert.ok(active.targets(p,true).some(t=>t.id==='gift:'+seller.id));
  assert.equal(active.greet(seller.id),seller);
  active.update(p,.05);
  assert.equal(seller.gesture,'greet');
  assert.equal(seller.speed,0);
  const before=seller.time;
  active.update(p,0);
  assert.equal(seller.time,before);
});

test('A walker detours around the player or an animal, rejoins the route and stays in the live spatial index',()=>{
  const space=new StreetSpace({terrain,routes:[],homes:[],market:[],obstacles:[]});
  const a={x:10,z:-25},b={x:20,z:-25};
  assert.ok(space.clear(a,b));
  for(const animal of [false,true]){
    const obstacle={x:15,z:-25,radius:.61};
    const r:Resident={...crowd.people[0],...a,y:space.height(a),station:null,purpose:'traveller',
      wait:0,heading:Math.PI/2,watch:null,pace:1,route:[a,b],next:1};
    const index=new StreetNeighbours();
    index.add(r);
    const sim=new StreetMotion(space,index,[r],undefined);
    const hero=animal?{x:18,z:-31}:obstacle;
    let sidestep=0;
    for(let i=0;i<360&&r.next===1;i++){
      const last={x:r.x,z:r.z};
      sim.frame(hero,.05,animal?[obstacle]:[]);
      sim.update(r,.05,squared(hero,r));
      assert.ok(squared(r,last)<.09**2);
      assert.ok(index.blocked(r.x,r.z,.05));
      assert.ok(squared(obstacle,r)>(animal?.97:.78)**2);
      sidestep=Math.max(sidestep,Math.abs(r.z-a.z));
    }
    assert.ok(sidestep>1);
    assert.equal(r.next,0);
    assert.equal(index.blocked(a.x,a.z,.1),false);
  }
});

test('A bystander holds the camera gap until the player turns away, then returns without sliding',()=>{
  const space=new StreetSpace({terrain,routes:[],homes:[],market:[],obstacles:[]});
  const a={x:15,z:-25},p={x:13,z:-25};
  const r:Resident={...crowd.people[0],...a,y:space.height(a),station:null,purpose:'neighbour',
    wait:0,watch:null,pace:1,route:[a],next:0};
  const index=new StreetNeighbours();
  index.add(r);
  const sim=new StreetMotion(space,index,[r],undefined);
  const step=(eye:Vec2)=>{
    sim.frame(p,.05,[],eye);
    sim.update(r,.05,squared(p,r));
  };
  const eye={x:17,z:-25};
  for(let i=0;i<180;i++)step(eye);
  assert.ok(segmentDistance2(r,p,eye)>1);
  const waiting={x:r.x,z:r.z};
  for(let i=0;i<180;i++)step(eye);
  assert.equal(squared(r,waiting),0);
  for(let i=0;i<180;i++)step({x:13,z:-21});
  assert.ok(squared(r,a)<1e-7);
  assert.equal(r.speed,0);
});

test('Story and teaching routes stay walkable on the mobile budget with a following companion',()=>{
  const light=new StreetCrowd(city,models,true);
  assert.ok(city.story.length);
  let player=start;
  for(const s of [...city.routes,...city.story]){
    const samples=Math.max(1,Math.ceil(Math.hypot(s.bx-s.ax,s.bz-s.az)/.51));
    for(let i=0;i<=samples;i++){
      const x=s.ax+(s.bx-s.ax)*i/samples,z=s.az+(s.bz-s.az)*i/samples;
      const next={x,z};
      light.update(next,.09,[player]);
      assert.ok(!light.blocks(x,z,player));
      assert.ok(!light.occupied(x,z,.38));
      player=next;
    }
  }
});

test('An animal that loaded before a stationary resident gets room without a teleport',()=>{
  const space=new StreetSpace({terrain,routes:[],homes:[],market:[],obstacles:[]});
  const a={x:15,z:-25},p={x:4,z:-25};
  const r:Resident={...crowd.people[0],...a,y:space.height(a),station:null,purpose:'neighbour',
    wait:12,watch:null,pace:1,route:[a],next:0};
  const index=new StreetNeighbours();
  index.add(r);
  const sim=new StreetMotion(space,index,[r],undefined);
  const animal={x:15.28,z:-25,radius:.65};
  for(let frame=0;frame<330;frame++){
    const last={x:r.x,z:r.z};
    sim.frame(p,.035,[animal]);
    sim.update(r,.035,squared(p,r));
    assert.ok(squared(r,last)<=.04**2);
    assert.ok(squared(r,animal)>=squared(last,animal)-1e-9);
  }
  assert.ok(squared(r,animal)>(RESIDENT_RADIUS+animal.radius)**2);
  assert.equal(r.speed,0);
});

test('Livestock and residents share entry checks and body clearance through the city and shore',()=>{
  const residents=new StreetCrowd(city,models,false,true);
  const blocked=faunaObstacles(city.blocked,city.treeBlocked),assets=faunaAssetsManifest(false);
  const occupied=(x:number,z:number,r:number)=>residents.occupied(x,z,r);
  const population=createFaunaPopulation({
    terrain:{size:terrain.size,meta:terrain.meta,inside:terrain.inside.bind(terrain),heightAt:(x,z)=>city.physics.ground(x,z)},
    routes:city.routes,buildings:city.plans,courtyards:animalYards(terrain.meta.points.start),
    species:assets.map(a=>a.kind),bodies:Object.fromEntries(assets.map(a=>[a.kind,a.body])),
    blocked,occupied,maxAgents:48,
  });
  const stops=city.routes.slice(0,4).map(s=>({x:(s.ax+s.bx)/2,z:(s.az+s.bz)/2}));
  const seen=new Set<string>();
  for(const p of [start,visit,...yards,...stops,{x:-12,z:335},{x:24,z:330}]){
    for(let i=0;i<60;i++){
      const {agents}=population.update(p);
      stepFauna(agents,population.habitatTerrain,blocked,p,.05,{activeRadius:45,occupied});
      residents.update(p,.05,agents,{x:p.x,z:p.z-4.34});
      for(const a of agents){
        if(a.kind==='fish'||squared(p,a)>45**2)continue;
        seen.add(a.kind);
        assert.ok(!occupied(a.x,a.z,a.radius),a.id);
      }
    }
  }
  assert.ok(seen.has('chicken')&&seen.has('donkey'));
});

test('Neighbours take turns conversing, pause and answer a greeting before resuming',()=>{
  const active=new StreetCrowd(city,models,false);
  active.update(visit,0);
  const host=active.near.find(r=>r.partner!==null&&r.route.length===1&&
    active.people[r.partner].route.length===1)!;
  const guest=active.people[host.partner!];
  const gestures=new Set<string>();
  for(let i=0;i<240;i++){
    active.update(visit,.05);
    gestures.add([host,guest].map(p=>Number(p.gesture!=='idle')).join(''));
  }
  assert.ok(['10','01','00'].every(key=>gestures.has(key)));
  const player={x:host.x+1.2,z:host.z};
  assert.equal(active.greet(host.id),host);
  active.update(player,.05);
  assert.equal(host.gesture,'greet');
  assert.ok(host.attention>0&&guest.gesture==='idle');
  for(let i=0;i<120;i++)active.update(visit,.05);
  assert.equal(host.attention,0);
  assert.equal(host.partner,guest.id);
});

test('installed density follows a live change at rest and preserves identity, position and the nearest residents',()=>{
  const c=new StreetCrowd(city,models,false,true),initial=c.people.slice();
  c.update(visit,0);
  const top=c.near.slice(0,12),ids=c.near.map(r=>r.id);
  const positions=c.people.map(r=>[r.x,r.z]);
  top[0].greeted=true;
  for(const [density,range,limit] of [['max',118,240],['light',38,40],['high',70,100],['ultra',90,156],
    ['max',118,240],['auto',90,156]] as const){
    c.setDensity(density);
    c.update(visit,0);
    assert.deepEqual([c.range,c.limit,c.near.length],[range,limit,limit]);
    assert.equal(new Set(c.near).size,limit);
    assert.ok(c.near.every(r=>initial[r.id]===r&&squared(r,visit)<range**2));
    assert.ok(top.every(r=>c.near.includes(r))&&top[0].greeted);
    assert.ok(c.near.filter(r=>r.lod===0).length<=12);
    if(limit>=156)assert.ok(ids.slice(0,140).every(n=>c.near.includes(initial[n])));
  }
  assert.deepEqual(c.people.map(r=>[r.x,r.z]),positions);
  c.setDensity('max');c.update(visit,1/40);
  assert.ok(c.moving>25);
  assert.deepEqual([c.range,c.limit,c.near.length],[118,240,240]);
});
