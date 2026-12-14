import {test} from 'node:test';
import assert from 'node:assert/strict';
import {existsSync,readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js';
import {animalClear,animalGap,animalSweep,animalTop,AnimalSpace} from '../src/animal-space.ts';
import {faunaAssetsManifest} from '../src/fauna-assets-manifest.ts';
import {careRig} from '../src/fauna-gestures.ts';
import {donkeyPad,prepareDonkeyPad} from '../src/donkey-pad.ts';
import type {FaunaAgent} from '../src/fauna-simulation.ts';
import type {Terrain} from '../src/terrain.ts';
import {Traversal,type Drive,type TravelSpace} from '../src/traversal.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {RoadCruise,type CruiseMove} from '../src/galilee-cruise.ts';
import type {YardBlock} from '../src/galilee-passing.ts';

function agent(kind:'donkey'|'chicken',scale=1,heading=0):FaunaAgent{
  return {id:'yard-'+kind,kind,scale,heading,x:0,y:2,z:0,incline:{pitch:0,roll:0},time:0,homeX:0,homeZ:0,
    phase:0,speed:0,seed:0,moving:false,radius:(kind==='donkey'?.91:.28)*scale,halfHeight:(kind==='donkey'?.70:.23)*scale};
}
const local=(a:FaunaAgent,x:number,z:number)=>({
  x:a.x+Math.cos(a.heading)*x-Math.sin(a.heading)*z,z:a.z+Math.sin(a.heading)*x+Math.cos(a.heading)*z,
});

test('the measured flanks admit a hand on either side without cutting through a turning muzzle',()=>{
  for(const scale of [.85,1,1.15])for(const heading of [0,-1.2,2.9]){
    const a=agent('donkey',scale,heading);a.x=-6200;a.z=3304;
    for(const side of [-1,1]){
      const target=local(a,side*(.408+.24*scale),-.31*scale);
      assert.ok(animalGap(a,target)>.03);
      assert.ok(animalClear(a,local(a,side*1.75,-.31*scale),target));
    }
    assert.ok(animalGap(a,local(a,-.41*scale,-.625*scale),0)<0);
    assert.ok(animalGap(a,local(a,.41*scale,-.625*scale),0)>0);
    const p=local(a,-2,-.62*scale),q=local(a,2,-.62*scale);
    assert.ok(animalGap(a,p)>0&&animalGap(a,q)>0);
    assert.ok(animalSweep(a,p,q)<-.3&&!animalClear(a,p,q));
    assert.ok(Math.abs(animalSweep(a,p,q)-animalSweep(a,q,p))<1e-7);
    assert.equal(animalGap(a,p,.3,heading+.5),animalGap({...a,heading:heading+.5},p));
  }
});

test('only visible, supported species share the floor, with room to separate after activation',()=>{
  let queries=0;
  const space=new AnimalSpace(()=>{queries++;return false;});
  const a=agent('donkey'),p={x:-1.8,z:0};
  assert.equal(space.blocks(2,0,p,2),false);
  space.sync([{...a,kind:'fish'},...Array.from({length:47},(_,i)=>({...a,x:40+i}))]);
  assert.equal(space.blocks(2,0,p,2),false);
  assert.equal(space.pass(p,.025,0,2),undefined);
  assert.equal(queries,0);
  space.sync([a]);
  assert.ok(space.blocks(2,0,p,2));
  assert.ok(!space.blocks(2,0,p,4));
  assert.ok(!space.blocks(2,0,p,0));
  const inside={x:.56,z:.15};
  assert.ok(animalGap(a,inside)<0);
  assert.equal(space.pass(inside,0,0,2),undefined);
  assert.ok(space.blocks(.5,.15,inside,2));
  assert.ok(space.blocks(-1,.15,inside,2));
  assert.ok(!space.blocks(.59,.15,inside,2));
  assert.equal(space.pass(inside,.03,0,2),undefined);
  space.sync([]);
  assert.ok(!space.blocks(2,0,p,2));
  assert.equal(queries,0);
});

test('a drinking vessel is reserved only during the water offer',()=>{
  const a=agent('donkey');
  a.care={response:'water',elapsed:1,duration:3.4,settled:8,sated:9,leading:false,accompanied:false,attentive:true,
    approach:false,path:[],planIn:0,halted:0,offeredFrom:{x:0,z:-1.5}};
  const rim={x:-.355,z:-.447};
  const during=animalGap(a,rim,0);
  assert.ok(during<0);
  a.care.response='quiet';
  assert.ok(animalGap(a,rim,0)>during);
});

type Trip={a:FaunaAgent;hz:number;speed:number;angle?:number;wall?:number;jump?:boolean;change?:'reverse'|'stop'};
function trip({a,hz,speed,angle=0,wall=0,jump=false,change}:Trip){
  const physics=new VillagePhysics({n:3} as Terrain,[],wall?[{x:wall,hx:.1,z:0,hz:5,rot:0,bottom:2,top:4}]:[]);
  physics.ground=()=>2;
  const motion=new Traversal(),space=new AnimalSpace(wall?physics.blocked.bind(physics):undefined);
  space.sync([a]);
  const x=Math.sin(angle),z=-Math.cos(angle);
  const body={pos:{x:-3.1*x+Math.sign(wall)*.16,z:-3.1*z},heading:angle};
  const along=()=>body.pos.x*x+body.pos.z*z;
  let over=false,leap=-1,landed=false,hi=0,forward=0;
  motion.reset(body.pos,2);
  const world:TravelSpace={support:()=>2,ceiling:()=>Infinity,
    move(p,dx,dz,y,standing){
      const v=Math.hypot(motion.vx,motion.vz);
      const correction=space.pass(p,dx,dz,y,standing,motion.vy,v);
      const mx=correction?.x??dx,mz=correction?.z??dz;
      assert.ok(Math.hypot(mx,mz)<=Math.hypot(dx,dz)+1e-10);
      if(jump&&!change&&a.kind==='chicken')assert.ok(Math.abs(p.x+mx)<.01);
      const q=physics.moveBody(p,mx,mz,y,standing,(sx,sz)=>space.blocks(sx,sz,p,y,standing,motion.vy,v));
      if(animalSweep(a,p,q)<-1e-7){
        assert.equal(a.kind,'chicken');
        assert.ok(y>=a.y+animalTop(a));over=true;
      }
      if(wall)assert.ok(!physics.blocked(q.x,q.z));
      hi=Math.max(hi,v);
      return q;
    }};
  for(let i=0;i<hz*(change?2:8);i++){
    const request:Drive={x,z,walkSpeed:speed,run:speed===5.2,jump:false};
    if(jump&&leap<0&&along()>=-1.75){request.jump=true;leap=i/hz;}
    if(change&&leap>=0&&i/hz-leap>.17){
      request.x=change==='reverse'?-x:0;request.z=change==='reverse'?-z:0;
    }
    const air=motion.airborne;
    motion.update(1/hz,body,request,world);
    if(air&&!motion.airborne){
      landed=true;assert.ok(animalGap(a,body.pos)>=-1e-7);
    }
    forward=along();
    if(!change&&forward>1.9&&(!jump||landed))break;
  }
  assert.ok(hi<=speed+1e-6);
  if(jump)assert.ok(landed);
  if(!change)assert.ok(forward>1.9);
  return over;
}

test('a sustained input glides round either stationary animal without crossing or increased speed',()=>{
  for(const kind of ['donkey','chicken'] as const)for(const speed of [.95,2.5,5.2])for(let i=0;i<8;i++){
    const a=agent(kind,i%2?.85:1.15,.21);
    a.incline={pitch:.094,roll:-.08};
    assert.equal(trip({a,speed,angle:i*Math.PI/4,hz:[15,30,60,144][i%4]}),false);
  }
});

test('a wall against the preferred side leaves the opposite side usable',()=>{
  for(const side of [-1,1])for(const speed of [.95,2.5,5.2]){
    const a=agent('donkey');
    trip({a,hz:30,speed,wall:side*.74});
  }
});

test('a running jump clears a hen and still lands outside after braking or reversing, never through a donkey',()=>{
  for(const hz of [15,30,60,144]){
    for(const scale of [.85,1.15]){
      const a=agent('chicken',scale);
      assert.ok(trip({a,hz,speed:5.2,jump:true}));
      for(const change of ['reverse','stop'] as const)trip({a,hz,speed:5.2,jump:true,change});
    }
    assert.equal(trip({a:agent('donkey',.85),hz,speed:5.2,jump:true}),false);
  }
});


// The in-memory GLB copy needs no Node image decoder. Keep the original
// vertex data, skeleton, animation tracks and scale used by FaunaScene.
for(const mobile of [false,true])for(const profile of faunaAssetsManifest(mobile)){
  const kind=profile.kind;
  if(kind!=='chicken'&&kind!=='donkey')continue;
  const file=new URL('../public'+profile.url,import.meta.url);
  test(`the tilted ${kind} envelope contains the animated ${mobile?'mobile':'desktop'} skin`,
    {skip:existsSync(file)?false:'Requires the optional R8 files.'},async()=>{
      const raw=readFileSync(file),length=raw.readUInt32LE(12),doc=JSON.parse(raw.toString('utf8',20,20+length));
      for(const m of doc.meshes)for(const p of m.primitives)delete p.material;
      delete doc.materials;delete doc.textures;delete doc.images;
      raw.fill(32,20,20+length);raw.write(JSON.stringify(doc),20);
      const {scene,animations}=await new GLTFLoader().parseAsync(new Uint8Array(raw).buffer,'');
      const root=new THREE.Group();root.add(scene);
      const mixer=new THREE.AnimationMixer(scene);
      const a=agent(kind,mobile?.85:1.15,.976);
      a.x=-7202;a.z=3521;root.scale.setScalar(a.scale);root.position.set(a.x,a.y,a.z);
      if(kind==='donkey')prepareDonkeyPad(scene);
      const pad=kind==='donkey'?donkeyPad(root,scene):null;
      const rig=careRig(root,scene,a);assert.ok(rig);
      const meshes:THREE.Mesh[]=[];
      root.traverse(o=>{if((o as THREE.Mesh).isMesh)meshes.push(o as THREE.Mesh);});
      const point=new THREE.Vector3();
      let samples=0;
      for(const clip of animations){
        mixer.stopAllAction();mixer.clipAction(clip).reset().play();
        for(let i=0;i<8;i++){
          const pitch=i%2?.23:-.14,roll=i%3?-.20:.26;
          a.incline={pitch,roll};root.rotation.set(pitch,-a.heading,roll,'YXZ');
          rig.restore();mixer.setTime(i*clip.duration/8);
          a.moving=clip.name===profile.locomotion.clip;a.time=i*.49;
          a.care=i<3?undefined:{response:i<6?'calm':kind==='donkey'?'water':'grain',
            elapsed:i<6?.85:1.23,duration:3.4,settled:8,sated:9,leading:false,accompanied:false,
            attentive:true,approach:false,path:[],planIn:0,halted:0,offeredFrom:null};
          rig.apply(a,local(a,i%2?1:-1,0),.45);
          pad?.update();root.updateMatrixWorld(true);
          const top=a.y+animalTop(a);
          for(const mesh of meshes){
            for(let j=i;j<mesh.geometry.attributes.position.count;j+=11){
              mesh.getVertexPosition(j,point).applyMatrix4(mesh.matrixWorld);
              assert.ok(point.y<=top+1e-6);
              assert.ok(animalGap(a,point,0)<=1e-6);
              samples++;
            }
          }
        }
      }
      assert.ok(samples>3000);pad?.dispose();
    });
}

function mapWalk(a:FaunaAgent,hz:number,sealed=false){
  const walls=(sealed?[-.84,.84]:[.88]).map(z=>({x:0,hx:10,z,hz:.1,rot:0,bottom:2,top:4}));
  const village=new VillagePhysics({n:3} as Terrain,[],walls);village.ground=()=>2;
  const yard=new AnimalSpace(),road=new RoadCruise();
  const end={x:6.1,z:0},start={x:-3.9,z:0},dt=1/hz;
  let p=start,maxCalls=0,attempts=0,traces=0;
  const move:CruiseMove=(from,dx,dz)=>{
    attempts++;
    return village.move(from,dx,dz,(x,z)=>yard.blocks(x,z,from,2));
  };
  const blocked:YardBlock=(u,v,margin)=>{traces++;return yard.routeBlocked(u,v,2,margin);};
  yard.sync([a]);assert.ok(road.start([p,{x:1.6,z:0},end]));
  const step=()=>{
    const prev=p;attempts=0;
    p=road.step(p,dt,5.2,move,[],blocked);
    maxCalls=Math.max(maxCalls,attempts);
    assert.ok(a.y+animalTop(a)<2||animalClear(a,prev,p),'must not cut through an animal');
    assert.ok(!village.blocked(p.x,p.z));
    assert.ok(Math.hypot(p.x-prev.x,p.z-prev.z)<=5.2*dt+1e-6);
  };
  return {road,step,here:()=>p,max:()=>maxCalls,count:()=>traces,end};
}
test('map travel passes a hen or angled donkey by the wall, including an empty street',()=>{
  for(const hz of [10,15,30,60,120])for(const kind of ['chicken','donkey'] as const)for(const angle of [0,1.1,-.5]){
    const a=agent(kind,1,angle);
    const before=structuredClone(a);
    const {road,step,here,end,max,count}=mapWalk(a,hz);
    for(let i=0;i<9*hz&&road.active;i++)step();
    assert.equal(road.status,'arrived',kind+' '+angle+' at '+hz+' Hz');
    assert.ok(road.passes>0&&road.passes<=3&&count()>0);
    assert.deepEqual(a,before);
    assert.ok(max()<=182);
    assert.ok(Math.hypot(here().x-end.x,here().z-end.z)<1e-7);
  }
});

test('an impassable alley waits for the bird without moving it or forcing a way through the walls',()=>{
  for(const clears of [true,false]){
    const a=agent('chicken',1.15);
    const {road,step,here,end}=mapWalk(a,30,true);
    for(let i=0;i<75;i++)step();
    assert.ok(road.waiting&&here().x<-.30);assert.equal(road.passes,0);
    if(clears)a.z=3;
    for(let i=0;i<240&&road.active;i++)step();
    assert.equal(road.status,clears?'arrived':'blocked');
    assert.ok(!road.waiting);
    if(clears)assert.ok(Math.hypot(here().x-end.x,here().z-end.z)<1e-7);
    else assert.ok(here().x<-.3);
  }
});

test('a hen beneath the path cannot trigger a detour or any yard search on an unobstructed route',()=>{
  const a=agent('chicken');a.y=0;
  const {road,step,here,end,count}=mapWalk(a,30);
  for(let i=0;i<120&&road.active;i++)step();
  assert.equal(road.status,'arrived');assert.equal(count(),0);assert.ok(Math.hypot(here().x-end.x,here().z-end.z)<1e-7);
});
