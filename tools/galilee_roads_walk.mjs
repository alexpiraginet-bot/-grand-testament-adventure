// Verify the static walking corridors with the actual player controller.
// No graphics context, scripted passengers, NPCs or time acceleration needed.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {terrain,homes,stations,boxes} from './quarter/fixture.ts';
import {GALILEE,GalileeField} from '../src/galilee-field.ts';
import {GALILEE_SITES} from '../src/galilee-sites.ts';
import {galileeRoads} from '../src/galilee-roads.ts';
import {RoadCruise} from '../src/galilee-cruise.ts';
import {RegionalGuide} from '../src/galilee-roads-guide.ts';
import {marketSquare,accessTrails} from '../src/galilee-access.ts';
import {PORT_SITES} from '../src/lake-voyage-ports.ts';
import {galileeTowns} from '../src/galilee-towns.ts';
import {groveLayout} from '../src/galilee-grove-layout.ts';
import {missionRoutes,buildingPoint} from '../src/world-layout.ts';
import {marketLayout} from '../src/market-layout.ts';
import {STEP_RUN,STEP_WIDTH} from '../src/dwelling-plan.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {townLife} from '../src/town-life-layout.ts';
import {workSites} from '../src/handwork-layout.ts';
import {Workshop} from '../src/handwork-physics.ts';
import {harborLayout} from '../src/harbor-pier.ts';
import {plantVillage} from '../src/grove-layout.ts';

terrain.extend(new GalileeField(readFileSync(new URL('../public/'+GALILEE.url,import.meta.url)),terrain));
const routes=missionRoutes(terrain),roads=galileeRoads(terrain);
const access=accessTrails(),connected=[...roads,...access];
const towns=galileeTowns(terrain,roads,homes.length);
const lanes=[...connected,...towns.flatMap(t=>t.streets)];
const plans=homes.map(h=>h.plan);
const doorways=homes.map(h=>{
  const b=h.plan,d=STEP_RUN*h.steps.length+.52;
  return {...buildingPoint(b,h.gate.x,b.d/2+d/2),rot:b.rot,hx:STEP_WIDTH/2,hz:d/2};
});

// The core fixture uses a box for the imported courtyard wall. Keep its
// building and yard geometry but rebuild the markets with regional streets.
const buildings=boxes.slice(0,homes.length);
const details=boxes.slice(homes.length,boxes.length-stations.flatMap(s=>s.colliders).length);
const stalls=marketLayout(terrain,homes,routes,[...buildings,...doorways,...details],towns,roads);
const allHomes=[...homes,...towns.flatMap(t=>t.homes)];
const exterior=[...details,...stalls.flatMap(s=>s.colliders)];
const physics=new VillagePhysics(terrain,allHomes,exterior);
const obstacles=[...buildings,...towns.flatMap(t=>t.boxes),...exterior];
const doors=[...doorways,...towns.flatMap(t=>t.thresholds)];
const local=items=>items.filter(p=>Math.max(Math.abs(p.x),Math.abs(p.z))<terrain.size/2);
const point=([x,z])=>({x,z});
const life=townLife({terrain,plans,routes,boxes:local(obstacles),margin:60,
  start:point(terrain.meta.points.start),beach:point(terrain.meta.points.beach)});
const keep=[...routes,...life?.keepClear??[]];
const workshop=new Workshop(physics,workSites({terrain,physics,keep,homes:allHomes,stations:stalls,
  obstacles:[...obstacles,...doors]}));
const harbor=harborLayout(terrain);
const reserve=[...obstacles,...workshop.boxes,...doors];
const grove=plantVillage(terrain,keep,[...local(reserve),...harbor.obstacles],true,lanes);
const regional=groveLayout(terrain,lanes,reserve,grove.treeBlocked);

const origin=GALILEE_SITES.find(s=>s.id==='chorazin');
let player={...origin.square};
let metres=0,substeps=0,legs=0,frames=0;
const cruise=new RoadCruise();
const seen=new Set(),places=new Set();
const distance=(a,b)=>Math.hypot(a.x-b.x,a.z-b.z);
const outside=(x,z)=>{
  substeps++;
  return !terrain.inside(x,z,60)||grove.treeBlocked(x,z,.26)||regional.blocked(x,z,.26)||
    harbor.blocked(x,z)||workshop.blocked(x,z)||harbor.deckHeight(x,z)===null&&terrain.heightAt(x,z)<-.55;
};
const move=(from,dx,dz)=>physics.move(from,dx,dz,outside);
const ticks=[1/60,1/32,.05,.04];
function walk(points,id){
  assert.ok(distance(player,points[0])<1e-4,'Disconnected start on '+id);
  assert.ok(cruise.start(points));
  const span=cruise.remaining;
  let seconds=0;
  while(cruise.active){
    const dt=ticks[frames++%ticks.length],speed=legs%2?5.2:2.5;
    player=cruise.step(player,dt,speed,move);
    seconds+=dt;
    if(seconds>span/speed+2)throw Error('Cruise timed out on '+id);
  }
  assert.equal(cruise.status,'arrived',`${id} stopped at ${JSON.stringify(player)}`);
  assert.ok(distance(player,points.at(-1))<1e-4);
  metres+=span;
  legs++;
}
// Depth-first walk returning over every road in reverse. Never reposition
// the actor. A missed turn, tree or market stall must fail the run.
function visit(place){
  places.add(place);
  for(const road of roads){
    if(seen.has(road.id)||road.from!==place&&road.to!==place)continue;
    const forward=road.from===place;
    seen.add(road.id);
    const ordered=forward?road.points:[...road.points].reverse();
    walk(ordered,road.id);
    visit(forward?road.to:road.from);
    walk([...ordered].reverse(),road.id);
  }
}
visit(origin.id);
assert.equal(seen.size,roads.length);
assert.equal(legs,2*roads.length);
assert.ok(distance(player,origin.square)<1e-4);
console.log(JSON.stringify({startAndFinish:origin.id,places:places.size,roads:roads.length,legs,
  metres:Math.round(metres),simulationTicks:frames,collisionChecks:substeps,homes:allHomes.length,markets:stalls.length,
  physics:physics.diagnostics,tables:workshop.boxes.length,trunks:grove.trunks.length,
  groveCellsGenerated:regional.stats().made},null,2));

// Separate departure trials with the same planner used by the compass.
// Each new departure creates its own actor. No actor is repositioned in flight.
const env={blocked:(x,z)=>outside(x,z)||physics.blocked(x,z),
  clearLine:(a,b)=>physics.clearLine(a,b),homes:allHomes,
  heightAt:(x,z)=>harbor.deckHeight(x,z)??physics.heightAt(x,z),
  gateOpen:id=>!!physics.doors.get(id)?.open};
const points=[['campaign',point(terrain.meta.points.start)],['visit',marketSquare],
  ['quay',access.find(t=>t.to==='port-capernaum').points.at(-1)],['beach',point(terrain.meta.points.beach)]];
const targets=[...GALILEE_SITES.map(s=>[s.id,s.square]),...PORT_SITES.map(s=>[s.id,s])];
for(const [name,from] of points){
  let travelled=0,steps=0;
  for(const [id,to] of targets){
    const route=new RegionalGuide(env,connected),actor=new RoadCruise();
    let p={...from},ms=0;
    route.sync(p,to,ms);
    if(route.pending)route.advance(Infinity);
    const description=name+' -> '+id;
    assert.ok(route.usable&&actor.start(route.points),'No route for '+description);
    const length=actor.remaining;
    while(actor.active){
      const dt=ticks[steps++%ticks.length];
      p=actor.step(p,dt,5.2,move);
      ms+=dt*1000;
      route.sync(p,to,ms);
      if(route.pending||ms>1000*(length/5.2+2))throw Error('Lost '+description+' at '+JSON.stringify(p));
    }
    assert.equal(actor.status,'arrived',description+' stopped at '+JSON.stringify(p));
    assert.ok(distance(p,to)<1e-4,description+' missed its destination');
    assert.equal(route.usable,false);
    travelled+=length;
  }
  console.log(JSON.stringify({origin:name,targets:targets.length,metres:Math.round(travelled),ticks:steps}));
}
regional.dispose();
