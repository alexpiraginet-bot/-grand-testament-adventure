import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {Terrain,type WorldMeta} from '../src/terrain.ts';
import {VillagePhysics,contact} from '../src/village-physics.ts';
import {ridingBody,ridingSpace,ridingWorld,type RidingWorldOptions} from '../src/riding-world.ts';
import {Riding} from '../src/riding.ts';
import type {MountBodyQuery,MountedState} from '../src/mount-controller.ts';
import {world as galilee} from '../tools/region-fixture.ts';
import {registerRoofAccess,roofFootprint,roofLadders} from '../src/roof-access.ts';
import {StreetCrowd} from '../src/residents.ts';
import {createFaunaPopulation} from '../src/fauna-population.ts';
import {faunaAssetsManifest} from '../src/fauna-assets-manifest.ts';
import {faunaObstacles} from '../src/fauna-steering.ts';
import {animalYards} from '../src/animal-care.ts';
import {marketSquare} from '../src/galilee-access.ts';
import {footpath} from '../src/cartography-route.ts';

const point=(x=0,z=0,y=1)=>({x,y,z});
const id='fauna:donkey:0';
const animal={...point(),...ridingBody(1),id,kind:'donkey' as const,heading:0,approved:true,visualReady:true};
const ride:MountBodyQuery={from:point(),to:point(),phase:'ride',animalId:id,height:animal.mountedHeight,
  radius:animal.radius,halfLength:animal.halfLength,fromHeading:0,toHeading:0};
const foot:MountBodyQuery={from:point(),to:point(),phase:'mount',animalId:id,height:1.76,radius:.3};
function scene(options:Partial<RidingWorldOptions>={},slope=0,level=1){
  const t=new Terrain({n:81,size:80,step:1} as WorldMeta,new Int16Array(81**2));
  for(let i=0;i<t.h.length;i++)t.h[i]=level+(i%81-40)*slope;
  const physics=new VillagePhysics(t,[],[]);
  const world=ridingWorld({physics,margin:2,obstacles:[],blocked:()=>false,shore:()=>false,
    occupied:()=>false,animals:()=>[],...options});
  return {world,physics};
}

test('the three crowd discs contain the whole R8 capsule through turns and banks',()=>{
  const bank=scene({},.18).world;
  for(const scale of [.85,1,1.15]){
    const b=ridingBody(scale);
    assert.ok(b.radius+1e-9>=.225*scale+.26+.089*scale+.04&&b.mountedHeight>=1.01*scale+1.05);
    for(const heading of [0,Math.PI/4,Math.PI/2,Math.PI]){
      const s:MountedState={...point(),...b,animalId:id,heading,speed:0,height:b.mountedHeight};
      const discs=ridingSpace(s,bank),u=Math.sin(heading),v=-Math.cos(heading);
      assert.equal(discs.length,3);
      const side=Math.abs(v*.18),grade=Math.abs(u*.18);
      const r=b.radius+scale*side/Math.hypot(1,side);
      const arm=b.halfLength-b.radius+1.1*scale*grade/Math.hypot(1,grade);
      for(let i=-12;i<=12;i++)for(let k=0;k<32;k++){
        const a=k*Math.PI/16,x=u*arm*i/12+r*Math.sin(a),z=v*arm*i/12+r*Math.cos(a);
        assert.ok(discs.some(d=>Math.hypot(d.x-x,d.z-z)<=d.radius+1e-6));
      }
    }
  }
  assert.throws(()=>ridingBody(NaN));
  assert.throws(()=>scene({margin:-1}));
});

test('a 6 mm oblique wall stops both transfers and travel between clear endpoints',()=>{
  const wall={x:.08,z:0,hx:.003,hz:2,rot:.21,bottom:1,top:2.8};
  for(const mode of ['static','village','movable'] as const){
    const {world,physics}=scene({obstacles:mode==='static'?[wall]:[],
      blocked:(x,z,r)=>mode==='movable'&&!!contact(x,z,wall,r)});
    if(mode==='village')physics.addStationary(wall);
    for(const q of [foot,ride,{...foot,phase:'dismount' as const}]){
      const a=point(-1.85),b=point(1.85);
      assert.ok(world.bodyClear({...q,from:a,to:a})&&world.bodyClear({...q,from:b,to:b}));
      assert.equal(world.bodyClear({...q,from:a,to:b}),false);
    }
  }
});

test('an in-place pivot and a turn through the angle seam use different swept arcs',()=>{
  const post={x:1.04,z:0,hx:.02,hz:.02,rot:0};
  const {world}=scene({obstacles:[post]});
  assert.ok(world.bodyClear(ride));
  assert.ok(world.bodyClear({...ride,fromHeading:Math.PI,toHeading:Math.PI}));
  assert.equal(world.bodyClear({...ride,toHeading:Math.PI}),false);
  assert.ok(world.bodyClear({...ride,fromHeading:Math.PI-.04,toHeading:-Math.PI+.04}));
});

test('a projecting market crossbeam fits a walker but reaches the mounted rider',()=>{
  const {world,physics}=scene();
  physics.addMarketCovers([{...point(1.49),rot:0,kind:'well',canopy:false}]);
  assert.ok(world.bodyClear(foot));
  assert.equal(world.bodyClear(ride),false);
  const roof={...point(),hx:1,hz:1,rot:0,bottom:3.12,top:3.23};
  assert.ok(scene({obstacles:[roof]}).world.bodyClear(ride));
  physics.addBody({...roof,bottom:2.68});
  assert.equal(world.bodyClear(foot),false);
});

test('dry centre alone cannot authorize a bank, a pier, a lake edge or the map margin',()=>{
  const post={x:.735,z:0,hx:.01,hz:.01,rot:0};
  assert.ok(scene({obstacles:[post]}).world.bodyClear(ride));
  assert.equal(scene({obstacles:[post]},.18).world.bodyClear(ride),false);
  assert.equal(scene({},.5).world.bodyClear(ride),false);
  const low=point(0,0,.31);
  assert.equal(scene({},.18,.31).world.bodyClear({...ride,from:low,to:low}),false);
  assert.equal(scene({shore:(_x,z)=>z< -1.12}).world.bodyClear(ride),false);
  const edge=point(37.6);
  assert.equal(scene().world.bodyClear({...ride,from:edge,to:edge}),false);
});

test('moving fauna, a bystander and a stale dismount offer are rechecked without relocation',()=>{
  const animals:ReturnType<RidingWorldOptions['animals']>[number][]=[animal,{...animal,id:'fish',kind:'fish'}];
  let person:ReturnType<typeof point>|null=null;
  const {world}=scene({animals:()=>animals,occupied:(x,z,r)=>!!person&&Math.hypot(x-person.x,z-person.z)<r+.335});
  assert.ok(world.bodyClear(ride));
  animals.push({...animal,id:'second',kind:'goat',x:0,z:1.4,radius:.28});
  assert.equal(world.bodyClear(ride),false);
  animals.pop();
  person=point(0,-1.4);
  assert.equal(world.bodyClear(ride),false);
  person=null;
  const controller=new Riding({walkSpeed:2.5});
  assert.ok(controller.tryMount(animal,point(1.55),world).ok);
  const exit=controller.previewDismount(world,1),before=controller.state;
  assert.ok(exit);
  person=exit.position;
  assert.equal(controller.tryDismount(world,exit).ok,false);
  assert.deepEqual(controller.state,before);
  assert.ok(controller.tryDismount(world,-1).ok);
});

test('invalid shapes, air starts and excessive strides fail closed',()=>{
  const {world}=scene();
  for(const patch of [{to:point(5)},{from:point(0,0,1.2)},{to:point(0,0,1.2)},
    {radius:.1},{height:NaN},{halfLength:.1},{fromHeading:undefined},{toHeading:Infinity},{animalId:''}]){
    assert.equal(world.bodyClear({...ride,...patch}),false);
  }
});

test('Cafarnaum has two reachable flanks, room to turn and a working exit for each R8 donkey',()=>{
  const {terrain,physics,city,env,faunaBlocked,region}=galilee();
  const {harbor,homes,market,routes,work}=city;
  physics.addMarketCovers(market);
  for(const t of work)physics.addBody(t.box);
  const ladders=roofLadders(homes,physics);
  registerRoofAccess(physics,ladders);
  const rails=ladders.map(roofFootprint),obstacles=[...city.obstacles,...rails];
  const models=JSON.parse(readFileSync('src/data/resident-assets.json','utf8'));
  const crowd=new StreetCrowd({...city,obstacles},models,false,true);
  crowd.setDensity('max');
  crowd.update(marketSquare,0);
  const occupied=(x:number,z:number,r:number)=>crowd.occupied(x,z,r);
  const assets=faunaAssetsManifest(false),extra=faunaObstacles(rails);
  const blocked=Object.assign((x:number,z:number)=>faunaBlocked(x,z)||extra(x,z),{
    disc:(x:number,z:number,r:number)=>!!(faunaBlocked.disc?.(x,z,r)||extra.disc?.(x,z,r))});
  const population=createFaunaPopulation({routes,buildings:homes.map(h=>h.plan),occupied,
    terrain:{size:terrain.extent,meta:terrain.meta,inside:terrain.inside.bind(terrain),
      heightAt:(x,z)=>physics.ground(x,z)},
    courtyards:animalYards(terrain.meta.points.start),playableMargin:60,maxAgents:48,
    blocked,
    species:assets.map(a=>a.kind),bodies:Object.fromEntries(assets.map(a=>[a.kind,a.body]))});
  let group=population.update(marketSquare);
  for(let i=0;i<64&&group.pendingSectors;i++)group=population.update(marketSquare);
  assert.equal(group.pendingSectors,0);
  const mounts=group.agents.filter(a=>a.kind==='donkey');
  assert.ok(mounts.length>=4&&mounts.some(a=>Math.hypot(a.x+13.4,a.z-45)<.001));
  const w=ridingWorld({physics,obstacles,occupied,animals:()=>group.agents,
    blocked:(x,z,r)=>region.blocked(x,z,r),
    shore:(x,z)=>harbor.deckHeight(x,z)!==null||harbor.ride.deckHeight(x,z)!==null||
      harbor.blocked(x,z)||harbor.ride.blocked(x,z)});
  for(const a of mounts){
    const t={...a,...ridingBody(a.scale),approved:true,visualReady:true};
    assert.ok(w.bodyClear({...ride,from:a,to:a,radius:t.radius,halfLength:t.halfLength,
      height:t.mountedHeight,animalId:a.id,fromHeading:a.heading,toHeading:a.heading+Math.PI}),a.id);
    for(const sign of [1,-1] as const){
      const offset=(t.radius+.48)*sign,x=a.x+Math.cos(a.heading)*offset,z=a.z+Math.sin(a.heading)*offset;
      const p=point(x,z,w.heightAt(x,z)),job=footpath(env,marketSquare,p);
      let result=job.next();
      while(!result.done)result=job.next();
      const end=result.value.points.at(-1);
      assert.ok(end&&Math.hypot(end.x-x,end.z-z)<.001,a.id);
      const r=new Riding({walkSpeed:2.5});
      const board=r.tryMount(t,p,w,sign);
      assert.ok(board.ok,a.id);
      assert.equal(board.approach.side,sign);
      assert.ok(r.validTransfer(board.approach,w));
      const input={x:Math.sin(t.heading),z:-Math.cos(t.heading)};
      for(let i=0;i<12;i++)r.update(1/30,input,w);
      for(let i=0;i<40&&!r.diagnostics().canStop;i++)r.update(1/30,{x:0,z:0},w);
      const s=r.state;
      assert.ok(s&&Math.hypot(s.x-a.x,s.z-a.z)>.20,a.id);
      assert.ok(r.tryDismount(w).ok,a.id);
    }
  }
  // A fully open dwelling still belongs to the walking navigation mesh.
  const open=physics.openDoors()[0],house=physics.doors.get(open)!;
  const {x,z}=house.home.plan,centre=point(x,z,w.heightAt(x,z));
  assert.ok(house.open);
  assert.equal(w.bodyClear({...ride,from:centre,to:centre}),false);
});
