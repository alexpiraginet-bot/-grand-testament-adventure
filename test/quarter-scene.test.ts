import assert from 'node:assert/strict';
import {test} from 'node:test';
import * as THREE from 'three/webgpu';
import {boxes,fixture,homes,maps,stations,terrain} from '../tools/quarter/fixture.ts';
import {quarter} from '../src/quarter.ts';
import {districtKit} from '../src/quarter-kit.ts';
import {dryingLines} from '../src/quarter-lines.ts';
import {vines} from '../src/quarter-vines.ts';
import {renderedGroundHeight} from '../src/village-house-placement.ts';
import {localPoint,GATE_WIDTH} from '../src/dwelling-plan.ts';
import {buildingPoint} from '../src/world-layout.ts';

const start={x:-9.1,z:35.1};

test('lines clear the street, side vines are attached to walls and stems never cross a gate',()=>{
  const group=new THREE.Group(),kit=districtKit(group,false);
  const lines=dryingLines(kit,terrain,homes,stations,maps,false,boxes).spans;
  assert.ok(lines.some(s=>s.a===5&&s.b===44));
  const used=new Set<number>();
  for(const s of lines){
    assert.ok(s.length>=3&&s.length<=9.35);
    assert.ok(s.clearance>=2.70);
    for(const id of [s.a,s.b]){assert.ok(!used.has(id));used.add(id);}
  }
  for(const a of vines(kit,terrain,homes,maps,false)){
    const h=homes[a.id],b=h.plan,p=localPoint(b,a.x,a.z);
    assert.ok(Math.abs(a.y-renderedGroundHeight(terrain,a.x,a.z))<1e-6);
    if(a.side)assert.ok(Math.abs(p.x-a.side*b.w/2)<1e-6);
    else{
      assert.ok(Math.abs(p.z-b.d/2)<1e-6);
      assert.ok(Math.abs(p.x-h.gate.x)>1.3);
      kit.update(a,0);
      const leaves=group.getObjectByName('Parreiras / folhas') as THREE.InstancedMesh;
      const matrix=new THREE.Matrix4(),blade=leaves.geometry.getAttribute('position');
      for(let i=0;i<leaves.count;i++){
        leaves.getMatrixAt(i,matrix);
        if(Math.hypot(a.x-matrix.elements[12],a.z-matrix.elements[14])>.0001)continue;
        const v=new THREE.Vector3();
        for(let j=0;j<blade.count;j++){
          v.fromBufferAttribute(blade,j).applyMatrix4(matrix);
          if(v.y>=b.y+1.94)continue;
          assert.ok(Math.abs(localPoint(b,v.x,v.z).x-h.gate.x)>GATE_WIDTH/2);
        }
      }
    }
  }
});

test('each contact follows the terrain triangles and disappears outside the city',()=>{
  const scene=quarter(terrain,homes,stations,maps,true,boxes);
  scene.update(start,0);
  const patch=scene.group.getObjectByName('Contato de soleiras, pés e jarros') as THREE.Mesh;
  const geo=patch.geometry,p=geo.getAttribute('position');
  assert.equal(geo.drawRange.count/3,scene.stats.contactTriangles);
  assert.ok(scene.stats.contactTriangles>100);
  for(let i=0;i<p.count;i+=19){
    const ground=renderedGroundHeight(terrain,p.getX(i),p.getZ(i));
    assert.ok(Math.abs(p.getY(i)-ground-.007)<.0001);
  }
  scene.update({x:1e4,z:1e4},0);
  assert.equal(scene.stats.contactTriangles,0);assert.equal(scene.stats.drawn,0);
  assert.equal(patch.visible,false);
});

test('local pools never overflow across all 434 addresses and mobile draws fewer triangles',()=>{
  const tiers=[];
  for(const mobile of [false,true]){
    const scene=quarter(terrain,homes,stations,maps,mobile,boxes);
    scene.update(start,0,'morning');
    const day=scene.stats.drawn;
    tiers.push(scene.stats.triangles);
    scene.update(start,0,'night');
    assert.equal(scene.stats.drawn,day+2);
    for(const h of homes){
      scene.update(h.plan,.05,'night');
      assert.equal(scene.stats.truncated,0);
      assert.ok(scene.stats.instances<scene.stats.placements*.09);
      assert.ok(scene.stats.triangles<(mobile?105000:240000));
    }
  }
  assert.ok(tiers[1]<tiers[0]*.68);
});

test('an opening door follows the same pivot across the two tiers and survives eviction',()=>{
  const {town}=fixture(true);
  const shell=town.group.getObjectByName('Cafarnaum / casas e pátios')!;
  const stats=town.diagnostics.sectors;
  const h=homes[5],p=buildingPoint(h.plan,h.gate.x,h.plan.d/2+2);
  const visible=(name:string)=>shell.getObjectByName(name) as THREE.InstancedMesh;
  const near=visible('Folhas móveis'),far=visible('Folhas móveis ao fundo');
  const matrix=new THREE.Matrix4();
  const confirmDoor=(batch:THREE.InstancedMesh)=>{
    const door=town.physics.doors.get(h.id)!;
    for(let i=0;i<batch.count;i++){
      batch.getMatrixAt(i,matrix);
      if(Math.hypot(matrix.elements[12]-door.leaf.x,matrix.elements[14]-door.leaf.z)>1e-4)continue;
      assert.ok(Math.abs(matrix.elements[13]-door.leaf.bottom!)<1e-4);
      assert.ok(Math.abs(matrix.elements[0]-Math.cos(door.leaf.rot))<1e-5);
      return;
    }
    assert.fail('door absent at '+batch.name);
  };
  town.sync(p);
  confirmDoor(near);
  assert.equal(town.physics.toggle(h.id,p),'swing');
  for(let i=0;i<8;i++){town.physics.step(.085,p);town.sync(p);confirmDoor(near);}
  town.physics.step(.2,p);
  town.sync({x:p.x+17,z:p.z});
  confirmDoor(far);
  for(let i=0;i<homes.length;i+=43){
    town.sync(homes[i].plan);
    assert.equal(near.count+far.count,stats.highDetail);
    assert.ok(stats.resident<=20);
    assert.ok(stats.bufferBytes<34*1024*1024);
  }
  assert.ok(stats.evictions>0);
  town.sync(p);
  confirmDoor(near);
  assert.ok(town.physics.doors.get(h.id)!.open);
  let resident=0;
  shell.traverse(o=>{
    const mesh=o as THREE.Mesh;
    if(mesh.isMesh)resident+=mesh.geometry.index!.count/3;
  });
  assert.equal(stats.residentTriangles,resident);
});

test('the worker protocol transfers indexed walls without allocating new vertex buffers',async()=>{
  const {buildCourts,unpackCourt}=await import('../src/quarter-house.ts');
  const job=buildCourts([homes[5],homes[44]]);
  let result=job.next();while(!result.done)result=job.next();
  const roofs=result.value;
  const transfer=roofs.flatMap(p=>[p.position.buffer,p.normal.buffer,p.color.buffer,p.uv.buffer,p.index.buffer]);
  const received=structuredClone(roofs,{transfer});
  assert.equal(roofs[0].position.byteLength,0);
  assert.equal(received.length,5);
  for(const part of received){
    const geometry=unpackCourt(part);
    assert.equal(geometry.getAttribute('position').array,part.position);
    const indices=geometry.index!;
    const p=geometry.getAttribute('position');
    assert.equal(indices.count%3,0);
    for(const i of indices.array)assert.ok(i>=0&&i<p.count);
    const old=geometry.boundingSphere!.clone();
    geometry.computeBoundingSphere();
    assert.ok(old.center.distanceTo(geometry.boundingSphere!.center)<1e-6);
    assert.ok(Math.abs(old.radius-geometry.boundingSphere!.radius)<1e-6);
  }
});
