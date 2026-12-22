// CPU replay of the first courier circuit with live street traffic. No WebGL,
// downloaded meshes, private player profiles or test teleports in --full.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {parseArgs} from 'node:util';
import type {Vec2} from '../src/missions.ts';
import {marketSquare} from '../src/galilee-access.ts';
import {GalileeJourney} from '../src/galilee-journey.ts';
import {RoadCruise} from '../src/galilee-cruise.ts';
import {RegionalGuide} from '../src/galilee-roads-guide.ts';
import {Household} from '../src/household.ts';
import {MarketPlay} from '../src/market-play.ts';
import {candidates,headingTo} from '../src/interactions.ts';
import {StreetCrowd,RESIDENT_RADIUS,type Wardrobe} from '../src/residents.ts';
import {MAX_WALKERS} from '../src/simulation-settings.ts';
import {faunaAssetsManifest} from '../src/fauna-assets-manifest.ts';
import {createFaunaPopulation} from '../src/fauna-population.ts';
import {stepFauna} from '../src/fauna-simulation.ts';
import {animalYards} from '../src/animal-care.ts';
import {world} from './region-fixture.ts';

const {values}=parseArgs({options:{
  full:{type:'boolean'},short:{type:'boolean'},pace:{type:'string',default:'both'},
  wait:{type:'string',default:'0.67'},help:{type:'boolean'},
}});
if(values.help){
  console.log('node tools/validate_journey.ts [--short | --full] [--pace=1|4|both] [--wait=0.67]');
  process.exit(0);
}
assert.ok(!values.short||!values.full,'Escolha --short ou --full.');
assert.ok(['1','4','both'].includes(values.pace),'Use --pace=1, --pace=4 ou --pace=both.');
const delay=Number(values.wait);
assert.ok(values.wait.trim()&&delay>=0&&delay<=60,'Use --wait entre 0 e 60 segundos.');
const mode=values.full?'full':'short',dt=1/30,speed=5.2,sample=160;
const distance=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
const bytes=(name:string)=>readFileSync(new URL('../'+name,import.meta.url));
const json=(name:string)=>JSON.parse(bytes(name).toString());
const wardrobe:Wardrobe[]=json('src/data/resident-assets.json');
const report=(data:object)=>console.log(JSON.stringify(data,(_,v)=>typeof v==='number'?+v.toFixed(4):v));

// Short mode starts a separate approach sample on each long road. Preserve
// exactly the same original corners and destination as the complete journey.
function finalApproach(path:readonly Vec2[]){
  let left=sample;
  for(let i=path.length-2;i>=0;i--){
    const a=path[i+1],b=path[i],span=distance(a,b);
    if(span>=left){
      const k=left/span;
      return [{x:a.x+(b.x-a.x)*k,z:a.z+(b.z-a.z)*k},...path.slice(i+1)];
    }
    left-=span;
  }
  throw Error('Amostra de chegada fora do caminho.');
}

function replay(w:ReturnType<typeof world>,fast:boolean){
  const {city,physics,terrain,env,network,outside,faunaBlocked}=w;
  const life=new Household(physics),market=new MarketPlay(city.market,life),trip=new GalileeJourney(city.market,life,market);
  life.bind('qa',null);trip.bind('qa',null);
  assert.ok(trip.start());assert.equal(trip.view()?.total,6);
  const crowd=new StreetCrowd(city,wardrobe,false,true);
  crowd.setDensity('max');
  const manifest=faunaAssetsManifest(false);
  const occupied=(x:number,z:number,r:number)=>crowd.occupied(x,z,r);
  const fauna=createFaunaPopulation({courtyards:animalYards(terrain.meta.points.start),occupied,
    terrain:{size:terrain.extent,meta:terrain.meta,inside:terrain.inside.bind(terrain),heightAt:(x,z)=>physics.ground(x,z)},
    routes:city.routes,buildings:city.homes.map(h=>h.plan),blocked:faunaBlocked,playableMargin:60,
    species:manifest.map(a=>a.kind),bodies:Object.fromEntries(manifest.map(a=>[a.kind,a.body])),maxAgents:48});
  const profile={mode,pace:fast?4:1,ticksPerSecond:1/dt,wait:delay};
  let p={...marketSquare},yaw=-city.market[0].rot;
  let ticks=0,walking=0,waiting=0,passes=0,checks=0,peak=0,plan=0,walked=0,skipped=0,highest=1;
  let nearestSquared=Infinity;
  function update(){
    const agents=fauna.update(p).agents;
    stepFauna(agents,fauna.habitatTerrain,faunaBlocked,p,dt,{activeRadius:45,occupied});
    // Approximate the third-person boom for pedestrians' soft camera line.
    // As in the game, pedestrian motion runs after the hero and animals.
    const reach=4.4*Math.cos(.15);
    crowd.update(p,dt,agents,{x:p.x-Math.sin(yaw)*reach,z:p.z+Math.cos(yaw)*reach});
    // Measure actual bodies at frame boundaries, ignoring speculative
    // collision probes from the detour planner. Match StreetCrowd.blocks.
    for(const a of crowd.near){
      const d=(p.x-a.x)**2+(p.z-a.z)**2;
      if(d>=nearestSquared)continue;
      nearestSquared=d;
      if(mode==='full'&&d<(RESIDENT_RADIUS+.26-1e-5)**2){
        report({...profile,status:'overlap',ticks,p,resident:a.id,x:a.x,z:a.z});
        throw Error('Contato indevido com pedestre.');
      }
    }
    peak=Math.max(peak,crowd.near.length);ticks++;
  }
  const move=(from:Vec2,dx:number,dz:number)=>physics.move(from,dx,dz,(x,z)=>{
    checks++;return outside(x,z)||crowd.blocks(x,z,p);
  });
  const actor=new RoadCruise();
  function walk(goal:Vec2){
    if(distance(p,goal)<.01)return; // Magdala receives grain and supplies bread at one stall.
    const guide=new RegionalGuide(env,network);
    guide.sync(p,goal,0);guide.advance(Infinity);
    const path=guide.points;
    assert.ok(guide.usable&&guide.gate===null&&distance(path.at(-1)!,goal)<.01,'Rota sem acesso à banca.');
    assert.ok(actor.start(path));
    const length=actor.remaining,cut=mode==='short'&&length>2*sample+5;
    plan+=length;
    if(fast&&actor.eligible)assert.ok(actor.togglePace());
    let sampled=false;
    const started=ticks;
    while(actor.active){
      const old=p;
      p=actor.step(old,dt,speed,move,crowd.near);
      const d=distance(p,old);
      assert.ok(d<=speed*dt*(fast?4:1)+1e-5,'Salto sem caminhada.');
      if(d>.0001){
        const turn=Math.atan2(p.x-old.x,old.z-p.z);
        yaw+=Math.atan2(Math.sin(turn-yaw),Math.cos(turn-yaw))*Math.min(1,3*dt);
      }
      walked+=d;walking++;if(actor.waiting)waiting++;highest=Math.max(highest,actor.pace);
      update();
      if((ticks-started)*dt>(cut?2*sample:length)/speed+90){
        report({...profile,status:'timeout',leg:trip.view()?.leg,p,goal,remaining:actor.remaining});
        throw Error('Tempo excedido em '+trip.view()?.title);
      }
      if(cut&&!sampled&&actor.active&&actor.remaining<=length-sample){
        const tail=finalApproach(path);
        skipped++;sampled=true;passes+=actor.passes;
        p=tail[0];yaw=headingTo(p,tail[1]);update();
        assert.ok(actor.start(tail));
      }
    }
    passes+=actor.passes;
    if(actor.status!=='arrived'||distance(p,goal)>.01){
      const near=crowd.near.filter(a=>distance(a,p)<2).map(a=>({id:a.id,x:a.x,z:a.z,purpose:a.purpose}));
      report({...profile,status:actor.status,leg:trip.view()?.leg,stage:trip.view()?.stage,p,goal,remaining:actor.remaining,near});
      throw Error('Percurso interrompido em '+trip.view()?.title);
    }
  }
  for(let i=0;i<12;i++){
    const v=trip.view()!;
    assert.equal(v.leg,1+Math.floor(i/2));assert.equal(v.stage,i%2?'deliver':'pickup');
    for(let j=0;j<Math.round((i?delay:.85)/dt);j++)update();
    walk(v.pin);
    yaw=headingTo(p,v.station);
    const [order]=trip.targets(p);
    assert.ok(order,'Encomenda indisponível em '+v.pin.label);
    const actions=candidates([...market.targets(p),...crowd.targets(p,life.trade.figs>0),order],
      {pos:p,heading:yaw,height:env.heightAt(p.x,p.z)},{clearLine:env.clearLine,deepWater:q=>env.heightAt(q.x,q.z)<0});
    assert.ok(actions.some(a=>a.id===order.id),'Encomenda fora do alcance.');
    assert.ok(trip.use(order.id,p),'Troca recusada na banca.');
    if(i%2)report({...profile,leg:v.leg,destination:v.to,goods:v.goods,passes,walked,walkingSeconds:walking*dt});
  }
  assert.equal(trip.view()?.completed,6);assert.equal(trip.view()?.cycle,2);
  assert.equal(life.trade.coins,19);assert.equal(peak,MAX_WALKERS);
  assert.equal(highest,fast?4:1);
  if(mode==='full'){assert.equal(skipped,0);assert.ok(Math.abs(plan-walked)<plan*.01);}
  report({...profile,status:'ok',completed:trip.view()?.completed,skippedRoadSections:skipped,plannedMetres:plan,
    walkedMetres:walked,simulationSeconds:ticks*dt,walkingSeconds:walking*dt,waitingSeconds:waiting*dt,
    passes,checks,residents:crowd.people.length,maxActive:peak,nearestMetres:Math.sqrt(nearestSquared),ticks});
  fauna.clear();
}

const w=world();
try{
  if(values.pace!=='4')replay(w,false);
  if(values.pace!=='1')replay(w,true);
}finally{w.region.dispose();}
