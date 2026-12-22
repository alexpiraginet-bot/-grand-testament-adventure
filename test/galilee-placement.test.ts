import {test} from 'node:test';
import {strict as assert} from 'node:assert';
import * as THREE from 'three/webgpu';
import {GalileePhysics,register} from '../src/physics/world.ts';
import {Household} from '../src/household.ts';
import {furnishings} from '../src/village-furnishings.ts';
import {marketScene} from '../src/market-scene.ts';
import {setupHarbor} from '../src/harbor.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {terrain,details,homes,stations,maps} from '../tools/quarter/fixture.ts';

test('2 · original village, market and pier art have a unique, movable placement',async()=>{
  const sim=await GalileePhysics.create(),market=marketScene(stations,maps,false);
  const village=new VillagePhysics(terrain,homes,details.boxes);
  const contents=furnishings(homes,new Household(village),maps,false);
  const scene=new THREE.Scene(),harbor=setupHarbor(scene,terrain,maps);
  try{
    register(sim.props,{looseJars:details.looseJars,market:stations},market,harbor,contents);
    const items=Array.from(sim.props.all.values()),kinds=new Set(items.map(p=>p.kind));
    for(const kind of ['basket','jar','bench','coil','amphora','stall','pitcher','fish'] as const)assert.ok(kinds.has(kind),kind);
    for(const at of [{x:-3.65,z:355.05},stations[0],details.looseJars[0].center]){
      sim.advance(1/60,at);
      assert.ok(sim.diagnostics().sleeping>0);
      assert.equal(sim.diagnostics().awake,0);
      for(const p of sim.props.current.values())assert.ok(Math.hypot(at.x-p.position.x,at.z-p.position.z)<=20);
    }
    const pier=sim.props.all.get('pier:basket:0')!;
    const displaced={x:33,y:1.23,z:142};
    pier.paint!({position:displaced,rotation:pier.rotation});
    const mesh=scene.getObjectByName('Cestos do cais') as THREE.InstancedMesh;
    const m=new THREE.Matrix4();mesh.getMatrixAt(0,m);
    assert.ok(new THREE.Vector3().setFromMatrixPosition(m).distanceTo(new THREE.Vector3().copy(displaced))<.0001);
    for(const s of stations.filter(s=>s.merchant).slice(0,12)){
      const item=sim.props.all.get('market:'+s.id+':0')!;
      displaced.x+=1;
      item.paint!({position:displaced,rotation:item.rotation});market.update(displaced,null,0);
      const m=market.group.children.find(m=>m instanceof THREE.Mesh&&m.visible&&m.position.x===displaced.x);
      assert.ok(m&&Math.abs(m.position.y+item.half.y-displaced.y)<1e-5);
    }
  }finally{sim.dispose();market.dispose();}
});

test('3 · moving a yard prop updates support, sight and both walking grids across cells',()=>{
  const from={x:2,z:2},to={x:-14,z:36},base=terrain.heightAt(from.x,from.z);
  const o={...from,rot:0,hx:.3,hz:.3,bottom:base,top:base+.7};
  const physics=new VillagePhysics(terrain,[],[o]);
  const before={...o};
  assert.ok(physics.blocked(from.x,from.z));
  physics.replaceObstacle(o,{...o,...to,rot:Math.PI/4});
  assert.equal(physics.blocked(from.x,from.z),false);
  assert.equal(physics.cameraSolid(from.x,base+.35,from.z,.05),false);
  assert.ok(physics.blocked(to.x,to.z)&&physics.cameraSolid(to.x,base+.35,to.z,.05));
  assert.ok(physics.supportAt(to.x,to.z,base+.7,true)>=base+.699);
  physics.replaceObstacle(o,before);
  assert.ok(physics.blocked(from.x,from.z)&&!physics.blocked(to.x,to.z));
});

import {Traversal} from '../src/traversal.ts';
import {buildingPoint} from '../src/world-layout.ts';
import {STEP_RUN} from '../src/dwelling-plan.ts';

test('8 · Cafarnaum doorsteps catch one stride even though the camera follows a smooth rise',()=>{
  const land=new VillagePhysics(terrain,homes,[...details.boxes,...stations.flatMap(s=>s.colliders)]);
  const world={support:land.supportAt.bind(land),ceiling:land.ceilingAt.bind(land),
    move:land.moveBody.bind(land),riser:land.riserAt.bind(land)};
  for(const id of [0,2,3,5,7])for(const run of [false,true])for(const hz of [15,60,144]){
    const h=homes[id],b=h.plan,a=-b.rot;
    const pos=buildingPoint(b,h.gate.x,b.d*.5+STEP_RUN*h.steps.length+2.81);
    const player={pos,heading:a},m=new Traversal();
    m.reset(pos,land.heightAt(pos.x,pos.z),false);
    for(let i=0;i<2*hz;i++)m.update(1/hz,player,{x:Math.sin(a),z:-Math.cos(a),jump:false,run},world);
    const d=m.diagnostics();
    assert.equal(d.stumbles,run?1:0,JSON.stringify({id,run,hz,d}));
    assert.equal(m.stumble,0);
    assert.equal(d.falls,0);
  }
});

test('3 · every streamed floor triangle coincides with the chosen mobile or desktop mesh',async()=>{
  for(const segments of [192,256]){
    const sim=await GalileePhysics.create(segments===192);
    try{
      const land=new VillagePhysics(terrain,[],[],segments),s=terrain.size/segments;
      sim.terrain(land);
      const center={x:-7,z:41,y:land.ground(-7,41)+1};
      const jar=sim.props.add({kind:'jar',id:'ground',center,half:{x:.4,y:.41,z:.4}});
      sim.advance(1/60,center);sim.props.activate(jar);sim.advance(1/60,center);
      let n=0;
      sim.world.forEachCollider(c=>{
        if(c.shapeType()!==sim.engine.ShapeType.TriMesh)return;
        const pos=c.translation(),v=c.vertices();
        assert.equal(pos.x%s,0*Math.sign(pos.x));
        assert.equal(pos.z%s,0*Math.sign(pos.z));
        assert.equal(v[3],s);assert.equal(v[8],s);
        for(let i=0;i<12;i+=3)
          assert.ok(Math.abs(v[i+1]-land.ground(pos.x+v[i],pos.z+v[i+2]))<1e-5);
        n++;
      });
      assert.ok(n>0);
    }finally{sim.dispose();}
  }
});
