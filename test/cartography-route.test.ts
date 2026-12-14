import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {canWalk,footpath,WalkingGuide,WALK_LIMITS,type WalkMesh} from '../src/cartography-route.ts';
import {distance,doorPin,floorAt} from '../src/cartography.ts';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {buildingPoint,missionRoutes,settlementLayout} from '../src/world-layout.ts';
import {planDwelling} from '../src/dwelling-plan.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {Household} from '../src/household.ts';
import {candidates,headingTo} from '../src/interactions.ts';
import type {Vec2} from '../src/missions.ts';

const origin={x:0,z:0};
const open:WalkMesh={blocked:()=>false};
function finish(job:ReturnType<typeof footpath>){
  for(let i=0;i<50_000;i++){
    const r=job.next();
    if(r.done)return r.value;
  }
  assert.fail('search budget exceeded');
}
function traversable(env:WalkMesh,path:Vec2[]){
  assert.ok(path.length>=2);
  for(let i=1;i<path.length;i++)assert.ok(canWalk(env,path[i-1],path[i]),'bad leg '+i);
}

test('sweeps reject thin obstacles, oversized steps, invalid data and long-range shortcuts',()=>{
  const end={x:3,z:0};
  assert.ok(canWalk({...open,heightAt:x=>x*.2},origin,end));
  assert.ok(!canWalk({blocked:x=>x>.82&&x<.95},origin,end));
  assert.ok(!canWalk({...open,heightAt:x=>x>1?.28:0},origin,end));
  assert.ok(!canWalk({...open,heightAt:()=>NaN},origin,end));
  assert.ok(!canWalk(open,{x:Infinity,z:1},end));
  assert.ok(!canWalk(open,origin,{x:WALK_LIMITS.radius+1,z:0}));
});

test('bounded A* finds the gaps in two staggered walls and never draws shortcuts across them',()=>{
  const mesh={blocked:(x:number,z:number)=>x>2&&x<3&&z<1.5||x>5&&x<6&&z>-.6};
  const end={x:8,z:0};
  const {points,visits}=finish(footpath(mesh,origin,end));
  assert.ok(visits>0&&visits<WALK_LIMITS.nodes);
  assert.deepEqual(points[0],origin);assert.deepEqual(points.at(-1),end);
  assert.ok(points.some(p=>p.z>=1.5));assert.ok(points.some(p=>p.z<=-.6));
  traversable(mesh,points);
  const blocked={blocked:(x:number)=>x>1&&x<2};
  assert.deepEqual(finish(footpath(blocked,origin,end,35)),{points:[],gate:null,visits:35});
  assert.deepEqual(finish(footpath(open,origin,{x:800,z:0})),{points:[],gate:null,visits:0});
});

test('a single route job is replaced cleanly on repinning, arrival, cancellation and changing region',()=>{
  const guide=new WalkingGuide(open),first={x:490,z:80},second={x:4,z:3};
  let clock=0;
  guide.sync(origin,first,clock);
  assert.equal(guide.advance(2,()=>clock++),false);
  assert.ok(guide.pending);assert.deepEqual(guide.points,[]);
  guide.sync(origin,second,20);guide.advance(Infinity);
  assert.deepEqual(guide.points,[origin,second]);
  guide.sync(second,second,30);assert.equal(guide.pending,false);assert.deepEqual(guide.points,[]);
  guide.sync(origin,first,40);guide.sync(origin,null,50);
  assert.equal(guide.pending,false);assert.equal(guide.advance(Infinity),false);
  guide.sync(origin,first,60);guide.sync({x:-950,z:-200},first,70);
  assert.equal(guide.pending,false);assert.deepEqual(guide.points,[]);
  guide.sync({x:488,z:79},first,80);guide.advance(Infinity);
  assert.deepEqual(guide.points.at(-1),first);
});

test('parallel alleys separated by a wall cannot be joined by trimming the previous route',()=>{
  const env={blocked:(x:number,z:number)=>z>.35&&z<.65&&x<4};
  const guide=new WalkingGuide(env),end={x:6,z:0};
  guide.sync(origin,end,0);guide.advance(Infinity);
  const reroute={x:1,z:1};
  guide.sync(reroute,end,200);assert.ok(guide.pending);assert.deepEqual(guide.points,[]);
  guide.advance(Infinity);assert.deepEqual(guide.points[0],reroute);
  traversable(env,guide.points);
});

function household(id:number){
  const read=(name:string)=>JSON.parse(readFileSync(new URL('../public/world/'+name+'.json',import.meta.url),'utf8'));
  const t=new Terrain(read('cafarnaum'),decodeHeights(read('cafarnaum-heights')));
  const cap=t.meta.places.find(p=>p.id==='Capernaum')!;
  const lot=settlementLayout(t,missionRoutes(t),cap.x,cap.z)[id],home=planDwelling(t,lot,id);
  const homes=[home],village=new VillagePhysics(t,homes,[]);
  const env:WalkMesh={homes,clearLine:(a,b)=>village.clearLine(a,b),gateOpen:id=>{
    const door=village.doors.get(id)!;return door.moving?!door.open:door.open;
  },
    blocked:(x,z)=>village.blocked(x,z),heightAt:(x,z)=>village.heightAt(x,z)};
  return {home,homes,village,env};
}

test('a real Cafarnaum doorway stops the guide on the accessible side, then route resumes as the leaf opens',()=>{
  const {home,homes,village,env}=household(0);
  const porch=doorPin(home),outside=buildingPoint(home.plan,home.gate.x,home.plan.d/2+3);
  const object=home.fixtures[0],inside=buildingPoint(home.plan,object.x,object.z);
  const guide=new WalkingGuide(env);
  guide.sync(outside,inside,0);guide.advance(Infinity);
  traversable(env,guide.points);
  assert.ok(distance(guide.points.at(-1)!,porch)<.01);
  assert.equal(guide.hint,null);
  guide.sync(porch,inside,200);assert.equal(guide.hint,'Abra a porta');
  assert.equal(village.toggle(home.id,porch),'swing');
  village.step(1,porch);
  guide.sync(porch,inside,400);guide.advance(Infinity);
  assert.equal(guide.hint,null);
  traversable(env,guide.points);
  const approach=guide.points.at(-1)!;
  assert.equal(floorAt(approach,homes),home);
  assert.ok(distance(approach,inside)<1.3);
  village.restore([]);
  guide.sync(approach,outside,600);guide.advance(Infinity);
  traversable(env,guide.points);
  const exit=guide.points.at(-1)!;
  assert.equal(floorAt(exit,homes),home);
  guide.sync(exit,outside,800);assert.equal(guide.hint,'Abra a porta');
  assert.equal(village.toggle(home.id,exit),'swing','interior stop must clear door swing');
  village.step(1,exit);
  guide.sync(exit,outside,1000);guide.advance(Infinity);
  traversable(env,guide.points);assert.deepEqual(guide.points.at(-1),outside);
  assert.equal(guide.hint,null);
});

test('a jar hidden behind the open leaf can be reached by closing the door from inside',()=>{
  const {home,homes,village,env}=household(2);
  village.restore([home.id]);
  const jar=home.fixtures.find(f=>f.kind==='water')!;
  const target=buildingPoint(home.plan,jar.x,jar.z);
  const guide=new WalkingGuide(env);
  guide.sync(doorPin(home),target,0);guide.advance(Infinity);
  traversable(env,guide.points);
  const stop=guide.points.at(-1)!;
  assert.equal(floorAt(stop,homes),home);
  const handle=buildingPoint(home.plan,home.gate.x+.07,home.gate.z-.242);
  assert.ok(distance(stop,handle)<1.5&&village.clearLine(stop,handle));
  guide.sync(stop,target,200);assert.equal(guide.hint,'Feche a porta');
  assert.equal(village.toggle(home.id,stop),'swing');
  village.step(.15,stop);guide.sync(stop,target,350);
  assert.equal(guide.pending,false);
  village.step(1,stop);guide.sync(stop,target,1350);guide.advance(Infinity);
  assert.equal(guide.hint,null);
  traversable(env,guide.points);
  const p=guide.points.at(-1)!;
  assert.ok(distance(p,target)<1.5&&village.clearLine(p,target));
});

test('the way out of an open door pocket keeps the original street pin through both swings',()=>{
  for(const id of [1,2,9,26,33,35,48,58,63,65,66,81,85,86,87,88,92,99,118,143]){
    const {home,village,env}=household(id),life=new Household(village);
    village.restore([]);
    const place=(x:number,z:number)=>buildingPoint(home.plan,home.gate.x+x,home.plan.d/2+z);
    const guide=new WalkingGuide(env),street=doorPin(home);
    let p:Vec2=street,now=0;
    function follow(path:Vec2[]){
      assert.ok(path.length);
      assert.deepEqual(path[0],p);
      for(const goal of path.slice(1)){
        assert.ok(canWalk(env,p,goal));
        const next=village.moveBody(p,goal.x-p.x,goal.z-p.z,village.heightAt(p.x,p.z),true);
        assert.ok(distance(next,goal)<1e-6,'body blocked in '+id);
        p=goal;
      }
    }
    function toggle(want:boolean){
      const t=life.targets(p).find(t=>t.id==='door:'+id)!;
      const hero={pos:p,heading:headingTo(p,t.anchor),height:village.heightAt(p.x,p.z)};
      assert.ok(candidates([t],hero,{clearLine:env.clearLine!,deepWater:()=>false}).length);
      assert.ok(life.use(t.id,p));
      village.step(1,p);
      assert.equal(env.gateOpen!(id),want);
    }
    function route(){
      guide.sync(p,street,now+=1000);
      guide.advance(Infinity);
      follow(guide.points);
      guide.sync(p,street,now+=200);
    }

    toggle(true);
    follow([p,place(0,-1.45),place(.84,-1.45)]);
    toggle(false);
    follow([p,place(-1.2,-1.06)]);
    toggle(true);
    if(id===66)follow([p,place(-2.04,-1.69)]); // Out of reach of the pull.
    assert.ok(!canWalk(env,p,street));
    assert.deepEqual(finish(footpath(env,p,street,1)).points,[],'respect a spent search budget');
    route();
    assert.equal(guide.gate,id);
    assert.equal(guide.hint,'Feche a porta');
    toggle(false);
    route();
    assert.equal(guide.gate,id);
    assert.equal(guide.hint,'Abra a porta');
    toggle(true);
    route();
    assert.equal(guide.hint,null);
    assert.ok(distance(p,street)<1e-6);
  }
});

test('stepping away from the rear pull restores the walking cue before asking to close',()=>{
  const {env,village,home}=household(66),life=new Household(village);
  village.restore([home.id]);
  const point=(x:number,z:number)=>buildingPoint(home.plan,home.gate.x+x,home.plan.d/2+z);
  const spot=point(-1.2,-1.06),far=point(-2.04,-1.69),street=doorPin(home);
  const guide=new WalkingGuide(env);
  assert.ok(canWalk(env,spot,far));
  guide.sync(spot,street,0);guide.advance(Infinity);
  assert.equal(guide.hint,'Feche a porta');
  assert.equal(guide.points.length,1);
  assert.ok(!life.targets(far).some(t=>t.id==='door:66'));
  guide.sync(far,street,300);guide.advance(Infinity);
  assert.equal(guide.hint,null);
  traversable(env,guide.points);
  const near=guide.points.at(-1)!;
  assert.ok(life.targets(near).some(t=>t.id==='door:66'));
  guide.sync(near,street,600);
  assert.equal(guide.hint,'Feche a porta');
});
