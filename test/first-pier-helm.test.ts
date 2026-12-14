import {test} from 'node:test';
import assert from 'node:assert/strict';
import {Group} from 'three/webgpu';
import {terrain,maps} from '../tools/quarter/fixture.ts';
import {lakeSampler} from '../src/lake-surface.ts';
import {harborMaterials} from '../src/harbor-mesh.ts';
import {fastness,harborLayout,PIER_SITES} from '../src/harbor-pier.ts';
import {harborRide} from '../src/harbor-ride.ts';
import {PIER_BOATS,type PierBoat} from '../src/first-pier-channel.ts';
import {firstPierSpot,pierNames} from '../src/first-pier-access.ts';
import {candidates,receiver} from '../src/interactions.ts';
import {WaterActionBuffer} from '../src/context-action.ts';

function scene(id:PierBoat,dt=1/30){
  const pier=PIER_SITES[0],spot=firstPierSpot(id);
  const actor={pos:{x:pier.x,z:spot.z},heading:Math.PI},cam={yaw:Math.PI,pitch:.21,idle:2};
  const group=new Group(),mats=harborMaterials(maps,false);
  const ride=harborRide(group,mats,false,lakeSampler(terrain,false),terrain,harborLayout(terrain).solids);
  const m=ride.mooring!;
  let t=7;
  const use=(key:string,carrying=false,leading=false)=>ride.use('ride:'+key,actor,cam,carrying,leading);
  const choose=()=>ride.targets(actor.pos).map(o=>o.id);
  function tick(y=0,seconds=dt){
    ride.prepareFleet(t+=seconds,seconds);
    if(ride.active)ride.tick(actor,cam,{move:{x:0,y},run:false},true,seconds,t);
    ride.update(t,actor.pos,1);
  }
  function until(done:()=>boolean,y=0,limit=30){
    const time=t+limit;
    while(!done()&&t<time)tick(y);
    assert.ok(done(),JSON.stringify([id,ride.snapshot().phase,ride.snapshot().walk,m.channel?.stage]));
  }
  tick();
  return {actor,ride,m,spot,use,choose,tick,until};
}

for(const id of PIER_BOATS)test('guided and manual helm alternate without changing the course of '+pierNames[id],()=>{
  const {ride,m,spot,actor,use,choose,tick,until}=scene(id,1/[14,30,60][id]);
  const markers=ride.pierTasks();
  assert.deepEqual(markers.map(p=>p.kind),['board','board','board']);
  assert.ok(markers.some(p=>p.id===id&&p.z===spot.z&&p.label.endsWith(pierNames[id])));
  assert.deepEqual(choose(),['ride:pier-'+id]);
  assert.match(use('pier-'+id,true),/carga/);
  assert.match(use('pier-'+id,false,true),/animal/);
  assert.ok(!ride.active);
  assert.match(use('pier-'+id),/Passarela/);
  assert.ok(ride.active&&ride.crossing&&!ride.manual);
  assert.equal(ride.helm,null);assert.deepEqual(choose(),[]);assert.deepEqual(ride.pierTasks(),[]);
  until(()=>!!m.channel);
  const channel=()=>ride.mooring!.channel!;
  const sign=id===1?-1:1;
  assert.equal(channel().inputSign,sign);
  assert.equal(fastness(m,id,-.366),1);assert.equal(fastness(m,id,.366),1);
  assert.deepEqual(choose(),['ride:assist','ride:abort']);
  const actions=candidates(ride.targets(actor.pos),{...actor,height:ride.seat.y},{clearLine:()=>true,deepWater:()=>false});
  const main=receiver({candidates:actions,ongoing:null,mission:null,chosen:null});
  assert.ok(main.to==='target'&&main.id==='ride:assist');
  assert.match(ride.view(true).guidance,id===1?/baixo/:/cima/);
  use('assist');until(()=>channel().progressRatio>.07);
  assert.ok(ride.snapshot().assisted);
  tick(sign);assert.ok(!ride.snapshot().assisted);
  use('assist');until(()=>channel().progressRatio>.34);use('hold');
  for(let k=0;k<24;k++)tick();
  const at=channel().progressRatio;
  assert.equal(fastness(m,id,-.366),0);assert.equal(fastness(m,id,.366),0);
  for(let k=0;k<40;k++)tick();
  assert.equal(channel().progressRatio,at);assert.ok(at>.33&&at<.82);
  assert.ok(!ride.manual&&!ride.canHop&&!ride.canSwim);
  use('assist');until(()=>m.state(id)==='free');
  assert.ok(!ride.snapshot().assisted&&ride.manual&&ride.canHop&&ride.canSwim);
  assert.equal(ride.pierTasks()[0].kind,'dock');assert.equal(choose()[0],'ride:moor');
  use('moor');assert.equal(m.state(id),'docking');
  assert.equal(channel().inputSign,-sign);assert.deepEqual(choose(),['ride:assist','ride:abort']);
  use('abort');assert.equal(m.state(id),'free');
  use('moor');use('assist');until(()=>ride.crossing);
  assert.equal(ride.access?.diagnostics()?.back,true);
  assert.equal(fastness(m,id,-.366),1);assert.equal(fastness(m,id,.366),1);
  until(()=>!ride.active);assert.ok(!ride.crossing);
  assert.ok(Math.hypot(actor.pos.x-spot.x,actor.pos.z-spot.z)<.002);
  assert.equal(m.state(id),'tied');
  assert.equal(ride.pierTasks().length,3);
});

test('the player can decline, recover or backtrack before leaving the mooring',()=>{
  const id=0,{ride,m,use,tick,until,choose}=scene(id);
  ride.setPierOccupancy(()=>true);
  assert.deepEqual(choose(),[]);
  assert.match(use('pier-0'),/livre/);
  ride.setPierOccupancy(()=>false);use('pier-0');tick();ride.secure();
  assert.ok(!ride.active&&!ride.crossing);
  assert.equal(ride.access?.bridge(),null);
  use('pier-0');until(()=>!!m.channel);use('abort');until(()=>!ride.active);
  assert.equal(m.state(id),'tied');
  use('pier-0');until(()=>!!m.channel);
  until(()=>m.channel!.fraction>.25,1);
  until(()=>ride.crossing,-1);
  until(()=>!ride.active);
  assert.equal(m.state(id),'tied');
});

test('drifting just out of docking range does not turn the intended tap into a dive',()=>{
  const b=new WaterActionBuffer();
  const dock={to:'target',label:'Atracar no cais',id:'ride:moor'} as const;
  const side={to:'target',label:'Saltar na água',id:'shore:off--1'} as const;
  b.painted(dock,9);
  assert.equal(b.filter(dock,9.3,null),dock);
  assert.deepEqual(b.filter(side,9.75,null),{to:'none'});
  assert.equal(b.filter(side,9.75,side.id),side);
  assert.equal(b.filter(side,9.87,null),side);
});
