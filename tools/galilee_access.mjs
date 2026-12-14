// Node 24. Rebuild and walk the two local links without starting a renderer.
// --plan prints replacement control points if the underlying village changes.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {terrain,homes,stations,boxes} from './quarter/fixture.ts';
import {GALILEE,GalileeField} from '../src/galilee-field.ts';
import {GALILEE_SITES} from '../src/galilee-sites.ts';
import {PORT_SITES} from '../src/lake-voyage-ports.ts';
import {BOAT_SPOT} from '../src/harbor-ride.ts';
import {harborLayout} from '../src/harbor-pier.ts';
import {buildingPoint,missionRoutes} from '../src/world-layout.ts';
import {STEP_RUN,STEP_WIDTH} from '../src/dwelling-plan.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {townLife} from '../src/town-life-layout.ts';
import {workSites} from '../src/handwork-layout.ts';
import {Workshop} from '../src/handwork-physics.ts';
import {plantVillage} from '../src/grove-layout.ts';
import {footpath,canWalk} from '../src/cartography-route.ts';
import {galileeRoads,shortestRoadPath} from '../src/galilee-roads.ts';
import {accessTrails,marketSquare} from '../src/galilee-access.ts';
import {RoadCruise} from '../src/galilee-cruise.ts';

terrain.extend(new GalileeField(readFileSync(new URL('../public/'+GALILEE.url,import.meta.url)),terrain));
const roads=galileeRoads(terrain),junction=roads.find(r=>r.from==='capernaum').points[0];
const physics=new VillagePhysics(terrain,homes,boxes.slice(homes.length));
const routes=missionRoutes(terrain),point=([x,z])=>({x,z});
const life=townLife({terrain,plans:homes.map(h=>h.plan),routes,boxes,margin:60,
  start:point(terrain.meta.points.start),beach:point(terrain.meta.points.beach)});
const keep=[...routes,...life?.keepClear??[]];
const doors=homes.map(h=>{
  const b=h.plan,d=STEP_RUN*h.steps.length+.52;
  return {...buildingPoint(b,h.gate.x,b.d/2+d/2),rot:b.rot,hx:STEP_WIDTH/2,hz:d/2};
});
const workshop=new Workshop(physics,workSites({terrain,physics,keep,homes,stations,obstacles:[...boxes,...doors]}));
const harbor=harborLayout(terrain),pier=harbor.piers[1];
const grove=plantVillage(terrain,keep,[...boxes,...workshop.boxes,...doors,...harbor.obstacles],true,[...roads,...accessTrails()]);
const boat={x:BOAT_SPOT.x,z:BOAT_SPOT.z};
const first=stations[0],table=first.approach,heading=-first.rot;
const spawn={x:table.x-2.9*Math.sin(heading),z:table.z+2.9*Math.cos(heading)};

// Keep the entire path width out of houses, stairs, worktops and vendors.
// Timber decking is walkable even where the terrain underneath is submerged.
const merchants=stations.filter(s=>s.merchant).map(s=>({...s.merchant,rot:0,hx:.36,hz:.36}));
const solids=new VillagePhysics(terrain,[],[...boxes,...doors,...workshop.boxes,...merchants,...harbor.barriers]);
const corridor=r=>({
  blocked:(x,z)=>solids.blocked(x,z,r)||grove.treeBlocked(x,z,r)||
    (harbor.deckHeight(x,z)===null&&terrain.heightAt(x,z)<.01),
  heightAt:(x,z)=>harbor.deckHeight(x,z)??physics.heightAt(x,z),
});
const distance=(a,b)=>Math.hypot(a.x-b.x,a.z-b.z);
const mix=(a,b,t)=>({x:a.x+(b.x-a.x)*t,z:a.z+(b.z-a.z)*t});
const round=p=>({x:+p.x.toFixed(2),z:+p.z.toFixed(2)});
const clear=(env,path)=>path.every((p,i)=>!i||canWalk(env,path[i-1],p));
function turn(a,b,c){
  const cosine=((b.x-a.x)*(c.x-b.x)+(b.z-a.z)*(c.z-b.z))/distance(a,b)/distance(b,c);
  return Math.acos(Math.min(1,Math.max(-1,cosine)))*180/Math.PI;
}

function plan(goal,r,landing=false){
  const env=corridor(r),search=footpath(env,spawn,goal);
  let step=search.next();
  while(!step.done)step=search.next();
  const {points}=step.value;
  assert.ok(points.length>1,'No path to '+JSON.stringify(goal));
  // Retain only turns that cannot be skipped with a clear swept line.
  const path=[spawn];
  for(let i=0;i<points.length-1;){
    let j=points.length-1;
    while(j>i+1&&!canWalk(env,points[i],points[j]))j--;
    path.push(points[j]);i=j;
  }
  if(landing)path.push(boat);
  // Round each bend with a quadratic arc. Shrink the tangent distance at
  // tight corners. Check the actual chords after centimetre quantisation.
  const result=[spawn],margin=corridor(r-.028);
  for(let i=1;i<path.length-1;i++){
    const a=path[i-1],b=path[i],c=path[i+1],degrees=turn(a,b,c);
    if(degrees<9){result.push(round(b));continue;}
    const count=Math.max(2,Math.ceil(degrees/12));
    let d=Math.min(5,distance(a,b)*.43,distance(b,c)*.43);
    for(;;){
      assert.ok(d>.25,'Unable to round '+JSON.stringify(b));
      const p=mix(b,a,d/distance(a,b)),q=mix(b,c,d/distance(b,c));
      const arc=Array.from({length:count+1},(_,n)=>{
        const t=n/count;
        return round(mix(mix(p,b,t),mix(b,q,t),t));
      });
      if(clear(margin,[result.at(-1),...arc,c])){result.push(...arc);break;}
      d*=.7;
    }
  }
  result.push(path.at(-1));
  return result;
}
const traces=[plan(junction,.96),plan({x:pier.x,z:pier.z-1.2},1,true)];
if(process.argv.includes('--plan')){
  console.log(JSON.stringify(traces.map(path=>path.map(p=>[p.x,p.z]))));
  process.exit(0);
}
const access=accessTrails(),network=[...roads,...access];
assert.equal(new Set(network.map(r=>r.id)).size,network.length);
assert.equal(first.kind,'bakery');
assert.ok(distance(marketSquare,spawn)<1e-8&&physics.clearLine(table,spawn));
assert.deepEqual(access.map(r=>r.points),traces);
assert.equal(access[0].to,'capernaum');
assert.equal(access[0].from,access[1].from);
assert.equal(access[1].to,'port-capernaum');
assert.ok(harbor.deckHeight(boat.x,boat.z)>0);
for(const {points,width,id} of access){
  assert.ok(clear(corridor(width/2),points),id+' overlaps a static obstacle');
  const metres=points.reduce((d,p,i)=>d+(i?distance(p,points[i-1]):0),0);
  assert.ok(metres<distance(points[0],points.at(-1))*1.04,id+' detour');
  for(let i=1;i+1<points.length;i++)assert.ok(turn(points[i-1],points[i],points[i+1])<15,id+' sharp bend');
}

// No teleport between legs. Seeded local vegetation covers the entire walk.
// Regional trees only begin at 509 m. Moving crowds are outside this fixture.
let player={...table},checks=0,ticks=0,metres=0;
const outside=(x,z)=>{
  checks++;
  assert.ok(Math.hypot(x,z)<508,'Outside local fixture');
  return !terrain.inside(x,z,60)||grove.treeBlocked(x,z,.26)||harbor.blocked(x,z)||
    workshop.blocked(x,z)||(harbor.deckHeight(x,z)===null&&terrain.heightAt(x,z)<-.55);
};
const move=(p,dx,dz)=>physics.move(p,dx,dz,outside);
const cruise=new RoadCruise(),times=[1/60,1/32,.05,.04,.1];
const stops=[junction,boat,spawn,junction,spawn,boat,table];
for(const [i,to] of stops.entries()){
  const path=shortestRoadPath(network,player,to);
  assert.ok(cruise.start(path));
  const speed=i%2?5.2:2.5,span=cruise.remaining;
  let seconds=0;
  while(cruise.active){
    const dt=times[ticks++%times.length];
    player=cruise.step(player,dt,speed,move);
    seconds+=dt;
    assert.ok(seconds<span/speed+2,'Timed out on approach to '+JSON.stringify(to));
  }
  assert.equal(cruise.status,'arrived',JSON.stringify(player));
  assert.ok(distance(player,to)<1e-5);
  metres+=span;
}
// Ensure none of the nine remote destinations falls back to a straight
// bearing when approaching from either the first stall or the local pier.
const sites=[...GALILEE_SITES.map(s=>s.square),...PORT_SITES];
for(const start of [table,spawn,boat])for(const dest of sites){
  const route=shortestRoadPath(network,start,dest);
  assert.ok(route.some(p=>distance(p,junction)<1e-5),'Disconnected route to '+JSON.stringify(dest));
  assert.ok(distance(route.at(-1),dest)<1e-5);
}
console.log(JSON.stringify({spawn,boat,access:access.map(r=>r.id),network:network.length,
  remoteDestinations:sites.length,legs:stops.length,metres:Math.round(metres),ticks,checks},null,2));
