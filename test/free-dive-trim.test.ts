import assert from 'node:assert/strict';
import {test} from 'node:test';
import {readFileSync} from 'node:fs';
import {FreeDive} from '../src/free-dive.ts';
import {MOTION,Traversal,type TravelSpace} from '../src/traversal.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {lakeSampler} from '../src/lake-surface.ts';
import {DIVE_PIN} from '../src/worldmap-dive.ts';
import {anchorOffer} from '../src/anchor-story.ts';

const origin={x:0,z:0},open=()=>true;
const close=(x:number,y:number,eps=1e-7)=>assert.ok(Math.abs(x-y)<eps,`${x} vs ${y}`);
const rates=[4,14,30,60,120,144];
function wait(d:FreeDive,time:number,hz:number,p=origin){
  for(let i=0;i<time*hz;i++)d.update(p,1/hz);
}

test('zero trim, including opposed buttons, keeps the original automatic trajectory',()=>{
  const d=new FreeDive(()=>-10,open);
  assert.equal(d.setTrim(-1),false);
  assert.ok(d.start(origin));
  // Offset, speed and pitch from the pre-trim controller at 120 Hz.
  const reference=new Map([
    [60,[.43092708333,1.68,.56647774674]],
    [360,[4.63092708333,1.68,.73999999875]],
    [840,[6.44185448377,.04450301538,.01744224738]],
    [3360,[6.47191854629,-.09283472358,-.02105730342]],
  ]);
  for(let i=1;i<=3360;i++){
    d.setTrim(1-1);d.update(origin,1/120);
    assert.equal(d.manual,false);
    const ref=reference.get(i);
    if(ref){
      close(d.offset,ref[0]);close(d.diagnostics().rate,ref[1]);close(d.pitch,ref[2]);
    }
  }
  assert.equal(d.diagnostics().reason,'time');
});

test('partial rise, braking, buoyant hold, second descent and release back to the bed at 4–144 Hz',()=>{
  for(const hz of rates){
    const d=new FreeDive(()=>-10,open);
    d.start(origin);wait(d,5,hz);
    assert.ok(d.setTrim(-1));
    wait(d,2,hz);
    assert.ok(d.manual&&d.pitch<-.31&&!d.rising);
    const at=d.offset,hold=d.diagnostics().trimTarget;
    assert.ok(at>4.1&&at<4.3&&hold<at);
    d.setTrim(1-1);
    const before=d.diagnostics();
    for(const dt of [0,-1,NaN,Infinity])d.update(origin,dt);
    for(let j=0;j<7;j++)d.canMove(.05,.01,origin);
    assert.deepEqual(d.diagnostics(),before);
    wait(d,1,hz);
    assert.ok(at-d.offset>.18&&at-d.offset<.34);
    let high=0,low=10;
    for(let i=0;i<hz*2;i++){
      d.setTrim(0);d.update(origin,1/hz);
      high=Math.max(high,d.offset);low=Math.min(low,d.offset);
      close(d.offset,hold,.04);
      assert.ok(Math.abs(d.diagnostics().rate)<.06);
    }
    assert.ok(high-low>.01&&high-low<.07);
    d.setTrim(.5);wait(d,1,hz);
    close(d.diagnostics().trimTarget-hold,.63);
    assert.ok(d.pitch>.18);
    d.setTrim(NaN);assert.equal(d.diagnostics().trim,0);
    wait(d,1,hz);close(d.offset,hold+.63,.04);
    const previous=d.offset;
    assert.ok(d.resumeBed());assert.ok(!d.manual&&!d.resumeBed());
    assert.equal(d.offset,previous);
    close(d.remaining,16);
    wait(d,3,hz);
    assert.ok(d.offset>6.3&&!d.manual);
  }
});

test('the surface and the bed bound manual travel, including reversal and a fresh dive',()=>{
  for(const hz of rates){
    const d=new FreeDive(()=>-10,open);
    d.start(origin);d.setTrim(-100);
    assert.equal(d.diagnostics().trim,-1);
    wait(d,2,hz);
    close(d.offset,.74,.04);assert.equal(d.blend,1);
    d.setTrim(100);assert.equal(d.diagnostics().trim,1);
    wait(d,6,hz);
    close(d.offset,6.465,.04);
    for(const a of [-1,1,-1]){
      d.setTrim(a);
      for(let j=0;j<2*hz;j++){
        const old=d.diagnostics();
        d.update(origin,1/hz);
        const now=d.diagnostics();
        assert.ok(Math.abs(now.rate-old.rate)*hz<3.451);
        assert.ok(now.rate>=-1.98&&now.rate<=1.68);
        assert.ok(now.offset>.65&&now.offset<6.55&&now.blend===1);
      }
    }
    d.reset();
    assert.ok(!d.manual&&!d.active&&d.diagnostics().trimHold===null);
    assert.ok(d.start(origin));wait(d,5,hz);
    assert.ok(!d.manual&&d.offset>6.3);
  }
});

test('a trimmed swimmer anticipates diagonal rises and resumes the held depth beyond the crest',()=>{
  for(const hz of [4,30,120])for(const angle of [0,.76,2.1]){
    const ux=Math.cos(angle),uz=Math.sin(angle),p={x:0,z:0};
    const level=(u:number)=>-Math.min(8.9,3.46+.42*Math.max(0,Math.abs(u-21)-.42));
    const d=new FreeDive((x,z)=>level(x*ux+z*uz),open);
    assert.ok(d.start(p));wait(d,5,hz);
    d.setTrim(1);d.setTrim(0);
    const initial=d.diagnostics().trimHold!;
    let lowest=10;
    // 4.5 m/s on an uphill grade of .42 requires 1.89 m/s of rise.
    // Even the deliberately long probes fit the 1.98 m/s envelope.
    for(let i=0;i<hz*10;i++){
      const x=p.x+ux*4.5/hz,z=p.z+uz*4.5/hz;
      assert.ok(d.canMove(x,z,p),`${hz} Hz, ${angle} rad at ${i}`);
      p.x=x;p.z=z;d.update(p,1/hz);
      const u=x*ux+z*uz,nearest=Math.max(u-1.45,Math.min(21,u+1.45));
      assert.ok(-1.315-d.offset-level(nearest)>=.95);
      lowest=Math.min(lowest,d.offset);
      assert.ok(d.manual&&!d.rising);
      close(d.diagnostics().trimHold!,initial);
    }
    assert.ok(lowest<1.22);
    wait(d,2,hz,p);close(d.offset,initial,.04);
  }
});

test('an abrupt underwater shelf still requires vertical clearance, then permits continued travel',()=>{
  const d=new FreeDive(x=>x<11||x>17?-9:-3.8,open),p={x:0,z:0};
  d.start(p);wait(d,5,120);d.setTrim(1);
  let waits=0;
  for(let i=0;i<16*120&&p.x<23;i++){
    if(d.canMove(p.x+.025,0,p))p.x+=.025;
    else waits++;
    d.update(p,1/120);
    if(p.x>11-1.45&&p.x<17+1.45)assert.ok(-1.315-d.offset+3.8>=.95);
  }
  assert.ok(waits>0&&waits<3*120&&p.x>=23);
  assert.ok(d.manual&&!d.rising);
});

test('manual depth cannot veto an explicit return, a shallow bank, a moving hull or the breath cue',()=>{
  for(const reason of ['manual','time','shallow','obstacle']){
    const p={x:0,z:0};
    let edge=12;
    const d=new FreeDive(x=>reason==='shallow'&&x>6?-2:-9,x=>x<edge);
    d.start(p);wait(d,4,30);d.setTrim(-1);wait(d,1,30);
    assert.ok(d.manual);d.setTrim(1);
    if(reason==='manual')assert.ok(d.rise());
    if(reason==='time')wait(d,23,30);
    if(reason==='shallow')for(let i=0;i<120&&!d.rising;i++){
      if(d.canMove(p.x+.05,0,p))p.x+=.05;
      d.update(p,1/30);
    }
    if(reason==='obstacle'){
      edge=-.65;wait(d,5,30);
      assert.ok(d.rising&&d.offset>=1.49&&d.diagnostics().overhead);
      edge=12;
    }
    assert.ok(!d.manual&&d.rising);
    assert.equal(d.diagnostics().reason,reason);
    assert.equal(d.setTrim(1),false);
    assert.equal(d.resumeBed(),false);
    wait(d,5,30,p);
    assert.ok(!d.active&&d.offset===0&&d.pitch===0);
  }
});

const read=(suffix:string)=>JSON.parse(readFileSync(new URL('../public/world/cafarnaum'+suffix+'.json',import.meta.url),'utf8'));
const terrain=new Terrain(read(''),decodeHeights(read('-heights')));
const physics=new VillagePhysics(terrain,[],[]);
const bed=physics.ground.bind(physics);

test('Capernaum: rise away from the stone, dive to examine it again, turn and kick while submerged',()=>{
  for(const hz of [4,30,120]){
    const d=new FreeDive(bed,open),m=new Traversal(),wave=lakeSampler(terrain,hz<=30);
    const p={x:DIVE_PIN.x,z:DIVE_PIN.z},body={pos:p,heading:Math.PI};
    const anchor={x:-5,z:403,y:bed(-5,403)+.15};
    let time=0;
    const world:TravelSpace={
      support:physics.supportAt.bind(physics),ceiling:physics.ceilingAt.bind(physics),
      move:(p,dx,dz,y,standing)=>physics.moveBody(p,dx,dz,y,standing,(x,z)=>!d.canMove(x,z,p)),
      wave:(x,z)=>wave(x,z,time),
    };
    m.dive=d;m.reset(p,bed(p.x,p.z));assert.ok(d.start(p));
    const offer=()=>anchorOffer(null,{pos:p,bed:anchor,rootY:m.y,diving:true,offset:d.offset,remaining:d.remaining});
    function swim(seconds:number,x=0,z=0,kick=false){
      for(let i=0;i<seconds*hz;i++){
        time+=1/hz;
        m.update(1/hz,body,{x,z,jump:kick&&i===0,run:true},world);
        assert.ok(m.swimming&&!m.airborne&&m.pose.dive&&d.active);
        if(time>=1)assert.equal(d.blend,1);
        close(m.pose.dive.pitch,d.pitch);
        for(let k=0;k<12;k++){
          const a=k*Math.PI/6;
          assert.ok(m.y-bed(p.x+1.44*Math.cos(a),p.z+1.44*Math.sin(a))>.94);
        }
      }
    }
    swim(3);
    assert.equal(offer()?.step,'look');
    d.setTrim(-1);swim(2);d.setTrim(0);swim(1);
    assert.equal(offer(),null);
    d.setTrim(1);swim(2);d.setTrim(0);swim(1);
    assert.equal(offer()?.step,'look');
    const height=d.offset;
    swim(2,.6,.8,true);
    assert.ok(d.manual&&m.diagnostics().kicks===1);
    assert.ok(p.x>DIVE_PIN.x+2.4&&p.z>DIVE_PIN.z+3.5);
    close(d.offset,height,.07);
    close(d.remaining,17);
  }
});
