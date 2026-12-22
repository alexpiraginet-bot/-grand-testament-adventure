import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {buildingPoint,missionRoutes,pathIntersects,settlementLayout} from '../src/world-layout.ts';
import {districts} from '../src/districts.ts';
import {planDwelling,STEP_RUN,STEP_WIDTH} from '../src/dwelling-plan.ts';
import {settlementDetails} from '../src/settlement-details.ts';
import {marketLayout,collide} from '../src/market-layout.ts';
import {townLife} from '../src/town-life-layout.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {headingTo} from '../src/interactions.ts';
import {workSites} from '../src/handwork-layout.ts';
import {Workshop} from '../src/handwork-physics.ts';
import {Household} from '../src/household.ts';
import {MarketPlay} from '../src/market-play.ts';
import {handwork} from '../src/handwork.ts';
import {EARTH_HEIGHT} from '../src/interiores-layout.ts';
import type {HouseMaps} from '../src/facade-materials.ts';

const read=(path:string)=>JSON.parse(readFileSync(new URL('../'+path,import.meta.url),'utf8'));
function city(){
  const t=new Terrain(read('public/world/cafarnaum.json'),decodeHeights(read('public/world/cafarnaum-heights.json')));
  const routes=missionRoutes(t),center=t.meta.places.find(p=>p.id==='Capernaum')!;
  const lots=settlementLayout(t,routes,center.x,center.z);
  const homes=districts(t,lots,routes).map((b,i)=>planDwelling(t,b,i)),plans=homes.map(h=>h.plan);
  const boxes=plans.map(b=>({...b,hx:b.w/2+.04,hz:b.d/2+.04}));
  const thresholds=homes.map(h=>{
    const b=h.plan,d=STEP_RUN*h.steps.length+.52;
    return {...buildingPoint(b,h.gate.x,b.d/2+d/2),rot:b.rot,hx:STEP_WIDTH/2,hz:d/2};
  });
  // Placement reads just the approved wall's bounds. No GLB or renderer required.
  const {max,min}=read('src/data/tripo-assets.json').assets['muro-pedra'].bounds;
  const box=new THREE.Box3(new THREE.Vector3(...min),new THREE.Vector3(...max));
  const wall=new THREE.BoxGeometry(...box.getSize(new THREE.Vector3()).toArray());
  wall.translate(...box.getCenter(new THREE.Vector3()).toArray());
  const details=settlementDetails(t,plans,routes,[...boxes,...thresholds],new THREE.Mesh(wall));
  const stations=marketLayout(t,homes,routes,[...boxes,...thresholds,...details.boxes]);
  const exterior=[...details.boxes,...stations.flatMap(p=>p.colliders)];
  const physics=new VillagePhysics(t,homes,exterior);
  const pt=([x,z]:number[])=>({x,z});
  const start=pt(t.meta.points.start),beach=pt(t.meta.points.beach);
  const life=townLife({terrain:t,start,beach,routes,plans,boxes:[...boxes,...exterior],margin:60});
  const keep=[...routes,...life?.keepClear??[]];
  return {start,terrain:t,physics,homes,stations,keep,obstacles:[...boxes,...thresholds,...exterior]};
}

const layout=city();

test('Cafarnaum work surfaces leave missions, doors and shops clear and all pieces can be lifted and rested',()=>{
  const sites=workSites(layout);
  assert.deepEqual(workSites(layout),sites);
  assert.equal(sites.length,72);
  assert.ok(Math.hypot(sites[0].x-layout.start.x,sites[0].z-layout.start.z)<=10.41);
  const w=new Workshop(layout.physics,sites);
  assert.equal(w.items.length,144);
  for(const s of sites){
    assert.ok(!layout.keep.some(r=>pathIntersects(r,s.box)));
    assert.ok(!layout.obstacles.some(b=>collide(s.box,b,.12)));
    assert.equal(layout.physics.blocked(s.approach.x,s.approach.z),false);
  }
  for(const s of layout.stations)assert.equal(w.blocked(s.approach.x,s.approach.z),false);
  for(const item of w.items){
    const t=sites[item.table],pos=t.approach,p={pos,heading:headingTo(pos,item)};
    assert.ok(w.use('work:take-'+item.id,p).ok);
    p.heading=headingTo(pos,t);
    assert.ok(w.use('work:table-'+t.id,p).ok);
    p.heading=headingTo(pos,item);
    assert.ok(w.use('work:take-'+item.id,p).ok);
    p.heading+=Math.PI;
    assert.ok(w.use('work:loose',p).ok,'release '+item.id);
    for(let f=0;f<90&&w.active;f++)w.step(1/30,pos);
    assert.equal(w.active,0,'sleep '+item.id);
    assert.ok(Math.abs(item.y-layout.physics.heightAt(item.x,item.z))<1e-5);
    assert.ok(new Workshop(layout.physics,sites).restore(w.encode(),false));
  }
});

test('separate local saves, an occupied hand and a paid delivery cannot duplicate inventory',()=>{
  const old=Object.getOwnPropertyDescriptor(globalThis,'localStorage');
  const data=new Map<string,string>();
  const storage={getItem:(key:string)=>data.get(key)??null,setItem:(key:string,value:string)=>{data.set(key,value);}};
  try{
    Object.defineProperty(globalThis,'localStorage',{value:storage,configurable:true});
    const {physics,homes,stations}=layout;
    const town={physics,homes,market:stations,boxes:layout.obstacles,thresholds:[]} as unknown as Parameters<typeof handwork>[0];
    const life=new Household(physics),market=new MarketPlay(stations,life);
    life.bind('first',storage);
    const work=handwork(town,new THREE.Group(),life,market,{} as HouseMaps,true,layout.keep);
    const t=work.tables[0],pos=t.approach;
    const p={pos,heading:headingTo(pos,work.snapshot().items[0])};
    const potter=stations.find(s=>s.kind==='potter')!;
    const coins=life.trade.coins,bag={...life.bag};
    assert.ok(work.use('work:take-0',p));work.update(p,.5);
    assert.equal(work.canTrade(potter.id),false);
    assert.equal(work.carrying,true);
    assert.equal(life.trade.coins,coins);
    life.bind('second',storage);work.update(p,.5);
    assert.equal(work.carrying,false);
    assert.equal(work.snapshot().items[0].table,0);
    life.bind('first',storage);work.update(p,.5);
    assert.equal(work.snapshot().held,0);
    p.heading=headingTo(pos,t);
    assert.ok(work.use('work:table-0',p));work.update(p,.5);
    assert.ok(work.canTrade(potter.id)&&market.use(potter.id));work.update(p,.5);
    assert.equal(work.snapshot().delivery,true);
    assert.equal(work.snapshot().held,null);
    assert.equal(work.carrying,true);
    assert.equal(work.targets(p).length,0);
    assert.equal(work.use('work:take-1',p),false);
    assert.equal(life.trade.coins,coins);
    assert.ok(market.use(market.destination!.id));
    work.update(p,.5);
    assert.equal(work.snapshot().delivery,false);
    assert.equal(work.carrying,false);
    assert.equal(life.trade.coins,coins+2);
    assert.equal(life.trade.delivered,1);
    assert.deepEqual(life.bag,bag);
  }finally{
    if(old)Object.defineProperty(globalThis,'localStorage',old);
    else Reflect.deleteProperty(globalThis,'localStorage');
  }
});

test('indoor supports use the packed-earth surface and keep bedding free',()=>{
  const w=new Workshop(layout.physics,workSites(layout)),h=layout.homes[5],b=h.plan;
  const mat=h.fixtures.find(f=>f.kind==='mat')!;
  const place=(x:number,z:number)=>{
    const p=buildingPoint(b,x,z);
    return w.restore(JSON.stringify({version:1,count:w.items.length,changes:[[0,'g',p.x,p.z,0,0,0]]}),false);
  };
  assert.equal(place(mat.x,mat.z),false);
  assert.ok(place(0,h.partition-1.15));
  assert.ok(Math.abs(w.items[0].y-(b.y+EARTH_HEIGHT))<.0001);
});

test('Cafarnaum tosses keep all workshop pieces and fragments clear of walls and resumable',()=>{
  const sites=workSites(layout),resume=new Workshop(layout.physics,sites);
  let broken=0,soft=0;
  for(let id=0;id<sites.length*2;id++){
    const w=new Workshop(layout.physics,sites);
    const item=w.items[id],pos=sites[item.table].approach;
    const p={pos,heading:headingTo(pos,item),speed:id%2?5.2:0};
    assert.ok(w.use('work:take-'+id,p).ok);
    p.heading+=Math.PI;
    assert.ok(w.use('work:toss',p).ok);
    for(let i=0;i<2000&&(w.active||w.debris.breaks.some(b=>!b.rest));i++){
      w.step(.01,pos);
      assert.equal(layout.physics.blocked(item.x,item.z,.04),false);
      if(i%30===0)assert.ok(resume.restore(w.encode(),false));
    }
    assert.equal(w.active,0,'sleep '+id);
    assert.ok(resume.restore(w.encode(),false));
    if(item.kind==='jar'||item.kind==='bowl'){
      if(item.mode==='broken')broken++;
    }else{
      assert.equal(item.mode,'rest');
      soft++;
    }
    for(const b of w.debris.breaks)for(const f of b.parts){
      assert.ok(f.sleep&&f.y>=f.floor);
      assert.equal(layout.physics.blocked(f.x,f.z,.02),false);
    }
  }
  assert.ok(broken>0&&broken<=sites.length);
  assert.equal(soft,sites.length);
});

test('an explicit save checkpoints the timer without writing every frame',()=>{
  const old=Object.getOwnPropertyDescriptor(globalThis,'localStorage');
  const data=new Map<string,string>();
  let writes=0;
  const storage={getItem:(key:string)=>data.get(key)??null,setItem:(key:string,value:string)=>{
    data.set(key,value);
    if(key.startsWith('gta.workshop.'))writes++;
  }};
  try{
    Object.defineProperty(globalThis,'localStorage',{value:storage,configurable:true});
    const {physics,homes,stations}=layout;
    const town={physics,homes,market:stations,boxes:layout.obstacles,thresholds:[]} as unknown as Parameters<typeof handwork>[0];
    const life=new Household(physics),market=new MarketPlay(stations,life);
    life.bind('ceramics',storage);
    const work=handwork(town,new THREE.Group(),life,market,{} as HouseMaps,true,layout.keep);
    const pos=work.tables[1].approach,p={pos,heading:headingTo(pos,work.snapshot().items[2])};
    const hits:string[]=[];
    work.onImpact((kind,broken)=>hits.push(kind+(broken?'!':'')));
    assert.ok(work.use('work:take-2',p));work.update(p,.4);
    assert.ok(work.framing>0&&work.framing<1);
    p.heading+=Math.PI;
    assert.ok(work.use('work:toss',p));
    assert.equal(work.framing,1);
    for(let i=0;i<130;i++)work.update(p,.01);
    assert.deepEqual(hits,['bowl!']);
    const before=writes;
    for(let i=0;i<180;i++)work.update(p,.01);
    assert.equal(writes,before);
    const state=work.snapshot();
    assert.equal(work.framing,0);
    work.persist();
    assert.equal(writes,before+1);
    life.bind('other',storage);work.update(p,0);
    assert.equal(work.snapshot().broken.length,0);
    life.bind('ceramics',storage);work.update(p,0);
    assert.deepEqual(work.snapshot().broken,state.broken);
    assert.equal(work.snapshot().shards.length,0);
  }finally{
    if(old)Object.defineProperty(globalThis,'localStorage',old);
    else Reflect.deleteProperty(globalThis,'localStorage');
  }
});
