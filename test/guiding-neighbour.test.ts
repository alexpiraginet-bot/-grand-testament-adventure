import {test} from 'node:test';
import assert from 'node:assert/strict';
import {terrain} from '../tools/quarter/fixture.ts';
import {GuidingNeighbour,guideCandidate} from '../src/guiding-neighbour.ts';
import type {WellWalk} from '../src/street-guide-path.ts';
import type {Resident} from '../src/residents.ts';
import {StreetMotion} from '../src/street-motion.ts';
import {StreetNeighbours} from '../src/street-neighbours.ts';
import {StreetSpace,squared} from '../src/street-space.ts';
import type {Vec2} from '../src/missions.ts';
import type {Other} from '../src/street-motion.ts';

const pt=(x:number,z=0)=>({x:10+x,z:-25+z});
const at=(a:Vec2)=>({x:a.x,z:a.z});
const range=(a:Vec2,b:Vec2)=>Math.sqrt(squared(a,b));
const angle=(a:number)=>Math.atan2(Math.sin(a),Math.cos(a));
const dt=1/30;
function scene(){
  const space=new StreetSpace({terrain,routes:[],homes:[],market:[],obstacles:[]});
  const people:Resident[]=[],index=new StreetNeighbours();
  function spawn(pos:Vec2,next?:Vec2){
    const r:Resident={...pos,id:people.length,y:space.height(pos),model:0,palette:0,occupation:0,
      height:1.73,build:1,heading:Math.PI/2,look:0,gesture:'idle',phase:1.3,time:0,lod:0,
      station:null,purpose:'neighbour',deck:false,pace:1,route:next?[at(pos),at(next)]:[at(pos)],
      next:next?1:0,partner:null,watch:null,attention:0,greeted:false,stride:0,speed:0,stuck:0,
      wait:0,direction:1,detour:null,retry:0};
    index.add(r);people.push(r);return r;
  }
  const r=spawn(pt(0),pt(-3));
  const hero=pt(-1.7);
  const plan:WellWalk={well:{id:91,kind:'well',name:'Poço',...pt(8,-1.5),y:space.height(pt(8)),
    rot:0,merchant:null,approach:pt(8),colliders:[],canopy:false,district:'Feira'},
    path:[at(r),pt(4),pt(8),pt(9.65)],length:9.65};
  const guide=new GuidingNeighbour(space,index),motion=new StreetMotion(space,index,people,undefined);
  function tick(h=dt,others:Other[]=[]){
    const before=at(r),yaw=r.heading;
    const actor=guide.actor;
    guide.tick(hero,h,others);
    motion.frame(hero,h,others);
    for(const person of people)if(person!==actor)motion.update(person,h,squared(hero,person));
    assert.ok(index.blocked(r.x,r.z,.01));
    assert.ok(!space.blocked(before,r,true));
    assert.ok(range(before,r)<1.321*h+1e-8);
    assert.ok(Math.abs(angle(r.heading-yaw))<=3.86*h+1e-8);
    assert.ok(Math.abs(space.height(r)-r.y)<1e-7);
  }
  const follow=()=>{hero.x=r.x-1.7;hero.z=r.z;};
  return {space,index,people,r,hero,plan,guide,tick,spawn,follow};
}

test('a nearby neighbour with free hands can guide, vendors, travellers in pairs and errands keep their routines',()=>{
  const {r,plan,hero,guide,space}=scene();
  assert.ok(guideCandidate(r));
  for(const busy of [{station:plan.well},{partner:1},{loop:true},{travellingWith:3},{deck:true},{occupation:1}]){
    assert.equal(guideCandidate({...r,...busy}),false);
    assert.equal(guide.start({...r,...busy},plan,hero),false);
  }
  for(const bad of [{...plan,path:[pt(0),pt(3)]},{...plan,path:[pt(0),pt(8)]},
    {...plan,path:[pt(0),pt(NaN),pt(9.65)]},{...plan,path:[pt(1),pt(9.65)]}]){
    assert.equal(guide.start(r,bad,hero),false);
  }
  assert.equal(guide.start(r,plan,pt(-5)),false);
  const blocked=new StreetSpace({terrain,routes:[],homes:[],market:[],
    obstacles:[{...pt(5),hx:.01,hz:2,rot:0}]});
  assert.equal(new GuidingNeighbour(blocked,new StreetNeighbours()).start(r,plan,hero),false);
  assert.ok(space.clear(pt(0),pt(8),true));
  assert.equal(guide.actor,null);
});

test('greet once, pause cleanly, leave the well clear for ten seconds and walk home along a physical detour',()=>{
  for(const h of [1/12,1/30,1/60]){
    const {r,hero,guide,plan,tick,follow,index}=scene();
    const original=at(r),errand={route:r.route,next:r.next,wait:r.wait,direction:r.direction,pace:r.pace};
    assert.ok(guide.start(r,plan,hero));
    assert.equal(guide.start(r,plan,hero),false);
    assert.equal(String(guide.phase),'greet');
    for(let i=0;i*h<1.95;i++)tick(h);
    assert.deepEqual(at(r),original);
    const before=guide.diagnostics(),still=structuredClone(r);
    for(const dt of [0,NaN,-.1,Infinity])guide.tick(hero,dt);
    assert.deepEqual(guide.diagnostics(),before);assert.deepEqual(r,still);
    let time=0,arrival=0,departure=0;
    while(guide.actor&&time<40){
      time+=h;
      if(!arrival)follow();
      tick(h);
      if(guide.phase==='there'&&!arrival){
        arrival=time;
        assert.ok(range(r,plan.well.approach)>1.4);
        assert.ok(!index.blocked(plan.well.approach.x,plan.well.approach.z,.3));
        Object.assign(hero,plan.well.approach);
      }
      if(guide.phase==='back'&&!departure)departure=time;
      assert.ok(range(r,hero)>.72);
    }
    assert.ok(arrival&&Math.abs(departure-arrival-10)<=h+.05);
    assert.equal(guide.phase,'idle');assert.equal(guide.actor,null);assert.equal(guide.walk,null);
    assert.ok(guide.diagnostics().reroutes>0);
    assert.equal(guide.lastReason,'arrived');
    assert.deepEqual(at(r),original);
    assert.deepEqual({route:r.route,next:r.next,wait:r.wait,direction:r.direction,pace:r.pace},errand);
    assert.equal(r.attention,0);assert.equal('guidePose' in r,false);
    tick(h);
    assert.ok(r.time>time&&index.blocked(r.x,r.z,.01));
  }
});

test('wait for a slower player, resume when close and head back after a long absence',()=>{
  const {r,hero,guide,plan,tick}=scene();
  assert.ok(guide.start(r,plan,hero));
  for(let i=0;i<360&&guide.waitingFor!=='hero';i++)tick();
  assert.equal(guide.waitingFor,'hero');assert.ok(range(r,hero)>4.49);
  const wait=at(r);
  for(let i=0;i<300;i++)tick();
  assert.deepEqual(at(r),wait);assert.ok(guide.phaseTime>9.99);
  hero.x=r.x-2.1;tick();assert.equal(guide.phase,'out');
  hero.x=-1+pt(0).x;
  for(let i=0;i<900&&guide.actor;i++)tick();
  assert.equal(guide.lastReason,'left');assert.equal(guide.actor,null);
  assert.ok(range(r,pt(0))<1e-7);
});


test('reserve space in the shared index while two moving residents detour around each other',()=>{
  const {r,guide,plan,tick,hero,index,spawn}=scene();
  const other=spawn(pt(4,-5),pt(4,4));
  other.heading=Math.PI;
  assert.ok(guide.start(r,plan,hero));
  let min=Infinity,moved=0;
  const bin:Resident[]=[];
  for(let i=0;i<650&&guide.phase!=='there';i++){
    const a=at(other);
    hero.x=r.x-1.8;hero.z=r.z+1.4;
    tick();
    min=Math.min(min,range(other,r));
    moved+=range(a,other);
    assert.equal(index.collect(at(r),.05,bin).filter(p=>p===r).length,1);
  }
  assert.ok(min>.74&&moved>3);
  assert.ok(!index.blocked(pt(0).x,pt(0).z,.05));
  assert.equal(guide.phase,'there');
});

test('yield to a stationary person, rejoin beyond the blocked waypoint and return without moving them',()=>{
  const {r,guide,plan,tick,hero,spawn}=scene();
  const vendor=spawn(pt(4));vendor.station=plan.well;
  assert.ok(guide.avoid(pt(0),pt(5),r));
  assert.ok(!guide.avoid(pt(0),pt(2),r));
  assert.ok(guide.start(r,plan,hero));
  let waited=false,bend=0,there=false;
  for(let i=0;i<1200&&guide.actor;i++){
    if(guide.phase==='there'){there=true;guide.cancel();}
    if(!there){hero.x=r.x-1.9;hero.z=r.z+1.65;}
    tick();
    assert.ok(range(vendor,r)>.74);
    assert.deepEqual(at(vendor),pt(4));
    waited||=guide.waitingFor==='path';
    bend=Math.max(bend,Math.abs(r.z-pt(0).z));
  }
  assert.ok(there&&waited&&bend>.74&&guide.diagnostics().reroutes>0);
  assert.equal(guide.lastReason,'arrived');assert.deepEqual(at(r),pt(0));
});

test('a player can step aside or cancel the invitation, even while the volunteer is turning',()=>{
  const {r,hero,guide,plan,tick}=scene();
  Object.assign(hero,pt(1));
  assert.ok(guide.start(r,plan,hero));
  for(let i=0;i<110&&!guide.heroBlocking;i++)tick();
  assert.equal(guide.heroBlocking,true);
  Object.assign(hero,pt(-1.2));tick();
  assert.ok(!guide.heroBlocking);
  for(let i=0;i<26;i++)tick();
  const before=at(r),stride=r.stride;
  assert.ok(range(r,pt(0))>.45);
  guide.cancel();guide.cancel();
  assert.deepEqual(at(r),before);assert.equal(guide.phase,'back');
  assert.equal('guidePose' in r,false);
  for(let i=0;i<120&&guide.actor;i++)tick();
  assert.equal(guide.actor,null);assert.equal(guide.lastReason,'cancelled');
  assert.ok(r.stride>stride&&range(r,pt(0))<1e-7);
  assert.ok(guide.start(r,plan,hero));guide.cancel();
  assert.equal(guide.phase,'idle');
});

test('an impassable crowd or a change of level ends the request and the resident walks back',()=>{
  for(const leave of [false,true]){
    const {r,hero,guide,plan,tick}=scene();
    const wall:Other[]=Array.from({length:13},(_,i)=>({...pt(3,i-6),radius:.42}));
    assert.ok(guide.start(r,plan,hero));
    let wait=0,away=0;
    for(let i=0;i<800&&guide.actor;i++){
      if(leave&&guide.waitingFor==='path'){
        guide.tick(hero,dt,wall,false);
        assert.equal(guide.phase,'back');
      }
      tick(dt,wall);
      for(const p of wall)assert.ok(range(r,p)>.8);
      away=Math.max(away,r.x-pt(0).x);
      if(guide.waitingFor==='path')wait+=dt;
    }
    assert.equal(guide.actor,null);
    assert.equal(guide.lastReason,leave?'left':'blocked');
    assert.ok(away>1&&away<3&&range(r,pt(0))<1e-7);
    if(!leave)assert.ok(wait>6.8);
  }
});

test('a customer taking the last half metre leaves the guide room to point from beside the well',()=>{
  const {r,hero,guide,plan,tick,spawn,follow}=scene();
  assert.ok(guide.start(r,plan,hero));
  for(let i=0;i<480&&range(r,plan.well.approach)>.96;i++){follow();tick();}
  const shopper=spawn(pt(10.31));shopper.station=plan.well;
  const shop=at(shopper);
  for(let i=0;i<240&&guide.phase!=='there';i++){
    follow();tick();assert.ok(range(shopper,r)>.745);
  }
  assert.equal(guide.phase,'there');assert.deepEqual(at(shopper),shop);
  assert.ok(range(plan.well.approach,r)>=1.1);
  assert.ok(range(r,plan.path.at(-1)!)>.1);
  Object.assign(hero,pt(7.1,1.8));
  for(let i=0;i<235;i++){
    guide.stayForWater(plan.well.id);tick();
  }
  const held=at(r),time=guide.phaseTime;
  for(let i=0;i<135;i++)tick();
  assert.equal(guide.phase,'there');assert.deepEqual(at(r),held);
  assert.ok(guide.phaseTime>time+4.4);
  guide.cancel();
  for(let i=0;i<650&&guide.actor;i++)tick();
  assert.equal(guide.lastReason,'arrived');assert.deepEqual(at(r),pt(0));
});
