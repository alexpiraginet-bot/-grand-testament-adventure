import {test} from 'node:test';
import assert from 'node:assert/strict';
import {InstancedMesh,Mesh,Scene} from 'three/webgpu';
import {lakeWind,sailDrive} from '../src/lake-wind.ts';
import {Weave} from '../src/physics/weave.ts';
import {FabricField} from '../src/physics/fabric.ts';
import {marketScene} from '../src/market-scene.ts';
import {setupHarbor} from '../src/harbor.ts';
import {RACK} from '../src/harbor-pier.ts';
import {maps,stations,terrain} from '../tools/quarter/fixture.ts';
import {renderedGroundHeight} from '../src/village-house-placement.ts';

test('7 · the sail and suspended line have one wind, fixed ends and damped spring motion after release',()=>{
  for(const small of [true,false])for(const kind of ['sail','sheet','line','net','awning','rig'] as const){
    const sheet=new Weave(kind,small);
    const i=Math.floor(sheet.displacement.length/2);
    sheet.contact[i]=.27;
    for(let j=0;j<80;j++)sheet.tick(j/120,0);
    assert.ok(sheet.displacement[i]>.045);
    assert.ok(sheet.displacement[i-1]>.003);
    assert.equal(sheet.displacement[0],0);
    assert.equal(sheet.displacement[sheet.cols-1],0);
    sheet.contact.fill(0);
    for(let j=0;j<300;j++)sheet.tick(j/120,0);
    assert.ok(sheet.peak<.002);
    for(let j=0;j<600;j++){
      const w=lakeWind(j/120),v=sailDrive(j/120,.28,.81);
      const across=w.x*Math.cos(.28)+w.z*Math.sin(.28);
      assert.ok(Math.abs(v.heel-.038*.81*across)<1e-8);
      sheet.tick(j/120,across);
      assert.ok(Number.isFinite(sheet.peak)&&sheet.peak<.37);
    }
  }
});

test('7 · the installed quay net reacts at the actual pedestrian boundary; its supports stay still',()=>{
  for(const small of [true,false]){
    const scene=new Scene(),harbor=setupHarbor(scene,terrain,maps,small);
    const fabric=new FabricField(small);fabric.attach(scene);
    const x=RACK.x,z=RACK.z-RACK.d/2-.06-.301;
    const hero={x,y:renderedGroundHeight(terrain,x,z),z};
    harbor.update(0,hero);
    const positions=(name:string)=>(scene.getObjectByName(name) as Mesh).geometry.attributes.position.array;
    const net=positions('Rede e cordões'),frame=positions('Cavaletes'),before=net.slice(),support=frame.slice();
    for(let i=0;i<58;i++)fabric.update(hero,i/60,2);
    const log=fabric.diagnostics();
    assert.ok(log.touches>0&&log.panels.some(p=>p.kind==='net'&&p.contact&&p.peak>.012),JSON.stringify(log));
    assert.ok(net.some((v,i)=>Math.abs(v-before[i])>.009));assert.deepEqual(frame,support);
    // This full sail did not exist at attach time. It becomes drawable
    // only once the camera reaches the boat.
    const at={x:11.5,z:362.4,y:.28};
    harbor.update(1.12,at);fabric.update(at,1.12,2);
    assert.ok(fabric.diagnostics().panels.some(p=>p.kind==='sail'));
    assert.deepEqual(net,before);
    fabric.update({x:0,y:9,z:0},3,2);assert.equal(fabric.diagnostics().active,0);
    fabric.dispose();
  }
});

test('7 · visible awnings keep their original colour, one draw per instance and bounded geometry on repeated visits',()=>{
  const scene=new Scene(),m=marketScene(stations,maps,false);
  const a=stations.find(s=>s.kind==='bakery'&&s.canopy)!;
  const fabric=new FabricField();scene.add(m.group);fabric.attach(scene);
  const batch=m.group.getObjectByName('Mercado / canopy') as InstancedMesh;
  const copies=()=>m.group.children.filter(v=>v.name==='Mercado / canopy · perto');
  let count=0;
  for(let i=0;i<32;i++){
    m.update(a,null,0,i);
    if(!i)count=batch.count;
    fabric.update(a,i,2);
    assert.equal(batch.count+copies().filter(c=>c.visible).length,count);
    assert.ok(fabric.diagnostics().panels.some(p=>p.kind==='awning'));
    assert.ok(copies().length<=4);
    m.update({x:1000,z:1000},null,0,i+.5);fabric.update({x:1000,y:0,z:1000},i+.5,2);
    assert.equal(copies().filter(c=>c.visible).length,0);
    assert.equal(fabric.diagnostics().active,0);
  }
  fabric.dispose();assert.equal(copies().length,0);m.dispose();
});
