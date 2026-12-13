import {test} from 'node:test';
import assert from 'node:assert/strict';
import type {Vec2} from '../src/missions.ts';
import {RoadCruise,walkingRestriction,type CruiseMove} from '../src/galilee-cruise.ts';
import {galileeRoads,shortestRoadPath} from '../src/galilee-roads.ts';
import {GALILEE_SITES} from '../src/galilee-sites.ts';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {GALILEE,GalileeField} from '../src/galilee-field.ts';
import {readFileSync} from 'node:fs';

test('an outstanding jar explains why the guided route is unavailable until handoff',()=>{
  const free={visiting:true,aboard:false,carrying:false,delivery:false,talking:false,leading:false};
  const message=(patch:Partial<typeof free>)=>walkingRestriction({...free,...patch});
  assert.equal(message({carrying:true,delivery:true}),'Entregue o jarro para seguir');
  assert.match(message({carrying:true})!,/objeto/);
  assert.match(message({aboard:true})!,/Desembarque/);
  assert.match(message({talking:true})!,/conversa/);
  assert.match(message({leading:true})!,/animal/);
  assert.match(message({visiting:false})!,/exploração livre/);
  assert.equal(message({}),null);
});

const start={x:0,z:0},end={x:4,z:0};
const free:CruiseMove=(p,x,z)=>({x:p.x+x,z:p.z+z});
const dist=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);

test('no jumps across corners or on the last step, even in a closed loop',()=>{
  const c=new RoadCruise();
  const turn={x:.18,z:0},tip={x:.18,z:.15};
  const path=[start,start,turn,turn,tip,start];
  assert.equal(c.status,'idle');
  assert.equal(c.start(path),true);
  path.length=0; // the compass can refresh its own line while we walk
  const visited:Vec2[]=[];
  const step:CruiseMove=(p,x,z)=>{
    const next=free(p,x,z);visited.push(next);return next;
  };
  let p=c.step(start,.1,5.2,step);
  assert.deepEqual(visited.slice(0,2),[turn,tip]);
  assert.ok(dist(p,start)>.01&&c.remaining<.05);
  p=c.step(p,.1,5.2,step);
  assert.ok(dist(p,start)<1e-6);
  assert.ok(dist(visited.at(-1)!,p)<1e-8);
  assert.equal(c.status,'arrived');
  assert.equal(c.remaining,0);
  assert.equal(c.active,false);
  assert.equal(visited.length,4);
});

test('no time debt on pauses or tab suspension, stale starts still use collision movement',()=>{
  const c=new RoadCruise();
  assert.ok(c.start([start,end]));
  const before={x:-1,z:0};
  for(const [dt,v] of [[-1,2],[0,2],[NaN,2],[Infinity,2],[.02,0],[.02,NaN],[.02,-1]]){
    assert.deepEqual(c.step(before,dt,v,()=>assert.fail()),before);
  }
  assert.equal(c.status,'moving');
  const p=c.step(before,200,30,free);
  assert.ok(dist(before,p)<=.52);
  assert.ok(p.x<0&&p.x>before.x);
  assert.equal(before.x,-1);
  c.cancel();
  assert.equal(c.status,'idle');
  assert.deepEqual(c.step(p,.05,3,()=>assert.fail()),p);
  assert.equal(c.remaining,0);
});

test('a temporary obstacle clears, a persistent block and side-to-side loop stop the walker',()=>{
  const c=new RoadCruise();
  const still:CruiseMove=p=>p;
  assert.ok(c.start([start,end]));
  let p=start;
  for(let i=0;i<20;i++)p=c.step(p,.05,3,still);
  assert.deepEqual(p,start);
  assert.ok(c.active);
  for(let i=0;i<50;i++)p=c.step(p,.05,3,free);
  assert.equal(c.status,'arrived');
  assert.ok(dist(p,end)<1e-6);

  for(const blocked of [still,({x,z}:Vec2)=>({x,z:z>0?0:.03})]){
    assert.ok(c.start([start,end]));
    p=start;
    for(let i=0;i<40;i++)p=c.step(p,.05,3,blocked);
    assert.equal(c.status,'blocked');
    assert.equal(c.active,false);
    assert.equal(p.x,0);
    assert.ok(c.remaining>=4);
    assert.deepEqual(c.step(p,.05,3,free),p);
  }
});

test('invalid coordinates, degenerate paths and displaced collision results fail closed',()=>{
  const c=new RoadCruise();
  assert.equal(c.start([]),false);
  assert.equal(c.status,'invalid');
  assert.equal(c.start([start,{x:NaN,z:1},end]),false);
  assert.equal(c.start(Array(2000).fill(start)),false);
  assert.equal(c.status,'arrived');
  for(const result of [end,{x:1,z:Infinity}]){
    assert.ok(c.start([start,end]));
    assert.deepEqual(c.step(start,.04,2,()=>result),start);
    assert.equal(c.status,'invalid');
  }
});

function regionalTerrain(){
  const read=(path:string)=>readFileSync(new URL('../public/'+path,import.meta.url));
  const local=(part:string)=>JSON.parse(read('world/cafarnaum'+part+'.json').toString());
  const terrain=new Terrain(local(''),decodeHeights(local('-heights')));
  terrain.extend(new GalileeField(read(GALILEE.url),terrain));
  return terrain;
}

test('walk a real route from Corazim to Tibérias at two simulation rates',()=>{
  const terrain=regionalTerrain();
  const square=(id:string)=>GALILEE_SITES.find(s=>s.id===id)!.square;
  const a=square('chorazin'),b=square('tiberias');
  const path=shortestRoadPath(galileeRoads(terrain),a,b);
  assert.ok(path.length>300);
  for(const dt of [.05,1/60]){
    const c=new RoadCruise();
    assert.ok(c.start(path));
    const speed=5.2,ticks=Math.ceil(c.remaining/(speed*dt));
    let player:Vec2=a;
    for(let i=0;i<ticks;i++)player=c.step(player,dt,speed,free);
    assert.equal(c.status,'arrived');
    assert.ok(dist(player,b)<1e-6);
  }
});

test('manual acceleration only applies to the current long route and never carries time across pauses',()=>{
  const c=new RoadCruise(),route=[start,{x:400,z:0}];
  assert.equal(c.etaSeconds,0);assert.equal(c.togglePace(),false);
  assert.ok(c.start([start,{x:200,z:0}]));
  assert.equal(c.eligible,false);assert.equal(c.togglePace(),false);
  assert.ok(c.start(route));assert.equal(c.eligible,true);assert.equal(c.accelerated,false);
  assert.equal(c.etaSeconds,400/5.2);
  assert.ok(c.togglePace());assert.equal(c.pace,1);
  // Two linear speed ramps over 24 m each, 262 m at 4×, 90 m at 1×.
  assert.ok(Math.abs(c.etaSeconds-(2*48/5+262/4+90)/5.2)<1e-8);
  let p=start;
  for(let i=0;i<20;i++)p=c.step(p,.1,5.2,free);
  assert.equal(c.pace,4);
  assert.deepEqual(c.step(p,0,5.2,()=>assert.fail()),p);
  const q=c.step(p,90,50,free);
  assert.ok(Math.abs(q.x-p.x-2.08)<1e-7);
  assert.equal(c.togglePace(),false);assert.equal(c.pace,1);
  assert.equal(c.etaSeconds,c.remaining/5.2);
  assert.ok(c.togglePace());assert.equal(c.pace,1);
  assert.ok(c.start(route));assert.equal(c.accelerated,false);
  assert.ok(c.togglePace());c.cancel();
  assert.equal(c.accelerated,false);assert.equal(c.pace,1);assert.equal(c.etaSeconds,0);
});

test('the camera gets time at sharp turns and the last 90 metres always stay at 1×',()=>{
  const c=new RoadCruise(),turn={x:150,z:0},target={x:150,z:175};
  assert.ok(c.start([start,turn,{x:150,z:.2},turn,target]));
  assert.ok(c.togglePace());
  let p=start,visits=0,slow=0;
  const move:CruiseMove=(from,dx,dz)=>{
    const q=free(from,dx,dz);
    if(dist(q,turn)<1e-6)visits++;
    return q;
  };
  for(let i=0;c.active&&i<2000;i++){
    const before=c.remaining;
    p=c.step(p,.05,5.2,move);
    if(dist(p,turn)<.25){assert.ok(c.pace<1.1);slow++;}
    if(c.remaining<=90){
      assert.equal(c.pace,1);assert.equal(c.eligible,false);
      assert.equal(c.accelerated,false);assert.equal(c.togglePace(),false);
      if(before<=90)assert.ok(before-c.remaining<=.26+1e-6);
    }
  }
  assert.ok(slow>0);assert.equal(visits,2);
  assert.equal(c.status,'arrived');assert.ok(dist(p,target)<1e-6);
});

test('a thin wall stops a fast traveller and a temporary block cannot bank unused time',()=>{
  const c=new RoadCruise(),wall={x:-320,z:-300,hx:.015,hz:3,rot:0};
  const physics=new VillagePhysics(regionalTerrain(),[],[wall]);
  const a={x:-500,z:-300},b={x:-100,z:-300};
  assert.ok(c.start([a,b]));assert.ok(c.togglePace());
  let p=a;
  const move:CruiseMove=(from,dx,dz)=>physics.move(from,dx,dz);
  for(let i=0;i<50;i++)p=c.step(p,.1,5.2,move);
  assert.equal(c.pace,4);
  const at=p,eta=c.etaSeconds;
  for(let i=0;i<10;i++)p=c.step(p,.1,5.2,from=>from);
  assert.deepEqual(p,at);assert.equal(c.etaSeconds,eta);
  p=c.step(p,.1,5.2,move);assert.ok(dist(p,at)<=2.08+1e-6);
  for(let i=0;c.active&&i<120;i++)p=c.step(p,.1,5.2,move);
  assert.equal(c.status,'blocked');assert.ok(p.x<wall.x-.3&&p.x>wall.x-.4);
  assert.equal(c.pace,1);assert.equal(c.accelerated,false);assert.equal(c.etaSeconds,0);
});

test('the ETA tracks the complete accelerated Corazim–Tibérias route at variable frame rates',()=>{
  const terrain=regionalTerrain(),physics=new VillagePhysics(terrain,[],[]);
  const square=(id:string)=>GALILEE_SITES.find(s=>s.id===id)!.square;
  const a=square('chorazin'),b=square('tiberias');
  const path=shortestRoadPath(galileeRoads(terrain),a,b),c=new RoadCruise();
  assert.ok(c.start(path));const normal=c.etaSeconds;
  assert.ok(c.togglePace());const eta=c.etaSeconds;
  assert.ok(eta>normal/4&&eta<normal/3);
  let p:Vec2=a,elapsed=0,calls=0;
  for(let i=0;c.active&&elapsed<normal;i++){
    const dt=[.05,.1,1/60,1/32][i%4],before=p;
    p=c.step(p,dt,5.2,(from,dx,dz)=>{
      calls++;assert.ok(Math.hypot(dx,dz)<=5.2*dt+1e-6);
      return physics.move(from,dx,dz);
    });
    elapsed+=dt;
    assert.ok(dist(p,before)<=4*5.2*dt+1e-6);
    assert.ok(c.pace>=1&&c.pace<=4);
    assert.ok(Math.abs(eta-elapsed-c.etaSeconds)<=dt+1e-5);
  }
  assert.equal(c.status,'arrived');assert.ok(dist(p,b)<1e-6);assert.ok(calls>path.length);
});
