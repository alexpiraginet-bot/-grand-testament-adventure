import {test} from 'node:test';
import assert from 'node:assert/strict';
import {BuoyContact} from '../src/buoy-contact.ts';

const pin={x:-4.68136647,z:402.95316371},x=pin.x-.39,z=pin.z+.28,clear=()=>true;
for(const speed of [1.62,2.48,4.15])test('the buoy gives way once at '+speed+' m/s and returns inside the tether radius',()=>{
 for(const hz of [4,15,30,120])for(let i=0;i<16;i++){
  const angle=Math.PI*i/8,b=new BuoyContact();
  let max=0,sep=10;
  for(let j=-hz;j<=hz*4;j++){
   const swimmer=Object.freeze({x:x+speed*j/hz*Math.sin(angle),z:z+speed*j/hz*Math.cos(angle)});
   b.step(pin,x,z,1/hz,{swimmer,clear});
   max=Math.max(max,b.report().offset);
   sep=Math.min(sep,Math.hypot(x+b.x-swimmer.x,z+b.z-swimmer.z));
   assert.ok(Math.hypot(x+b.x-pin.x,z+b.z-pin.z)<=1.04001);
   assert.ok(Math.hypot(b.vx,b.vz)<=3.6001);
  }
  assert.ok(sep>.51);
  assert.ok(max>.58&&max<.86);
  assert.equal(b.report().pushes,1);
  assert.ok(b.report().offset<.001);
  assert.ok(b.sink<.001);
 }
});

test('a passing keel pushes the spool down and the photo clock holds this displacement',()=>{
 const b=new BuoyContact();
 for(let i=0;i<10;i++)b.step(pin,x,z,.035,{swimmer:null,clear:()=>false});
 assert.ok(b.sink>.83);
 const held=b.report();
 for(const dt of [0,-.25,NaN,Infinity])b.step(pin,x,z,dt,{swimmer:null,clear});
 assert.deepEqual(b.report(),held);
 for(let i=0;i<18;i++)b.step(pin,x,z,.095,{swimmer:null,clear});
 assert.ok(b.sink<.001);
});

test('a swimmer emerging on top of the marker never creates a non-finite normal',()=>{
 const b=new BuoyContact();
 for(let i=0;i<90;i++)b.step(pin,x,z,1/60,{swimmer:{x,z},clear});
 assert.ok(b.report().offset>.5&&Number.isFinite(b.z+b.sink));
 b.reset();
 assert.deepEqual(b.report(),{pushes:0,touching:false,offset:0,sink:0});
});
