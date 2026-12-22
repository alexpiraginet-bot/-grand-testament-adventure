import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {world} from '../tools/region-fixture.ts';
import {shoreDir} from '../src/episode.ts';
import {BOATS,boatPose,SKIFF} from '../src/harbor-fleet.ts';
import {lakeSampler} from '../src/lake-surface.ts';
import {exploration} from '../src/traversal-scene.ts';
import {hullInset} from '../src/traversal-shore.ts';
import {PORTRAITS,Portrait,decodePortrait} from '../src/portrait-geometry.ts';
import {FISHER_BOATS,type FisherBoat} from '../src/fisher-loan.ts';
import {fisherMarkers} from '../src/fisher-markers.ts';
import {BASKET_OWNER} from '../src/lake-basket.ts';
import {ContextAction} from '../src/context-action.ts';
import {receiver,switchFocus,type Target} from '../src/interactions.ts';
import type {Vec2} from '../src/missions.ts';

function kit(){
  const models=new Map<string,Portrait>();
  for(const name of ['pescador','oleiro']){
    const spec=PORTRAITS.find(s=>s.id===name)!;
    const read=(archive:typeof spec.street)=>decodePortrait(readFileSync(new URL('../public/'+archive.url,import.meta.url)),spec,archive);
    const levels=[...read(spec.full),...read(spec.street)];
    models.set(name,new Portrait(spec,levels,new THREE.Texture(),new THREE.Texture()));
  }
  return {portraits:{models}};
}
const distance=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
const report:object[]=[];
test('all seven crews stay with the same hull through a voluntary climb, swim, reboard and handoff',()=>{
  const {terrain,city,physics,bodyBlocked}=world(),{harbor}=city,{ride,crew}=harbor;
  const rest=JSON.stringify(BOATS),controller=new AbortController(),library=kit();
  const hero=new THREE.Group(),wave=lakeSampler(terrain,false);
  harbor.useCrew(library,controller.signal);
  const deck=(x:number,z:number)=>ride.deckHeight(x,z)??harbor.deckHeight(x,z);
  const [x,z]=terrain.meta.points.barco,along=shoreDir(terrain.meta,{x,z});
  const story=Object.freeze({x,z,yaw:-Math.atan2(along.z,along.x),scale:1});
  const ex=exploration({physics,harbor,deck,wave,crowd:()=>null,other:bodyBlocked,boat:()=>story,say:()=>{}});
  const m=ex.motion,cam={yaw:0,pitch:.2,idle:4},body={pos:{x:0,z:0},heading:0};
  const pos=body.pos,loan=ride.loan!,button=new ContextAction();
  const now=(id:number)=>ride.moved(id)??boatPose(BOATS[id],t,id,wave);
  let t=9,dt=1/30;
  function circuit(id:FisherBoat,side:number,hz:number){
    dt=1/hz;
    const plan=BOATS[id],stage=id===BASKET_OWNER?'completed':'accepted';
    let min=Infinity,minBoard=Infinity,checks=0,maxStep=0,cargo=0;
    const frame=(jump=false,x=0,z=0)=>{
      const last=now(id);
      t+=dt;
      ex.prepare(body,t,cam.yaw,dt,true);
      if(ride.active){
        ride.tick(body,cam,{move:{x,y:z},run:true},true,dt,t);
        ex.aboard(body,dt,jump);
      }else ex.manual(body,dt,{x,z,run:true,jump});
      const p=now(id);
      maxStep=Math.max(maxStep,distance(p,last)/dt);
      assert.ok(distance(p,last)<dt*9, 'hull jump '+id);
      crew.update(t,pos);
      const person=crew.target(pos,t,id);
      if(distance(p,pos)<5.45){
        assert.ok(person,'crew missing on '+id+' at '+t);
        const at=person.anchor,standard=new THREE.Vector3(-1.79,.174,0).multiplyScalar(plan.scale)
          .applyEuler(new THREE.Euler(p.roll,p.yaw,p.pitch,'YXZ')).add(new THREE.Vector3(p.x,p.y,p.z));
        assert.ok(distance(at,standard)<1e-6&&Math.abs(person.height-standard.y)<1e-6);
        if(checks%24===0){
          const mark=fisherMarkers(crew,ride,stage).find(f=>f.id===id)!;
          assert.ok(mark&&distance(at,mark)<1e-6,'map follows the actual stern');
          assert.equal(mark.role,ride.helm===id?'aboard':loan.permits(id)?'return':'ask');
        }
        const gap=distance(at,pos);
        assert.ok(gap>.74,'passenger overlap '+gap);
        if(ride.active)minBoard=Math.min(minBoard,gap);
        min=Math.min(min,gap);checks++;
      }
      if(id===BASKET_OWNER){
        harbor.carrier.update(t,dt,pos,'completed',hero,ride.helm,ride.helmPose);
        const a=harbor.basket.afloat!;
        assert.ok(a,'lost returned basket');
        const expected=new THREE.Vector3(-2.5*plan.scale,.472*plan.scale+.068,0)
          .applyEuler(new THREE.Euler(p.roll,p.yaw,p.pitch,'YXZ')).add(new THREE.Vector3(p.x,p.y,p.z));
        assert.ok(a.distanceTo(expected)<1e-6);cargo++;
        assert.ok(distance(harbor.basket.diagnostics(),expected)<1e-6);
      }
    };
    const until=(test:()=>boolean,seconds:number,next=()=>frame())=>{
      const limit=t+seconds;
      while(!test()&&t<limit)next();
      assert.ok(test(),JSON.stringify({id,side,t,here:pos,m:ex.diagnose(),boat:now(id),status:ride.snapshot().fleet}));
    };
    const decide=(returning=false)=>{
      assert.ok(!ride.active&&!m.airborne&&!m.climbing&&m.wet);
      const owner=crew.target(pos,t)!;
      assert.equal(owner?.id,'crew:'+id);
      const c={pos,owner,basket:stage} as const;
      const offer=loan.target(c)!;
      assert.equal(offer?.givingBack,returning);
      const list:Target[]=[owner,offer];
      const chosen=switchFocus(list,owner.id);
      const action=receiver({chosen,mission:null,candidates:list,ongoing:null});
      button.present(action);const selected=button.take(true,action);
      assert.ok(selected.to==='target'&&selected.id===offer.id);
      const before=now(id);
      const reply=ride.handoff!(selected.id,c,b=>crew.acknowledge(b,pos,t));
      assert.ok(reply,'no handoff at '+JSON.stringify({id,here:pos,owner,pose:before}));
      assert.equal(loan.permits(id),!returning);
      const ownerPin=fisherMarkers(crew,ride,stage).find(f=>f.id===id)!;
      assert.equal(ownerPin.role,returning?'ask':'return');
      assert.equal(ride.markers().some(m=>m.label===ownerPin.vessel),!returning);
      assert.equal(ride.handoff!(selected.id,c,()=>true),null);
      const after=now(id);
      assert.ok(distance(after,before)<1e-8&&Math.abs(after.y-before.y)<1e-8);
      for(const key of ['yaw','roll','pitch'] as const)assert.ok(Math.abs(Math.sin(after[key]-before[key]))<1e-7);
      assert.equal(ride.snapshot().fleet!.locations.filter(p=>p.id===id).length,1);
      if(returning)ex.path.clear();
    };
    const place=()=>{
      const p=now(id),c=Math.cos(p.yaw),s=Math.sin(p.yaw);
      const cross=side*(1.08*plan.scale+.93);
      pos.x=p.x-.43*c+s*cross;pos.z=p.z+.43*s+c*cross;
      body.heading=Math.atan2(-s*side,c*side);
      ex.carry(pos,terrain.heightAt(pos.x,pos.z));
    };
    const climb=()=>{
      frame(true);assert.ok(m.climbing);
      until(()=>ride.active,1.4);
      assert.equal(ride.helm,id);assert.ok(distance(pos,ride.seat)<.075);
      assert.equal(ride.mooring!.capture(),null);
      assert.equal(ride.mooring!.dock(),false);
      assert.ok(!ride.targets(pos).some(q=>q.id==='ride:moor'));
    };
    const leave=(exit:number)=>{
      assert.ok(ride.clearSide(exit));
      assert.ok(ex.dive(body,exit));
      assert.equal(ride.released,id);assert.equal(ride.helm,null);
      assert.ok(loan.permits(id));frame();assert.ok(m.airborne);
      until(()=>!m.airborne,1.6);
      assert.ok(hullInset({...now(id),scale:plan.scale},pos.x,pos.z)<0);
      assert.ok(m.wet);
    };
    // Fixture placement only, once per independent encounter.
    t+=10;place();crew.update(t-1,pos);crew.update(t,pos);frame();
    assert.notEqual(m.edgeBoat,id);assert.equal(ride.berth(id),null);
    assert.equal(ride.takeHelm(id),false);assert.equal(ride.takeHelm(-1),false);
    decide();until(()=>m.edgeBoat===id,2.2);climb();
    assert.equal(ride.takeHelm(SKIFF),false);
    const launch={...pos},jumpCount=m.diagnostics().jumps;
    for(let j=0;j<2*hz;j++)frame(j===Math.floor(hz*.65),0,1);
    assert.equal(m.diagnostics().jumps,jumpCount+1);
    assert.ok(distance(launch,pos)>1.4,'forward motion');
    const exit=ride.clearSide(side)?side:-side;
    leave(exit);
    for(let j=0;j<hz*.7;j++)frame(false,Math.sin(body.heading),-Math.cos(body.heading));
    assert.ok(ex.path.toggle());
    until(()=>m.edgeBoat===id,12,()=>{
      if(ex.path.active)return frame();
      const a=ride.anchorPoint,d=distance(a,pos);
      frame(false,(a.x-pos.x)/d,(a.z-pos.z)/d);
    });
    climb();
    for(let j=0;j<hz;j++)frame();
    leave(ride.clearSide(-exit)?-exit:exit);
    until(()=>!!crew.target(pos,t)&&distance(crew.target(pos,t)!.anchor,pos)<4.65,8,()=>{
      const a=ride.anchorPoint,d=distance(a,pos);
      frame(false,(a.x-pos.x)/d,(a.z-pos.z)/d);
    });
    decide(true);
    const here=now(id);
    for(let j=0;j<hz*2;j++)frame();
    assert.equal(ride.takeHelm(id),false);assert.equal(ride.berth(id),null);
    assert.ok(distance(now(id),here)<.09);
    assert.notEqual(m.edgeBoat,id);
    const record={id,hz,side,checks,min:+min.toFixed(3),minBoard:+minBoard.toFixed(3),speed:+maxStep.toFixed(2),cargo};
    report.push(record);console.log('CIRCUIT',JSON.stringify(record));
  }
  for(const [i,id] of FISHER_BOATS.entries())circuit(id,Number(process.env.FISH_SIDE)||(i%2?-1:1),Number(process.env.FISH_HZ)||[14,30,60][i%3]);
  assert.equal(report.length,7);
  assert.equal(JSON.stringify(BOATS),rest);
  assert.equal(ride.snapshot().fleet!.locations.length,7);
  controller.abort();
  for(const model of library.portraits.models.values())model.dispose();
});
