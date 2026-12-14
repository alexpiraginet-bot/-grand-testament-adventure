import {test} from 'node:test';
import assert from 'node:assert/strict';
import {MOTION,Traversal,type Drive,type Walker,type TravelSpace} from '../src/traversal.ts';
import {BODY_HEIGHT} from '../src/village-physics.ts';
import {SafeFooting} from '../src/safe-footing.ts';

const idle:Drive={x:0,z:0,jump:false,run:false};
const run:Drive={...idle,x:1,run:true};
const leap={...idle,jump:true};
const free:TravelSpace={support:()=>2,ceiling:()=>Infinity,move:(p,x,z)=>({x:p.x+x,z:p.z+z})};
function pilot(space:TravelSpace=free,initial=space.support(0,0,0,true)){
  const body:Walker={pos:{x:0,z:0},heading:0},m=new Traversal();
  m.reset(body.pos,initial);
  const step=(dt:number,drive:Drive=idle)=>m.update(dt,body,drive,space);
  return {body,m,step};
}
const close=(a:number,b:number,epsilon=.005)=>assert.ok(Math.abs(a-b)<=epsilon,a+' != '+b);

test('jump height, take-off, touchdown and braking are stable from 12 to 144 Hz',()=>{
  const distances:number[]=[];
  for(const hz of [12,14,20,30,45,60,90,120,144]){
    const {m,step,body}=pilot();
    let peak=0,landed=0;
    for(let i=0;i<hz*2;i++){
      step(1/hz,{...run,jump:i===Math.round(.5*hz)});
      peak=Math.max(peak,m.y-2);
      if(m.landed>0)landed++;
    }
    close(peak,MOTION.launch**2/(2*MOTION.gravity),.013);
    assert.equal(landed,1);assert.equal(m.diagnostics().jumps,1);
    assert.ok(m.standing);assert.equal(m.y,2);
    const start=body.pos.x;
    for(let i=0;i<hz;i++)step(1/hz);
    distances.push(body.pos.x);assert.ok(body.pos.x>start+.38&&body.pos.x<start+.45);
    assert.equal(m.vx,0);
  }
  assert.ok(Math.max(...distances)-Math.min(...distances)<.02);
});

test('early and late input work once each, arbitrary double jumps do not',()=>{
  const cliff={...free,support:(x:number)=>x>.44?1:2};
  const {m,step}=pilot(cliff);
  for(let n=0;n<40&&!m.airborne;n++)step(1/60,run);
  assert.equal(m.diagnostics().falls,1);step(.052,run);step(1/60,{...run,jump:true});
  assert.ok(m.vy>4);assert.equal(m.diagnostics().jumps,1);
  step(.19,leap);step(.22);assert.equal(m.diagnostics().jumps,1);
  for(let n=0;n<80&&m.y>1.35;n++)step(1/60);
  assert.ok(m.airborne&&m.vy<0);
  step(1/60,leap);step(.08);
  assert.equal(m.diagnostics().jumps,2);assert.ok(m.vy>0);
  const late=pilot(cliff);
  while(!late.m.airborne)late.step(.05,run);
  late.step(.17);late.step(.05,leap);assert.ok(late.m.vy<0);
});

test('hard fall uses gravity, capped impact, and a single landing',()=>{
  const {m,step}=pilot(free,13);
  step(.18);close(m.y,13-.5*MOTION.gravity*.18**2);
  assert.ok(m.airborne&&m.vy<0);
  let land=0;
  for(let i=0;i<60;i++){step(.05);land+=m.landed;}
  assert.equal(m.ground,2);close(m.y,2);assert.equal(m.diagnostics().impact,11);
  assert.equal(m.diagnostics().landings,1);assert.equal(land,1);assert.equal(m.land,0);
});

test('a low lintel prevents penetration, load reduces jump and a wall cancels horizontal momentum',()=>{
  const {step,m}=pilot({...free,ceiling:()=>2+BODY_HEIGHT+.32});
  let high=0;for(let i=0;i<64;i++){step(1/60,i?idle:leap);high=Math.max(m.y,high);}
  close(high,2.32);assert.ok(m.standing);
  const low=pilot({...free,ceiling:()=>2+BODY_HEIGHT+.025});
  low.step(.05,leap);assert.equal(low.m.diagnostics().jumps,0);
  const jar=pilot();jar.step(.01,{...leap,loaded:true});assert.ok(jar.m.vy>3.5&&jar.m.vy<4);
  const w=pilot({...free,move:(p,dx,dz)=>({x:Math.min(.8,p.x+dx),z:p.z+dz})});
  for(let i=0;i<24;i++)w.step(.08,run);
  assert.equal(w.body.pos.x,.8);close(w.m.vx,0);w.step(.05,{...run,x:-1});assert.ok(w.m.vx<0);
});

test('swimming follows crests, resists surface chatter, boosts once and wades ashore',()=>{
  let floor=-.89,wave=0;
  const {m,step,body}=pilot({...free,support:()=>floor,wave:()=>wave});
  assert.equal(m.mode,'wade');
  floor=-.98;step(.05);assert.ok(m.swimming);
  floor=-.865;step(.05);assert.ok(m.swimming);
  floor=-.81;step(.05);assert.ok(m.standing);
  for(let n=0;n<200;n++){
    floor=Math.max(-7,floor-.015);wave=.082*Math.sin(n*.05);
    step(.025);
    if(floor< -1.35)close(m.y,-MOTION.waterline+wave,.03);
  }
  assert.ok(m.swimming);assert.equal(m.diagnostics().falls,0);
  step(.02,leap);assert.ok(m.kick);step(.08,leap);assert.ok(!m.kick);
  const paused=m.diagnostics();
  step(0,leap);step(NaN);assert.equal(m.stroke,paused.stroke);assert.equal(m.diagnostics().boost,paused.boost);
  for(let n=0;n<60;n++)step(.02);
  assert.ok(body.pos.z<-.44);step(.05,leap);assert.equal(m.diagnostics().kicks,2);
  for(let n=0;n<170;n++){floor=Math.min(.2,floor+.05);step(.025);}
  assert.ok(m.standing&&!m.wet&&!m.swimming);assert.equal(m.swim,0);close(m.y,.2);
});

test('a flight on a moving grating inherits heave and lands once on its new elevation',()=>{
  for(const hz of [12,30,60,144]){
    const {m,body}=pilot();
    let peak=0,floor=0;
    for(let i=0;i<hz*3;i++){
      floor=.46+.06*Math.sin(3.3*i/hz);
      body.pos.x=4.2*i/hz;body.pos.z=Math.sin(i/hz);
      m.ride(1/hz,body,floor,i===hz);
      peak=Math.max(peak,m.y-floor);
      assert.ok(m.y>=floor-.0002);
    }
    assert.ok(peak>.75&&peak<1.15);
    assert.equal(m.diagnostics().landings,1);assert.equal(m.diagnostics().jumps,1);
    assert.equal(m.y,floor);assert.ok(m.standing);
  }
});

test('recovery rechecks live obstructions and walks backwards through unique points',()=>{
  const trail=new SafeFooting(),clear=()=>true;
  const who={pos:{x:0,z:0},heading:1};
  for(let i=0;i<75;i++){who.pos.x=i;trail.remember(who,'magdala',clear);}
  assert.equal(trail.size,36);assert.equal(trail.latest?.pos.x,74);
  who.pos.x=79;
  const end=trail.retreat(who.pos,p=>p.x<70);
  assert.equal(end?.pos.x,68);assert.equal(end?.port,'magdala');
  const earlier=trail.retreat(end!.pos,clear);
  assert.equal(earlier?.pos.x,66);
  earlier!.pos.x=-1;
  assert.equal(trail.latest?.pos.x,66);
  assert.equal(trail.retreat(who.pos,()=>false),null);
  trail.reset();assert.equal(trail.latest,null);assert.equal(trail.retreat(who.pos,clear),null);
});

test('a long drop absorbs speed without damage, a forced fall or an input lock',()=>{
  for(const hz of [14,30,60,120]){
    const {m,step}=pilot(free,7.5);
    for(let i=0;i<hz*2&&!m.landed;i++)step(1/hz,run);
    assert.ok(m.standing&&m.landed===1&&m.vx<3.1&&m.vx>0);
    const compressed=m.diagnostics().recovery;
    assert.ok(compressed>.85);
    step(0,leap);close(m.diagnostics().recovery,compressed);
    step(.084,{...run,x:-1});
    assert.ok(m.vx<1,'can brake on a heavy landing');
    for(let i=0;i<hz;i++)step(1/hz,run);
    assert.equal(m.diagnostics().recovery,0);close(m.vx,5.2);
    step(1/hz,leap);assert.ok(m.airborne);
  }
});
test('a normal jump keeps its speed and deep water absorbs a drop',()=>{
  const level=pilot();
  for(let i=0;i<110;i++)level.step(1/60,{...run,jump:i===18});
  assert.equal(level.m.diagnostics().landings,1);
  assert.equal(level.m.diagnostics().recovery,0);close(level.m.vx,5.2);
  const lake=pilot({...free,support:()=>-6},7.5);
  for(let i=0;i<130&&!lake.m.swimming;i++)lake.step(1/60,run);
  assert.ok(lake.m.swimming);assert.equal(lake.m.diagnostics().recovery,0);assert.equal(lake.m.land,0);
});

test('boarding ends the shore update on the seat, with no spurious fall for the residual frame',()=>{
  for(const hz of [4,10,14,15,24,30,60,120,144]){
    for(const vessel of [6,7,22,25]){
      let transfers=0,probes=0;
      const seat={x:.17,z:-1.75},floor=vessel===25?.28:.59;
      const {body,m,step}=pilot({...free,support:()=>{if(transfers)probes++;return -4;},
        ledge:()=>({boat:true,point:seat,edge:{x:0,z:-.42},floor,top:floor+.18,heading:0,vessel}),
        climbEnd:()=>{transfers++;}});
      step(1/hz,leap);
      for(let n=0;!transfers&&n<2*hz;n++)step(1/hz,run);
      assert.equal(transfers,1);
      assert.equal(probes,0);
      assert.equal(m.mode,'ground');
      assert.deepEqual(body.pos,seat);
      assert.equal(m.diagnostics().falls,0);assert.equal(m.diagnostics().climbs,1);
      close(m.y,floor);close(m.vy,0);
      m.ride(1/hz,body,floor+.015,false);
      assert.ok(m.standing&&!m.airborne);close(m.y,floor+.015);
      assert.equal(m.diagnostics().falls,0);assert.equal(m.diagnostics().landings,0);
    }
  }
});

test('8 · one shortened stride at a low riser while running; no input lock, false fall or extra jump',()=>{
  for(const hz of [15,30,60,120,144]){
    const stairs={...free,support:(x:number)=>2+(x>1.75?.16:0)+(x>2.04?.16:0)};
    const {step,m}=pilot(stairs);
    let lowest=MOTION.runSpeed as number,peak=0,start=-1;
    for(let i=0;i<hz*2;i++){
      step(1/hz,run);
      if(m.tripped)start=i;
      if(m.stumble){peak=Math.max(peak,m.stumble);lowest=Math.min(lowest,m.vx);}
      if(start>=0&&i-start>.31*hz)assert.equal(m.stumble,0);
      assert.equal(m.airborne,false);
    }
    const d=m.diagnostics();
    assert.equal(d.stumbles,1);assert.equal(d.caughtOn,'step');
    assert.equal(d.falls+d.jumps+d.landings,0);
    assert.ok(peak>.65&&lowest>1.7&&lowest<4.3);
    close(m.vx,MOTION.runSpeed,1e-10);
    const walk=pilot(stairs);
    for(let i=0;i<hz;i++)walk.step(1/hz,{...run,run:false});
    assert.equal(walk.m.diagnostics().stumbles,0);
    const turning=pilot(stairs);
    for(let i=0;i<hz&&!turning.m.tripped;i++)turning.step(1/hz,run);
    assert.equal(turning.m.tripped,true);
    turning.step(1/hz,{...run,x:0,z:1,jump:true});
    assert.ok(turning.m.leap&&turning.m.vy>0&&turning.m.vz>0);
    assert.equal(turning.m.stumble,0);
  }
});

test('8 · a heavy contact costs less than a third of a second and allows reversing immediately',()=>{
  const {step,m}=pilot();
  step(.23,run);
  assert.ok(m.catchStep('load',m.vx));
  assert.equal(m.catchStep('load',m.vx),false);
  const before=m.vx;
  step(.075,{...run,x:-1});
  assert.ok(m.vx<before-1&&m.stumble>.8);
  step(.23,{...run,x:-1});
  assert.ok(m.vx<0);assert.equal(m.stumble,0);
  assert.equal(m.diagnostics().stumbles,1);
  const swimming=pilot({...free,support:()=>-3});
  swimming.step(.2,run);
  assert.equal(swimming.m.catchStep('load',5),false);
  assert.equal(swimming.m.diagnostics().stumbles,0);
});
