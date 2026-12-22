import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {Group} from 'three/webgpu';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {BoatContacts,OVERBOARD_SPEED} from '../src/boat-contact.ts';
import {DeckWalk} from '../src/boat-deck.ts';
import {FreeBoatWater} from '../src/free-boat-water.ts';
import {FreeBoatPilot} from '../src/free-boat-pilot.ts';
import {PIER_SITES} from '../src/harbor-pier.ts';
import {actionCues} from '../src/town-audio.ts';
import {BOAT_SPOT,harborRide} from '../src/harbor-ride.ts';
import {ROWER} from '../src/harbor-ride-buoyancy.ts';
import {BERTH} from '../src/harbor-ride-pilot.ts';
import {hullResponse} from '../src/hull-response.ts';
import type {HarborMaterials} from '../src/harbor-mesh.ts';

const json=(n:string)=>JSON.parse(readFileSync(new URL('../public/world/'+n+'.json',import.meta.url),'utf8'));
const field=new Terrain(json('cafarnaum'),decodeHeights(json('cafarnaum-heights')));
const drive=(x=0,y=0)=>({move:{x,y},run:false});

test('6 · the normal impulse conserves momentum between drifting hulls and preserves the tangent',()=>{
  const c=new BoatContacts();
  const a={heading:0,speed:2.2,sway:.34};
  const b={heading:Math.PI/2,speed:.4,sway:0,anchored:true,response:{massKg:1250}};
  c.boats=new Map([[9,b]]);
  const before=1800*a.speed;
  const contact={kind:'fleet' as const,id:9,nx:0,nz:1,depth:.001};
  assert.ok(c.resolve(a,1800,contact));
  assert.ok(a.speed<2&&b.sway<0);
  assert.ok(Math.abs(1800*a.speed-1250*b.sway-before)<1e-8);
  assert.equal(a.sway,.34);
  assert.ok(Math.abs(b.speed-.4)<1e-8);
  assert.equal(c.count,1);
  for(let i=0;i<5;i++)c.resolve(a,1800,contact);
  assert.equal(c.count,1);
});

test('6 · actual swept hull and pier impacts give a single wood cue and a free reverse',()=>{
  for(const target of ['fleet','pier']){
    const water=new FreeBoatWater(field);
    const {x,z,length}=PIER_SITES[0];
    const start=target==='pier'?{x,z:z+length+9}:{x:21.4,z:368};
    const p=new FreeBoatPilot(3,water,{...start,yaw:Math.PI/2});
    const hits:string[]=[];
    water.contacts.notify=hit=>{
      hits.push(hit.kind);
      assert.ok(hit.impulse>300);
      const cue=actionCues('ride:knock',hit.kind);
      assert.equal(cue[0].kind,'wood');assert.ok(cue[0].gain>.08);
    };
    let bounced=false;
    for(let i=1;i<=480;i++){
      water.beginFrame(i/120);
      p.tick(drive(0,1),1/120);
      if(p.hit){
        const {nx,nz}=p.hit;
        const rebound=p.velocity.x*nx+p.velocity.z*nz;
        assert.ok(rebound>.04,'must separate along the true contact normal');
        bounced=true;break;
      }
    }
    assert.ok(bounced,target+JSON.stringify(p.hit));
    assert.deepEqual(hits,[target]);
    assert.equal(water.inspect(3,p),null);
    const at=p.z;
    for(let i=0;i<420;i++)p.tick(drive(0,-1),1/120);
    assert.ok(p.z>at+.5&&p.speed<-.7,JSON.stringify({target,at,z:p.z,speed:p.speed}));
  }
});

test('6 · changing rail moves the load, the surface and the hero continuously at 30 and 120 Hz',()=>{
  function run(hz:number){
    const d=new DeckWalk();d.toggle();
    for(let i=0;i<hz*2;i++)d.tick(drive(-1),1/hz,.93,true);
    assert.ok(d.z<-.5&&d.roll<-.01);
    for(let i=0;i<hz*3;i++)d.tick(drive(1),1/hz,.93,true);
    assert.ok(d.z>.5&&d.roll>.01);
    const right=d.snapshot();d.toggle();
    for(let i=0;i<2*hz;i++)d.tick(drive(),1/hz,.93,true);
    assert.equal(d.active,false);
    return right;
  }
  assert.deepEqual(run(30),run(120));
});

test('6 · live skiff uses one moving seat, releases the hands and recoils opposite a successful jump',()=>{
  const r=harborRide(new Group(),{} as HarborMaterials,false,()=>0,field);
  const hero={pos:{x:BOAT_SPOT.x,z:BOAT_SPOT.z},heading:Math.PI},cam={yaw:Math.PI,pitch:.2,idle:3};
  let t=0;
  const tick=(side=0)=>{
    t+=1/60;
    r.prepareFleet(t,1/60);r.tick(hero,cam,drive(side),false,1/60,t);
  };
  r.use('ride:board',hero,cam,false,false);
  for(let i=0;i<920&&!r.manual;i++)tick();
  assert.ok(r.manual&&r.targets(hero.pos).some(a=>a.id==='ride:deck'));
  const initial={...hero.pos};
  r.use('ride:deck',hero,cam,false,false);
  for(let i=0;i<125;i++)tick(1);
  assert.equal(r.gesture,undefined);
  assert.ok(Math.hypot(hero.pos.x-initial.x,hero.pos.z-initial.z)>.5);
  assert.ok(r.helmPose.roll>.01);
  assert.ok(Math.abs(r.seat.y-r.floor(hero.pos.x,hero.pos.z)!)<1e-6);
  assert.equal(r.dropAnchor(-1),false);
  assert.ok(r.dropAnchor(1));
  const mass=hullResponse(BERTH).massKg-ROWER.mass;
  assert.ok(Math.abs(r.snapshot().sway*mass+ROWER.mass*OVERBOARD_SPEED)<1e-6);
  assert.ok(!r.active&&!r.walking);
});
