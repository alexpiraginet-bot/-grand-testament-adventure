import {test} from 'node:test';
import assert from 'node:assert/strict';
import {homes,terrain} from '../tools/quarter/fixture.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {Household} from '../src/household.ts';
import {doorPin,fixturePin} from '../src/cartography.ts';
import {approachDoor,doorwayHeading,homeView,homeHeading} from '../src/door-arrival.ts';
import {candidates} from '../src/interactions.ts';

const angle=(a:number)=>Math.atan2(Math.sin(a),Math.cos(a));

test('each street entrance faces its reachable handle at the end of a guided walk',()=>{
  const world=new VillagePhysics(terrain,homes,[]),life=new Household(world);
  for(const open of [false,true]){
    world.restore(open?homes.map(h=>h.id):[]);
    for(const h of homes){
      const pos=doorPin(h),aim=doorwayHeading(life,pos,pos);
      assert.notEqual(aim,null);
      const hero={pos,heading:aim!,height:world.heightAt(pos.x,pos.z)};
      const list=candidates(life.targets(pos),hero,{clearLine:(a,b)=>world.clearLine(a,b),deepWater:()=>false});
      assert.equal(list[0]?.id,'door:'+h.id);
      assert.equal(list[0].label,open?'Fechar porta':'Abrir porta');
      if(!open)assert.equal(doorwayHeading(life,fixturePin(h,h.fixtures[0]),pos),aim);
    }
  }
});

test('no alignment away from a marked entrance, on a moving leaf or on an unrelated route',()=>{
  const world=new VillagePhysics(terrain,homes,[]),life=new Household(world);
  const pos=doorPin(homes[14]);
  assert.equal(doorwayHeading(life,null,pos),null);
  assert.equal(doorwayHeading(life,{...pos,label:'Meu destino'},pos),null);
  assert.equal(doorwayHeading(life,pos,{x:pos.x+.2,z:pos.z}),null);
  assert.equal(doorwayHeading(life,doorPin(homes[0]),pos),null);
  assert.equal(world.toggle(14,pos),'swing');
  assert.equal(doorwayHeading(life,pos,pos),null);
});

test('the final turn takes the short arc at different frame rates without turning at a stall',()=>{
  for(const fps of [10,15,30,60,120]){
    const start=2.31,aim=-2.08;
    let remaining=1.4,yaw=start;
    while(remaining>0){
      const after=Math.max(0,remaining-5.2/fps);
      const next=approachDoor(yaw,start,aim,remaining,after);
      assert.ok(next>=yaw-1e-9&&next<=start+angle(aim-start)+1e-9);
      assert.equal(approachDoor(yaw,yaw,aim,remaining,remaining),yaw);
      assert.equal(approachDoor(yaw,start,null,remaining,after),start);
      remaining=after;yaw=next;
    }
    assert.ok(Math.abs(angle(yaw-aim))<1e-9);
  }
});

test('automatic framing leads a real entrance turn without snapping or spinning at the wrap',()=>{
 for(const fps of [4,10,30,60,120]){
  const dt=1/fps;
  for(const aim of [-3,1.38,2.9]){
   let yaw=aim===1.38?-.53:aim<0?3.01:-3.02,remaining=5.8;
   assert.equal(homeView(yaw,yaw+.2,null,3,dt),yaw+.2);
   assert.equal(homeView(yaw,yaw+.2,aim,6,dt),yaw+.2);
   assert.equal(homeView(yaw,yaw+.2,aim,2,0),yaw);
   for(let n=0;n<Math.ceil((5.8/5.2+.6)/Math.min(dt,.1));n++){
    remaining=Math.max(0,remaining-5.2*Math.min(dt,.1));
    const next=homeView(yaw,yaw,aim,remaining,dt);
    assert.ok(Math.abs(next-yaw)<=2.55*dt+1e-8);
    assert.ok(Math.abs(angle(next-aim))<=Math.abs(angle(yaw-aim))+1e-8);
    yaw=next;
   }
   assert.ok(Math.abs(angle(yaw-aim))<.03);
  }
 }
});

test('an interior marker turns to the first usable handle without opening it',()=>{
 const world=new VillagePhysics(terrain,homes,[]),life=new Household(world);
 const original=world.openDoors();
 const h=homes[42],mark=fixturePin(h,h.fixtures.find(f=>f.kind==='lamp')!),end=doorPin(h);
 assert.equal(homeHeading(life,mark,end,h.id),doorwayHeading(life,end,end));
 assert.equal(homeHeading(life,{...mark,label:'Outra marca'},end,null),null);
 assert.equal(homeHeading(life,mark,{x:end.x+100,z:end.z-60},42),null);
 assert.deepEqual(world.openDoors(),original);
});
