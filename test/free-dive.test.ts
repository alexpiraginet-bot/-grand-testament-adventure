import assert from 'node:assert/strict';
import {test} from 'node:test';
import {readFileSync} from 'node:fs';
import {FreeDive} from '../src/free-dive.ts';
import {MOTION,Traversal,type TravelSpace} from '../src/traversal.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {lakeSampler} from '../src/lake-surface.ts';

const p0={x:0,z:0},clear=()=>true;
const close=(a:number,b:number,tol=1e-7)=>assert.ok(Math.abs(a-b)<tol,`${a} vs ${b}`);
const rates=[4,14,30,60,120];
function advance(d:FreeDive,seconds:number,p=p0){
  for(let i=0;i<Math.round(120*seconds);i++)d.update(p,1/120);
}

test('start only with clearance for a full turn, recheck live traffic, freeze on pause',()=>{
  for(const floor of [()=>-2.99,()=>NaN,(x:number,z:number)=>Math.hypot(x-1.15,z-.78)<.25?-1:-9]){
    const d=new FreeDive(floor,clear);
    assert.equal(d.ready(p0),false);assert.equal(d.start(p0),false);
  }
  let open=true;
  const d=new FreeDive(()=>-3,(x,z)=>open||Math.hypot(x-1.5,z)>.28);
  assert.ok(d.ready(p0));
  open=false;assert.equal(d.start(p0),false);
  open=true;assert.ok(d.start(p0));
  assert.equal(d.start(p0),false);
  advance(d,2);
  assert.ok(d.offset>.53&&d.offset<.74);
  const before=d.diagnostics();
  for(const h of [0,-.04,Infinity,NaN])d.update(p0,h);
  for(let i=0;i<12;i++)d.canMove(.05,-.01,p0);
  assert.deepEqual(d.diagnostics(),before);
  d.reset();
  assert.ok(!d.active&&!d.rising&&!d.offset&&!d.blend&&!d.pitch);
  assert.equal(d.rise(),false);
});

test('smooth descent, buoyant glide and return without a time or damage penalty at 4–120 Hz',()=>{
  for(const hz of rates){
    const d=new FreeDive(()=>-9,clear);
    assert.ok(d.start(p0));
    let high=0,low=10,down=0,up=0,before=0;
    for(let i=1;i<=hz*33;i++){
      d.update(p0,1/hz);
      const delta=(d.offset-before)*hz;
      assert.ok(delta<=1.681&&delta>=-1.981);
      assert.ok(d.pitch>=-.65&&d.pitch<=.75&&d.blend>=0&&d.blend<=1);
      before=d.offset;
      down=Math.max(down,d.pitch);up=Math.min(up,d.pitch);
      if(i/hz>=7&&i/hz<=27){
        assert.ok(d.active&&!d.rising);
        close(d.blend,1);
        high=Math.max(high,d.offset);low=Math.min(low,d.offset);
        close(d.remaining,28-i/hz);
      }
      if(i===hz*28){assert.ok(d.active&&d.rising);close(d.remaining,0);}
    }
    assert.ok(high<=6.55&&low>=6.35&&high-low>.07);
    assert.ok(down>.69&&up<-.58);
    assert.equal(d.diagnostics().reason,'time');
    assert.ok(!d.active&&!d.offset&&!d.pitch&&!d.blend);
    assert.ok(d.start(p0));
    advance(d,1.5);
    assert.ok(d.rise());assert.equal(d.rise(),false);
    advance(d,4);
    assert.ok(!d.active&&!d.offset);
    assert.equal(d.diagnostics().reason,'manual');
  }
});

test('opposing slope, submerged shelf, diagonal bank and steep shallows never cut the bed',()=>{
  const shapes=[
    (x:number,z:number)=>-Math.max(1,9-Math.max(0,.5*x+.2*z)),
    (x:number)=>x<11?-9:x<16?-4:-1,
    (x:number,z:number)=>x+z<15?-9:-.5,
    (x:number,z:number)=>Math.hypot(x-12,z-3.6)<.65?-.4:-9,
  ];
  for(const floor of shapes)for(const hz of rates){
    const p={...p0},d=new FreeDive(floor,clear);
    assert.ok(d.start(p));advance(d,5);
    let waits=0,previous=d.offset;
    for(let frame=0;d.active&&frame<hz*18;frame++){
      // Probe long frames as well as the actual small steps of Traversal.
      const x=p.x+2.4/hz,z=p.z+.72/hz;
      if(d.canMove(x,z,p)){p.x=x;p.z=z;}else waits++;
      d.update(p,1/hz);
      assert.ok(Math.abs(d.offset-previous)*hz<2.001);
      previous=d.offset;
      const root=-MOTION.waterline-.073-d.offset;
      for(let k=0;k<24;k++){
        const a=k*Math.PI/12;
        const bottom=floor(p.x+1.44*Math.cos(a),p.z+1.44*Math.sin(a));
        assert.ok(root-bottom>=.949,`${hz} Hz at ${p.x} / ${p.z}, ${root} vs ${bottom}`);
      }
    }
    assert.equal(d.diagnostics().reason,'shallow',String(floor)+' '+hz+' Hz');
    assert.equal(d.active,false);
    assert.ok(p.x>6);
    if(floor===shapes[1])assert.ok(waits>0&&p.x>13);
  }
});

test('allow steering out of a moving hull and only surface after the column clears',()=>{
  let edge=8;
  const free=(x:number)=>x<edge;
  const d=new FreeDive(()=>-9,free),p={...p0};
  assert.ok(d.start(p));advance(d,5);
  assert.equal(d.canMove(12,0,p),false);
  assert.equal(d.rising,false);
  for(let i=0;d.active&&i<1200;i++){
    if(d.canMove(p.x+.03,p.z,p))p.x+=.03;
    d.update(p,1/120);
    assert.ok(p.x+1.44<edge);
  }
  assert.ok(!d.active&&d.diagnostics().reason==='obstacle');
  p.x=0;assert.ok(d.start(p));advance(d,5);
  edge=-.65;
  advance(d,6);
  assert.ok(d.rising&&d.diagnostics().overhead&&d.offset>=1.49);
  assert.equal(d.canMove(.03,0,p),false);
  while(p.x>-3){
    const x=p.x-.025;
    assert.equal(d.canMove(x,0,p),true);
    p.x=x;d.update(p,1/120);
  }
  advance(d,3,p);
  assert.ok(!d.active&&!d.offset);
});

test('height queries reuse the local grid, including turns and stationary dives',()=>{
  let reads=0;
  const d=new FreeDive(()=>{reads++;return -9;},clear),p={...p0};
  assert.ok(d.start(p));
  const warm=reads;
  assert.ok(warm<=384);
  advance(d,5);assert.equal(reads,warm);
  for(let i=0;i<1200;i++){
    const x=p.x+.023,z=p.z+.012;
    assert.ok(d.canMove(x,z,p));p.x=x;p.z=z;
    d.update(p,1/120);
  }
  assert.ok(reads-warm<3100,String(reads));
  d.reset();
  const n=reads;assert.ok(d.start(p));assert.ok(reads>n);
});

const read=(name:string)=>JSON.parse(readFileSync(new URL('../public/world/cafarnaum'+name+'.json',import.meta.url),'utf8'));
const terrain=new Terrain(read(''),decodeHeights(read('-heights')));
const physics=new VillagePhysics(terrain,[],[]);
const bed=physics.ground.bind(physics);

test('Capernaum beach: retain the normal turn, strokes, kick and support on the rendered lake floor',()=>{
  const [x,z]=terrain.meta.points.beach;
  for(const hz of rates){
    const dive=new FreeDive(bed,clear);
    assert.ok(!dive.ready({x,z})&&!dive.ready({x,z:z+50})&&dive.ready({x,z:z+55}));
    const m=new Traversal(),body={pos:{x,z:z+85},heading:Math.PI};
    const water=lakeSampler(terrain,hz<30);
    let t=0,h=0,least=Infinity,peak=0,fast=0,normal=0;
    // Insert the offset once through the existing wave hook to exercise the
    // unmodified horizontal controller and the real surface wobble together.
    const world:TravelSpace={
      support:physics.supportAt.bind(physics),ceiling:physics.ceilingAt.bind(physics),
      move:(p,dx,dz,y,standing)=>physics.moveBody(p,dx,dz,y,standing,(u,v)=>!dive.canMove(u,v,p)),
      wave:(u,v)=>{
        t+=h;dive.update(body.pos,h);
        return water(u,v,t)-dive.offset;
      },
    };
    m.reset(body.pos,bed(x,z+85));
    assert.ok(dive.start(body.pos));
    for(let i=0;dive.active&&i<hz*25;i++){
      const dt=1/hz,age=i*dt;
      h=dt/Math.ceil(dt/MOTION.step);
      const turn=age<2,run=age>=3;
      m.update(dt,body,{x:turn?.35:0,z:turn?1:-1,run,jump:i===hz*5},world);
      const p=body.pos;
      assert.ok(m.swimming&&m.wet&&!m.airborne);
      for(let j=0;j<12;j++){
        const a=j*Math.PI/6;
        least=Math.min(least,m.y-bed(p.x+1.44*Math.cos(a),p.z+1.44*Math.sin(a)));
      }
      if(age>1&&age<2)normal=Math.max(normal,Math.hypot(m.vx,m.vz));
      fast=Math.max(fast,Math.hypot(m.vx,m.vz));peak=Math.max(peak,dive.offset);
    }
    assert.ok(least>.94&&peak>2.8&&fast>normal+.75);
    assert.equal(m.diagnostics().kicks,1);
    assert.ok(!dive.active&&dive.diagnostics().reason==='shallow');
    assert.ok(body.pos.z<z+55&&body.pos.x>x&&Math.cos(body.heading)>.9);
    close(m.y,-MOTION.waterline,.075);
  }
});


test('approach a pier obliquely at maximum impulse, including long movement probes',()=>{
  for(const hz of rates)for(const angle of [0,.145,.46,.76,1.12]){
    const vx=Math.cos(angle),vz=Math.sin(angle),p={...p0};
    const d=new FreeDive(()=>-9,(x,z)=>x*vx+z*vz<8.32);
    assert.ok(d.start(p));advance(d,4);
    for(let i=0;i<9*hz&&d.active;i++){
      const x=p.x+4.5*vx/hz,z=p.z+4.5*vz/hz;
      if(d.canMove(x,z,p)){p.x=x;p.z=z;}
      d.update(p,1/hz);
      assert.ok(p.x*vx+p.z*vz+1.44<8.32);
    }
    assert.ok(!d.active&&d.diagnostics().reason==='obstacle',hz+' Hz, '+angle);
  }
});
