import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {GalileeField} from '../src/galilee-field.ts';
import {LakeChart} from '../src/lake-voyage-water.ts';
import {BOATS,SKIFF,boatPose} from '../src/harbor-fleet.ts';
import {harborLayout} from '../src/harbor-pier.ts';
import {SkiffPilot,GATE} from '../src/harbor-ride-pilot.ts';
import {FreeBoatWater,type Helm} from '../src/free-boat-water.ts';
import {FreeBoatPilot} from '../src/free-boat-pilot.ts';
import {freeBoatPlay} from '../src/free-boat-play.ts';
import {FISHER_BOATS} from '../src/fisher-loan.ts';
import {PIER_BOATS} from '../src/first-pier-channel.ts';
import {regionalBoatId,regionalBoatPlan,regionalGate} from '../src/regional-boat.ts';
import {pierPoint} from '../src/lake-voyage-ports.ts';
import {lakeElevation} from '../src/lake-surface.ts';
import type {Vec2} from '../src/missions.ts';
import {WaterActionBuffer} from '../src/context-action.ts';
const read=(name:string)=>readFileSync(new URL('../public/world/'+name,import.meta.url));
const data=(name:string)=>JSON.parse(read(name+'.json').toString());
const terrain=new Terrain(data('cafarnaum'),decodeHeights(data('cafarnaum-heights')));
terrain.extend(new GalileeField(read('galilee-r17.bin'),terrain));
const chart=()=>new LakeChart(terrain,GATE,.475*.93,(x,z)=>terrain.heightAt(x,z)<-.55);
const ports=chart().ports,solids=harborLayout(terrain).solids;
const float=(p:Helm)=>({x:p.x,z:p.z,yaw:Math.PI/2-p.heading});
const gap=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);

test('a departing invitation cannot trigger swim return on the next tap',()=>{
  const prompt=new WaterActionBuffer();
  prompt.painted({to:'target',id:'loan:ask-8',label:'Pedir o leme'},3);
  const back={to:'target',id:'shore:return',label:'Nadar de volta'} as const;
  assert.equal(prompt.filter(back,3.4,null).to,'none');
  assert.equal(prompt.filter(back,3.4,back.id),back);
  assert.equal(prompt.filter(back,4.1,null),back);
});

test('crew keep the three local and four moving cargo slips open without a phantom hull for other traffic',()=>{
  const w=new FreeBoatWater(terrain,solids,ports);
  assert.equal(ports.length,4);
  const away=(id:number)=>({x:350+id*12,z:750,yaw:0});
  for(const id of PIER_BOATS){
    const p=BOATS[id],berth={x:p.x,z:p.z,heading:Math.PI/2-p.rot};
    w.beginFrame(4,n=>n===id?away(id):undefined);
    for(const boat of FISHER_BOATS)assert.equal(w.inspect(boat,berth)?.kind,'pier');
  }
  for(const p of ports){
    const id=regionalBoatId(p),plan=regionalBoatPlan(p),slot={...plan,heading:p.heading};
    const gate=regionalGate(p);
    w.beginFrame(4);
    assert.equal(w.inspect(3,slot)?.id,id);
    for(const boat of FISHER_BOATS){
      w.beginFrame(4,n=>n===id?float(gate):undefined);
      assert.equal(w.inspect(3,slot),null);
      assert.equal(w.inspect(boat,slot)?.kind,'pier');
      assert.equal(w.inspect(boat,gate)?.id,id);
      const start={...pierPoint(p,p.length-9,-14),heading:p.heading};
      const stop=w.sweep(boat,start,slot);
      assert.equal(stop.hit?.kind,'pier');
      assert.equal(w.inspect(boat,stop),null);
      for(let k=0;k<12;k++){
        w.beginFrame(4+k*1.1);
        assert.equal(w.inspect(boat,stop),null);
      }
    }
  }
});

test('a regional cargo boat can wait while a fisher lends the helm, then return through its own channel',()=>{
  for(const p of ports){
    const home=new SkiffPilot();home.chart=chart();assert.ok(home.restorePort(p.site.id));
    const fleet=freeBoatPlay(terrain,solids,lakeElevation,home),m=fleet.mooring;
    const id=regionalBoatId(p),body={pos:{x:0,z:0},heading:0},cam={yaw:0,idle:0};
    const dt=1/20;let t=70;
    const tick=(y:number)=>{
      t+=dt;
      fleet.prepare(t,dt,undefined,boatPose({...BOATS[SKIFF],...p.berth,rot:Math.PI/2-p.heading},t,SKIFF));
      fleet.tick(body,cam,{move:{x:0,y},run:true},false,dt,t);
    };
    tick(0);assert.ok(m.launch(id));
    for(let n=0;n<280&&m.channel;n++)tick(1);
    assert.equal(m.channel,null);assert.ok(fleet.release(1)||fleet.release(-1));
    const parked=fleet.read(id)!;
    const ask=(give:boolean)=>{
      const boat=fleet.read(7)??boatPose(BOATS[7],t,7);
      const anchor={x:boat.x-1.79*Math.cos(boat.yaw),z:boat.z+1.79*Math.sin(boat.yaw)};
      const pos={x:anchor.x+2*Math.sin(boat.yaw),z:anchor.z+2*Math.cos(boat.yaw)};
      const owner={id:'crew:7',anchor,kind:'talk' as const,label:'Cumprimentar',height:.17,available:true};
      return fleet.handoff(give?'loan:return-7':'loan:ask-7',{owner,pos,basket:'accepted'},b=>b===7);
    };
    assert.ok(ask(false));
    for(let k=0;k<36;k++)tick(0);
    assert.ok(fleet.take(7));
    assert.equal(m.capture(),null);assert.equal(m.dock(),false);assert.equal(fleet.take(id),false);
    for(let k=0;k<24;k++)tick(1);
    assert.ok(fleet.release(1)||fleet.release(-1));
    for(let k=0;k<46;k++)tick(0);
    assert.ok(ask(true));
    const fisher=fleet.read(7)!;
    assert.equal(fleet.take(7),false);assert.ok(gap(parked,fleet.read(id)!)<.001);
    assert.ok(fleet.take(id));assert.ok(m.dock());
    for(let k=0;k<280&&m.state(id)!=='landing';k++)tick(-1);
    assert.ok(m.complete(id));assert.equal(fleet.read(id),undefined);
    assert.ok(gap(fisher,fleet.read(7)!)<.01);assert.equal(m.state(7),'protected');
    assert.equal(home.phase,'ashore');assert.ok(gap(home,p.berth)<1e-6);
  }
});
