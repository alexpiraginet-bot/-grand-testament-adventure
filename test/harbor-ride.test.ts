import {test} from 'node:test';
import assert from 'node:assert/strict';
import {existsSync,readFileSync} from 'node:fs';
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js';
import {animatedActor} from '../src/animated-actor.ts';
import {gripLayer} from '../src/handwork-pose.ts';
import * as THREE from 'three/webgpu';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {renderedGroundHeight} from '../src/village-house-placement.ts';
import {journeyRoute} from '../src/journey.ts';
import {candidates} from '../src/interactions.ts';
import {setupHarbor} from '../src/harbor.ts';
import {BERTH,GATE,ROWING_PATCH,SkiffPilot,waterMargin} from '../src/harbor-ride-pilot.ts';
import {BOATS,boatPose,hull,SKIFF} from '../src/harbor-fleet.ts';
import {BOAT_SPOT} from '../src/harbor-ride.ts';
import {FISHING_SPOT} from '../src/harbor-pier.ts';
import {lakeSampler} from '../src/lake-surface.ts';
import type {HouseMaps} from '../src/facade-materials.ts';

const read=(name:string)=>JSON.parse(readFileSync(new URL('../public/world/'+name+'.json',import.meta.url),'utf8'));
const terrain=new Terrain(read('cafarnaum'),decodeHeights(read('cafarnaum-heights')));
const rest={move:{x:0,y:0},run:false};
const ahead={move:{x:0,y:1},run:false};
const full={...ahead,run:true};
const camera=()=>({yaw:Math.PI,pitch:.2,idle:2});
const player=()=>({pos:{x:BOAT_SPOT.x,z:BOAT_SPOT.z},heading:Math.PI});
const distance=(a:{x:number;z:number},b:{x:number;z:number})=>Math.hypot(a.x-b.x,a.z-b.z);
const launch=()=>{
  const p=new SkiffPilot();
  assert.equal(p.board(),true);assert.equal(p.board(),false);
  for(let i=0;i<260&&p.phase!=='free';i++)p.tick(rest,.05);
  assert.equal(p.phase,'free');assert.ok(distance(p,GATE)<1e-5);return p;
};

test('the second pier can be boarded without stealing the net or carrying cargo or animals',()=>{
  const harbor=setupHarbor(new THREE.Scene(),terrain,{} as HouseMaps,true);
  const r=harbor.ride,p=player(),cam=camera();
  assert.notEqual(BERTH,BOATS[0]);
  assert.equal(BERTH.sail,'bare');
  assert.equal(harbor.blocked(p.pos.x,p.pos.z),false);
  const y=harbor.deckHeight(p.pos.x,p.pos.z)!;
  assert.ok(y>.1);assert.equal(r.floor(p.pos.x,p.pos.z),null);
  assert.deepEqual(harbor.targets(p.pos),[]);assert.deepEqual(r.targets(FISHING_SPOT),[]);
  const options=candidates(r.targets(p.pos),{...p,height:y},{clearLine:()=>true,deepWater:()=>false});
  assert.equal(options.length,1);assert.equal(options[0].id,'ride:board');
  assert.match(r.use('ride:board',p,cam,true,false),/carga/);
  assert.match(r.use('ride:board',p,cam,false,true),/animal/);
  assert.equal(r.active,false);
  const far={...p,pos:{x:BOAT_SPOT.x,z:BOAT_SPOT.z-2.3}};
  r.use('ride:board',far,cam,false,false);
  assert.equal(r.active,false);
  r.use('ride:board',p,cam,false,false);
  assert.equal(r.active,true);assert.deepEqual(r.targets(p.pos),[]);
  assert.equal(harbor.diagnostics.fishing.casts,0);
});

test('the rowing patch has continuous under-keel clearance on both terrain meshes',()=>{
  const {west,east,north,south}=ROWING_PATCH;
  for(const size of [192,256]){
    // Include bow, stern, and the full radius of a turn at the boundary.
    for(let x=west-5;x<=east+5;x+=4)for(let z=north-5;z<=south+5;z+=4){
      assert.ok(renderedGroundHeight(terrain,x,z,size)<-.71);
    }
  }
  assert.ok(waterMargin(GATE.x,GATE.z).margin>2.5);
  for(let z=GATE.z;z<south-4;z++)assert.ok(waterMargin(GATE.x,z).margin>3.8||z<GATE.z+1);
});

test('propulsion integrates thrust, drag, inertia, steering, astern, pause and low frame rate',()=>{
  const p=launch(),s=launch(),slow=launch();
  for(let i=0;i<80;i++){p.tick(ahead,.05);s.tick(full,.05);}
  for(let i=0;i<8;i++)slow.tick(ahead,.5);
  assert.ok(Math.abs(p.distance-slow.distance)<.2);
  assert.ok(s.distance>p.distance+1.2);
  assert.ok(p.speed>1.8&&p.speed<3.7);
  const state=JSON.stringify(p);
  p.tick(full,0);p.tick(full,-.3);p.tick(full,NaN);
  assert.equal(JSON.stringify(p),state);
  const before=p.distance,v0=p.speed;
  p.tick(rest,.44);
  assert.ok(p.distance>before&&p.speed<v0);
  for(let i=0;i<12;i++)p.tick({move:{x:.51,y:-.74},run:false},.24);
  assert.ok(p.speed<-.97);
  assert.ok(p.turn>.32);
  assert.ok(p.heading<-.8);
  for(let i=0;i<110;i++)s.tick(full,.5);
  assert.ok(s.z>ROWING_PATCH.south-2&&s.z<ROWING_PATCH.south);
  assert.equal(s.alert,'edge');assert.ok(Math.abs(s.speed)<.14);
  for(let i=0;i<12;i++)s.tick({move:{x:0,y:-1},run:false},.3);
  assert.ok(s.z<ROWING_PATCH.south-3);
});

test('all departure and return segments clear shoreline, traffic lanes and the original hulls',()=>{
  let deepest=0,longest=0,traffic=false;
  const plan=JSON.stringify(BOATS);
  for(let i=0;i<16;i++){
    const p=launch();
    const steer={move:{x:i<8?1:-1,y:0},run:false};
    for(let f=0;f<Math.abs((i%8)-.77)*6;f++)p.tick(steer,.05);
    const check=()=>{
      if(!p.rolling)return;
      const room=waterMargin(p.x,p.z);
      assert.ok(room.margin>=-1e-6,'contact with traffic or leaving the patch');
      if(p.alert==='fleet')traffic=true;
      longest=Math.max(longest,p.waypoints.length);
    };
    for(let f=0;f<270;f++){
      const t=p.time;
      const ctl=f<135?full:{move:{x:.182*Math.sin(.31*t+i),y:.91},run:false};
      p.tick(ctl,.22);check();
      for(let id=0;id<BOATS.length;id++){
        if(id===SKIFF)continue;
        const q=boatPose(BOATS[id],t,id);
        assert.ok(distance(q,p)>5.3);
      }
    }
    assert.equal(p.returnNow(),true);assert.equal(p.returnNow(),false);
    let resumed=false;
    for(let f=0;f<1200&&p.phase!=='moored';f++){
      const last={x:p.x,z:p.z};
      p.tick(full,.2);check();
      assert.ok(distance(last,p)<.94,'no teleport on a long frame');
      if(!resumed&&i%3===0&&p.phase==='return'&&p.elapsed>1.17){
        assert.ok(p.resume());assert.equal(p.phase,'free');
        p.tick(steer,.22);assert.ok(p.returnNow());resumed=true;
      }
    }
    deepest=Math.max(deepest,p.distance);
    assert.equal(p.phase,'moored');
    assert.equal(p.excursions,1);
    assert.ok(distance(p,BERTH)<1e-6);
    assert.equal(p.land(),true);assert.equal(p.land(),false);
    for(let f=0;f<5;f++)p.tick(rest,.5);
    assert.equal(p.active,false);
  }
  assert.equal(JSON.stringify(BOATS),plan);
  assert.ok(longest>=2);assert.ok(traffic);assert.ok(deepest>385);
});

test('the body, feet, hull, lake and oars share the same clock throughout boarding and landing',()=>{
  for(const mobile of [true,false]){
    const scene=new THREE.Scene(),harbor=setupHarbor(scene,terrain,{} as HouseMaps,mobile);
    const r=harbor.ride,p=player(),cam=camera();
    const water=lakeSampler(terrain,mobile);
    r.use('ride:board',p,cam,false,false);
    let previousY=.57,t=0,manual=0,docked=false;
    const q=new THREE.Vector3(),rotation=new THREE.Euler();
    for(let i=0;i<820;i++){
      const previous={...p.pos};
      t+=.05;
      r.tick(p,cam,ahead,true,.05,t);
      harbor.update(t,p.pos);
      const y=r.floor(p.pos.x,p.pos.z)??.57;
      assert.ok(Math.abs(previousY-y)<.154,'boarding step');
      previousY=y;
      assert.ok(distance(p.pos,previous)<.246,'no teleport');
      const snap=r.snapshot(),pose=snap.pose;
      if(!r.active){docked=true;break;}
      if(!r.crossing){
        assert.ok(Math.abs(snap.support[1]-y)<1e-6);
        assert.ok(Math.abs(snap.support[0]-p.pos.x)<1e-6);
        assert.ok(Math.abs(snap.support[2]-p.pos.z)<1e-6);
        assert.ok(Math.abs(pose.y-water(pose.x,pose.z,t))<.08);
        rotation.set(pose.roll,pose.yaw,pose.pitch,'YXZ');
        for(let n=-1;n<=1;n+=.125){
          q.set(...hull(n,0,0)).multiplyScalar(BERTH.scale).applyEuler(rotation);
          const h=renderedGroundHeight(terrain,pose.x+q.x,pose.z+q.z,mobile?192:256);
          assert.ok(pose.y+q.y-.084>h);
        }
      }
      if(snap.phase==='free'){
        assert.equal(r.targets(p.pos)[0].id,'ride:home');
        const view=r.view(mobile),route=journeyRoute(view.routes,p.pos,r.spot);
        assert.ok(Math.abs(view.dist!-distance(p.pos,r.spot))<.001);
        assert.ok(distance(route.at(-1)!,r.spot)<.001);
        assert.ok(route.some(point=>distance(point,BERTH)<.001));
        if(++manual===60)r.use('ride:home',p,cam,false,false);
      }
      if(snap.phase==='moored'){
        assert.equal(r.targets(p.pos)[0].id,'ride:land');
        r.use('ride:land',p,cam,false,false);
      }
      if(i===121||i===247){
        const b=JSON.stringify([p,cam,r.snapshot()]);
        r.tick(p,cam,full,true,0,t);
        assert.equal(JSON.stringify([p,cam,r.snapshot()]),b);
      }
    }
    assert.ok(docked);assert.ok(distance(p.pos,BOAT_SPOT)<.001);
    assert.equal(harbor.targets(FISHING_SPOT)[0].id,'harbor:net');
  }
});


const asset=new URL('../public/models/tripo-r1/heroi-2fe504810710.glb',import.meta.url);
test('the licensed skeleton grips both oars and lifts each blade out of the water between strokes',{
  skip:!existsSync(asset)?'Prepare the approved actor to exercise its skinned hands.':false,
},async()=>{
  // Parse only the rig, clips and geometry. No browser and no derivative
  // asset is needed to exercise the real standing pose and arm lengths.
  const bytes=readFileSync(asset),n=bytes.readUInt32LE(12);
  const source=JSON.parse(bytes.toString('utf8',20,20+n));
  delete source.images;delete source.textures;source.materials=[{}];
  for(const mesh of source.meshes)for(const part of mesh.primitives)part.material=0;
  bytes.fill(32,20,20+n);
  const json=JSON.stringify(source);
  assert.ok(Buffer.byteLength(json)<=n);
  bytes.write(json,20,'utf8');
  const data=bytes.buffer.slice(bytes.byteOffset,bytes.byteOffset+bytes.byteLength) as ArrayBuffer;
  const {scene,animations}=await new GLTFLoader().parseAsync(data,'');
  const actor=animatedActor(scene,animations),hands=gripLayer(actor.root);
  const lake=new THREE.Scene(),harbor=setupHarbor(lake,terrain,{} as HouseMaps,false);
  const {ride}=harbor,cam=camera(),p=player();
  actor.setGround((x,z)=>ride.floor(x,z)??harbor.deckHeight(x,z)??terrain.heightAt(x,z));
  let cues=0,turns=0;
  ride.onSplash(()=>cues++);
  ride.use('ride:board',p,cam,false,false);
  const trials=[{low:Infinity,high:-Infinity},{low:Infinity,high:-Infinity}];
  const direction=new THREE.Vector3(),point=new THREE.Vector3();
  const turn={move:{x:1,y:0},run:false};
  for(let i=1;i<=390;i++){
    const before={...p.pos};
    ride.tick(p,cam,i<301?ahead:turn,true,.05,i*.05);
    const y=ride.floor(p.pos.x,p.pos.z)!;
    actor.root.position.set(p.pos.x,y,p.pos.z);
    actor.root.rotation.y=-p.heading;
    actor.update(ride.crossing?distance(before,p.pos)/.05:0,.05);
    harbor.update(i*.05,p.pos);hands.update(null,.05,harbor.gesture);ride.hands(actor.root);
    const snap=ride.snapshot();
    if(snap.phase!=='free')continue;
    assert.ok(hands.diagnostics().error<.001);
    const [a,b]=snap.oars;
    assert.ok(a.visible&&b.visible);
    for(const [index,o] of snap.oars.entries()){
      const d=direction.fromArray(o.tip).distanceTo(point.fromArray(o.hand));
      assert.ok(Math.abs(d-3.72)<.001);
      trials[index].low=Math.min(trials[index].low,o.tip[1]);
      trials[index].high=Math.max(trials[index].high,o.tip[1]);
      assert.ok(o.tip[1]>-.58&&o.tip[1]<.55);
    }
    const pair=ride.gesture;
    if(pair&&Math.abs(pair.oars.left[2]-pair.oars.right[2])>.08)turns++;
  }
  for(const sweep of trials){assert.ok(sweep.low<-.18);assert.ok(sweep.high>.19);}
  assert.ok(turns>15,'pivoting gives the two wrists opposite longitudinal motion');
  assert.ok(cues>4&&cues<ride.snapshot().splashes,'twin contacts share a sound');
  const before=ride.snapshot().splashes;
  for(let i=0;i<5;i++)ride.hands(actor.root);
  assert.equal(ride.snapshot().splashes,before,'painting a paused pose cannot replay a contact');
});


test('a joystick held to the end stop still boards through the gap between the posts',()=>{
  for(const x of [23.52,24.36,25.49]){
    const h=setupHarbor(new THREE.Scene(),terrain,{} as HouseMaps,true);
    const p=player(),cam=camera(),r=h.ride;
    p.pos.x=x;p.pos.z=358.774;
    assert.equal(h.blocked(p.pos.x,p.pos.z),false);
    assert.equal(r.targets(p.pos)[0]?.id,'ride:board');
    r.use('ride:board',p,cam,false,false);
    let steps=0;
    while(r.crossing&&steps<150){
      const old={...p.pos};
      r.tick(p,cam,full,true,.05,++steps*.05);
      if(p.pos.x<23.36)assert.ok(Math.abs(p.pos.z-r.spot.z)<.095);
      assert.ok(distance(old,p.pos)<.154);
    }
    assert.equal(r.snapshot().phase,'launch');
    assert.ok(distance(p.pos,BERTH)<.52);
  }
});
