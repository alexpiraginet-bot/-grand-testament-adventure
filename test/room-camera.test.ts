import {test} from 'node:test';
import assert from 'node:assert/strict';
import {Vector3} from 'three/webgpu';
import {homes,terrain} from '../tools/quarter/fixture.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {roomCamera} from '../src/room-camera.ts';

// Recorded at the bend just inside Casa 103, from the entrance to the lamp.
const path=[
 [-66.04757,-46.68882,-.14146],[-66.10596,-47.20553,-.12227],
 [-66.48779,-47.50579,-.64084],[-66.94318,-47.75681,-.92340],
 [-67.38110,-48.03015,-.98267],[-67.73375,-48.41230,-.82527],
];
const world=new VillagePhysics(terrain,homes,[]);world.restore([102]);
function boom([x,z,yaw]:number[]){
 const head=new Vector3(x,world.heightAt(x,z)+1.55,z),angle=.2;
 const wish=new Vector3(-Math.sin(yaw)*Math.cos(angle),Math.sin(angle),Math.cos(yaw)*Math.cos(angle)).multiplyScalar(2.48).add(head);
 const hit=world.ray(head,wish,.16);
 const eye=head.clone().lerp(wish,hit<1?Math.max(.095,hit*2.48-.055)/2.48:1);
 return {head,wish,eye};
}
test('the open leaf in Casa 103 no longer hides the actor while passing the lamp',()=>{
 const chamber=roomCamera(world);let close=0;
 for(const row of path){
  const {head,wish,eye}=boom(row);
  if(eye.distanceTo(head)<=.78)close++;
  const actor=head.clone(),request=wish.clone();
  chamber.update(head,wish,eye,.221,true);
  assert.ok(eye.distanceTo(head)>.81);
  assert.equal(world.ray(head,eye,.16),1);
  assert.equal(world.cameraSolid(eye.x,eye.y,eye.z,.14),false);
  assert.deepEqual(head,actor);assert.deepEqual(wish,request);
 }
 assert.equal(close,1);
});
test('disabled, unobstructed and deliberately zoomed views need no secondary rays',()=>{
 const chamber=roomCamera({ray(){throw Error('Unexpected ray')}});
 for(const [i,enabled] of [[0,true],[2,false]] as const){
  const {head,wish,eye}=boom(path[i]),original=eye.clone();
  assert.equal(chamber.update(head,wish,eye,.05,enabled),false);
  assert.deepEqual(eye,original);
 }
 const {head,wish,eye}=boom(path[2]);
 assert.equal(chamber.update(head,wish.lerp(head,.7),eye,1/30,true),false);
});
test('an enclosed recess never forces an impossible view or an unbounded search',()=>{
 let calls=0;
 const chamber=roomCamera({ray(){calls++;return .046}});
 const {head,wish,eye}=boom(path[2]),original=eye.clone();
 assert.equal(chamber.update(head,wish,eye,.066,true),false);
 assert.ok(calls>0&&calls<=10);
 assert.deepEqual(eye,original);
});
