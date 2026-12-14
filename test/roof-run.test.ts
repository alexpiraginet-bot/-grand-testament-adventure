import assert from 'node:assert/strict';
import {test} from 'node:test';
import {boxes,homes,stations,terrain} from '../tools/quarter/fixture.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {PARAPET,registerRoofAccess,roofLadders,type RoofLadder} from '../src/roof-access.ts';
import {RoofAscent} from '../src/roof-ascent.ts';
import {RoofRun} from '../src/roof-run.ts';
import {localPoint} from '../src/dwelling-plan.ts';
import {Traversal,type Drive} from '../src/traversal.ts';

function town(){
  const physics=new VillagePhysics(terrain,homes,boxes.slice(homes.length));
  physics.addMarketCovers(stations);
  const ladders=roofLadders(homes,physics);
  registerRoofAccess(physics,ladders);
  const world={support:physics.supportAt.bind(physics),ceiling:physics.ceilingAt.bind(physics),
    move:physics.moveBody.bind(physics)};
  return {physics,ladders,world};
}
const {physics,ladders,world}=town();
const pairs=[[337,338],[338,337],[396,397],[397,396]];
const ladder=(id:number)=>ladders.find(l=>l.home===id)!;
const idle:Drive={x:0,z:0,run:false,jump:false};
function spawn(l:RoofLadder,d=0,side=0){
  const p={x:l.end.x+l.dx*d-l.dz*side,z:l.end.z+l.dz*d+l.dx*side};
  const body={pos:p,heading:Math.atan2(l.dx,-l.dz)};
  const m=new Traversal();
  m.reset(p,physics.supportAt(p.x,p.z,l.end.y,true),false);
  return {body,p,m};
}

test('offer only the four measured, level, quiet starts and require an explicit action',()=>{
  const run=new RoofRun(ladders);
  for(const l of ladders){
    const {p,m}=spawn(l);
    const allowed=pairs.some(([home])=>home===l.home);
    assert.equal(run.available(p,m),allowed?l:null);
    assert.equal(run.begin(p,m,-1),false);
    run.update(p,m,.1,()=>assert.fail('automatic start'));
    assert.equal(run.active,false);
    if(!allowed)continue;
    for(const [d,s] of [[.46,0],[0,-.52],[-.25,0],[-.4,.13]]){
      const other=spawn(l,d,s);
      assert.equal(run.available(other.p,other.m),null);
    }
    m.reset(p,l.end.y-3,false);assert.equal(run.available(p,m),null);
    m.reset(p,l.end.y,false);
    m.update(.04,{pos:p,heading:0},{...idle,x:1},world);
    assert.equal(run.available(p,m),null);
    m.update(.04,{pos:p,heading:0},{...idle,jump:true},world);
    assert.equal(run.available(p,m),null);
  }
  const l=ladder(337),{p,m}=spawn(l);
  assert.equal(new RoofRun([l]).available(p,m),null);
  const dest=ladder(338);
  assert.equal(new RoofRun([l,{...dest,end:{...dest.end,y:dest.end.y+1}}]).available(p,m),null);
});

test('drive the real runner across both alleys from the landing and its edges, preserving impulses',()=>{
  const starts=[[0,0],[0,.4],[0,-.4],[.41,0],[-.125,0],[-.11,.39],[-.11,-.39],[.29,.29],[.29,-.29]];
  const clocks=[[1/14],[1/30],[1/60],[1/120],[.25],[.018,.237,.055,.002,.091,.035,.162,.25]];
  for(const [from,to] of pairs){
    const l=ladder(from),dest=ladder(to),home=homes.find(h=>h.id===to)!;
    const climb=new RoofAscent(ladders,physics);
    assert.ok(climb.start(l.start,0,l.id));
    let end=climb.pose!;
    while(climb.active)end=climb.update(1/30)!;
    assert.ok(Math.hypot(end.x-l.end.x,end.y-l.end.y,end.z-l.end.z)<1e-6);
    for(const [d,s] of starts)for(const clock of clocks){
      const run=new RoofRun(ladders),{p,m,body}=spawn(l,d,s);
      const tag=from+' / '+d+' / '+s+' / '+clock.join(',');
      assert.ok(run.begin(p,m,l.id),tag);
      let frames=0,leaps=0,lands=0,launches=0;
      while(run.active&&frames<600){
        const dt=clock[frames++%clock.length];
        let used=0,impulse=false;
        run.update(p,m,dt,(h,drive)=>{
          assert.ok(!impulse,'an extra manual call would clear the event');
          if(drive.jump){
            assert.ok(m.standing&&Math.abs(m.y-l.end.y-PARAPET)<.01,tag);
            assert.ok(Math.hypot(m.vx,m.vz)>5.1);
            launches++;
          }
          used+=h;
          m.update(h,body,drive,world);
          impulse=m.leap||m.landed>0;
        });
        assert.ok(Math.abs(used-dt)<1e-8,tag);
        if(m.leap)leaps++;
        if(m.landed)lands++;
      }
      assert.equal(run.diagnostics().phase,'arrived',tag+' '+JSON.stringify({...p,y:m.y}));
      assert.equal(run.diagnostics().crossings,1);
      assert.equal(launches,1);assert.equal(leaps,1);assert.ok(lands>=1);
      assert.equal(m.diagnostics().jumps,1);assert.equal(m.diagnostics().landings,lands);
      assert.ok(m.standing&&Math.abs(m.y-dest.end.y)<.01);
      assert.ok(Math.hypot(m.vx,m.vz)<.04);
      assert.equal(physics.at(p.x,p.z)?.id,to);
      const r=home.roofs[0],q=localPoint(home.plan,p.x,p.z);
      assert.ok(r.w/2-Math.abs(q.x-r.x)>.65&&r.d/2-Math.abs(q.z-r.z)>.65,tag);
    }
  }
});

test('freeze on pause and release immediately on manual cancellation, even in the air',()=>{
  const l=ladder(396);
  for(const midAir of [false,true]){
    const {body,m,p}=spawn(l),run=new RoofRun(ladders);
    assert.ok(run.begin(p,m,l.id));
    for(let i=0;i<(midAir?19:5);i++)run.update(p,m,.1,(h,drive)=>m.update(h,body,drive,world));
    assert.equal(m.airborne,midAir);
    const state=run.diagnostics();
    run.update(p,m,0,()=>assert.fail());
    assert.deepEqual(run.diagnostics(),state);
    run.cancel();
    run.update(p,m,.1,()=>assert.fail('manual control not returned'));
    assert.equal(run.active,false);
    assert.equal(m.airborne,midAir);
    assert.equal(run.diagnostics().crossings,0);
  }
});

test('veto occupied landings on offer, on acceptance and at take-off, leaving room to brake',()=>{
  for(const [from] of pairs)for(const dt of [1/14,.25]){
    const l=ladder(from),{p,m,body}=spawn(l);
    let block=false;
    const run=new RoofRun(ladders,q=>{
      const d=(q.x-l.end.x)*l.dx+(q.z-l.end.z)*l.dz;
      return !block||d<11.4||d>12.0;
    });
    assert.equal(run.available(p,m),l);
    block=true;
    assert.equal(run.available(p,m),null);
    assert.equal(run.begin(p,m,l.id),false);
    block=false;
    assert.ok(run.begin(p,m,l.id));
    for(let i=0;run.active&&i<60;i++)run.update(p,m,dt,(h,drive)=>{
      assert.equal(drive.jump,false);
      m.update(h,body,drive,world);
      if(m.y>l.end.y+.2)block=true;
    });
    assert.equal(run.diagnostics().phase,'blocked');
    for(let i=0;i<12;i++)m.update(1/30,body,idle,world);
    assert.equal(m.standing,true,from+' / '+dt);
    assert.equal(m.diagnostics().jumps,0);
    assert.ok(m.y>=l.end.y-.01);
  }
});

test('do not trigger on a false curb, a wall or a missing piece of coping',()=>{
  for(const height of [PARAPET,1.6,0]){
    const {physics,ladders,world}=town(),l=ladder(337),{body,p,m}=spawn(l);
    if(height)physics.addBody({x:l.end.x+2*l.dx,z:l.end.z+2*l.dz,
      rot:0,hx:.16,hz:.88,bottom:l.end.y,top:l.end.y+height});
    else{
      const plain=new VillagePhysics(terrain,homes,[]);
      world.support=plain.supportAt.bind(plain);world.move=plain.moveBody.bind(plain);
    }
    const run=new RoofRun(ladders);
    assert.ok(run.begin(p,m,l.id));
    for(let i=0;run.active&&i<100;i++)run.update(p,m,1/30,(h,drive)=>{
      assert.equal(drive.jump,false);
      m.update(h,body,drive,world);
    });
    assert.equal(run.active,false);
    assert.equal(m.diagnostics().jumps,0);
    assert.equal(run.diagnostics().crossings,0);
  }
});

test('honour static clearance and relinquish a route if the body is moved off it',()=>{
  for(const [from] of pairs)for(const nudge of [false,true]){
    const l=ladder(from),{p,m,body}=spawn(l);
    body.heading+=Math.PI;
    const run=new RoofRun(ladders,q=>!physics.cameraSolid(q.x,q.y+.9,q.z,.28));
    assert.ok(run.begin(p,m,l.id));
    let calls=0;
    for(let i=0;run.active&&i<60;i++){
      if(nudge&&i===10){p.x+=.12*l.dx;p.z+=.12*l.dz;}
      run.update(p,m,.1,(h,drive)=>{
        m.update(h,body,drive,world);
        if(drive.jump)calls++;
      });
    }
    assert.equal(run.diagnostics().phase,nudge?'lost':'arrived');
    assert.equal(calls,nudge?0:1);
  }
});
