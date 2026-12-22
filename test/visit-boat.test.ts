import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync,existsSync} from 'node:fs';
import {NodeIO} from '@gltf-transform/core';
import {ALL_EXTENSIONS} from '@gltf-transform/extensions';
import * as THREE from 'three/webgpu';
import {world} from '../tools/region-fixture.ts';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {goals,shoreDir} from '../src/episode.ts';
import {initialState,start,step,type EpisodeData,type Vec2} from '../src/missions.ts';
import {finishedState} from '../src/freeroam.ts';
import {LocalSaveStore,recordMission,restartEpisode,SAVE_KEY} from '../src/save.ts';
import {exploration} from '../src/traversal-scene.ts';
import {hullInset} from '../src/traversal-shore.ts';
import {lakeSampler} from '../src/lake-surface.ts';
import {FreeBoatWater} from '../src/free-boat-water.ts';
import {freeBoatPlay} from '../src/free-boat-play.ts';
import {SkiffPilot} from '../src/harbor-ride-pilot.ts';
import {FisherBasketDrift,BASKET_MOORING} from '../src/fisher-basket.ts';
import {basketTarget,useBasket} from '../src/lake-basket.ts';
import {VISIT_BOAT as id,VISIT_BOAT_LABEL as label,VISIT_STATION,visitBoatReady,visitInset,restoreVisitPin} from '../src/visit-boat.ts';

const json=(name:string)=>JSON.parse(readFileSync(new URL('../'+name+'.json',import.meta.url),'utf8'));
const ep:EpisodeData=json('src/data/mc-pescadores');
const small=new Terrain(json('public/world/cafarnaum'),decodeHeights(json('public/world/cafarnaum-heights')));
const marks=goals(small.meta);
const [x,z]=small.meta.points.barco,dir=shoreDir(small.meta,{x,z});
const story={x,z,yaw:-Math.atan2(dir.z,dir.x),scale:1};
const span=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
const local=(q:Vec2&{yaw:number},u:number,v:number)=>({
  x:q.x+u*Math.cos(q.yaw)+v*Math.sin(q.yaw),z:q.z+v*Math.cos(q.yaw)-u*Math.sin(q.yaw),
});

test('a separate visit must have a completed campaign in both copies, with no current scene or actors',()=>{
  const values=new Map<string,string>(),db=new LocalSaveStore({
    getItem:k=>values.get(k)??null,setItem:(k,v)=>values.set(k,v),removeItem:k=>values.delete(k),
  });
  let now=1,save=db.load(now);
  const visit=initialState(),run=initialState();
  start(visit);start(run);
  const eligible=()=>visitBoatReady(ep,visit,save,db.load(now),true,true,true);
  assert.ok(db.ensureProfile(save));assert.equal(eligible(),false);
  const events:string[]=[];
  for(const goal of marks){
    const input={pos:goal.at,groundHeight:small.heightAt(goal.at.x,goal.at.z),action:true};
    do{
      for(const e of step(run,ep,marks,input,.25)){
        events.push(e.type);
        if(e.type==='mission-done'){
          save=recordMission(save,ep.id,e.mission,marks.length,++now);
          assert.ok(db.write(save));
        }
      }
      assert.equal(visitBoatReady(ep,run,save,db.load(now),false,true,true),false);
      if(run.phase!=='done')assert.equal(eligible(),false);
    }while(run.phase==='line');
  }
  assert.equal(events.at(-1),'episode-done');
  assert.deepEqual(run.followers,['simao','andre','tiago','joao']);
  const untouched=values.get(SAVE_KEY);
  assert.equal(eligible(),true);
  assert.equal(visitBoatReady(ep,finishedState(ep,marks),save,save,true,true,true),false);
  assert.equal(visitBoatReady(ep,visit,save,save,false,true,true),false);
  assert.equal(visitBoatReady(ep,visit,save,save,true,false,true),false);
  assert.equal(visitBoatReady(ep,visit,save,save,true,true,false),false);
  assert.equal(visitBoatReady(ep,visit,save,null,true,true,true),false);
  assert.equal(visitBoatReady(ep,visit,save,{...save,id:'different-profile'},true,true,true),false);
  const current={episode:ep.id,mission:0,pos:{x,z},heading:0};
  assert.equal(visitBoatReady(ep,visit,save,{...save,current},true,true,true),false);
  assert.equal(values.get(SAVE_KEY),untouched);
  // A replay retains completion dates. Even a stale intro tab must respect it.
  assert.ok(db.write(restartEpisode(save,ep.id,++now)));
  assert.ok(db.ensureProfile(save));assert.equal(eligible(),false);
});

test('the protected boat is a barrier only, and a failed launch never creates a marker',()=>{
  const stale={x:x+42,z:z-17,label},shore={...marks[2].at,label:'Margem · Zebedeu'};
  for(const anchor of [story,undefined,{...story,id,x:marks[0].at.x,z:marks[0].at.z}]){
    const session=freeBoatPlay(small,[],()=>0,new SkiffPilot());
    session.prepare(1,.016,anchor,undefined);
    assert.ok(!session.take(id));
    assert.equal(session.mooring.state(id),'protected');
    assert.ok(!session.mooring.swimmable(id));
    assert.equal(session.read(id),undefined);
    assert.ok(!session.markers().some(m=>m.label===label));
    assert.equal(restoreVisitPin(stale,session.markers()),null);
    assert.equal(restoreVisitPin(shore,session.markers()),shore);
    assert.equal(restoreVisitPin(null,session.markers()),null);
  }
  const reserve=new FreeBoatWater(small,[],[],story);
  assert.throws(()=>reserve.plan(id),RangeError);
  assert.equal(reserve.inspect(12,{x,z,heading:Math.PI/2-story.yaw})?.kind,'fleet');
  const water=new FreeBoatWater(small,[],[],{...story,id});
  const here={x,z,heading:Math.PI/2-story.yaw};
  assert.equal(water.inspect(12,here)?.id,id);
  const moved={...local(story,0,24),yaw:story.yaw};
  water.beginFrame(1,n=>n===id?moved:undefined);
  assert.equal(water.inspect(12,here),null);
  assert.equal(water.inspect(12,{...moved,heading:here.heading})?.id,id);
  const live=freeBoatPlay(small,[],()=>0,new SkiffPilot());
  live.prepare(0,0,{...story,id},undefined);
  assert.equal(live.mooring.state(id),'anchored');
  assert.ok(live.take(id));
  const body={pos:{x,z},heading:0},cam={yaw:0,pitch:.2,idle:4};
  for(let i=1;i<=60;i++)live.tick(body,cam,{move:{x:0,y:1},run:true},true,1/30,i/30);
  const at=live.read(id)!;
  assert.ok(span(at,story)>2);
  live.secure();
  assert.equal(live.active,null);assert.equal(live.mooring.state(id),'anchored');
  assert.ok(span(live.markers().find(m=>m.label===label)!,at)<1e-6);
  // The next page starts with the original berth and no persisted helm.
  const again=freeBoatPlay(small,[],()=>0,new SkiffPilot());
  again.prepare(0,0,{...story,id},undefined);
  assert.equal(again.active,null);assert.ok(span(again.read(id)!,story)<1e-6);
  assert.deepEqual(restoreVisitPin(stale,again.markers()),{x,z,label});
  assert.equal(restoreVisitPin(shore,again.markers()),shore);
});

test('walk from the mission shore, board, jump underway, dive and swim back, then row home and wade ashore',()=>{
  const {terrain,physics,city:{harbor},bodyBlocked}=world(),{ride}=harbor;
  const deck=(x:number,z:number)=>ride.deckHeight(x,z)??harbor.deckHeight(x,z);
  const wave=lakeSampler(terrain,true),anchor={...story,id};
  const ex=exploration({physics,harbor,deck,wave,crowd:()=>null,other:bodyBlocked,boat:()=>anchor,say:()=>{}});
  const start=marks[2].at,body={pos:{...start},heading:Math.PI-story.yaw},pos=body.pos;
  const cam={yaw:story.yaw,pitch:.2,idle:4},m=ex.motion;
  ex.carry(pos,terrain.heightAt(pos.x,pos.z));
  let t=2;
  const hz=15,dt=1/hz,now=()=>ride.moved(id)!;
  const frame=(jump=false,a=0,b=0)=>{
    t+=dt;ex.prepare(body,t,cam.yaw,dt,true);
    if(ride.active){
      ride.tick(body,cam,{move:{x:a,y:b},run:true},true,dt,t);
      ex.aboard(body,dt,jump);
      assert.ok(span(pos,ride.seat)<1e-6);
    }else ex.manual(body,dt,{x:a,z:b,jump,run:true});
  };
  const until=(pred:()=>boolean,seconds:number,go=()=>frame())=>{
    const end=t+seconds;
    while(t<end&&!pred())go();
    assert.ok(pred(),JSON.stringify(ex.diagnose()));
  };
  const toward=(s:Vec2)=>{
    const d=span(pos,s);frame(false,(s.x-pos.x)/d,(s.z-pos.z)/d);
  };
  const pins=()=>ride.markers().filter(m=>m.label===label);
  const climb=()=>{
    assert.equal(ride.mooring!.state(id),'anchored');
    assert.equal(pins().length,1);assert.ok(span(pins()[0],now())<1e-6);
    until(()=>m.edgeBoat===id,15,()=>toward(now()));
    assert.equal(m.button,'climb');
    frame(true);until(()=>ride.active,2);
    assert.equal(ride.helm,id);assert.equal(pins().length,0);
    assert.equal(ride.mooring!.state(id),'free');
  };
  frame();climb();
  let lift=0;
  for(let i=0;i<hz*11;i++){
    frame(i===hz*4,i<1.8*hz?.79:0,1);
    const q=now();
    const station=new THREE.Vector3().copy(VISIT_STATION).applyEuler(new THREE.Euler(q.roll,q.yaw,q.pitch,'YXZ')).add(q);
    assert.ok(station.distanceTo(ride.seat)<1e-5);
    if(i>=hz*4)lift=Math.max(lift,m.y-ride.seat.y);
  }
  assert.ok(lift>.45&&!m.airborne);
  for(let i=0;i<hz;i++)frame();
  assert.ok(span(now(),story)>32&&ride.clearSide(1)&&ride.clearSide(-1));
  assert.ok(ex.dive(body,1));frame();
  until(()=>!m.airborne,1.8);assert.ok(m.swimming);
  for(let i=0;i<.73*hz;i++)frame(false,Math.sin(body.heading),-Math.cos(body.heading));
  // No invisible second hull at the old mooring.
  ex.shore.update(story,t,anchor);
  assert.equal(ex.shore.closest(story,true),null);
  climb();
  until(()=>span(now(),story)<1.35,35,()=>{
    const q=now(),d=span(q,story);
    const a=Math.atan2(x-q.x,q.z-z)-(Math.PI/2-q.yaw),e=Math.atan2(Math.sin(a),Math.cos(a));
    const turn=ride.snapshot().fleet!.locations.find(b=>b.id===id)!.turn;
    frame(false,Math.max(-1,Math.min(1,1.25*e-.32*turn)),Math.abs(e)<.56?Math.min(1,d/7):0);
  });
  for(let i=0;i<=hz;i++)frame();
  const toLand=Math.atan2(start.x-pos.x,pos.z-start.z),side=Math.sin(toLand-body.heading)>0?1:-1;
  assert.ok(ex.dive(body,side));frame();until(()=>!m.airborne,1.8);
  until(()=>span(pos,start)<.48,21,()=>toward(start));
  const log=m.diagnostics(),boats=ride.snapshot().fleet!.locations;
  assert.ok(!ride.active&&!m.inMotion&&m.depth<.1);
  assert.equal(log.climbs,2);assert.equal(log.jumps,3);assert.ok(log.swum>4);
  assert.equal(boats.length,1);assert.ok(boats[0].distance>70&&boats[0].anchored);
  assert.equal(pins().length,1);assert.ok(span(pins()[0],now())<1e-6);
});

test('the floating basket clears the unequal bow and stern and remains reachable from both sides',()=>{
  for(const sign of [-1,1])for(const side of [-1,1]){
    const basket=new FisherBasketDrift();
    let picks=0;
    for(let i=0;i<=180;i++){
      const t=i/30,yaw=sign*.68+.12*Math.sin(t),origin={...BASKET_MOORING,yaw};
      const deck={...local(origin,sign*(3*t-9),side*1.1),yaw,scale:1,id};
      const b=basket.step(t,1/30,n=>n===id?deck:null);
      assert.ok(hullInset(deck,b.x,b.z)<-.10);
      const ctx={aboard:true,deck,owner:null,basket:b,pos:local(deck,VISIT_STATION.x,0)};
      if(basketTarget('accepted',ctx)){
        assert.equal(useBasket('accepted','basket:pick',ctx)?.stage,'returned');picks++;
      }
    }
    assert.ok(picks>5);
  }
});

const model=new URL('../public/'+json('src/data/tripo-assets').assets['barco-galileia'].file,import.meta.url);
test('the support, rail, creel and collision outline fit the shipped GLB', {skip:!existsSync(model)}, async()=>{
  const doc=await new NodeIO().registerExtensions(ALL_EXTENSIONS).readBinary(readFileSync(model));
  const node=doc.getRoot().listNodes().find(n=>n.getMesh())!,p=node.getMesh()!.listPrimitives()[0];
  const geometry=new THREE.BufferGeometry();
  geometry.setAttribute('position',new THREE.Float32BufferAttribute(p.getAttribute('POSITION')!.getArray()!,3));
  geometry.setIndex(Array.from(p.getIndices()!.getArray()!));
  geometry.applyMatrix4(new THREE.Matrix4().fromArray(node.getWorldMatrix()));
  geometry.translate(0,-.35,0);
  const v=geometry.getAttribute('position');
  for(let i=0;i<v.count;i++)assert.ok(visitInset(v.getX(i),v.getZ(i))>=.33-1e-5);
  const mesh=new THREE.Mesh(geometry,new THREE.MeshBasicMaterial({side:THREE.DoubleSide}));
  const ray=new THREE.Raycaster(new THREE.Vector3(),new THREE.Vector3(0,-1,0));
  const top=(x:number,z:number)=>{ray.ray.origin.set(x,2,z);return ray.intersectObject(mesh)[0].point.y;};
  for(const z of [-.22,0,.22]){
    assert.ok(Math.abs(top(VISIT_STATION.x,z)-VISIT_STATION.y)<.012);
    assert.ok(Math.abs(top(1,z)-.31)<.03);
  }
  for(const z of [-1.02,1.02])for(const x of [-.607,-.327,-.047])assert.ok(top(x,z)>.35);
  geometry.dispose();mesh.material.dispose();
});
