import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {renderedGroundHeight} from '../src/village-house-placement.ts';
import {missionRoutes,pathIntersects} from '../src/world-layout.ts';
import {candidates} from '../src/interactions.ts';
import {setupHarbor} from '../src/harbor.ts';
import {FISHING_SPOT,harborLayout,PIER_SITES} from '../src/harbor-pier.ts';
import {BOATS,BOAT_METRES,boatPose,hull} from '../src/harbor-fleet.ts';
import {Fishing,NET_TIMING} from '../src/harbor-fishing.ts';
import {LAKE_STYLE,lakeElevation,lakeSampler,lakeGeometry,water} from '../src/lake-surface.ts';
import type {HouseMaps} from '../src/facade-materials.ts';

const read=(name:string)=>JSON.parse(readFileSync(new URL('../public/world/'+name+'.json',import.meta.url),'utf8'));
const meta=read('cafarnaum');
const terrain=new Terrain(meta,decodeHeights(read('cafarnaum-heights')));
const {x,z}=FISHING_SPOT;
const dry={x:-12,z:335};

test('dock approaches, planks and end stops are walkable over the unchanged bed',()=>{
  const original=terrain.h.slice();
  const h=harborLayout(terrain),world=new VillagePhysics(terrain,[],[]),routes=missionRoutes(terrain);
  const other=(x:number,z:number)=>h.blocked(x,z)||(h.deckHeight(x,z)===null&&terrain.heightAt(x,z)<-.55);
  assert.deepEqual(h.obstacles.filter(b=>routes.some(r=>pathIntersects(r,b))),[]);
  for(const box of h.barriers)assert.ok(h.blocked(box.x,box.z));
  assert.equal(h.deckHeight(dry.x,dry.z),null);
  for(const p of h.piers){
    const start={x:p.x,z:p.z-.68};
    for(const sign of [-1,1]){
      const x=p.x+sign*p.half;
      const step=h.deckHeight(x,p.z)!-renderedGroundHeight(terrain,x,p.z);
      assert.ok(step>0&&step<.09);
      assert.ok(h.blocked(x,p.z+6));
    }
    const end=world.move(start,0,p.length+2,other);
    assert.ok(end.z>p.z+p.length-.55&&end.z<p.z+p.length-.29);
    assert.equal(h.deckHeight(end.x,end.z),p.top);
    assert.ok(terrain.heightAt(end.x,end.z)<-.55);
    const back=world.move(end,0,start.z-end.z,other);
    assert.ok(Math.abs(back.z-start.z)<1e-6);
    assert.ok(h.ray(new THREE.Vector3(p.x,3,end.z),new THREE.Vector3(p.x,-1,end.z))<1);
    assert.equal(h.ray(new THREE.Vector3(p.x,3,end.z),new THREE.Vector3(p.x,2,p.z)),1);
  }
  assert.deepEqual(terrain.h,original);
});

test('keels clear the measured lakebed throughout a drift cycle',()=>{
  const actor=new THREE.Vector3(),angles=new THREE.Euler();
  const a=hull(1,1,1),b=hull(-1,1,1);
  assert.equal(a[0]-b[0],BOAT_METRES.length);
  assert.equal(hull(0,1,1)[2]-hull(0,1,-1)[2],BOAT_METRES.beam);
  for(const sample of [lakeSampler(terrain,false),lakeSampler(terrain,true)]){
    for(let i=0;i<BOATS.length;i++)for(let time=0;time<135;time+=1.5){
      const plan=BOATS[i],p=boatPose(plan,time,i,sample);
      assert.ok(Math.abs(p.y)<=LAKE_STYLE.maximumWaveHeight);
      assert.ok(Math.abs(lakeElevation(p.x,p.z,time))<=LAKE_STYLE.maximumWaveHeight);
      angles.set(p.roll,p.yaw,p.pitch,'YXZ');
      for(let section=-1;section<=1;section+=.25){
        actor.set(...hull(section,0,0)).multiplyScalar(plan.scale).applyEuler(angles);
        const bottom=renderedGroundHeight(terrain,p.x+actor.x,p.z+actor.z);
        assert.ok(actor.y+p.y-.085*plan.scale>bottom,'boat '+i+' touches bottom');
      }
    }
  }
});

test('boat and net flotation samples the rendered water triangles at each resolution',()=>{
  for(const mobile of [false,true]){
    const sample=lakeSampler(terrain,mobile),geo=lakeGeometry(meta.far.size,terrain,mobile);
    const p=geo.attributes.position,ix=geo.index!;
    let tested=0;
    for(let i=0;i<ix.count;i+=3){
      const a=ix.getX(i),x=p.getX(a),z=p.getZ(a);
      if(x< -12||x>12||z<360||z>388)continue;
      const ids=[a,ix.getX(i+1),ix.getX(i+2)];
      const mean=(f:(id:number)=>number)=>ids.reduce((a,b)=>a+f(b),0)/3;
      const t=5.7;
      const actual=sample(mean(j=>p.getX(j)),mean(j=>p.getZ(j)),t);
      const expected=mean(j=>lakeElevation(p.getX(j),p.getZ(j),t));
      assert.ok(Math.abs(actual-expected)<1e-5);
      tested++;
    }
    assert.ok(tested>20);
    assert.equal(sample(1700,1700,7),0);
    geo.dispose();
  }
});

test('only a camera near the shore activates the planar reflection pass',()=>{
  const {mesh}=water(meta.far.size,terrain,{reflection:true}),camera=new THREE.PerspectiveCamera();
  const scene=new THREE.Scene(),group=new THREE.Group();
  const frame=(x:number,z:number)=>{
    camera.position.set(x,12,z);camera.updateMatrixWorld();
    mesh.onBeforeRender({} as Parameters<typeof mesh.onBeforeRender>[0],scene,camera,mesh.geometry,mesh.material,group);
    return mesh.userData.lakeSurface.mirrorActive;
  };
  assert.equal(frame(-9.1,35.1),false);
  assert.equal(frame(-12,335),true);
  assert.equal(frame(-368,533.4),true);
  assert.equal(frame(-9.1,35.1),false);
  mesh.geometry.dispose();mesh.material.dispose();
});

test('casting, bite, bonus and haul respect the action button and pause clock',()=>{
  const net=new Fishing(),h=harborLayout(terrain);
  const options={clearLine:()=>true,deepWater:(p:{x:number;z:number})=>(h.deckHeight(p.x,p.z)??terrain.heightAt(p.x,p.z))<0};
  assert.equal(h.blocked(x,z),false);
  const hero={pos:FISHING_SPOT,heading:Math.PI,height:PIER_SITES[0].top};
  const choice=()=>candidates(net.targets(hero.pos),hero,options);
  assert.equal(choice().at(0)?.id,'harbor:net');
  hero.heading=0;assert.equal(choice().length,0);hero.heading=Math.PI;
  assert.equal(net.gesture,undefined);
  net.update(40,hero.pos);assert.equal(net.use(hero.pos).coins,0);
  assert.equal(net.phase,'throw');
  net.update(40.26,hero.pos);assert.ok(net.gesture!.lift>.5);
  net.update(41.7,hero.pos);assert.equal(net.phase,'wait');assert.equal(net.use(hero.pos).coins,0);
  net.update(40+net.biteAt+.2,hero.pos);assert.equal(net.phase,'strike');
  const time=40+net.biteAt+.9;
  net.update(time,hero.pos);assert.equal(choice()[0].label,'Puxar agora!');
  const snapshot=net.snapshot();
  for(let frame=0;frame<64;frame++)net.update(time,hero.pos);
  assert.deepEqual(snapshot,net.snapshot());
  assert.equal(net.use(hero.pos).coins,2);assert.equal(net.fish,3);
  assert.equal(net.use(hero.pos).coins,0);
  net.update(time+NET_TIMING.haul+.01,hero.pos);assert.equal(net.phase,'idle');
  assert.equal(net.gesture,undefined);
  net.use(hero.pos);net.update(time+NET_TIMING.haul+.23+net.biteAt,hero.pos);
  assert.equal(net.use(hero.pos).coins,1);assert.equal(net.fish,4);
});

test('an expired strike or leaving the pier cannot yield a reward',()=>{
  const net=new Fishing();
  assert.equal(net.targets(dry).length,0);assert.equal(net.use(dry).coins,0);
  assert.equal(net.casts,0);
  net.use(FISHING_SPOT);
  net.update(net.biteAt+NET_TIMING.escape+.01,FISHING_SPOT);
  assert.equal(net.phase,'haul');assert.equal(net.use(FISHING_SPOT).coins,0);
  net.update(10,FISHING_SPOT);assert.equal(net.phase,'empty');
  assert.equal(net.fish,0);assert.equal(net.targets(FISHING_SPOT)[0].label,'Tentar de novo');
  assert.equal(net.use(FISHING_SPOT).coins,0);assert.equal(net.casts,2);
  net.update(13,dry);assert.equal(net.phase,'idle');assert.equal(net.gesture,undefined);
  net.update(14,FISHING_SPOT);assert.equal(net.use(FISHING_SPOT).coins,0);
  net.update(1,FISHING_SPOT);assert.equal(net.phase,'idle');
});

test('wading excites local rings only as the actor advances through shallow water',()=>{
  const lake=water(meta.far.size,terrain,{mobile:true});
  const state=lake.mesh.userData.lakeSurface;
  lake.update(1,dry,1.5);assert.equal(state.steps,0);
  lake.update(2,{x:-11,z:337},1.5);assert.equal(state.steps,1);
  lake.update(2,{x:-13,z:337},1.5);assert.equal(state.steps,1);
  lake.update(2.2,{x:-11,z:337},1.5);assert.equal(state.steps,1);
  lake.update(2.3,{x:-11,z:338},0);assert.equal(state.steps,1);
  lake.update(2.6,{x:-11,z:338},1.2);assert.equal(state.steps,2);
  lake.update(3,FISHING_SPOT,1.2);assert.equal(state.steps,2);
  lake.mesh.geometry.dispose();lake.mesh.material.dispose();
});

test('shore detail sleeps in town and cast geometry stays finite in both budgets',()=>{
  for(const mobile of [false,true]){
    const scene=new THREE.Scene(),harbor=setupHarbor(scene,terrain,{} as HouseMaps,mobile);
    assert.equal(harbor.lamps.length,7);
    for(const basket of harbor.baskets){
      assert.ok(harbor.blocked(basket.x,basket.z));
      assert.equal(harbor.deckHeight(basket.x,basket.z),basket.y);
    }
    for(const lamp of harbor.lamps)assert.ok(harbor.blocked(lamp.x,lamp.z));
    const visible=()=>{
      let triangles=0;
      scene.traverseVisible(node=>{
        if(node instanceof THREE.Mesh){
          const g=node.geometry;
          triangles+=Math.min(g.drawRange.count,g.index?.count??g.attributes.position.count)/3*
            (node instanceof THREE.InstancedMesh?node.count:1);
        }
      });
      return triangles;
    };
    harbor.update(0,{x:meta.points.start[0],z:meta.points.start[1]});
    assert.equal(visible(),0);
    harbor.update(0,FISHING_SPOT);const idle=visible();
    assert.ok(idle>0&&idle<(mobile?135000:215000));
    harbor.use(FISHING_SPOT);
    for(const time of [.11,.84,1.46,3.27,3.81,4.18]){
      harbor.update(time,FISHING_SPOT);
      assert.ok(visible()>idle);
      const net=scene.getObjectByName('Trama e cordões da tarrafa') as THREE.Mesh;
      assert.ok(net.geometry.drawRange.count<=net.geometry.index!.count);
      assert.ok(net.geometry.attributes.position.array.every(Number.isFinite));
      if(time===3.27)assert.equal(harbor.use(FISHING_SPOT).coins,2);
    }
    harbor.update(5,FISHING_SPOT);assert.equal(visible(),idle);
    harbor.update(6,{x:meta.points.start[0],z:meta.points.start[1]});assert.equal(visible(),0);
  }
});
