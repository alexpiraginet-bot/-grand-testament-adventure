import {test} from 'node:test';
import assert from 'node:assert/strict';
import {Terrain,type WorldMeta} from '../src/terrain.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {headingTo} from '../src/interactions.ts';
import {BOARD,shelf,worktop} from '../src/handwork-layout.ts';
import {TYPES,Workshop,type Walker} from '../src/handwork-physics.ts';
import type {Obstacle} from '../src/world-layout.ts';

const tables=[worktop(0,0,0,1.017,0),worktop(1,4,0,1.017,-.37)];
function shop(extra:Obstacle[]=[]){
  const terrain=new Terrain({n:33,size:320,step:10} as WorldMeta,new Int16Array(33*33).fill(100));
  return new Workshop(new VillagePhysics(terrain,[],extra),tables);
}
function take(w:Workshop,id:number):Walker{
  const item=w.items[id],pos=tables[item.table].approach,p={pos,heading:headingTo(pos,item)};
  assert.equal(w.use('work:take-'+id,p).ok,true);
  assert.equal(w.held,item);
  return p;
}
function loose(w:Workshop,id:number,speed=3.2){
  take(w,id);
  const p={pos:{x:0,z:4},heading:Math.PI,speed};
  assert.equal(w.use('work:loose',p).ok,true);
  return p;
}
const delta=(...changes:unknown[])=>JSON.stringify({version:1,count:4,changes});

test('one object per hand and slot, accessible from the indicated side, on either table',()=>{
  const w=shop();
  assert.equal(w.items.length,4);
  assert.equal(w.blocked(0,0),true);
  assert.equal(w.blocked(0,1.13),false);
  assert.ok(w.ray({x:0,z:1,y:1.2},{x:0,z:-1,y:1.2})<1);
  assert.equal(w.ray({x:0,z:1,y:2},{x:0,z:-1,y:2}),1);
  assert.equal(w.use('work:take-0',{pos:{x:0,z:3.4},heading:0}).ok,false);
  assert.equal(w.use('work:take-0',{pos:tables[0].approach,heading:Math.PI}).ok,false);
  const p=take(w,0);
  assert.equal(w.use('work:take-1',p).ok,false);
  const t=tables[1],other={pos:t.approach,heading:headingTo(t.approach,t)};
  assert.equal(w.use('work:table-1',other).ok,true);
  assert.equal(w.held,null);
  const v=w.items[0],s=shelf(t,1);
  assert.deepEqual([v.x,v.y,v.z,v.slot,v.table],[s.x,t.y+BOARD.height,s.z,1,1]);
  take(w,1);
  assert.equal(w.use('work:table-1',other).ok,false);
  assert.equal(w.held,w.items[1]);
  assert.equal(w.use('work:table-0',{pos:p.pos,heading:0}).ok,true);
  assert.equal(w.held,null);
  assert.equal(shop().restore(w.encode(),false),true);
});

test('solid walls, dry ground, clearance and tree roots limit pickup and release',()=>{
  const wall={x:0,z:.82,hx:2,hz:.07,rot:0,bottom:0,top:4};
  const blocked=shop([wall]);
  assert.equal(blocked.use('work:take-0',{pos:tables[0].approach,heading:0}).ok,false);
  const w=shop(),p=take(w,0);
  p.heading=0;
  assert.equal(w.landing(p),null);
  w.setBlocker(()=>true);
  p.heading=Math.PI;
  assert.equal(w.use('work:down',p).ok,false);
  assert.equal(w.held?.id,0);
  assert.equal(w.use('work:space',p).ok,false);
  w.setBlocker(()=>false);
  w.physics.terrain.h.fill(-2);
  assert.equal(w.use('work:loose',p).ok,false);
  w.physics.terrain.h.fill(1);
  assert.equal(w.use('work:down',p).ok,true);
  assert.equal(w.items[0].y,1);
  assert.equal(w.items[0].mode,'rest');
  assert.equal(w.use('work:take-0',p).ok,true);
});

test('at 100 Hz all four objects fall, bounce, dissipate energy and stay above the support',()=>{
  const endAt:number[]=[];
  for(const i of [0,1,2,3]){
    const w=shop(),p=loose(w,i),v=w.items[i];
    assert.equal(w.active,1);
    const start=v.y;w.step(.1,p.pos);
    assert.ok(start-v.y>.05&&v.vy<-.95);
    let bounce=false,rock=false;
    for(let f=0;f<600;f++){
      w.step(.01,p.pos);
      assert.ok(v.y>=1-1e-8);
      if(v.vy>0)bounce=true;
      if(Math.abs(v.leanX)>.001)rock=true;
    }
    assert.ok(bounce);
    assert.equal(rock,v.kind!=='yarn');
    assert.equal(w.active,0);
    assert.equal(v.mode,'rest');
    assert.equal(v.y,1);
    assert.equal(Math.abs(v.roll)>.01,v.kind==='yarn');
    assert.equal(shop().restore(w.encode(),false),true);
    endAt.push(v.z);
  }
  assert.ok(endAt[3]>endAt[0]+.25);
});

test('variable frame rates preserve the fixed-step trajectory and a thin wall stops a rolling ball',()=>{
  const wall={x:0,z:5.09,hx:2.6,hz:.018,rot:0};
  const a=shop([wall]),b=shop([wall]),p=loose(a,3,10);
  loose(b,3,10);
  for(let i=0;i<500;++i){
    a.step(.01,p.pos);
    assert.ok(a.items[3].z<=wall.z-wall.hz-TYPES.yarn.radius+1e-6);
  }
  for(let i=0;i<50;++i)b.step(.1,p.pos);
  assert.deepEqual(a.items[3],b.items[3]);
  assert.equal(a.active,0);
});

test('a body crossing another projects to a safe contact and never creates an invalid save',()=>{
  const w=shop();
  assert.ok(w.restore(delta([3,'g',0,5.21,0,0,0]),false));
  const p=loose(w,0,4.8);
  for(let f=0;f<350;++f){
    w.step(.01,p.pos);
    const a=w.items[0],b=w.items[3];
    assert.ok(Math.hypot(a.x-b.x,a.z-b.z)>=TYPES.jar.radius+TYPES.yarn.radius-.002);
    if(f%20===0)assert.ok(shop().restore(w.encode(),false));
  }
  assert.ok(w.items[3].z>5.21);
  assert.equal(w.active,0);
});

test('walking pushes a resting piece without turning it into a road block',()=>{
  const w=shop();
  assert.ok(w.restore(delta([3,'g',0,5,0,0,0]),false));
  const v=w.items[3];
  for(let i=0;i<20;i++)w.step(.02,{x:0,z:4+i*.05});
  assert.ok(v.z>5.1&&v.vz>0);
  for(let i=0;i<300;i++)w.step(.02,{x:0,z:4.95});
  assert.equal(v.mode,'rest');
  assert.equal(w.blocked(v.x,v.z),false);
});

test('restore is atomic and rejects broken, duplicate, overlapping, out-of-bounds and double-carry states',()=>{
  const w=shop();
  take(w,0);
  const before=w.encode();
  for(const raw of [
    '{','[]','null',' '.repeat(32001),delta([0,'h'],[0,'h']),delta([1,'h'],[2,'h']),delta([99,'h']),
    delta([0,'g',0,0,0,0,0]),delta([0,'g',10000,0,0,0,0]),delta([1,'g',0,5,7,0,0]),delta([2,'t',0,0]),
    delta([2,'t',1,4]),delta([1,'g',0,4,0,0,0],[2,'g',.15,4,0,0,0]),delta([0,'g',null,3,0,0,0]),
  ]){
    assert.equal(w.restore(raw,false),false);
    assert.equal(w.encode(),before);
  }
  assert.equal(w.restore(before,true),false);
  assert.equal(w.restore(before,false),true);
  assert.equal(w.held?.id,0);
  assert.equal(w.restore(delta([0,'g',0,4,0,0,0]),true),true);
  assert.equal(w.held,null);
});

test('the incline affects the rolling sphere while a wide foot follows the grade',()=>{
  const w=shop(),t=w.physics.terrain;
  take(w,3);
  // A local 18% cross slope toward +x. The drop travels along z.
  for(let j=0;j<t.n;j++)for(let i=0;i<t.n;i++)t.h[j*t.n+i]=1-.18*(i-16)*t.step;
  const p={pos:{x:0,z:4},heading:Math.PI,speed:0};
  assert.ok(w.use('work:loose',p).ok);
  for(let i=0;i<100;i++)w.step(.01,p.pos);
  assert.ok(w.items[3].x>.02);
  assert.equal(w.items[3].normalZ,0);
  take(w,0);
  assert.ok(w.use('work:down',{...p,pos:{x:0,z:7}}).ok);
  assert.ok(Math.abs(w.items[0].normalZ-Math.atan(-.18))<.0001);
});
