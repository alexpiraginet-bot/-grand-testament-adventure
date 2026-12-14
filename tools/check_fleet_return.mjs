// Node 24. Run node tools/check_fleet_return.mjs > fleet.jsonl.
// This exercises the live controllers on the terrain fixture. Loan consent,
// channels and helm ownership are set up here. For HUD input and a complete
// walk from land, run check_boat_return.mjs against a build as well.
import assert from 'node:assert/strict';
import {world} from './region-fixture.ts';
import {maps} from './quarter/fixture.ts';
import {Group} from 'three/webgpu';
import {harborMaterials} from '../src/harbor-mesh.ts';
import {harborRide,BOAT_SPOT} from '../src/harbor-ride.ts';
import {exploration} from '../src/traversal-scene.ts';
import {hullInset} from '../src/traversal-shore.ts';
import {lakeSampler} from '../src/lake-surface.ts';
import {shoreDir} from '../src/episode.ts';
import {SKIFF} from '../src/harbor-fleet.ts';
import {PIER_BOATS} from '../src/first-pier-channel.ts';
import {FISHER_BOATS,isFisherBoat} from '../src/fisher-loan.ts';
import {VISIT_BOAT} from '../src/visit-boat.ts';
import {FREE_BOATS} from '../src/free-boat-water.ts';
import {REGIONAL_BOATS,vesselScale} from '../src/regional-boat.ts';
const {terrain,physics,env,city:{harbor:origin},bodyBlocked}=world(), wave=lakeSampler(terrain,true);
const [sx,sz]=terrain.meta.points.barco,dir=shoreDir(terrain.meta,{x:sx,z:sz});
const story={x:sx,z:sz,yaw:-Math.atan2(dir.z,dir.x),scale:1,id:VISIT_BOAT};
const mats=harborMaterials(maps,false);
const ids=[SKIFF,...FREE_BOATS,...PIER_BOATS,...REGIONAL_BOATS,...FISHER_BOATS,VISIT_BOAT];
const shape=(p)=>[+p.x.toFixed(3),+p.z.toFixed(3)];
const delta=(p,q)=>Math.hypot(p.x-q.x,p.z-q.z);
// Each ride has independent hulls. Register fixed dock bodies just once
// in the shared terrain fixture.
let registered=false;
function test(id,hz,side,travel,runDeck,steer){
 const ride=harborRide(new Group(),mats,true,wave,terrain,origin.solids);
 if(REGIONAL_BOATS.includes(id))ride.useLake(terrain,env.blocked,{maps});
 const harbor={...origin,ride,walkSolids:registered?[]:origin.walkSolids};
 registered=true;
 const deck=(x,z)=>ride.deckHeight(x,z)??harbor.deckHeight(x,z);
 const note=[];
 const ex=exploration({physics,harbor,deck,wave,crowd:()=>null,boat:()=>story,other:bodyBlocked,say:(v)=>note.push(v)});
 const m=ex.motion,path=ex.path,pos={x:BOAT_SPOT.x,z:BOAT_SPOT.z};
 const body={pos,heading:Math.PI},cam={yaw:Math.PI,pitch:.2,idle:0};
 let t=7;const dt=1/hz;
 const r={id,hz,side,travel,runDeck,steer};
 const frame=(a=0,b=0,j=false)=>{
  t+=dt;ex.prepare(body,t,cam.yaw,dt,true);
  const jumped=j&&ride.active&&!m.airborne&&ex.dive(body,side);
  if(ride.active){
   ride.tick(body,cam,{move:{x:a,y:b},run:true},false,dt,t);
   if(!ride.crossing)ex.aboard(body,dt,j&&ride.canHop&&!m.airborne);
   else ex.carry(pos,ride.floor(pos.x,pos.z)??ride.seat.y);
  }else ex.manual(body,dt,{x:jumped?0:a,z:b,run:true,jump:!jumped&&j});
  if(id===SKIFF)ride.update(t,pos,1);
 };
 const until=(f,secs=5,go=()=>frame())=>{
  const end=t+secs;
  while(!f()&&t<end)go();
  return f();
 };
 const over=(s,move=()=>frame())=>{for(let i=0;i<Math.round(s*hz);i++)move()};
 const finish=stage=>({...r,stage});
 const pose=()=>id===SKIFF?ride.pose:ride.moved(id);
 ex.carry(pos,1);
 frame();
 if(id===SKIFF){
  ride.use("ride:board",body,cam,false,false);
  if(!until(()=>ride.manual,22))return finish('board');
 }else if(PIER_BOATS.includes(id)||REGIONAL_BOATS.includes(id)){
  const moor=ride.mooring;
  if(!moor.launch(id))return finish('launch');
  if(!until(()=>ride.manual,40,()=>frame(0,moor.channel?.inputSign??0)))return finish('channel');
 }else{
  if(isFisherBoat(id)){
   const owner={id:'crew:'+id,kind:'talk',label:'Cumprimentar',anchor:{x:1.6,z:.4},height:.17,available:true};
   if(!ride.handoff?.('loan:ask-'+id,{pos:{x:0,z:0},owner,basket:'completed'},()=>true))return finish('loan');
   if(!until(()=>ride.mooring.swimmable(id),7))return finish('consent');
  }
  if(!ride.takeHelm(id))return finish('helm');
 }
 frame();
 over(travel,()=>frame(steer,1));
 if(runDeck){
  ride.use('ride:deck',body,cam,false,false);
  over(runDeck,()=>frame(side));
 }
 const open=ride.clearSide(side);
 const start=pose();
 r.speed=+Math.hypot(ride.velocity.x,ride.velocity.z).toFixed(2);
 r.depart=shape(pos);
 r.heel=+start.roll.toFixed(4);
 if(!open){
   if(ex.dive(body,side)||ride.helm!==id)return finish('unsafe');
   return finish('protected');
 }
 // The second finger has already released the virtual stick.
 frame(0,0,true);
 if(ride.active)return finish('denied');
 if(!until(()=>!m.airborne,2))return finish('air');
 r.ground=m.mode;
 r.touch=shape(pos);
 r.inset=+hullInset({...pose(),id,scale:vesselScale(id)},pos.x,pos.z).toFixed(4);
 if(r.inset>.01)return finish('in-hull');
 if(!m.swimming){
   over(.3);r.initial=[m.mode,+m.depth.toFixed(2),path.channel,m.edgeBoat,path.available];
 }
 over(.63,()=>frame(Math.sin(body.heading),-Math.cos(body.heading)));
 over(.27);
 const a=shape(pos);
 r.startReturn=a;
 // A dry-footed return has no automated wake. Walk toward the current
 // berth through the normal collision solver, then climb the same hull.
 if(!path.toggle()){
   r.walkBack=[path.channel,m.mode,+m.depth.toFixed(2),m.edgeBoat];
   if(!m.standing||m.mode!=='wade'||path.channel!=='shore')return finish('no-return');
   until(()=>m.edgeBoat===id,5,()=>{
      const p=ride.berth(id);
      if(!p)throw Error("berth gone");
      const d=Math.max(.01,delta(p,pos));
      frame((p.x-pos.x)/d,(p.z-pos.z)/d);
   });
 }
 if(!until(()=>!path.active,15))return finish('route');
 r.note=note.at(-1);r.surface=shape(pos);r.hull=shape(pose());
 r.stopId=m.edgeBoat;r.end=[m.mode,m.edgeBoat,m.button,+m.depth.toFixed(2)];
 if(m.edgeBoat!==id)return finish('grip');
 over(.53);
 if(m.edgeBoat!==id)return finish('lost');
 frame(0,0,true);
 if(!until(()=>ride.active,2)||ride.helm!==id)return finish('reboard');
 const after={...pos},h=m.y;
 r.after=shape(pos);r.err=+delta(ride.seat,pos).toFixed(5);
 frame();r.snap=+delta(after,pos).toFixed(5);r.snapY=+Math.abs(m.y-h).toFixed(5);
 if(r.err>.06||r.snap>.06||r.snapY>.07)return finish('snap');
 return finish('pass');
}
const results=[];
const patterns=[[0,.86,0],[2.35,.72,0],[2.7,0,0],[5,0,.14],[6,0,-.16]];
assert.equal(new Set(ids).size,24,'update the fixture if the playable fleet changes');
for(const hz of [12,30,60])for(const id of ids)for(const side of [1,-1]){
  for(const [seconds,deck,turn] of patterns){
    const result=test(id,hz,side,seconds,deck,turn);
    console.log(JSON.stringify(result));
    results.push(result);
    assert.ok(['pass','protected'].includes(result.stage),JSON.stringify(result));
  }
}
// Each individual hull must complete a deep-water swim and climb at each rate.
// In particular, closing every exit is not a valid way to avoid a failed climb.
for(const id of ids)for(const hz of [12,30,60])
  assert.ok(results.some(r=>r.id===id&&r.hz===hz&&r.stage==='pass'&&r.ground==='swim'),'no deep return '+id+' at '+hz+' Hz');
const count=fn=>results.filter(fn).length;
console.error(JSON.stringify({total:results.length,boats:ids.length,protected:count(r=>r.stage==='protected'),
  deep:count(r=>r.ground==='swim'),shallow:count(r=>r.ground==='wade'),walking:count(r=>!!r.walkBack),
  reboarded:count(r=>r.stage==='pass'),maxXZ:Math.max(...results.map(r=>r.snap||0)),maxY:Math.max(...results.map(r=>r.snapY||0))}));
