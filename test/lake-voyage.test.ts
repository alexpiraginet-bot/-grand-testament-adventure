import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import type {HouseMaps} from '../src/facade-materials.ts';
import type {Vec2} from '../src/missions.ts';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {GalileeField} from '../src/galilee-field.ts';
import {lakeSampler} from '../src/lake-surface.ts';
import {harborLayout} from '../src/harbor-pier.ts';
import {hull} from '../src/harbor-fleet.ts';
import {harborMaterials} from '../src/harbor-mesh.ts';
import {BOAT_SPOT,harborRide} from '../src/harbor-ride.ts';
import {GATE,BERTH,SkiffPilot} from '../src/harbor-ride-pilot.ts';
import {ROWER} from '../src/harbor-ride-buoyancy.ts';
import {PORT_SITES,pierPoint} from '../src/lake-voyage-ports.ts';
import {LakeChart} from '../src/lake-voyage-water.ts';
import {candidates} from '../src/interactions.ts';
import {journeyRoute} from '../src/journey.ts';

const read=(name:string)=>readFileSync(new URL('../public/world/'+name,import.meta.url));
const json=(name:string)=>JSON.parse(read(name+'.json').toString('utf8'));
const core=()=>new Terrain(json('cafarnaum'),decodeHeights(json('cafarnaum-heights')));
const world=core();
world.extend(new GalileeField(read('galilee-r17.bin'),world));
const blocked=(x:number,z:number)=>world.heightAt(x,z)<-.55;
const harbor=harborLayout(world);
const chart=new LakeChart(world,GATE,BERTH.scale*ROWER.station,blocked);
const distance=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
const idle={move:{x:0,y:0},run:false},full={move:{x:0,y:1},run:true};
const reverse={move:{x:0,y:-1},run:false};

function finishReturn(p:SkiffPilot){
  for(let i=0;i<2000&&p.phase!=='moored';i++)p.tick(idle,.4);
  assert.equal(p.phase,'moored');
}

function session(mobile=true){
  const group=new THREE.Group();
  const ride=harborRide(group,harborMaterials({} as HouseMaps,mobile),mobile,lakeSampler(world,mobile));
  const player={pos:{x:BOAT_SPOT.x,z:BOAT_SPOT.z},heading:Math.PI},cam={yaw:Math.PI,pitch:.2,idle:2};
  const surface=(p:Vec2)=>ride.deckHeight(p.x,p.z)??harbor.deckHeight(p.x,p.z)??world.heightAt(p.x,p.z);
  const foot=()=>ride.floor(player.pos.x,player.pos.z)??surface(player.pos);
  const choices=()=>candidates(ride.targets(player.pos),{...player,height:foot()},{
    clearLine:()=>true,deepWater:p=>!ride.active&&surface(p)<0,
  }).map(t=>t.id);
  let elapsed=0;
  function tick(dt:number){
    elapsed+=dt;
    ride.tick(player,cam,idle,true,dt,elapsed);
    ride.update(elapsed,player.pos,1);
  }
  const use=(id=choices()[0],carry=false,lead=false)=>ride.use(id,player,cam,carry,lead);
  return {group,ride,player,cam,choices,use,tick,foot};
}

test('no regional travel or stale mooring survives a missing, short or obstructed terrain',()=>{
  const {ride,player,use}=session(),original=ride.snapshot();
  assert.equal(ride.restorePort('port-gennesaret'),false);
  assert.equal(ride.useLake(core(),blocked),false);
  assert.equal(ride.useLake({heightAt:()=>-1}),false);
  assert.equal(ride.useLake(world,()=>true),false);
  assert.equal(ride.useLake({extent:30720,heightAt:()=>-5}),false);
  assert.deepEqual(ride.snapshot(),original);
  assert.deepEqual(ride.ports(),[]);
  assert.equal(ride.setDestination(PORT_SITES[0]),false);
  assert.equal(ride.useLake(world,(_,z)=>z===PORT_SITES[0].z),true);
  assert.equal(ride.ports().length,3);
  assert.equal(ride.restorePort(PORT_SITES[0].id),false);
  assert.equal(ride.restorePort('../../port-tiberias'),false);
  assert.deepEqual(ride.spot,BOAT_SPOT);
  assert.equal(ride.deckHeight(PORT_SITES[0].x,PORT_SITES[0].z),null);
  use('ride:board');
  assert.equal(ride.restorePort('port-tiberias'),false);
  assert.equal(ride.snapshot().phase,'board');
  assert.ok(distance(player.pos,BOAT_SPOT)<1e-6);
});

test('all four ports restore at rest using a validated berth, never arbitrary save coordinates',()=>{
  assert.deepEqual(chart.sites,PORT_SITES);
  for(const [i,p] of chart.ports.entries()){
    const {ride,choices,player,tick,use,group}=session(i%2===0);
    assert.ok(ride.useLake(world,blocked));
    assert.ok(ride.restorePort(p.site.id));
    assert.equal(ride.restorePort(PORT_SITES[(i+1)%4].id),false);
    const before=ride.snapshot();
    assert.equal(before.phase,'ashore');assert.equal(ride.active,false);assert.equal(ride.secured,false);
    assert.equal(ride.voyage.portId,p.site.id);assert.equal(ride.voyage.landings,0);
    assert.equal(ride.voyage.ashore,true);assert.equal(ride.voyage.speed,0);
    assert.equal(ride.voyage.sailing,false);assert.equal(before.travelled,0);
    assert.equal(ride.gesture,undefined);
    assert.equal(distance(ride.pose!,p.berth),0);assert.equal(ride.pose!.y,0);
    assert.equal(ride.pose!.yaw,Math.PI/2-p.heading);
    assert.equal(distance(ride.spot,p.site),0);
    // The visitor can be in town, not necessarily standing at the boat.
    assert.equal(distance(player.pos,BOAT_SPOT),0);assert.deepEqual(choices(),[]);
    player.pos={...PORT_SITES[(i+1)%4]};assert.deepEqual(choices(),[]);
    use('ride:reboard');assert.equal(ride.active,false);
    for(let u=0;u<p.length+1;u+=.5){
      const q=pierPoint(p,u);
      const h=ride.deckHeight(q.x,q.z);
      assert.ok(h!==null&&h>=.3&&h<=.601);
      assert.ok(h>world.heightAt(q.x,q.z));
      assert.equal(ride.floor(q.x,q.z),h);
      assert.equal(ride.blocked(q.x,q.z),false);
      if(u>1){
        const guard=pierPoint(p,u,.9);
        assert.equal(ride.blocked(guard.x,guard.z),true);
      }
      const side=pierPoint(p,u,1.5);
      assert.equal(ride.floor(side.x,side.z),null);
    }
    const end=pierPoint(p,p.length+1.15,.17);
    assert.ok(ride.blocked(end.x,end.z));
    assert.equal(ride.setDestination(p.site),false,'selecting the parked boat cannot select a new trip to the same dock');
    player.pos=pierPoint(p,p.length-3,.23);
    tick(.05);assert.deepEqual(choices(),['ride:reboard']);
    assert.equal(group.getObjectByName(p.site.label)?.visible,true);
    assert.equal(group.getObjectByName('Amarras')?.visible,true);
    assert.match(use('ride:reboard',true),/carga/);
    assert.match(use('ride:reboard',false,true),/animal/);
    assert.equal(ride.active,false);
    use();assert.equal(ride.snapshot().phase,'reboard');
    const first={...player.pos};
    tick(.05);assert.ok(distance(first,player.pos)<.12);
    for(let n=0;n<250&&ride.snapshot().phase!=='free';n++)tick(.1);
    assert.equal(ride.snapshot().phase,'free');assert.equal(ride.voyage.portId,null);
    assert.equal(choices()[0],'ride:home');
    assert.ok(distance(ride.pose!,p.approach)<1e-5);
    assert.equal(group.getObjectByName('Amarras')?.visible,false);
  }
});

test('the full circuit, four landings and return run continuously over the regional field',()=>{
  const {group,ride,choices,tick,player,use,foot}=session(false);
  assert.ok(ride.useLake(world,blocked));assert.deepEqual(ride.ports(),PORT_SITES);
  assert.ok(ride.setDestination(PORT_SITES[0]));
  assert.equal(ride.active,false);assert.equal(choices()[0],'ride:board');
  use();
  let fastest=0,sails=0,turns=0,walked=0;
  const point=new THREE.Vector3(),rotation=new THREE.Euler();
  const until=(phase:string)=>{
    let elapsed=0;
    while(ride.snapshot().phase!==phase&&elapsed<1050){
      const before=ride.snapshot(),from={...player.pos},h=foot(),onFoot=ride.crossing;
      const dt=onFoot?.05:.4;
      elapsed+=dt;tick(dt);
      const aft=ride.snapshot();
      const step=distance(from,player.pos);
      assert.ok(step<dt*31,'no spatial jump between simulation steps');
      if(onFoot&&before.phase!=='board'&&before.phase!=='land'){
        assert.ok(step<dt*2.4);
        assert.ok(Math.abs(h-foot())<.13);
        walked+=step;
      }
      const {x,y,z,roll,yaw,pitch}=aft.pose;
      rotation.set(roll,yaw,pitch,'YXZ');
      for(let section=-1;section<=1;section+=.2)for(const side of [-1,1]){
        point.set(...hull(section,0,side)).multiplyScalar(BERTH.scale).applyEuler(rotation);
        const bed=world.heightAt(x+point.x,z+point.z);
        assert.ok(y+point.y-bed>.22,'the swept keel needs clear water over the bed');
      }
      if(aft.voyage.sailing){
        assert.equal(group.getObjectByName('Barco a remo')?.visible,false);
        if(aft.voyage.sail===1){
          fastest=Math.max(fastest,aft.voyage.speed);
          if(Math.abs(aft.turn)>.012&&aft.voyage.speed>15)turns++;
          if(!sails++){
            const cloth=group.getObjectByName('Linho e ourelas de ocre') as THREE.Mesh;
            const attr=cloth.geometry.attributes.position;
            assert.ok(attr.array.every(Number.isFinite));
            assert.ok(attr.getY(0)-attr.getY(attr.count-1)>3);
            assert.ok(Math.abs(aft.pose.roll)>.001);
            // Check the actual three-sided rope endpoints after posing
            // two independent wrist targets in the moving hull frame.
            const actor=new THREE.Group();
            actor.position.set(player.pos.x,foot(),player.pos.z);
            actor.rotation.y=-player.heading;
            for(const side of ['Left','Right']){
              const hand=new THREE.Object3D();
              hand.name='mixamorig'+side+'Hand';
              hand.position.set(side==='Left'?-.27:.25,side==='Left'?1.16:1.03,-.29);
              actor.add(hand);
            }
            ride.hands(actor);
            const lines=group.getObjectByName('Escotas do veleiro') as THREE.Mesh;
            const positions=lines.geometry.attributes.position;
            assert.equal(lines.geometry.drawRange.count,108);
            for(let side=0;side<2;side++){
              const endpoint=new THREE.Vector3(),vertex=new THREE.Vector3();
              for(let i=0;i<3;i++)endpoint.add(vertex.fromBufferAttribute(positions,side*18+9+i));
              lines.localToWorld(endpoint.multiplyScalar(1/3));
              const palm=actor.children[side].getWorldPosition(new THREE.Vector3());
              palm.y-=.031;
              assert.ok(endpoint.distanceTo(palm)<.0001);
            }
            const frozen=ride.snapshot();tick(0);assert.deepEqual(ride.snapshot(),frozen);
          }
        }
      }
    }
    assert.equal(ride.snapshot().phase,phase);
  };
  until('free');
  for(const [i,port] of chart.ports.entries()){
    assert.ok(ride.setDestination(port.site));
    assert.equal(choices()[0],'ride:bound-'+port.site.id);
    assert.ok(choices().includes('ride:home'));
    assert.equal(ride.snapshot().phase,'free','marking a port must not move the boat');
    use();until('voyage');
    assert.equal(ride.voyage.portId,port.site.id);
    assert.equal(ride.goal.label,port.site.label);
    assert.deepEqual(choices(),['ride:manual','ride:turnback']);
    const path=journeyRoute(ride.view(false).routes,player.pos,ride.goal);
    assert.ok(path.length>2&&distance(path.at(-1)!,port.site)<.01);
    until('ashore');
    assert.equal(ride.active,false);assert.equal(ride.voyage.landings,i+1);
    assert.ok(distance(player.pos,port.site)<1e-6);assert.ok(foot()>.25);
    assert.ok(distance(ride.pose!,port.berth)<1e-6);
    assert.equal(choices()[0],'ride:reboard');
    // Let the avatar leave the dock and approach again from inland.
    player.pos=pierPoint(port,-9);tick(.1);assert.deepEqual(choices(),[]);
    assert.ok(distance(ride.pose!,port.berth)<1e-6);
    player.pos=pierPoint(port,-.93,.15);use();until('free');
    assert.equal(choices()[0],'ride:home');
  }
  assert.ok(sails>1000&&fastest>22&&fastest<30&&turns>1);
  assert.ok(walked>340);
  use();until('moored');assert.equal(choices()[0],'ride:land');
  use();until('tied');assert.ok(distance(player.pos,BOAT_SPOT)<1e-6);
  assert.equal(ride.snapshot().trips,1);assert.equal(ride.voyage.landings,4);
  assert.ok(ride.snapshot().travelled>40000);
  assert.equal(ride.restorePort('port-tiberias'),false);
});

test('manual sailing needs sea room, catches wind, turns under load and resumes after a cancelled crossing',()=>{
  const p=new SkiffPilot();p.chart=chart;
  p.board();
  for(let i=0;i<120&&p.phase!=='free';i++)p.tick(idle,.1);
  assert.equal(p.toggleSail(),false,'keep the sail stowed in the original channel');
  for(let i=0;i<190&&!p.canHoist;i++)p.tick(full,.3);
  assert.ok(p.toggleSail());assert.equal(p.hoist,0);
  p.tick(idle,.5);assert.ok(p.hoist>0&&p.hoist<.5);
  for(let i=0;i<35;i++)p.tick(idle,.2);
  assert.equal(p.hoist,1);assert.equal(p.pace,1);assert.ok(p.speed>5);
  const z=p.z;
  for(let i=0;i<30;i++)p.tick({...idle,run:true},.2);
  assert.equal(p.pace,4);assert.ok(p.z-z>115);
  assert.ok(p.windHeel<-.01,'on a southbound run an eastward breeze lowers the port rail');
  p.tick({move:{x:.72,y:0},run:true},.2);assert.equal(p.pace,1);assert.ok(p.turn>.08);
  p.tick(reverse,.15);assert.equal(p.canvas,false);assert.ok(p.speed<5);
  assert.ok(p.headTo(chart.ports[1]));
  for(let i=0;i<200;i++)p.tick(idle,.1);
  assert.equal(p.phase,'voyage');assert.ok(p.speed>3.4);
  assert.ok(p.resume());assert.equal(p.port,null);assert.equal(p.canvas,false);
  p.tick(idle,.17);
  assert.ok(p.headTo(chart.ports[3]));
  for(let i=0;i<120;i++)p.tick(idle,.1);
  assert.ok(p.returnNow());assert.equal(p.port,null);
  finishReturn(p);
});

test('the real shallows at Bethsaida arrest a glancing approach and allow backing out',()=>{
  const p=new SkiffPilot();p.chart=chart;
  assert.ok(p.restorePort('port-bethsaida'));assert.ok(p.reboard(44));
  for(let i=0;i<230&&p.phase!=='free';i++)p.tick(idle,.2);
  assert.equal(p.phase,'free');
  p.heading=Math.PI/4;
  for(let i=0;i<2000;i++){
    p.tick(full,.05);
    assert.ok(chart.margin(p.x,p.z).margin>.38);
    assert.ok(world.heightAt(p.x,p.z)<-.94);
    if(p.alert&&Math.abs(p.speed)<.08)break;
  }
  assert.equal(p.alert,'edge');assert.ok(Math.abs(p.speed)<.08);
  const held={x:p.x,z:p.z};
  for(let i=0;i<80;i++)p.tick(reverse,.05);
  assert.ok(distance(held,p)>3.6);assert.equal(p.alert,null);
  assert.ok(p.returnNow());
  finishReturn(p);
});


test('all twenty directed passages clear both terrain triangulations and every reserved lane',()=>{
  // Check both diagonals of every nearby 12 m quad. This is independent
  // of the bilinear sampler used when the pilot chooses its route.
  function higherTriangle(x:number,z:number){
    const u=Math.floor(x/12)*12,v=Math.floor(z/12)*12,s=(x-u)/12,t=(z-v)/12;
    const a=world.heightAt(u,v),b=world.heightAt(u+12,v),c=world.heightAt(u,v+12),d=world.heightAt(u+12,v+12);
    const ac=s+t<1?a*(1-s-t)+b*s+c*t:d*(s+t-1)+c*(1-s)+b*(1-t);
    const bd=s<t?a*(1-t)+c*(t-s)+d*s:a*(1-s)+b*(s-t)+d*t;
    return Math.max(ac,bd);
  }
  const marks=[null,...chart.ports];
  let count=0,length=0;
  for(const from of marks)for(const to of marks){
    if(from===to)continue;
    let a=from?.approach??GATE;
    const legs=chart.course(a,to,[GATE]);
    for(const b of legs){
      assert.ok(chart.clear(a,b),'every arc and straight must clear the protected capsules');
      const d=distance(a,b),n=Math.ceil(d/2);
      assert.ok(d>0);
      for(let j=0;j<=n;j++){
        const x=a.x+(b.x-a.x)*j/n,z=a.z+(b.z-a.z)*j/n;
        for(const w of [-4.1,0,4.1]){
          const u=x+(a.z-b.z)*w/d,v=z+(b.x-a.x)*w/d;
          assert.ok(higherTriangle(u,v)<-.72,'swept under-keel area must stay clear');
        }
      }
      length+=d;a=b;
    }
    assert.ok(distance(a,to?.approach??GATE)<1e-6);
    count++;
  }
  assert.equal(count,20);
  assert.ok(length>125000);
});


test('a long straight manual crossing respects the outer terrain margin with a compact safe return',()=>{
  let queries=0;
  const field={extent:world.extent,meta:world.meta,heightAt(x:number,z:number){
    queries++;
    return world.heightAt(x,z);
  }};
  const p=new SkiffPilot();
  p.chart=new LakeChart(field,GATE,BERTH.scale*ROWER.station,blocked);
  assert.ok(queries<40_000,'preflight only charted links during loading');
  p.board();
  for(let i=0;i<360&&!p.canHoist;i++)p.tick(full,.2);
  assert.ok(p.toggleSail());
  for(let i=0;i<2000&&p.alert!=='edge';i++)p.tick(full,.5);
  assert.equal(p.alert,'edge');assert.ok(p.z>15280);
  assert.ok(p.chart.atLimit(p.x,p.z));
  assert.ok(world.inside(p.x,p.z,65));
  assert.equal(p.chart.clear(GATE,{x:0,z:world.extent/2}),false);
  assert.ok(p.waypoints.length<5,'a straight line does not grow the HUD trail');
  assert.ok(queries<2_000_000,'manual contact probes must stay local');
  assert.ok(p.returnNow());finishReturn(p);
  assert.ok(p.distance>29800);
});

test('an obstructed dock a few metres away never sends the pilot back across the entire lake',()=>{
  for(const port of chart.ports){
    const a=pierPoint(port,port.length-5,-12);
    assert.ok(chart.margin(a.x,a.z).margin>.39);
    assert.equal(chart.clear(a,port.approach),false,'the straight route would clip the pier');
    const [corner,dest]=chart.course(a,port,[GATE]);
    assert.ok(chart.clear(a,corner)&&chart.clear(corner,dest));
    assert.ok(distance(a,corner)+distance(corner,dest)<32);
    assert.equal(distance(dest,port.approach),0);
  }
  const p=new SkiffPilot();p.chart=chart;p.board();
  for(let i=0;i<200&&p.phase!=='free';i++)p.tick(idle,.1);
  p.heading=13*Math.PI/16;
  for(let i=0;i<140;i++)p.tick(full,.25);
  const outward=p.distance;
  assert.equal(chart.clear(p,GATE),false);
  assert.ok(p.returnNow());finishReturn(p);
  assert.ok(p.distance-outward<130,'follow the known passage around the mooring');
});

test('changing a map pin underway offers a course change and requires confirmation without a jump',()=>{
  const {ride,use,player,choices,tick}=session();
  assert.ok(ride.useLake(world,blocked));
  assert.ok(ride.setDestination(PORT_SITES[3]));
  use();
  for(let n=0;n<85&&ride.snapshot().phase!=='free';n++)tick(.2);
  use();
  for(let n=0;n<260&&!ride.voyage.sailing;n++)tick(.2);
  assert.ok(ride.voyage.sailing);
  const before={...player.pos};
  assert.ok(ride.setDestination(PORT_SITES[1]));
  assert.equal(choices()[0],'ride:bound-port-magdala');
  assert.equal(ride.goal.label,PORT_SITES[3].label);
  use();
  assert.equal(ride.goal.label,PORT_SITES[1].label);
  assert.equal(distance(before,player.pos),0);
  tick(.05);assert.ok(distance(before,player.pos)<.39);
  for(let n=0;n<70&&ride.snapshot().phase!=='voyage';n++)tick(.15);
  assert.ok(ride.setDestination(BOAT_SPOT));assert.equal(choices()[0],'ride:home');
  use();
  assert.equal(ride.goal.label,BOAT_SPOT.label);
  for(let n=0;n<500&&ride.snapshot().phase!=='moored';n++)tick(.25);
  assert.equal(ride.snapshot().phase,'moored');
});

test('continuous bow bearings on the sharpest turn agree at low and high frame rates',()=>{
  const times:number[]=[],lengths:number[]=[];
  for(const hz of [12,60,144]){
    const p=new SkiffPilot();p.chart=chart;p.board();
    let t=0,max=0;
    for(;p.phase!=='ashore'&&t<310;t+=1/hz){
      if(p.phase==='free')p.headTo(chart.ports[3]);
      const a=p.heading;
      p.tick(idle,1/hz);
      const yaw=p.heading-a;
      if(p.pace>3.9)max=Math.max(max,Math.abs(Math.atan2(Math.sin(yaw),Math.cos(yaw)))*hz);
    }
    assert.equal(p.phase,'ashore');assert.ok(max>.45&&max<.72);
    times.push(t);lengths.push(p.distance);
  }
  assert.ok(Math.max(...times)-Math.min(...times)<.25);
  assert.ok(Math.max(...lengths)-Math.min(...lengths)<.001);
});
