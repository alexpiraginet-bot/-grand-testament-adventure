import {test} from 'node:test';
import assert from 'node:assert/strict';
import {PerspectiveCamera,Vector3} from 'three/webgpu';
import {terrain} from '../tools/quarter/fixture.ts';
import {Traversal} from '../src/traversal.ts';
import {FreeDive} from '../src/free-dive.ts';
import {AnchorVisit} from '../src/anchor-visit.ts';
import {anchorTie} from '../src/anchor-buoy.ts';
import {anchorLens,sternLens} from '../src/anchor-view.ts';
import {BOATS,boatPose} from '../src/harbor-fleet.ts';
import {lakeSampler} from '../src/lake-surface.ts';
const floor=(x:number,z:number)=>terrain.heightAt(x,z);
const knot=anchorTie(floor);
const point={x:-5,z:403,y:floor(-5,403)+.15};
const wave=lakeSampler(terrain,true);
const body=()=>({pos:{x:-3.65,z:400.5},heading:Math.PI});
const blank={x:0,z:0,jump:false,run:false};

for(const hz of [4,14,24,30,60,120])test('ordinary steering reaches the knot from every side at '+hz+' Hz',()=>{
 const dt=1/hz;
 for(let i=0;i<16;i++){
  const angle=i*Math.PI/8;
  const v=new AnchorVisit(knot),b=body();
  b.pos={x:point.x+3.64*Math.cos(angle),z:point.z+3.64*Math.sin(angle)};
  b.heading=angle;
  const m=new Traversal(),d=new FreeDive(floor,()=>true);
  m.dive=d;
  let time=i*9;
  const world={wave:(x:number,z:number)=>wave(x,z,time),support:floor,ceiling:()=>Infinity,
    ledge:()=>null,move:(p:{x:number;z:number},x:number,z:number)=>({x:p.x+x,z:p.z+z})};
  m.reset(b.pos,floor(b.pos.x,b.pos.z));
  assert.ok(d.start(b.pos));
  for(let j=0;j<Math.ceil(2.1*hz);j++)m.update(dt,b,blank,world);
  const start=time;
  assert.equal(v.begin('tie'),true);
  let touches=0;
  for(let j=0;j<Math.ceil(8*hz)&&v.active;j++){
   time+=dt;const previous={...b.pos};
   v.swim(b,dt,(h,drive)=>m.update(h,b,drive,world));
   assert.ok(Math.hypot(previous.x-b.pos.x,previous.z-b.pos.z)<dt*1.8+.0001);
   assert.equal(d.rising,false);
   const contact=v.advance(dt,b);
   if(contact){
    touches++;
    assert.ok(v.ready(b));assert.equal(contact,'tie');
    assert.ok(m.y>=-2.96&&m.y<=-2.67,'actual root '+m.y);
    assert.ok(m.y-floor(b.pos.x,b.pos.z)>.94);
    assert.equal(v.pose?.weight,1);assert.ok(time-start<5.8);
   }
  }
  assert.equal(touches,1,'missed contact from angle '+angle+' at '+hz+' Hz, '+JSON.stringify(v.report()));
  assert.equal(v.pose,undefined);assert.equal(v.active,false);
 }
});

test('blocked approach times out without inventing a touch or teleporting the body',()=>{
 const b=body(),v=new AnchorVisit(knot);
 v.begin('tie');
 for(let i=0;i<60;i++){
  v.swim(b,.1,()=>{});
  assert.equal(v.advance(.1,b),null);assert.equal(v.reach,0);
 }
 assert.deepEqual(b,body());assert.equal(v.active,false);
});

test('pause freezes inspection, cancel before acknowledgement leaves no discovery',()=>{
 const b=body(),v=new AnchorVisit(knot);
 assert.ok(v.begin('look'));assert.equal(v.begin('tie'),false);
 v.advance(.21,b);const hold=v.report();
 for(let i=0;i<50;i++)assert.equal(v.advance(0,b),null);
 assert.deepEqual(v.report(),hold);
 v.cancel();for(let i=0;i<30;i++)assert.equal(v.advance(.1,b),null);
 assert.equal(v.active,false);
});

test('inspection does not change lens settings and keeps the colored knot clear of the lower HUD',()=>{
 for(const [aspect,fov] of [[390/690,62],[320/700,62],[800/450,52],[16/9,62],[4/3,52]]){
  const b=body(),v=new AnchorVisit(knot),look=anchorLens(point);
  const cam=new PerspectiveCamera(fov,aspect,.05,400);
  v.begin('look');for(let i=0;i<5;i++)v.advance(.16,b);
  assert.equal(v.blend,1);
  assert.ok(look(cam,v,false));cam.updateMatrixWorld();
  const ndc=new Vector3().copy(knot).project(cam);
  assert.ok(Math.abs(ndc.x)<.85&&ndc.y>-.4&&ndc.y<.63,JSON.stringify({aspect,fov,ndc}));
  assert.equal(cam.fov,fov);assert.equal(cam.aspect,aspect);
  assert.ok(cam.position.y<-.3&&cam.position.y>floor(cam.position.x,cam.position.z)+.34);
 }
});

test('boat detail follows the moving aft post, never interpolates through the hull and gives back control on input',()=>{
 const look=sternLens();
 for(const aspect of [390/690,800/450]){
  const cam=new PerspectiveCamera(aspect<1?62:52,aspect,.05,300);
  const h=BOATS[8];
  for(let t0=0;t0<130;t0+=4){
   look.begin(t0);
   const initial=cam.position.clone();
   for(const age of [.7,1.4,1.7,2.5,3.6]){
    const t=t0+age,pose=boatPose(h,t,8,wave);
    const visible=look.draw(cam,t,()=>pose,h.scale,true);
    if(age<1){
     assert.equal(visible,false);
     assert.deepEqual(cam.position,initial);continue;
    }
    assert.equal(visible,true);
    assert.ok(cam.position.y>.34);
    assert.ok(Math.hypot(cam.position.x-pose.x,cam.position.z-pose.z)>5);
   }
   const last=cam.position.clone();
   assert.equal(look.draw(cam,t0+3.61,()=>boatPose(h,t0,8,wave),h.scale,false),false);
   assert.equal(look.draw(cam,t0+3.62,()=>boatPose(h,t0,8,wave),h.scale,true),false);
   assert.equal(look.visible,false);
   assert.deepEqual(cam.position,last);
  }
 }
});
test('anchoring keeps the working hand on screen for a range of portrait and landscape viewports',()=>{
 const b=body(),v=new AnchorVisit(knot);
 Object.assign(b.pos,v.place);
 v.begin('tie');v.swim(b,.14,()=>{});
 for(let i=0;i<6;i++)v.advance(.2,b);
 assert.equal(v.reach,1);
 for(const [aspect,fov] of [[390/690,62],[320/700,62],[800/450,52],[16/9,62],[4/3,52]]){
  const look=anchorLens(point),cam=new PerspectiveCamera(fov,aspect,.05,400);
  assert.equal(look(cam,v,false),false);
  cam.updateMatrixWorld();
  const ndc=knot.clone().project(cam);
  assert.ok(Math.abs(ndc.x)<.75&&ndc.y>-.8&&ndc.y<.6,JSON.stringify({aspect,fov,ndc}));
 }
});
