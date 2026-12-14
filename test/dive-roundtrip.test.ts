import assert from 'node:assert/strict';
import {test} from 'node:test';
import {Scene} from 'three/webgpu';
import {maps,terrain} from '../tools/quarter/fixture.ts';
import {setupHarbor} from '../src/harbor.ts';
import {FISHING_SPOT} from '../src/harbor-pier.ts';
import {lakeSampler} from '../src/lake-surface.ts';
import {aboveStreet} from '../src/roof-visit.ts';
import {MOTION} from '../src/traversal.ts';
import {exploration} from '../src/traversal-scene.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {DIVE_PIN} from '../src/worldmap-dive.ts';

// Exercise the real planks, rails, moving hulls, waves and lake bed without a renderer.
const harbor=setupHarbor(new Scene(),terrain,maps,true);
const {ride}=harbor;
const deck=(x:number,z:number)=>ride.deckHeight(x,z)??harbor.deckHeight(x,z);

for(const hz of [4,12,24,30,60,120])for(const reason of ['manual','shallow','time'] as const){
  test('Capernaum pier → free dive → swim back · '+reason+' · '+hz+' Hz',()=>{
    const physics=new VillagePhysics(terrain,[],[]),wave=lakeSampler(terrain,hz<=24);
    const ex=exploration({physics,harbor,deck,wave,crowd:()=>null,boat:()=>undefined,other:()=>false,say:()=>{}});
    const {motion:m,path,submersion:dive,shore}=ex;
    // Start from the Lake card. Only drive, jump and the normal water actions from here.
    const pos={x:FISHING_SPOT.x,z:FISHING_SPOT.z-4.15},player={pos,heading:Math.PI};
    const dt=1/hz,breath=28;
    let time=0;
    ex.carry(pos,deck(pos.x,pos.z)!);
    function step(z=0,jump=false){
      const {x:beforeX,z:beforeZ}=pos;
      ex.prepare(player,time+=dt,Math.PI,dt,true);
      ex.manual(player,dt,{x:0,z,jump,run:true});
      ride.update(time,pos,1);
      assert.ok(Math.hypot(pos.x-beforeX,pos.z-beforeZ)<=dt*MOTION.runSpeed+1e-6,'continuous movement');
      assert.equal(ride.active,false);
      assert.equal(aboveStreet(physics,pos,m.y),false,'roof actions over water');
      if(m.swimming){
        const y=wave(pos.x,pos.z,time)-MOTION.waterline-dive.offset;
        assert.ok(Math.abs(m.y-Math.max(m.ground,y))<.03,'wave, dive offset and stroke bob');
      }
      if(dive.active){
        assert.equal(m.mode,'dive');
        assert.equal(m.button,'swim');
        assert.ok(m.wet&&!m.airborne&&!path.active);
        for(let i=0;i<8;i++){
          const x=pos.x+1.44*Math.cos(i*Math.PI/4),z=pos.z+1.44*Math.sin(i*Math.PI/4);
          assert.ok(m.y-physics.ground(x,z)>.94,'body clear of bottom');
          assert.ok(shore.canSurface(x,z),'unobstructed column');
        }
      }
    }
    function until(seconds:number,done:()=>boolean,z=0){
      const end=time+seconds;
      while(time<end&&!done())step(z);
      assert.ok(done(),JSON.stringify({time,pos,mode:m.mode,dive:dive.diagnostics(),back:path.diagnostics()}));
    }
    const wait=(frames:number)=>{for(let i=0;i<frames;i++)step();};
    until(2,()=>pos.z>FISHING_SPOT.z-1.6,1);
    step(1,true);
    assert.ok(m.airborne);
    until(2,()=>m.swimming,1);
    assert.equal(dive.start(pos),false,'water is too shallow at the pier');
    until(19,()=>pos.z>=DIVE_PIN.z-.7,1);
    wait(hz);
    assert.ok(Math.hypot(pos.x-DIVE_PIN.x,pos.z-DIVE_PIN.z)<.8);
    assert.ok(m.mode==='swim'&&m.depth>3.7&&path.available);
    assert.equal(shore.closest(pos,true),null);
    assert.ok(dive.start(pos));
    const startZ=pos.z;
    assert.equal(dive.remaining,breath);
    wait(3*hz);
    assert.ok(dive.offset>1.15&&dive.blend===1&&m.y< -2.35);
    if(reason==='time'){
      wait((breath-3)*hz-1);
      assert.ok(!dive.rising&&Math.abs(dive.remaining-dt)<1e-6);
      step();
      assert.equal(pos.z,startZ,'no horizontal input during breath hold');
    }else{
      // Turn towards the shallows or carry on into deep water before pushing off.
      const direction=reason==='shallow'?-1:1;
      for(let i=0;i<hz;i++)step(direction);
      const start=pos.z;
      step(direction,true);
      assert.ok(m.kick&&!m.splash);
      for(let i=1;i<hz;i++)step(direction);
      assert.ok((pos.z-start)*direction>MOTION.swimFast+.3,'underwater thrust');
      if(reason==='manual')assert.ok(dive.rise());
      else {
        until(9,()=>dive.rising,direction);
        assert.ok(m.depth<3.1&&m.depth>2.7,'rise before bottom contact');
      }
    }
    assert.ok(dive.rising&&dive.active);
    assert.equal(dive.diagnostics().reason,reason);
    until(4,()=>!dive.active);
    assert.ok(m.mode==='swim'&&!dive.offset&&path.available);
    if(reason==='shallow')assert.equal(dive.ready(pos),false);
    assert.equal(path.label,'Voltar ao cais');
    assert.ok(path.toggle());
    until(25,()=>!path.active);
    wait(hz);
    assert.ok(m.mode==='swim'&&m.button==='climb'&&m.edgeBoat===null);
    assert.equal(m.diagnostics().climbs,0,'return stops at the edge');
    step(0,true);
    assert.ok(m.climbing);
    until(2,()=>m.standing);
    assert.ok(!m.wet&&!path.available&&m.y>0);
    assert.equal(m.y,harbor.deckHeight(pos.x,pos.z));
    const {entries,jumps,kicks,climbs,falls}=m.diagnostics();
    assert.deepEqual({entries,jumps,kicks,climbs,falls},{entries:1,jumps:1,kicks:reason==='time'?0:1,climbs:1,falls:0});
  });
}
