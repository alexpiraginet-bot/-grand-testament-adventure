import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import type {HouseMaps} from '../src/facade-materials.ts';
import type {Vec2} from '../src/missions.ts';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {GalileeField} from '../src/galilee-field.ts';
import {galileeRoads} from '../src/galilee-roads.ts';
import {galileeTowns} from '../src/galilee-towns.ts';
import {buildingPoint,missionRoutes,settlementLayout} from '../src/world-layout.ts';
import {districts} from '../src/districts.ts';
import {planDwelling,STEP_RUN,STEP_WIDTH} from '../src/dwelling-plan.ts';
import {settlementDetails} from '../src/settlement-details.ts';
import {marketLayout} from '../src/market-layout.ts';
import {townLife} from '../src/town-life-layout.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {plantVillage} from '../src/grove-layout.ts';
import {workSites} from '../src/handwork-layout.ts';
import {setupHarbor} from '../src/harbor.ts';
import {StreetCrowd,type Wardrobe} from '../src/residents.ts';
import {StreetSpace,squared} from '../src/street-space.ts';
import {StreetNeighbours} from '../src/street-neighbours.ts';
import {exploration} from '../src/traversal-scene.ts';
import {Household} from '../src/household.ts';
import {MarketPlay} from '../src/market-play.ts';
import {ContextAction} from '../src/context-action.ts';
import {candidates,receiver,switchFocus} from '../src/interactions.ts';

const bytes=(file:string)=>readFileSync(new URL('../'+file,import.meta.url));
const json=(file:string)=>JSON.parse(bytes(file).toString());
const models:Wardrobe[]=json('src/data/resident-assets.json');
function region(){
  const t=new Terrain(json('public/world/cafarnaum.json'),decodeHeights(json('public/world/cafarnaum-heights.json')));
  t.extend(new GalileeField(bytes('public/world/galilee-r17.bin'),t));
  const routes=missionRoutes(t),roads=galileeRoads(t),center=t.meta.places.find(p=>p.id==='Capernaum')!;
  const lots=settlementLayout(t,routes,center.x,center.z);
  const homes=districts(t,lots,routes).map((b,i)=>planDwelling(t,b,i)),plans=homes.map(h=>h.plan);
  const boxes=plans.map(b=>({x:b.x,z:b.z,rot:b.rot,hx:b.w/2+.04,hz:b.d/2+.04}));
  const thresholds=homes.map(h=>{
    const b=h.plan,d=STEP_RUN*h.steps.length+.52;
    return {...buildingPoint(b,h.gate.x,b.d/2+d/2),rot:b.rot,hx:STEP_WIDTH/2,hz:d/2};
  });
  // Same wall bounds as the interactive build, without a model download.
  const {max,min}=json('src/data/tripo-assets.json').assets['muro-pedra'].bounds;
  const box=new THREE.Box3(new THREE.Vector3(...min),new THREE.Vector3(...max));
  const wall=new THREE.BoxGeometry(...box.getSize(new THREE.Vector3()).toArray());
  wall.translate(...box.getCenter(new THREE.Vector3()).toArray());
  const details=settlementDetails(t,plans,routes,[...boxes,...thresholds],new THREE.Mesh(wall));
  const towns=galileeTowns(t,roads,homes.length);
  const market=marketLayout(t,homes,routes,[...boxes,...thresholds,...details.boxes],towns,roads);
  const point=([x,z]:number[])=>({x,z}),start=point(t.meta.points.start),beach=point(t.meta.points.beach);
  const exterior=[...details.boxes,...market.flatMap(s=>s.colliders)];
  const local=(p:Vec2)=>Math.max(Math.abs(p.x),Math.abs(p.z))<1536;
  const story=townLife({terrain:t,start,beach,routes,plans,boxes:[...boxes,...exterior].filter(local),margin:60})?.keepClear??[];
  for(const town of towns){
    homes.push(...town.homes);boxes.push(...town.boxes);thresholds.push(...town.thresholds);
  }
  const physics=new VillagePhysics(t,homes,exterior);
  const physical=[...boxes,...thresholds,...exterior],keep=[...routes,...story];
  const work=workSites({terrain:t,physics,homes,stations:market,keep,obstacles:physical});
  const harbor=setupHarbor(new THREE.Scene(),t,{} as HouseMaps,true);
  const blocked=[...physical,...work.map(t=>t.box),...harbor.obstacles];
  const grove=plantVillage(t,keep,blocked.filter(local),true);
  return {physics,terrain:t,routes,homes,work,story,obstacles:[...blocked,...grove.trunks],market,harbor,towns,roads};
}
const city=region(),space=new StreetSpace(city);
const d=(a:Vec2,b:Vec2)=>Math.sqrt(squared(a,b));
const cast=()=>new StreetCrowd(city,models,false,true);

test('market visits and travelling groups extend the original cast in every profile',()=>{
  const c=cast(),traffic=c.caravans!;
  const old=new StreetCrowd({...city,roads:[],towns:[]},models,true);
  assert.equal(old.people.length,3165);
  assert.deepEqual(c.people.slice(0,old.people.length),old.people);
  assert.equal(traffic.first,3483);
  assert.equal(traffic.travelling,2341);
  assert.equal(c.people.length,5824);
  const preview=new StreetCrowd(city,models,true);
  const specs=(s:StreetCrowd)=>s.people.map(r=>[r.id,r.x,r.z,r.y,r.model,r.palette,r.purpose,r.loop]);
  assert.deepEqual(specs(c),specs(preview));
  const index=new StreetNeighbours(),loops=new Set<Vec2[]>();
  for(const [id,r] of c.people.entries()){
    assert.equal(r.id,id);
    assert.ok(!index.blocked(r.x,r.z,.66));
    index.add(r);
    if(id<old.people.length)continue;
    if(r.loop){assert.ok(!c.occupied(r.x,r.z,.25));loops.add(r.route);}
    else for(let i=1;i<r.route.length;i++)assert.ok(space.clear(r.route[i-1],r.route[i]));
    assert.equal(r.y,space.height(r));
    assert.ok(models.some(m=>m.id===r.model));
  }
  assert.ok(loops.size>=60);
  for(const route of loops)for(let i=0;i<route.length;i++){
    const a=route[i],b=route[(i+1)%route.length];
    assert.ok(!space.blocked(a,b));
    const n=Math.max(1,Math.ceil(d(a,b)/3));
    for(let j=0;j<n;j++)assert.ok(space.height({x:a.x+(b.x-a.x)*j/n,z:a.z+(b.z-a.z)*j/n})>.15);
  }
});

test('customers come, talk and move without obstructing exchanges in any of the six towns',()=>{
  const c=cast();
  c.setDensity('max');
  const market=buildingPoint(city.market[0],0,4.12);
  for(const center of [market,...city.towns.map(t=>t.center)]){
    c.update(center,0);
    const local=()=>c.near.filter(r=>!r.loop&&squared(r,center)<15**2);
    assert.ok(local().length>=(center===market?30:36));
    assert.ok(local().filter(r=>r.partner!==null).length>=8);
    assert.ok(local().filter(r=>r.purpose==='shopper').length>=4);
    const stalls=city.market.filter(s=>s.merchant&&squared(s,center)<11**2);
    const arrivals=local().filter(r=>r.purpose==='shopper'&&r.route.length>1);
    const start=arrivals.map(({x,z})=>({x,z}));
    for(let i=0;i<260;i++){
      c.update(center,.05);
      if(i%26)continue;
      // Some neighbouring vendors stand 71 cm from the next approach.
      // Protect the actual player capsule plus an extra 9 cm of clearance.
      for(const s of stalls)assert.ok(!c.occupied(s.approach.x,s.approach.z,.35));
      for(const p of local())if(!p.station)assert.ok(!space.blocked(p,p));
    }
    assert.ok(arrivals.some((r,i)=>d(r,start[i])>1.4));
    assert.ok(local().filter(r=>r.speed>.1).length>=6);
  }
});

test('nearby travellers stop for greetings, distant trips use elapsed time without invisible bodies',()=>{
  const c=cast(),traffic=c.caravans!;
  const out=city.roads.find(r=>r.id==='magdala--tiberias')!;
  const p=out.points[Math.floor(out.points.length/2)];
  c.update(p,0);
  const r=c.near.find(r=>r.loop&&d(p,r)>5)!;
  assert.ok(r);
  const next=r.route[r.next];
  const hero={x:r.x+1.4*Math.cos(r.heading),z:r.z+1.4*Math.sin(r.heading)};
  c.update(hero,0);
  assert.equal(c.greet(r.id),r);
  const greeting={x:r.x,z:r.z};
  for(let i=0;i<20;i++)c.update(hero,.1);
  assert.equal(r.gesture,'greet');
  assert.equal(d(greeting,r),0);
  assert.ok(c.targets(hero).some(t=>t.id==='resident:'+r.id));
  assert.equal(r.route[r.next],next);
  const far={x:13900,z:-12900};
  c.update(far,0);
  assert.ok(!traffic.active.includes(r));
  assert.equal(c.occupied(r.x,r.z,.1),false);
  for(let i=0;i<100;i++)c.update(far,.1);
  c.update(hero,0);
  assert.ok(c.near.includes(r)&&c.occupied(r.x,r.z,.01));
  assert.ok(d(greeting,r)>7&&d(greeting,r)<19);
  assert.ok(r.greeted&&r.attention===0);
  const snapshot=()=>traffic.active.map(a=>[a.id,a.x,a.y,a.z,a.heading,a.stride,a.time]);
  const before=snapshot();
  for(const dt of [0,-1,NaN,Infinity,0])c.update(hero,dt);
  assert.deepEqual(snapshot(),before);
  const arrivals=new Set(c.near.map(a=>a.id));
  let entered=false;
  c.setDensity('light');
  for(let i=0;i<1500;i++){
    c.update(hero,.1);
    assert.ok(c.near.length<=40&&traffic.active.length<30);
    if(c.near.some(a=>!arrivals.has(a.id)))entered=true;
  }
  assert.ok(entered,'a stationary camera should see new arrivals');
});

test('moving along regional corridors keeps individual bodies, walls and the road surface separate',()=>{
  const c=cast(),seen=new Set<number>();
  c.setDensity('max');
  for(const road of city.roads){
    for(let i=1;i<road.points.length;i+=9){
      const a=road.points[i-1],b=road.points[i],n=Math.ceil(d(a,b)/.68);
      for(let j=0;j<n;j++){
        const player={x:a.x+(b.x-a.x)*j/n,z:a.z+(b.z-a.z)*j/n};
        const before=new Map(c.near.filter(r=>r.loop).map(r=>[r.id,{x:r.x,z:r.z}]));
        c.update(player,.09);
        for(const r of c.caravans!.active){
          const prev=before.get(r.id);
          if(prev)assert.ok(d(r,prev)<.15);
          assert.ok(!space.blocked(r,r)&&r.y>.1&&r.y===space.height(r));
          for(const q of c.near)if(q!==r)assert.ok(squared(q,r)>.74**2);
          seen.add(r.id);
        }
      }
    }
  }
  assert.ok(seen.size>1200,'saw '+seen.size+' road walkers');
});

test('pairs wait for one another and pass a stationary camera or hero without turning back',()=>{
  const c=cast();
  c.setDensity('max');
  const onRoad=c.people.filter(r=>r.loop);
  assert.equal(onRoad.filter(r=>r.travellingWith!==undefined).length,1820);
  assert.equal(onRoad.filter(r=>r.travellingWith===undefined).length,521);
  for(const r of onRoad)if(r.travellingWith!==undefined){
    const other=c.people[r.travellingWith];
    assert.equal(other.travellingWith,r.id);
    assert.notEqual(other.model,r.model);
    assert.notEqual(other.palette,r.palette);
  }
  for(const road of city.roads.slice(0,12)){
    const mid=Math.floor(road.points.length/2),a=road.points[mid],b=road.points[mid+1];
    if(city.towns.some(s=>d(s.center,a)<150))continue;
    const player={x:a.x-(b.z-a.z)*.97/d(a,b),z:a.z+(b.x-a.x)*.97/d(a,b)};
    const eye={x:player.x+2.7,z:player.z+2.7};
    const waiting=new Map<number,number>();
    for(let i=0;i<1500;i++){
      c.update(player,.1,[],eye);
      for(const r of c.caravans!.active){
        if(r.travellingWith===undefined||r.travellingWith<r.id)continue;
        const other=c.people[r.travellingWith];
        assert.equal(r.direction,other.direction);
        assert.ok(d(r,other)<4.2);
        const idle=r.speed===0&&other.speed===0?(waiting.get(r.id)??0)+1:0;
        waiting.set(r.id,idle);
        assert.ok(idle<65,'stationary camera trapped pair '+r.id);
      }
    }
    const poses=()=>onRoad.map(r=>[r.x,r.y,r.z,r.heading,r.stride]);
    const before=poses();
    c.setDensity('light');c.update(player,0);
    c.setDensity('max');c.update(player,0);
    assert.deepEqual(poses(),before);
  }
});

test('added visitors still leave the episode and teaching paths clear on the lightweight budget',()=>{
  const c=new StreetCrowd(city,models,true);
  const [x,z]=city.terrain.meta.points.start;
  let previous={x,z};
  for(const s of [...city.routes,...city.story]){
    const n=Math.ceil(Math.hypot(s.bx-s.ax,s.bz-s.az)/.51);
    for(let i=0;i<=n;i++){
      const p={x:s.ax+(s.bx-s.ax)*i/n,z:s.az+(s.bz-s.az)*i/n};
      c.update(p,.09,[previous]);
      assert.ok(!c.blocks(p.x,p.z,previous));
      assert.ok(!c.occupied(p.x,p.z,.38));
      previous=p;
    }
  }
});

test('Tiberias market comparison uses the same camera location, elapsed time and radius',()=>{
  const center=city.towns.find(t=>t.id==='tiberias')!.center;
  const measure=(c:StreetCrowd)=>{
    c.setDensity('max');
    const history=[];
    for(let i=0;i<=300;i++){
      c.update(center,i ? .05 : 0);
      const here=c.near.filter(p=>squared(p,center)<15**2);
      history.push([here.length,here.filter(p=>p.speed>.1).length]);
    }
    return [history[0],history.at(-1)];
  };
  const baseline=new StreetCrowd({...city,roads:[],towns:[]},models,false,true);
  assert.deepEqual(measure(baseline),[[9,0],[12,5]]);
  assert.deepEqual(measure(cast()),[[43,0],[45,22]]);
});

test('running into a conversation at each market elicits one exchange and a safe sidestep',()=>{
  const {physics,harbor}=city;
  const centers=[buildingPoint(city.market[0],0,4.12),...city.towns.map(t=>t.center)];
  let crowd:StreetCrowd;
  const hero=exploration({physics,harbor,deck:harbor.deckHeight,wave:()=>0,crowd:()=>crowd,
    other:()=>false,boat:()=>undefined,say:()=>{}});
  function approach(){
    for(const r of crowd.near){
      if(r.deck||r.station||r.loop||r.route.length!==1||r.partner===null)continue;
      for(const heading of [0,Math.PI/2,Math.PI,-Math.PI/2]){
        const x=Math.sin(heading),z=-Math.cos(heading),pos={x:r.x-1.2*x,z:r.z-1.2*z};
        if(!physics.blocked(pos.x,pos.z)&&physics.clearLine(pos,r)&&!crowd.occupied(pos.x,pos.z,.4)&&
          !space.blocked(pos,r,true))return {r,x,z,pos,heading};
      }
    }
    assert.fail('expected room to approach a pair of neighbours');
  }
  let time=0;
  for(const hz of [14,30,60]){
    crowd=new StreetCrowd(city,models,hz===14,hz!==14);
    if(hz!==14)crowd.setDensity('max');
    const dt=1/hz;
    for(const center of centers){
      crowd.update(center,0);
      const {r,x,z,pos,heading}=approach(),body={pos,heading},start={x:r.x,z:r.z};
      const previous=crowd.contact.diagnostics().spoken;
      const lines=new Map<string,string>();
      let offset=0,reacted=false;
      hero.carry(pos,physics.heightAt(pos.x,pos.z));
      crowd.update(pos,0);
      for(let frame=0;frame<5*hz;frame++){
        const old={x:r.x,z:r.z},run=frame<.41*hz;
        hero.prepare(body,time,heading,dt,true);
        hero.manual(body,dt,{x:run?x:0,z:run?z:0,run,jump:false});
        crowd.update(pos,dt,[],{x:pos.x-4*x,z:pos.z-4*z});
        time+=dt;
        const line=hero.dialogue();
        if(line)lines.set(line.speaker,line.line);
        assert.ok(d(pos,r)>=.595-1e-8&&d(r,old)<=1.57*dt+1e-8);
        offset=Math.max(offset,d(r,start));
        if(r.gesture==='pardon')reacted=true;
      }
      const {last,spoken}=crowd.contact.diagnostics();
      assert.ok(last&&last.id===r.id&&spoken===previous+1);
      assert.deepEqual([...lines],[['Você',last.line],[crowd.label(r),last.reply]]);
      assert.ok(reacted&&offset>.1&&hero.dialogue()===null);
    }
  }
});

test('after a brush, both travellers pass the stationary hero together and resume their route',()=>{
  const c=cast(),road=city.roads.find(r=>r.id==='capernaum--chorazin')!;
  const mid=road.points[Math.floor(road.points.length/2)];
  c.setDensity('max');c.update(mid,0);
  const r=c.near.find(r=>r.travellingWith!==undefined&&r.travellingWith>r.id&&d(r,mid)>5)!;
  assert.ok(r);
  const q=c.people[r.travellingWith!],x=Math.sin(r.heading),z=-Math.cos(r.heading);
  const p={x:r.x+.623*x,z:r.z+.623*z},start={x:r.x,z:r.z};
  c.update(p,0);
  assert.equal(c.brush(p,-3*x,-3*z,r.y)?.id,r.id);
  for(let i=0;i<240;i++){
    c.update(p,1/30);
    if(!i)assert.equal(r.gesture,'pardon');
    assert.ok(d(p,r)>.595&&d(p,q)>.595);
    assert.ok(d(r,q)>.74&&d(r,q)<4.2);
    assert.equal(r.direction,q.direction);
    assert.ok(!space.blocked(r,r)&&!space.blocked(q,q));
  }
  assert.ok(d(r,start)>3&&r.speed>.3&&q.speed>.3);
  assert.equal(r.reaction,undefined);
  assert.equal(c.contact.diagnostics().spoken,1);
});

test('a greeting ends a passing reply, the shoulder relaxes and one explicit gift keeps its recipient',()=>{
  const {physics,harbor}=city,crowd=cast(),life=new Household(physics);
  const market=new MarketPlay(city.market,life),button=new ContextAction();
  const hero=exploration({physics,harbor,deck:harbor.deckHeight,wave:()=>0,crowd:()=>crowd,
    other:()=>false,boat:()=>undefined,say:()=>{}});
  // At this crossing in Capernaum the second walker becomes the better
  // aligned candidate while the hero is braking after a shoulder brush.
  const pos={x:-21.54566,z:45.47636},body={pos,heading:Math.PI/2},dt=1/30;
  life.trade.figs=2;
  crowd.setDensity('max');crowd.update(pos,0);
  hero.carry(pos,physics.heightAt(pos.x,pos.z));
  const options=()=>candidates(crowd.targets(pos,life.trade.figs>0),{...body,height:hero.motion.y},
    {clearLine:(a,b)=>physics.clearLine(a,b),deepWater:()=>false});
  const choose=(chosen:string|null)=>receiver({candidates:options(),chosen,ongoing:null,mission:null});
  let t=0;
  const walk=(run:boolean)=>{
    t+=dt;hero.prepare(body,t,body.heading,dt,true);
    hero.manual(body,dt,{x:run?1:0,z:0,run,jump:false});
  };
  const update=()=>crowd.update(pos,dt,[],{x:pos.x-4.8,z:pos.z});
  while(!hero.dialogue()&&t<1){walk(true);update();}
  const first=crowd.contact.diagnostics().last;
  assert.ok(first&&Math.abs(hero.bump)>.5);
  assert.equal(hero.dialogue()?.speaker,'Você');
  const talk='resident:'+first.id,give='gift:'+first.id;
  const confirm=(shown:ReturnType<typeof choose>,current:ReturnType<typeof choose>,expected:string)=>{
    button.present(shown);
    const selected=button.take(true,current);
    assert.ok(selected.to==='target'&&selected.id===expected);
    hero.endAside();
    const r=crowd.greet(first.id)!;
    if(expected===give)assert.ok(market.offer(r,crowd));
    else market.converse(r,crowd);
    assert.equal(hero.dialogue(),null);
    return 'resident:'+r.id;
  };
  const shown=choose(null);
  walk(false);
  const focus=confirm(shown,choose(null),talk);
  assert.equal(life.trade.figs,2);
  assert.ok(Math.abs(hero.bump)>0);
  update();walk(false);
  assert.notEqual(options()[0].id,talk);
  const switched=switchFocus(options(),focus);
  assert.equal(switched,give);
  const gift=choose(switched);
  update();walk(false);
  const back=confirm(gift,choose(switched),give);
  assert.match(life.notice,/Agradeço os figos/);
  const after=choose(back);
  update();walk(false);
  confirm(after,choose(back),talk);
  assert.equal(life.trade.figs,1);
  for(let i=0;i<120;i++){
    update();walk(false);
    assert.equal(hero.dialogue(),null);
    if(i>15)assert.equal(hero.bump,0);
  }
  assert.equal(crowd.contact.diagnostics().spoken,1);
});

test('a pedestrian beneath a high player stays visible without separating from the shadow above',()=>{
  const c=cast();
  const r=c.people.find(q=>!q.station&&!q.deck&&!q.loop&&!q.detour&&!q.retry&&!q.attention&&
    q.route.length===1&&Math.hypot(q.x,q.z)<220)!;
  assert.ok(r);
  const p={x:r.x,z:r.z},eye={x:r.x,z:r.z+2.8};
  c.update(p,.06,[],eye,false);
  assert.ok(c.near.includes(r));assert.equal(r.lod,0);
  assert.equal(r.detour,null);assert.equal(r.retry,0);
  assert.equal(d(p,r),0);
  c.update(p,.06,[],eye,true);
  assert.ok(r.retry>0,'the same overlap on the street is resolved');
});
