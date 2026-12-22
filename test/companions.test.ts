import {test} from 'node:test';
import assert from 'node:assert/strict';
import {existsSync,readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {NodeIO} from '@gltf-transform/core';
import {ALL_EXTENSIONS} from '@gltf-transform/extensions';
import roster from '../src/data/tripo-assets.json' with {type:'json'};
import {renderedGroundHeight} from '../src/village-house-placement.ts';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {npcs,goals,heading} from '../src/episode.ts';
import {initialState,type Vec2} from '../src/missions.ts';
import {NpcNavigation,npcCanTraverse,npcSpawn,npcStandable,npcCrossesBox,NPC_MOTION,type NpcGround} from '../src/npc-navigation.ts';
import {CompanionTrail,COMPANION_MOTION,formationSlot,clearOf,type CompanionId} from '../src/companions-trail.ts';
import {companionShot} from '../src/companions-camera.ts';
import {Companions,type CompanionActor} from '../src/companions.ts';
import {findCastNetWaterPlacement} from '../src/cast-net-water-placement.ts';
import {companionLanding,companionNets} from '../src/companions-landing.ts';

const ids=['andre','tiago','joao'] as const;
const distance=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
const data=(name:string)=>JSON.parse(readFileSync(new URL('../public/world/'+name+'.json',import.meta.url),'utf8'));
const terrain=new Terrain(data('cafarnaum'),decodeHeights(data('cafarnaum-heights')));
const specs=npcs(terrain.meta,{}),targets=goals(terrain.meta),shore=targets[2].at;
const [x,z]=terrain.meta.points.barco,sea={x,z};
const field:NpcGround={heightAt:()=>.5,inside:()=>true,blocked:()=>false};
const land:NpcGround={heightAt:(x,z)=>terrain.heightAt(x,z),inside:(x,z)=>terrain.inside(x,z),blocked:()=>false};
const nearNet={x:-201.6125,z:432.318},nearBoat={x:-363.095,z:530.412};
const dt=.05;

class Actor implements CompanionActor{
  root=new THREE.Group();
  disposed=0;speed=0;gesture=0;paused=false;
  ground?:(x:number,z:number)=>number;
  setGround(sample:(x:number,z:number)=>number){this.ground=sample;}
  place(p:Vec2,y:number,h:number){this.root.position.set(p.x,y,p.z);this.root.rotation.y=h;}
  update(_dt:number,speed:number,visible:boolean,paused:boolean,gesture=0){
    this.speed=speed;this.paused=paused;this.gesture=gesture;this.root.visible=visible;
  }
  diagnostics(){return {speed:this.speed,gesture:this.gesture};}
  dispose(){this.root.removeFromParent();this.disposed++;}
}

function setup(ground=field,landing:ReturnType<typeof companionLanding>=null){
  const hero={pos:{...nearNet},heading:heading(nearNet,nearBoat)},state=initialState();
  state.phase='play';state.mission=1;
  const simao=new NpcNavigation(ground,npcSpawn(ground,specs[0].pos)!,0);
  const scene=new THREE.Scene(),abort=new AbortController(),actors=new Map<CompanionId,Actor>();
  const options={hero,state,scene,landing,specs,world:ground,net:targets[1].at,
    simao:()=>simao,visiting:()=>false,mobile:false};
  const companions=new Companions(options);
  const load=async(id:CompanionId)=>{const actor=new Actor();actors.set(id,actor);return actor;};
  const tick=(paused=false)=>{
    companions.advanceSimao(simao,dt,state.followers.includes('simao'),paused||state.phase==='line');
    companions.update(dt,paused,false);
  };
  return {hero,state,simao,companions,options,scene,abort,actors,load,tick};
}

test('story counters, duplicate rigs, failed loads and free visits never create phantom bodies',async()=>{
  const {companions,options,actors,state,abort,scene,load,tick}=setup();
  state.followers.push(...ids);
  options.visiting=()=>true;
  await companions.start(ids,load,abort.signal);tick();
  assert.equal(actors.size,0);assert.deepEqual(companions.followers(),[]);
  options.visiting=()=>false;
  const same=await load('andre');
  await companions.start([...ids,'joao'],async(id)=>{
    if(id==='joao')throw Error('GLB indisponível');
    return same;
  },abort.signal);
  await companions.start(ids,load,abort.signal);
  assert.deepEqual(companions.diagnostics().map(c=>c.status),['ready','unavailable','unavailable']);
  assert.equal(scene.children.length,1);assert.equal(same.disposed,0);
  assert.deepEqual(companions.followers().map(c=>c.id),['andre']);
  const pos=companions.position('andre')!;
  assert.equal(companions.occupied(pos.x,pos.z),true);
  assert.equal(companions.occupied(pos.x+1.1,pos.z),false);
  const initial={...pos};
  options.hero.pos.x+=150;
  tick();assert.deepEqual(companions.bodies(),[]);assert.deepEqual(companions.followers(),[]);
  assert.ok(distance(initial,pos)<=COMPANION_MOTION.maxSpeed*dt);
  options.hero.pos.x-=150;tick();
  scene.remove(same.root);tick();
  assert.deepEqual(companions.positions(),[]);assert.equal(companions.occupied(pos.x,pos.z),false);
  abort.abort();companions.dispose();
  assert.equal(same.disposed,1);
});

test('startup cancelled during a download disposes the late rig and starts no more loads',async()=>{
  const {companions,abort,actors,load,scene}=setup();
  const pending=companions.start(ids,load,abort.signal);
  abort.abort();await pending;
  assert.equal(actors.size,1);assert.equal(actors.get('andre')!.disposed,1);
  assert.equal(scene.children.length,0);assert.deepEqual(companions.bodies(),[]);
  assert.ok(companions.diagnostics().every(c=>c.status==='disposed'));
});

test('the first cast follows the local shoreline normal into a valid water footprint, with a separate spare net',()=>{
  const pile=new THREE.Mesh(new THREE.BoxGeometry(1.5,.3,1).translate(0,.15,0));
  const {cast,stowed}=companionNets(terrain,targets[1].at,pile);
  assert.ok(stowed&&stowed.box.bottom>0);
  assert.ok(land.heightAt(cast.x,cast.z)<0);
  assert.ok(Math.abs(distance(cast,targets[1].at)-3.2)<1e-6);
  const net={min:[-.92200599,-.271240212,-1.75],max:[.92200599,-.00458578,1.75]};
  const found=findCastNetWaterPlacement(terrain,net,{...cast,rot:0},{rootY:.07});
  assert.ok(found&&found.distance<=12);
  assert.ok(found.ranges.every(r=>r.max<=found.requiredMaxGroundHeight));
  const world={...land,segmentBlocked:(a:Vec2,b:Vec2,r:number)=>npcCrossesBox(a,b,stowed.box,r)};
  for(const spec of specs.slice(0,2)){
    const position=npcSpawn(world,spec.pos)!;
    assert.ok(npcStandable(world,position));
    assert.ok(distance(position,stowed.box)<2.6);
  }
});

test('André listens at the net, follows on the real DEM towards the second call and never warps',async()=>{
  const {companions,hero,simao,actors,load,state,abort,tick}=setup(land);
  await companions.start(['andre'],load,abort.signal);
  const actor=actors.get('andre')!,pos=companions.position('andre')!,spawn={...pos};
  assert.ok(npcStandable(land,spawn)&&distance(spawn,targets[1].at)<6);
  assert.equal(actor.ground?.(pos.x,pos.z),actor.root.position.y);
  assert.ok(distance(spawn,simao.pos)>NPC_MOTION.radius*2);
  tick();assert.deepEqual(pos,spawn);assert.equal(actor.speed,0);
  state.phase='line';state.followers.push('andre','simao');
  for(let i=0;i<25;i++)tick();
  assert.deepEqual(pos,spawn);assert.ok(actor.gesture>.98);assert.equal(actor.speed,0);
  assert.ok(Math.cos(actor.root.rotation.y-heading(pos,hero.pos))>.999);
  state.phase='play';state.mission=2;
  const count=Math.ceil(distance(nearNet,nearBoat)/(dt*1.36));
  for(let i=1;i<=count+170;i++){
    const u=Math.min(1,i/count);
    hero.pos.x=nearNet.x+(nearBoat.x-nearNet.x)*u;
    hero.pos.z=nearNet.z+(nearBoat.z-nearNet.z)*u;
    const previous={...pos};
    if(i===60){tick(true);assert.deepEqual(pos,previous);assert.equal(actor.speed,0);assert.ok(actor.paused);}
    tick();
    assert.ok(npcCanTraverse(land,previous,pos));
    assert.ok(distance(pos,simao.pos)>=2*NPC_MOTION.radius);
    assert.ok(distance(pos,hero.pos)>=NPC_MOTION.radius+.3);
    assert.ok(Math.abs(distance(previous,pos)-actor.speed*dt)<1e-8);
    assert.ok(actor.speed<=COMPANION_MOTION.maxSpeed+1e-8);
  }
  assert.ok(distance(pos,nearBoat)<3);assert.equal(actor.speed,0);assert.ok(actor.gesture<.001);
});

test('all four followers pass a wall, make turns and settle into separate positions',async()=>{
  const box={x:3,z:-10,hx:4.2,hz:2,rot:0};
  const world={...field,segmentBlocked:(a:Vec2,b:Vec2,r:number)=>npcCrossesBox(a,b,box,r)};
  const {companions,hero,simao,load,state,abort,tick,actors}=setup(world);
  hero.pos={x:0,z:0};hero.heading=0;
  simao.pos.x=0;simao.pos.z=1.6;state.followers.push('simao',...ids);
  await companions.start(ids,load,abort.signal);
  assert.equal(companions.bodies().length,3);
  const check=()=>{
    const before=companions.bodies();
    tick();
    const all=[simao.pos,...ids.map(id=>companions.position(id)!)];
    for(const b of before){
      const position=companions.position(b.id)!;
      assert.ok(npcCanTraverse(world,b.pos,position));
      assert.ok(distance(position,b.pos)<=COMPANION_MOTION.maxSpeed*dt+1e-8);
      assert.ok(distance(position,hero.pos)>=b.radius+.3);
      for(const p of all)if(p!==position)assert.ok(distance(p,position)>=b.radius*2-1e-7);
    }
  };
  for(const end of [{x:-2,z:-10},{x:0,z:-18}]){
    const from={...hero.pos},count=Math.ceil(distance(from,end)/(1.3*dt));
    hero.heading=heading(from,end);
    for(let i=1;i<=count;i++){
      hero.pos.x=from.x+(end.x-from.x)*i/count;hero.pos.z=from.z+(end.z-from.z)*i/count;
      check();
    }
  }
  for(let i=0;i<575;i++)check();
  for(const id of ids){
    assert.ok(distance(companions.position(id)!,formationSlot(id,hero))<.35);
    assert.equal(actors.get(id)!.speed,0);
  }
  assert.ok(distance(simao.pos,hero.pos)<1.6);
});

test('a nearby resident can change position after setup and be passed without clipping',()=>{
  const resident={x:7,z:-4.5};
  const occupied=(x:number,z:number,r:number)=>Math.hypot(x-resident.x,z-resident.z)<r+.28;
  const nav=new CompanionTrail('andre',field,{pos:{x:0,z:0},heading:0},false,occupied);
  const guide={pos:{x:0,z:-12},heading:0};
  let passed=false;
  for(let i=0;i<280;i++){
    if(i===16)resident.x=0;
    nav.update(dt,guide,true,[]);
    if(nav.reason==='passing')passed=true;
    assert.equal(occupied(nav.pos.x,nav.pos.z,NPC_MOTION.radius),false);
  }
  assert.ok(passed);assert.ok(distance(nav.pos,formationSlot('andre',guide))<.35);
});

test('a thin collision, disconnected land, invalid time and a distant target cannot cause a shortcut',()=>{
  assert.equal(clearOf({x:0,z:0},{x:5,z:0},{pos:{x:2,z:.5},radius:.32}),false);
  const world={...field,heightAt:(x:number)=>Math.abs(x-3)<.6?-.5:.2};
  const start={x:0,z:0},nav=new CompanionTrail('tiago',world,{pos:start,heading:Math.PI/2},true);
  const guide={pos:{x:6,z:0},heading:0};
  for(let i=0;i<90;i++)nav.update(dt,guide,true,[]);
  assert.deepEqual(nav.pos,start);
  guide.pos.x=200;nav.update(1,guide,true,[]);assert.deepEqual(nav.pos,start);
  assert.throws(()=>new CompanionTrail('andre',world,{pos:{x:3,z:0},heading:0}));
  guide.pos.x=2;
  for(const t of [0,NaN,-1,Infinity])nav.update(t,guide,true,[]);
  assert.deepEqual(nav.pos,start);
});

const hullFile=new URL('../public/'+roster.assets['barco-galileia'].file,import.meta.url);
test('the shipped hull sits in the shallows on its keel and the brothers have independent dry footing',
  {skip:!existsSync(hullFile)},async()=>{
  const doc=await new NodeIO().registerExtensions(ALL_EXTENSIONS).readBinary(readFileSync(hullFile));
  const node=doc.getRoot().listNodes().find(n=>n.getMesh())!;
  const position=node.getMesh()!.listPrimitives()[0].getAttribute('POSITION')!;
  const geometry=new THREE.BufferGeometry();
  geometry.setAttribute('position',new THREE.Float32BufferAttribute(position.getArray()!,3));
  geometry.applyMatrix4(new THREE.Matrix4().fromArray(node.getWorldMatrix()));
  const boat=new THREE.Group(),hull=new THREE.Mesh(geometry);
  hull.position.y=-.35;boat.add(hull);
  const landing=companionLanding(boat,shore,sea,land.heightAt);
  assert.ok(landing);landing.place();boat.updateMatrixWorld();
  assert.ok(distance(landing.center,shore)<3);
  assert.ok(land.heightAt(landing.center.x,landing.center.z)<0);
  assert.ok(Math.abs(landing.box.hx-4)<.01&&Math.abs(landing.box.hz-1.15)<.01);
  assert.ok(landing.solid(landing.center.x,.5,landing.center.z));
  assert.ok(!landing.solid(landing.center.x,2,landing.center.z));
  assert.ok(landing.ray({...shore,y:.5},{...sea,y:.5},.15)<1);
  let gap=Infinity;
  for(let i=0;i<position.getCount();i++){
    const p=new THREE.Vector3().fromBufferAttribute(geometry.attributes.position,i).applyMatrix4(hull.matrixWorld);
    gap=Math.min(gap,p.y-land.heightAt(p.x,p.z));
  }
  assert.ok(Math.abs(gap+.009)<1e-5);
  const {companions,hero,load,actors,state,abort,tick}=setup(land,landing);
  hero.pos={...nearBoat};hero.heading=heading(hero.pos,shore);state.mission=2;
  await companions.start(ids,load,abort.signal);
  assert.deepEqual(companions.bodies().map(b=>b.id),['tiago','joao']);
  for(const id of ['tiago','joao'] as const){
    const p=companions.position(id)!;
    assert.ok(npcStandable(land,p)&&distance(p,shore)<5);
    assert.ok(!landing.solid(p.x,.38,p.z));
    assert.ok(Math.cos(actors.get(id)!.root.rotation.y-heading(p,landing.center))>.99);
  }
  const before=companions.bodies();
  state.followers.push(...ids,'simao');state.phase='line';
  for(let i=0;i<22;i++)tick();
  assert.deepEqual(companions.bodies(),before);
  for(const id of ['tiago','joao'] as const)assert.ok(actors.get(id)!.gesture>.98);
  assert.equal(actors.get('andre')!.gesture,0);
  state.phase='done';hero.heading+=Math.PI;
  for(let i=0;i<70;i++){
    hero.pos.x+=Math.sin(hero.heading)*.05;hero.pos.z-=Math.cos(hero.heading)*.05;tick();
  }
  for(const b of companions.bodies()){
    assert.ok(npcStandable(land,b.pos));
    assert.ok(distance(before.find(v=>v.id===b.id)!.pos,b.pos)>.8);
  }
});

test('three distinct silhouettes fit at the two real calls across portrait, landscape and ultrawide views',()=>{
  const boat=new THREE.Group(),hull=new THREE.Mesh(new THREE.BoxGeometry(8,1.2,2.3).translate(0,.6,0));
  hull.position.y=-.35;boat.add(hull);
  const landing=companionLanding(boat,shore,sea,land.heightAt)!;
  const world={heightAt:land.heightAt,solid:()=>false};
  const scenes=[
    {goal:targets[1],a:npcSpawn(land,specs[0].pos)!,b:npcSpawn(land,specs[1].pos)!,boat:undefined},
    {goal:targets[2],a:landing.waiting.tiago,b:landing.waiting.joao,boat:landing.center},
  ];
  const subject=(p:Vec2)=>({...p,ground:land.heightAt(p.x,p.z)});
  for(const {goal,a,b,boat} of scenes)for(const aspect of [.46,1.6,2.39]){
    const fov=aspect<1?62:52,hfov=2*Math.atan(Math.tan(fov*Math.PI/360)*aspect);
    const camera=new THREE.PerspectiveCamera(fov,aspect,.1,1000);
    for(let i=0;i<12;i++){
      const angle=i*Math.PI/6;
      const point=(r:number)=>({x:goal.at.x+r*Math.cos(angle),z:goal.at.z+r*Math.sin(angle)});
      const people=[point(goal.radius),a,b].map(subject),from=point(goal.radius+4);
      const shot=companionShot(people,hfov,aspect,world,from,boat);
      assert.ok(shot);
      camera.position.copy(shot.eye);camera.lookAt(shot.look.x,shot.look.y,shot.look.z);camera.updateMatrixWorld();
      const projected=people.map(p=>new THREE.Vector3(p.x,Math.max(0,p.ground)+1.2,p.z).project(camera)).sort((a,b)=>a.x-b.x);
      assert.ok(projected.every(p=>Math.abs(p.x)<.9&&Math.abs(p.y)<.9&&p.z<1));
      assert.ok(Math.min(projected[1].x-projected[0].x,projected[2].x-projected[1].x)>.14);
      assert.equal(companionShot(people,hfov,aspect,{...world,solid:()=>true},from,boat),null);
    }
  }
});

test('5 · the actual called Simão takes a dry, bounded step when approached for six seconds',()=>{
  const at=npcSpawn(land,specs[0].pos)!,player={x:at.x,z:at.z-1.18};
  const surface={...land,heightAt:(x:number,z:number)=>renderedGroundHeight(terrain,x,z,terrain.n-1)};
  assert.ok(distance(at,{x:-205.9,z:435.2})<.05);
  assert.ok(!npcStandable(surface,at),'reproduces the installed render vs navigation mismatch');
  assert.ok(npcStandable(land,at));
  const nav=new NpcNavigation(land,at,0),state=initialState();
  state.phase='play';state.mission=2;state.followers.push('simao');
  const mates=new Companions({scene:new THREE.Scene(),hero:{pos:player,heading:Math.PI},state,
    specs,world:surface,landing:null,net:null,mobile:false,simao:()=>nav,visiting:()=>false});
  let spoken=0,peak=0;
  for(let i=0;i<360;i++){
    const hit=mates.brush(nav,player,land.heightAt(player.x,player.z),0,1.6);
    if(hit){assert.equal(hit.speaker,'Simão');assert.match(hit.line,/Desculpe/);spoken++;}
    const before={...nav.pos};
    mates.advanceSimao(nav,1/60,true,false);
    mates.update(1/60,false,false);
    const next={x:player.x,z:player.z+1.6/60};
    if(distance(next,nav.pos)>=NPC_MOTION.radius+.3)Object.assign(player,next);
    assert.ok(npcCanTraverse(land,before,nav.pos)&&distance(before,nav.pos)<.04);
    assert.ok(distance(player,nav.pos)>.679);
    peak=Math.max(peak,distance(nav.pos,at));
  }
  assert.equal(spoken,1);assert.ok(peak>.41);
  assert.ok(player.z>at.z+1,'the player is free to keep walking');
  assert.deepEqual(state.followers,['simao']);
});
