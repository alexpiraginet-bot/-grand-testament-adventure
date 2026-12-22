import assert from 'node:assert/strict';
import {test} from 'node:test';
import {world} from '../tools/region-fixture.ts';
import {BODY_HEIGHT} from '../src/village-physics.ts';
import {localPoint} from '../src/dwelling-plan.ts';
import {PARAPET,registerRoofAccess,roofLadders,type RoofPoint} from '../src/roof-access.ts';
import {roofCrossings,roofLanes,type RoofLane} from '../src/roof-crossings.ts';
import {RoofRun} from '../src/roof-run.ts';
import {aboveStreet} from '../src/roof-visit.ts';
import {Traversal,type Drive,type TravelSpace} from '../src/traversal.ts';
import type {Vec2} from '../src/missions.ts';

const {city,physics,bodyBlocked}=world();
physics.addMarketCovers(city.market);
for(const t of city.work)physics.addBody(t.box);
const ladders=roofLadders(city.homes,physics),lanes=roofLanes(ladders);
registerRoofAccess(physics,ladders);
const space:TravelSpace={
  move:(p,x,z,y,s)=>physics.moveBody(p,x,z,y,s,bodyBlocked),
  support:physics.supportAt.bind(physics),ceiling:physics.ceilingAt.bind(physics),
};
const clear=(p:RoofPoint)=>!physics.cameraSolid(p.x,p.y+.9,p.z,.28)&&aboveStreet(physics,p,p.y);
const slowClock=[.25,.012,.047,.179,.001,.231,.08,.135];
const idle:Drive={x:0,z:0,run:false,jump:false};
const speed=(m:Traversal)=>Math.hypot(m.vx,m.vz);
function start(lane:RoofLane,side=0){
  const {from:l,to:r}=lane;
  const p={x:l.end.x-side*l.dz,z:l.end.z+side*l.dx};
  const body={pos:p,heading:Math.atan2(l.dx,-l.dz)},m=new Traversal();
  const dx=r.end.x-p.x,dz=r.end.z-p.z,len=Math.hypot(dx,dz);
  const run={x:dx/len,z:dz/len,run:true,jump:false};
  const along=(q:Vec2=p)=>(q.x-l.end.x)*l.dx+(q.z-l.end.z)*l.dz;
  m.reset(p,physics.supportAt(p.x,p.z,l.end.y,true),false);
  const step=(dt:number,drive:Drive)=>m.update(dt,body,drive,space);
  return {p,m,along,run,step};
}
function stopped(home:number,p:Vec2,m:Traversal){
  const h=city.homes[home],roof=h.roofs[0],q=localPoint(h.plan,p.x,p.z);
  assert.equal(physics.at(p.x,p.z)?.id,home);
  assert.ok(m.standing&&!m.wet&&speed(m)<.04);
  assert.ok(Math.abs(m.y-h.plan.y-roof.top)<.001);
  assert.ok(roof.w/2-Math.abs(q.x-roof.x)>.80&&roof.d/2-Math.abs(q.z-roof.z)>.80);
}

test('every charted crossing is reversible, surveyed on the actual roof and unique across six towns',()=>{
  const links=roofCrossings(ladders);
  assert.equal(links.size,132);
  assert.equal(links.size,lanes.length);
  for(const town of city.towns)assert.ok(town.homes.some(h=>links.has(h.id)),town.id);
  assert.equal(links.get(337),338);assert.equal(links.get(396),397);
  for(const {from:a,to:b,lip} of lanes){
    assert.equal(links.get(a.home),b.home);
    assert.equal(links.get(b.home),a.home);
    // From 69 cm inside the near wall to the 30 cm radius contacting
    // the 24 cm coping whose centre is 11.5 cm from the far wall.
    assert.ok(Math.abs(city.homes[a.home].plan.w-1.225-lip)<.001);
    assert.equal(roofCrossings([a]).size,0);
    assert.equal(roofCrossings([a,b,b]).size,0);
    const run=new RoofRun([a,b]);
    const {p,m}=start({from:a,to:b,lip});
    assert.equal(run.available(p,m),a);
  }
});

test('a removed, rescaled or shifted landing cannot appear on the chart or initiate a crossing',()=>{
  const lane=lanes.find(l=>l.from.home>=434)!;
  const {from:a,to:b}=lane,{p,m}=start(lane);
  for(const other of [a,{...b,dx:1.2*b.dx,dz:1.2*b.dz},
    {...b,end:{...b.end,y:b.end.y+.26},rise:b.rise+.26},
    {...b,x:b.x+.35,end:{...b.end,x:b.end.x+.35}},
    {...b,x:NaN}]){
    assert.equal(roofCrossings([a,other]).size,0);
    assert.equal(new RoofRun([a,other]).begin(p,m,a.id),false);
  }
});

test('cross both ways under manual control and with assistance, clearing pedestrians and stopping inside the receiving roof',()=>{
  for(const lane of lanes)for(const assist of [false,true]){
    const {from,to,lip}=lane;
    const {p,m,step,run,along}=start(lane,assist?.39:0);
    const guide=new RoofRun([from,to],clear);
    const tag=from.home+' to '+to.home+' / '+(assist?'assisted':'manual');
    if(assist)assert.ok(guide.begin(p,m,from.id),tag);
    let flight=0,launches=0,impulses=0,landings=0;
    for(let i=0;i<180;i++){
      const dt=assist?slowClock[i%slowClock.length]:1/30;
      let used=0,event=false;
      function pilot(h:number,drive:Drive){
        assert.ok(!event,'split after an impulse');
        if(drive.jump){
          assert.ok(m.standing&&speed(m)>5.1&&Math.abs(m.y-from.end.y-PARAPET)<.01);
          launches++;
        }
        if(launches)flight+=h;
        const before=m.diagnostics().landings;
        used+=h;step(h,drive);
        if(m.leap)impulses++;
        // One long frame can hold both the coping and slab contacts.
        const contacts=m.diagnostics().landings-before;
        assert.equal(m.landed>0,contacts>0);
        landings+=contacts;
        event=m.leap||m.landed>0;
        assert.ok(m.y-physics.heightAt(p.x,p.z)>BODY_HEIGHT+.50,tag);
      }
      if(assist)guide.update(p,m,dt,pilot);
      else pilot(dt,flight>=.92?idle:{...run,jump:!launches&&along()>=lip+.25});
      assert.ok(Math.abs(used-dt)<1e-8,tag);
      if(assist?!guide.active:launches&&m.standing&&speed(m)<.04)break;
    }
    if(assist)assert.equal(guide.diagnostics().phase,'arrived',tag);
    assert.equal(launches,1,tag);assert.equal(impulses,1,tag);
    assert.ok(landings>=1&&landings===m.diagnostics().landings,tag);
    stopped(to.home,p,m);
  }
});

test('a new obstacle at head or shin height cancels takeoff and the runner steps away from the edge',()=>{
  for(const lane of lanes){
    const {from,to,lip}=lane,{p,m,step,along}=start(lane);
    let level=1;
    const clearLanding=(q:RoofPoint)=>{
      const d=along(q)-lip;
      return d<5.5||d>6.25||!level||level*(q.y-to.end.y)<.50;
    };
    const guide=new RoofRun([from,to],clearLanding);
    assert.equal(guide.available(p,m),null);
    level=-1;assert.equal(guide.begin(p,m,from.id),false);
    level=0;assert.ok(guide.begin(p,m,from.id));
    let retreat=false;
    for(let i=0;i<64&&guide.active;i++)guide.update(p,m,.25,(h,drive)=>{
      assert.ok(!drive.jump);
      step(h,drive);
      if(along()>lip+.16)level=1;
      if(m.vx*from.dx+m.vz*from.dz<-.4)retreat=true;
      assert.ok(along()<lip+.69&&m.y>=from.end.y-.001);
    });
    assert.ok(retreat&&guide.diagnostics().phase==='blocked');
    assert.ok(lip-along()>.45&&m.diagnostics().jumps===0);
    stopped(from.home,p,m);
  }
});

test('pause and manual takeover during a withdrawal never teleport the body or invent a jump',()=>{
  const lane=lanes.find(l=>l.from.home>=434)!;
  const {from,to,lip}=lane,{p,m,step,along}=start(lane);
  let blocked=false;
  const guide=new RoofRun([from,to],q=>!blocked||along(q)<lip+4);
  assert.ok(guide.begin(p,m,from.id));
  for(let i=0;i<240&&guide.diagnostics().phase!=='retreat';i++){
    guide.update(p,m,1/60,(h,d)=>{step(h,d);blocked||=along()>lip+.12;});
  }
  assert.equal(guide.diagnostics().phase,'retreat');
  const before={...p,...m.diagnostics()};
  guide.update(p,m,0,()=>assert.fail('movement during pause'));
  guide.cancel();
  guide.update(p,m,.2,()=>assert.fail('movement after cancel'));
  assert.deepEqual({...p,...m.diagnostics()},before);
  assert.equal(guide.diagnostics().phase,'cancelled');
  for(let i=0;i<20;i++)step(1/60,idle);
  assert.ok(m.standing&&m.diagnostics().jumps===0);
});


test('another occupant behind the runner delays the retreat without being pushed',()=>{
  const lane=lanes.find(l=>l.from.home>=434)!;
  const {from,to,lip}=lane,{p,m,step,along}=start(lane);
  let blocked=false,behind=false,back=false;
  const guide=new RoofRun([from,to],q=>{
    const d=along(q)-lip;
    if(blocked&&d>3)return false;
    return !(behind&&d<0&&d>-.55);
  });
  assert.ok(guide.begin(p,m,from.id));
  for(let i=0;i<240&&guide.diagnostics().phase!=='retreat';i++){
    guide.update(p,m,1/60,(h,d)=>{
      step(h,d);
      if(along()>lip+.12)blocked=behind=true;
    });
  }
  assert.ok(blocked&&behind);
  for(let i=0;i<26;i++)guide.update(p,m,1/60,(h,d)=>{
    assert.equal(d.x,0);assert.equal(d.z,0);
    step(h,d);
  });
  assert.ok(guide.active&&speed(m)<.04&&m.standing);
  behind=false;
  for(let i=0;i<120&&guide.active;i++)guide.update(p,m,1/60,(h,d)=>{
    step(h,d);
    if(along()<lip)back=true;
  });
  assert.ok(back&&!guide.active&&m.diagnostics().jumps===0);
  stopped(from.home,p,m);
});
