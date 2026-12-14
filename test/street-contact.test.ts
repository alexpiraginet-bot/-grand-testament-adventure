import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {MeshStandardMaterial,Texture,Vector3} from 'three/webgpu';
import {terrain,homes,stations,boxes} from '../tools/quarter/fixture.ts';
import {missionRoutes} from '../src/world-layout.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {StreetCrowd,type Resident} from '../src/residents.ts';
import {StreetMotion} from '../src/street-motion.ts';
import {StreetNeighbours} from '../src/street-neighbours.ts';
import {StreetContact,passPeople,BRUSH_REPLY,BRUSH_END,type StreetBump} from '../src/street-contact.ts';
import {Traversal,type TravelSpace} from '../src/traversal.ts';
import {StreetSpace,squared} from '../src/street-space.ts';
import {ResidentActor} from '../src/resident-actor.ts';
import {RESIDENT_MODELS,decodeResident} from '../src/resident-models.ts';
import {PortraitActor} from '../src/portrait-actor.ts';
import {PORTRAITS,Portrait,decodePortrait} from '../src/portrait-geometry.ts';

const space=new StreetSpace({terrain,routes:[],homes:[],obstacles:[],market:[]});
function bystander(id=0,x=10,z=-25):Resident{
  return {x,z,id,y:space.height({x,z}),route:[{x,z}],next:0,heading:-Math.PI/2,
    speed:0,look:0,gesture:'idle',stride:0,phase:.7,pace:1,build:1,height:1.73,lod:0,
    partner:null,purpose:'neighbour',watch:null,deck:false,direction:1,detour:null,retry:0,
    model:0,palette:1,station:null,occupation:0,attention:0,stuck:0,greeted:false,time:0,wait:0};
}

function street(...people:Resident[]){
  const index=new StreetNeighbours(),selected=new Uint8Array(people.length).fill(1);
  for(const r of people)index.add(r);
  return {index,selected,motion:new StreetMotion(space,index,people,undefined),
    contact:new StreetContact(index,selected,()=>'Vizinha')};
}

test('manual steps glance off either shoulder without moving a bystander or accelerating the hero',()=>{
  const r=bystander(),original={...r};
  for(const hz of [60,90,120])for(const side of [-1,0,1]){
    const step=5.2/hz;
    const p={x:r.x-1.17,z:r.z+.18*side};
    let nearest=Infinity;
    for(let i=0;i<hz;i++){
      const delta=passPeople(p,step,0,[r]);
      assert.ok(Math.hypot(delta.x,delta.z)<=step+1e-8);
      p.x+=delta.x;p.z+=delta.z;
      nearest=Math.min(nearest,Math.sqrt(squared(p,r)));
    }
    assert.ok(nearest>.595&&nearest<.61);
    assert.ok(p.x>r.x+2&&(p.z-r.z)*(side||1)>.59);
  }
  // A restored position already touching another body must still escape.
  assert.deepEqual(passPeople({x:r.x-.45,z:r.z},-.05,0,[r]),{x:-.05,z:0});
  assert.deepEqual(passPeople(r,0,0,[r]),{x:0,z:0});
  assert.deepEqual(r,original);
});

test('two simultaneous contacts cannot steer the hero through the opposite occupied space',()=>{
  const people=[bystander(0,-.2813,-.5314),bystander(1,.456,.38365)];
  const p={x:0,z:0},delta=passPeople(p,.057,0,people);
  for(const r of people)assert.ok(squared(delta,r)>=.595**2);
  assert.ok(Math.hypot(delta.x,delta.z)<=.057);
});

test('a brush needs a visible, approaching, unobstructed pair on the same level',()=>{
  const r=bystander(),p={x:r.x-.61,z:r.z+.085};
  const {contact,selected,motion}=street(r);
  const bump=()=>contact.brush(p,2.5,0,r.y,()=>true);
  selected[0]=0;
  assert.equal(bump(),null);
  assert.deepEqual(contact.pass(p,.055,0),{x:.055,z:0});
  selected[0]=1;
  assert.equal(contact.brush(p,0,0,r.y),null);
  assert.equal(contact.brush(p,-5.2,0,r.y),null);
  assert.equal(contact.brush(p,5.2,0,r.y-1),null);
  assert.equal(contact.brush(p,5.2,0,r.y,()=>false),null);
  assert.equal(contact.brush({...p,x:r.x-.9},5.2,0,r.y),null);
  r.heading=Math.PI/2;r.speed=1.3;
  assert.equal(contact.brush(p,.8,0,r.y),null);
  r.attention=1;
  assert.equal(bump(),null);
  assert.equal(r.passing?.motion,'pending');
  r.attention=0;
  const away={x:r.x-1.45,z:r.z};
  motion.frame(away,.05,[]);motion.update(r,.05,squared(r,away));
  assert.equal(r.passing,undefined);
  const step=contact.pass(p,.05,0);
  assert.ok(step.z>0);
  assert.equal(contact.diagnostics().count,0);
  const h=bump()!;
  assert.equal(h.side,1);
  assert.ok(h.strength>.2&&h.strength<1);
  assert.equal(h.speaker,'Vizinha');
  assert.match(h.line,/Desculpe/);
  assert.ok(h.message.includes(h.reply));
  assert.equal(r.greeted,false);
});

test('pause freezes the reaction, an adjacent collision stays quiet and holding contact never loops the apology',()=>{
  const a=bystander(),b=bystander(1,11.15),{contact}=street(a,b);
  const p={x:a.x-.61,z:a.z};
  const first=contact.brush(p,4,0,a.y)!;
  const snapshot=structuredClone(a.reaction);
  for(let i=0;i<200;i++)contact.tick(p,0);
  assert.deepEqual(a.reaction,snapshot);
  assert.equal(contact.brush({x:b.x+.61,z:b.z},-4,0,b.y),null);
  assert.equal(b.reaction?.spoken,false);
  for(let i=0;i<400;i++){
    contact.tick(p,.04);
    assert.equal(contact.brush(p,4,0,a.y),null);
  }
  assert.deepEqual(contact.diagnostics(),{count:2,spoken:1,last:first,active:[]});
  contact.tick({x:a.x-2,z:a.z},.05);
  const next=contact.brush(p,2,0,a.y)!;
  assert.notEqual(next.line,first.line);
  assert.notEqual(next.reply,first.reply);
  assert.ok(next.strength<first.strength);
});

test('a neighbour takes measured steps, acknowledges the player and returns to the same place',()=>{
  for(const dt of [.1,1/30,1/60]){
    const r=bystander(),{motion,contact,index}=street(r);
    const p={x:r.x-.62,z:r.z};
    const start={...r.route[0]};
    const hit=contact.brush(p,3.4,0,r.y)!;
    assert.equal(hit.side,1);
    let furthest=0,looked=false;
    for(let i=0;i<10/dt;i++){
      if(i*dt>2.9)p.x=4;
      const before={x:r.x,z:r.z};
      contact.tick(p,dt);
      motion.frame(p,dt,[]);
      motion.update(r,dt,squared(p,r));
      if(i*dt<1.5)assert.equal(r.gesture,'pardon');
      if(Math.abs(r.look)>.1)looked=true;
      assert.ok(squared(r,before)<=(1.57*dt)**2+1e-9);
      assert.ok(!space.blocked(r,before));
      assert.ok(index.blocked(r.x,r.z,.01));
      assert.ok(squared(r,p)>=.595**2);
      furthest=Math.max(furthest,start.z-r.z);
    }
    assert.ok(looked&&furthest>.75);
    assert.ok(squared(r,start)<1e-7);
    assert.equal(r.reaction,undefined);
    assert.equal(r.greeted,false);
    assert.equal(r.detour,null);
  }
});

test('a vendor and a pier worker stay at their posts during the exchange',()=>{
  for(const deck of [true,false]){
    const r=bystander(),p={x:r.x-.62,z:r.z};
    r.deck=deck;r.station=deck?null:stations[0];
    const {motion,contact}=street(r);
    const h=contact.brush(p,5.2,0,r.y)!;
    assert.match(h.reply,deck?/cais/:/feira/);
    for(let i=0;i<110;i++){
      contact.tick(p,1/30);motion.frame(p,1/30,[]);motion.update(r,1/30,squared(p,r));
      assert.equal(r.detour,null);assert.equal(squared(r,r.route[0]),0);
    }
    assert.equal(r.reaction,undefined);
  }
});

test('a vendor finishes the reply after a runner passes, without tracking them down the street',()=>{
  for(const hz of [14,30,60]){
    const r=bystander(),p={x:r.x-.62,z:r.z+.06},dt=1/hz;
    r.station=stations[0];
    const {motion,contact}=street(r);
    assert.ok(contact.brush(p,5.2,0,r.y));
    const n=Math.ceil(90/hz);
    let heard=false;
    for(let i=1;i<=(BRUSH_END+.2)*hz;i++){
      for(let k=0;k<n;k++){
        const step=contact.pass(p,5.2*dt/n,0);
        p.x+=step.x;p.z+=step.z;
      }
      const prev=r.heading;
      contact.tick(p,dt);motion.frame(p,dt,[]);motion.update(r,dt,squared(p,r));
      assert.ok(squared(p,r)>=.595**2);
      assert.equal(squared(r,r.route[0]),0);
      if(squared(p,r)>3.6**2)assert.equal(r.heading,prev);
      else assert.ok(Math.abs(r.heading-prev)<=1.72*dt+1e-8);
      if(i*dt>BRUSH_REPLY+.2&&i*dt<BRUSH_END-.1){
        assert.ok(squared(p,r)>5.5**2);
        assert.equal(r.gesture,'pardon');
        assert.ok(r.reaction?.spoken);
        if(i*dt>2.6)assert.ok(Math.abs(r.look)<.025);
        heard=true;
      }
    }
    assert.ok(heard);
    assert.equal(r.reaction,undefined);
    assert.notEqual(r.gesture,'pardon');
  }
});

test('the market aisle beside the bakery accommodates a runner without pushing anyone through a counter',()=>{
  const plan={terrain,homes,market:stations,routes:missionRoutes(terrain),obstacles:boxes};
  const world=new VillagePhysics(terrain,homes,boxes.slice(homes.length));
  // Check both directions, including the wall side and a customer who
  // would otherwise wait almost five seconds at the end of the counter.
  for(const hz of [14,30,60])for(const [lead,offset,seconds,wait,greet] of [
    [1.21,0,1.79,0],[1.32,.116,2.2,0],[1.32,-.12,2.2,4.8],[-.8,-.065,2.2,0],
    [1.32,.116,2.2,0,1],[1.32,.116,2.2,0,2],[-.8,-.065,2.2,0,2],
  ]){
    const crowd=new StreetCrowd(plan,RESIDENT_MODELS,true);
    // A traveller between the end of the counter and a wall. A full-width
    // detour is impossible, a short adjustment by both people is enough.
    const r=crowd.people.find(r=>squared(r,{x:-4.979,z:42.007})<.01)!;
    const start={x:r.x,z:r.z},route=structuredClone(r.route);
    if(wait)r.wait=wait;
    const direction=-Math.sign(lead);
    const p={x:r.x+lead,z:r.z+offset},body={pos:p,heading:direction*Math.PI/2};
    const dt=1/hz,travel=new Traversal();
    crowd.update(p,0);
    assert.ok(!world.blocked(p.x,p.z)&&!crowd.occupied(p.x,p.z,.26));
    const hits:StreetBump[]=[];
    const scene:TravelSpace={
      support:(x,z,y,s)=>world.supportAt(x,z,y,s),ceiling:(x,z,y)=>world.ceilingAt(x,z,y),
      move:(pos,dx,dz,y,s)=>{
        const delta=crowd.pass(pos,dx,dz);
        assert.ok(Math.hypot(delta.x,delta.z)<=Math.hypot(dx,dz)+1e-8);
        const q=world.moveBody(pos,delta.x,delta.z,y,s,(x,z)=>crowd.blocks(x,z,pos));
        const h=crowd.brush(q,travel.vx,travel.vz,y,(a,b)=>world.clearLine(a,b));
        if(h)hits.push(h);
        assert.ok(!world.blocked(q.x,q.z));
        for(const other of crowd.near)assert.ok(squared(other,q)>=.595**2);
        return q;
      },
    };
    // Speak before reaching the walker, or during their first sidestep.
    if(greet===1)crowd.greet(r.id);
    let farthest=0,stall=0,backstep=false;
    for(let frame=0;frame<hz*seconds;frame++){
      const before={x:r.x,z:r.z},previous={...p},stride=r.stride,heading=r.heading;
      travel.update(dt,body,{x:direction,z:0,run:true,jump:false},scene);
      if(greet===2&&r.reaction&&!r.greeted)crowd.greet(r.id);
      crowd.update(p,dt,[],{x:p.x-direction*4,z:p.z});
      if(r.greeted)assert.equal(r.gesture,'greet');
      assert.ok(squared(r,before)<=(1.57*dt)**2+1e-9);
      assert.ok(Math.abs(r.heading-heading)<=3.86*dt+1e-8);
      assert.ok(squared(p,r)>=.595**2);
      if(r.stride<stride)backstep=true;
      stall=squared(p,previous)<(.13*dt)**2?stall+dt:0;
      assert.ok(stall<.5);
      assert.ok(!world.blocked(r.x,r.z));
      farthest=Math.max(farthest,r.z-start.z);
      if((p.x-start.x)*direction>.8)break;
    }
    assert.deepEqual(hits.map(h=>h.id),greet===1?[]:[r.id]);
    assert.equal(crowd.contact.diagnostics().spoken,greet===1?0:1);
    if(greet)assert.ok(r.greeted);
    else assert.ok(backstep);
    assert.ok((p.x-start.x)*direction>.76&&farthest>.16);
    assert.deepEqual(r.route,route);
    assert.equal(crowd.greet(r.id),r);
    crowd.update(p,dt);
    assert.equal(r.gesture,'greet');
    assert.equal(r.reaction,undefined);
    for(let i=0;i<hz;i++)crowd.update({x:p.x+4,z:p.z},dt);
    assert.equal(r.passing,undefined);
  }
});

test('the two shipped skeletons lean away, keep the feet planted and restore the pose exactly',()=>{
  const bytes=(path:string)=>readFileSync(new URL('../public/'+path,import.meta.url));
  const spec=PORTRAITS[0],short=RESIDENT_MODELS[0],surface=new MeshStandardMaterial();
  const model=new Portrait(spec,[...decodePortrait(bytes(spec.full.url),spec,spec.full),
    ...decodePortrait(bytes(spec.street.url),spec,spec.street)],new Texture(),new Texture());
  const hd=new PortraitActor(model,1);
  const simple=new ResidentActor({spec:short,surface,levels:decodeResident(bytes(short.model.url),short)},1);
  for(const actor of [hd,simple]){
    const r=bystander(),{contact}=street(r);
    r.heading=Math.PI;
    const point=(i:number)=>actor.bones[i].getWorldPosition(new Vector3());
    const head=actor===hd?5:2,heel=actor===hd?9:5;
    actor.update(r,.1);
    const standing=point(head),foot=point(heel);
    const base=actor.bones.map(b=>b.quaternion.clone());
    contact.brush({x:r.x-.16,z:r.z+.59},0,-4,r.y);
    contact.tick(r,.14);
    assert.ok(r.reaction);
    actor.update(r,.1);
    const flinch=point(head);
    assert.ok(flinch.x>standing.x+.025&&flinch.x<standing.x+.145);
    assert.ok(point(heel).distanceTo(foot)<1e-7);
    for(let i=0;i<20;i++)actor.update(r,.01);
    assert.ok(flinch.distanceTo(point(head))<1e-7);
    for(let i=0;i<Math.ceil(BRUSH_END*10);i++){
      contact.tick({x:r.x-6.7,z:r.z},.1);actor.update(r,.1);
      assert.ok(point(heel).distanceTo(foot)<1e-7);
      if(actor===hd&&i===15)assert.ok(actor.bones[6].rotation.x>0);
      assert.ok(actor.bones.every(b=>Math.abs(b.quaternion.length()-1)<1e-7));
    }
    assert.equal(r.reaction,undefined);
    assert.ok(actor.bones.every((b,i)=>b.quaternion.angleTo(base[i])<1e-6));
    actor.dispose();
  }
  model.dispose();surface.dispose();
});
