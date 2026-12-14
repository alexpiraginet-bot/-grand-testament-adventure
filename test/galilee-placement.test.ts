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
