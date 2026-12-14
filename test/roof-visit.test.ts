import assert from 'node:assert/strict';
import {test} from 'node:test';
import {homes,terrain} from '../tools/quarter/fixture.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {roofLadders,registerRoofAccess} from '../src/roof-access.ts';
import {RoofAscent,roofDuration,sampleRoofAscent} from '../src/roof-ascent.ts';
import {aboveStreet,followLadder,reverseAction,roofHome,RungSound,stairAction} from '../src/roof-visit.ts';
import {footing} from '../src/town-audio.ts';

const world=new VillagePhysics(terrain,homes,[]);
const stairs=roofLadders(homes,world);
registerRoofAccess(world,stairs);

test('a terrace and the room below have separate targets and footsteps',()=>{
  const a=new RoofAscent(stairs,world);
  assert.equal(stairs.length,15);
  for(const l of stairs){
    assert.equal(aboveStreet(world,l.start,l.start.y),false);
    assert.equal(aboveStreet(world,l.end,l.end.y),true);
    assert.equal(roofHome(stairs,world,l.end,l.end.y)?.home,l.home);
    const floor=world.heightAt(l.end.x,l.end.z);
    assert.equal(roofHome(stairs,world,l.end,floor),undefined);
    assert.equal(aboveStreet(world,l.end,floor+.91),false);
    assert.equal(a.near({...l.end,y:floor}),null);
    const up=stairAction(a.near(l.start)!),down=stairAction(a.near(l.end)!);
    assert.equal(up.id,'roof:up:'+l.id);assert.equal(down.id,'roof:down:'+l.id);
    assert.equal(down.height,l.end.y);
    assert.equal(footing({x:l.end.x,z:l.end.z,inside:null,height:l.end.y,deck:false,
      traversal:{terrace:true,wet:false,airborne:false,swim:0,stroke:0,land:0,splash:0,leap:false,bump:0,depth:0}}),'stone');
  }
});

test('the reversal offered before the frame cannot apply again after changing direction',()=>{
  const l=stairs[0],p=sampleRoofAscent(l,3.5);
  const a=reverseAction(p,p.y,true,false),b=reverseAction(p,p.y,false,false);
  assert.notEqual(a.id,b.id);assert.notEqual(a.label,b.label);
  assert.equal(reverseAction(l.start,l.start.y,true,true).label,'Interromper');
});

test('a wooden footfall is emitted only on a new supporting rung, not on pause or repeated frames',()=>{
  const sounds=new RungSound();
  for(const l of stairs)for(const hz of [4,14,30,60])for(const up of [true,false]){
    const end=roofDuration(l);let count=0;
    for(let i=0;i<=Math.ceil(end*hz);i++){
      const p=sampleRoofAscent(l,up?i/hz:end-i/hz);
      const side=sounds.update(p);
      assert.equal(sounds.update(p),0);
      if(side)count++;
    }
    assert.equal(sounds.update(null),0);
    assert.equal(count,l.count,JSON.stringify({id:l.id,hz,up,count}));
  }
});

test('the orbit leaves manual look alone and recenters to the exterior along the short arc',()=>{
  const p=sampleRoofAscent(stairs[0],3);
  const eye={yaw:p.heading+2*Math.PI-.4,pitch:.4,idle:0};
  const begin={...eye};
  followLadder(eye,p,.2);assert.deepEqual(eye,begin);
  eye.idle=2;
  followLadder(eye,p,0);assert.equal(eye.yaw,begin.yaw);
  for(let i=0;i<55;i++){
    const yaw=eye.yaw;followLadder(eye,p,1/15);
    assert.ok(eye.yaw>yaw&&eye.yaw-yaw<=.14401);
  }
  assert.ok(Math.abs(eye.yaw-p.heading-2*Math.PI)<.0001);
  assert.ok(eye.pitch>.10&&eye.pitch<.13);
});

test('open water cannot select the rooftop layer or hide the swim-back action',()=>{
  for(const height of [-12,-4,-3.1,-1.2,-.3]){
    const depth={heightAt:()=>height},p={x:-3.65,z:400.5};
    for(const y of [-5.4,-1.24,0,.62,2.15,5])assert.equal(aboveStreet(depth,p,y),false);
  }
  assert.ok(aboveStreet({heightAt:()=>4},{x:1,z:2},6.8));
});
