import assert from 'node:assert/strict';
import {test} from 'node:test';
import {diveFrame,fitUnderwater,immersionAt} from '../src/dive-camera.ts';
import {FreeDive} from '../src/free-dive.ts';
import {WaterActionBuffer} from '../src/context-action.ts';

test('air mode preserves the original camera, including photo distance',()=>{
 for(const portrait of [false,true])for(const photo of [true,false]){
  for(const angle of [-.32,.05,.44,.97]){
   const v=diveFrame(0,6.7,11.75,angle,portrait,photo);
   assert.deepEqual(v,{y:6.7,dist:11.75,angle,side:0,aim:0,blend:0});
   const a={x:13,y:3,z:-7},b={...a};
   fitUnderwater(a,b,0,()=>assert.fail('no lake probes in air'));
   assert.deepEqual(a,b);
  }
 }
 assert.equal(immersionAt(.40),0);
 assert.equal(immersionAt(.01),1);
});

test('a full descent with automatic return passes through the lens only twice at every display rate',()=>{
 for(const hz of [4,14,30,60,120])for(const depth of [3.1,4.1,6,11]){
  const floor=()=>-depth,dive=new FreeDive(floor,()=>true);
  const player={x:-3.65,z:400.5};
  assert.ok(dive.start(player));
  let water=false,changes=0,oldY=NaN,largest=0,complete=false;
  for(let i=0;i<hz*36;i++){
   dive.update(player,1/hz);
   const v=diveFrame(dive.offset,.54,4.264,.275,true);
   const head={...player,y:v.y},eye={x:player.x-v.side,y:v.y+Math.sin(v.angle)*v.dist,z:player.z-Math.cos(v.angle)*v.dist};
   fitUnderwater(eye,head,v.blend,floor);
   if(eye.y<=0!==water){water=!water;changes++;}
   if(water)assert.equal(immersionAt(eye.y),1);
   if(i)largest=Math.max(largest,Math.abs(eye.y-oldY)*hz);
   oldY=eye.y;
   assert.ok(eye.y-floor()>=.55);
   if(!dive.active){complete=true;break;}
  }
  assert.equal(changes,2);assert.ok(!water&&complete);assert.ok(largest<18);
 }
});

test('underwater photography keeps manual distance, low and high angles and bed clearance',()=>{
 for(const portrait of [false,true]){
  const close=diveFrame(1.5,.54,.82,-.25,portrait,true);
  const far=diveFrame(1.5,.54,14*.82,1.1,portrait,true);
  assert.ok(far.dist>10*close.dist&&close.angle<0&&far.angle>0);
  assert.ok(close.aim>0&&far.aim<0);
  const a={x:0,y:-2,z:0},b={x:0,y:-2,z:6};
  fitUnderwater(b,a,1,(_x,z)=>z>3&&z<4?-1.8:-4);
  assert.ok(b.z>2.5&&b.z<=3);
  const low={x:0,y:-5,z:2};
  fitUnderwater(low,a,1,()=>-4);
  assert.ok(low.y>=-3.45);
 }
});

test('a drifting offer cannot turn the same touch into a dive',()=>{
 const buffer=new WaterActionBuffer();
 const next={to:'target',id:'shore:dive',label:'Mergulhar'} as const;
 buffer.painted({to:'target',id:'basket:take',label:'Pegar cesto'},4);
 assert.equal(buffer.filter(next,4.36,null).to,'none');
 assert.equal(buffer.filter(next,5.16,null).to,'target');
 buffer.painted({to:'target',id:'loan:ask-8',label:'Pedir o leme'},6);
 assert.equal(buffer.filter(next,6.35,null).to,'none');
 assert.equal(buffer.filter(next,6.35,'shore:dive').to,'target');
});

test('a tall window keeps sideways reach and restores boom length along the bed',()=>{
 for(const [aspect,fov] of [[390/690,62],[390/844,62],[414/896,52],[320/568,52]]){
  for(const angle of [-.35,-.19,.09,.28,.65,1.1]){
   const v=diveFrame(1.48,.54,3.28,angle,true,false,aspect,fov);
   const head={x:0,y:v.y,z:0};
   const eye={x:v.side,y:v.y+Math.sin(v.angle)*v.dist,z:-Math.cos(v.angle)*v.dist};
   const floor=()=>-3.53;
   fitUnderwater(eye,head,v.blend,floor,v.dist);
   const d=Math.hypot(eye.x,eye.y-v.y,eye.z);
   assert.ok(d>=v.dist-.001&&d<=v.dist+.25);
   assert.ok(eye.y<=-.399&&eye.y>=floor()+.559);
   assert.ok(Math.tan(Math.PI*fov/360)*aspect*d>1.075);
  }
 }
});
test('a restored portrait boom still obeys shallows and never bypasses the bank',()=>{
 const head={x:0,y:-1.2,z:0};
 const eye={x:0,y:-3,z:1.85};
 const bank=(_x:number,z:number)=>z>=2.9?-.52:-2.5;
 fitUnderwater(eye,head,1,bank,4.35);
 assert.ok(eye.z<2.9&&eye.z>1.85);
 assert.ok(eye.y<-.4&&eye.y>bank(0,eye.z)+.47);
});
