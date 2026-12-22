import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {AnimalCare} from '../src/animal-care.ts';
import {AnimalSpace,animalGap} from '../src/animal-space.ts';
import {faunaAssetsManifest} from '../src/fauna-assets-manifest.ts';
import {stepFauna,type FaunaAgent,type FaunaTerrain} from '../src/fauna-simulation.ts';
import {supportIncline} from '../src/fauna-steering.ts';
import {Riding} from '../src/riding.ts';
import {ridingBody,ridingWorld} from '../src/riding-world.ts';
import {Household} from '../src/household.ts';
import {Terrain} from '../src/terrain.ts';
import {Traversal,type TravelSpace} from '../src/traversal.ts';
import {VillagePhysics} from '../src/village-physics.ts';

const meta=JSON.parse(readFileSync(new URL('../public/world/cafarnaum.json',import.meta.url),'utf8'));
const plain=new Terrain({...meta,n:17,size:1024,step:64},new Int16Array(17*17).fill(250));
const open=()=>false;
const angle=(n:number)=>Math.atan2(Math.sin(n),Math.cos(n));
const at=(x:number,z:number,vx=0,vz=0)=>({x,z,vx,vz,y:2.5});
const catalog=faunaAssetsManifest(false);
function fixture(kind:'chicken'|'donkey',scale=1,heading=0){
  const {body}=catalog.find(spec=>spec.kind===kind)!;
  const a:FaunaAgent={id:kind+'-1',kind,x:0,z:0,y:2.5,heading,scale,
    homeX:0,homeZ:0,phase:.6,seed:4284,time:0,speed:0,moving:false,
    radius:body.radius*scale,halfHeight:body.halfHeight*scale};
  const home=new Household(new VillagePhysics(plain,[],[]));
  home.bag.water=1;home.bag.grain=1;
  const animals=[a],care=new AnimalCare(home,()=>animals);
  const use=(word:string,p:ReturnType<typeof at>)=>{
    const target=care.targets(p).find(t=>t.id.includes(word+':'));
    assert.ok(target,word);
    assert.ok(care.use(target.id,p));
  };
  return {a,home,care,animals,use};
}

test('a walking or running hero can cross a hen’s path while she steps forward on her heading',()=>{
  for(const scale of [.85,1.15])for(const hz of [12,60])for(const speed of [1.32,2.5,5.2]){
    const {a,animals,care,home}=fixture('chicken',scale,scale>1?Math.PI:.47);
    home.bag.grain=speed===2.5?0:1;
    const body={pos:{x:-5.65,z:0},heading:Math.PI/2},h=1/hz;
    const motion=new Traversal(),space=new AnimalSpace();
    motion.reset(body.pos,2.5);space.sync(animals);
    const world:TravelSpace={
      support:()=>2.5,ceiling:()=>Infinity,
      move(p,x,z,y,standing){
        const pace=Math.hypot(motion.vx,motion.vz);
        const step=space.pass(p,x,z,y,standing,motion.vy,pace);
        const q={x:p.x+(step?.x??x),z:p.z+(step?.z??z)};
        return space.blocks(q.x,q.z,p,y,standing,motion.vy,pace)?p:q;
      }
    };
    let steps=0,offset=0;
    for(let i=0;i<9*hz&&body.pos.x<2;i++){
      motion.update(h,body,{x:1,z:0,walkSpeed:speed,run:speed>3,jump:false},world);
      const hero=at(body.pos.x,body.pos.z,motion.vx,motion.vz);
      const {x,z,heading}=a;
      care.tick(h,hero);stepFauna(animals,plain,open,hero,h,{hero});
      assert.ok(animalGap(a,hero)>=-1e-7);
      assert.ok(Math.abs(angle(a.heading-heading))<=3.5*h+1e-7);
      if(a.moving){
        const d=Math.hypot(a.x-x,a.z-z);
        assert.ok(Math.abs(angle(Math.atan2(a.x-x,z-a.z)-a.heading))<1e-7);
        assert.ok(Math.abs(d-a.speed*h)<1e-7&&a.speed<=.72*scale);
        if(a.sideStep)steps+=d;
      }
      offset=Math.max(offset,Math.abs(body.pos.z));
    }
    assert.ok(body.pos.x>=2&&offset<.45);
    assert.ok(steps>.35&&steps<.98,'a few steps, '+steps);
  }
});

test('no pursuit through a wall, no response to an overhead crossing, no step through a neighbour',()=>{
  const h=.05;
  for(const scenario of ['wall','above','slow','neighbour','pen']){
    const {a,animals,care,home}=fixture('chicken');
    home.bag.grain=scenario==='above'?1:0;
    a.seed=1500; // A quiet phase, so only a reaction could move the bird.
    const hero=at(-1.6,0,scenario==='slow'?.48:2.5);
    if(scenario==='above')hero.y+=3;
    const blocked=(x:number)=>scenario==='wall'&&Math.abs(x+.8)<.19;
    const occupied=(_x:number,z:number)=>scenario==='pen'||scenario==='neighbour'&&z<-.025;
    for(let i=0;i<20;i++){
      care.tick(h,hero);stepFauna(animals,plain,blocked,hero,h,{hero,occupied});
      assert.ok(a.z>=-.025);
    }
    if(scenario==='neighbour')assert.ok(a.z>.03);
    else assert.equal(Math.hypot(a.x,a.z),0);
  }
});

test('flanks remain accessible at rest, throughout the reservation and after a real dismount hold',()=>{
  for(const side of [-1,1])for(const scale of [.85,1,1.15]){
    const {a,animals,care}=fixture('donkey',scale);
    const hero=at(side*(.445+.253*scale),-.31*scale);
    for(let i=0;i<15;i++){
      care.tick(.05,hero);stepFauna(animals,plain,open,hero,.05,{hero});
    }
    assert.ok(care.riders(hero).includes(a));
    assert.ok(care.targets(hero).some(t=>t.id.includes('water:')));
    assert.equal(a.heading,0);assert.equal(Math.hypot(a.x,a.z),0);
    const before=structuredClone(a);
    for(const dt of [0,-1,NaN,Infinity])stepFauna(animals,plain,open,hero,dt,{hero});
    assert.deepEqual(a,before);
    const far=at(6,0,3);
    stepFauna(animals,plain,open,far,.1,{hero:{...far,id:a.id}});
    assert.deepEqual(a,before);
    care.riding(a,true);
    const mounted=structuredClone(a);
    stepFauna(animals,plain,open,hero,.1,{hero,ridden:a.id});
    assert.deepEqual(a,mounted);
    care.riding(a,false);
    for(let i=0;i<30;i++){
      care.tick(.1,far);stepFauna(animals,plain,open,far,.1,{hero:far});
    }
    assert.ok(a.care!.postRideHold);assert.equal(a.heading,0);assert.equal(Math.hypot(a.x,a.z),0);
    for(let i=0;i<90;i++){
      care.tick(.1,far);stepFauna(animals,plain,open,far,.1,{hero:far});
    }
    assert.ok(Math.hypot(a.x,a.z)>.1);
  }
});

test('a close water offer clears the bowl before placement and never pivots the rim through the giver',()=>{
  for(const hz of [12,60])for(const slope of [0,.18,.26])for(const side of [-1,1]){
    const {a,animals,care,home,use}=fixture('donkey',1.15,Math.PI);
    const floor:FaunaTerrain={inside:()=>true,heightAt:(x,z)=>2.5+slope*(x-.54*z)};
    supportIncline(a,floor);
    const hero=at(side*.8*Math.sin(2*Math.PI/3),.4);
    if(animalGap(a,hero)<0)continue;
    use('water',hero);
    assert.equal(home.bag.water,0);
    let placed:number|undefined;
    for(let i=0;i<3.1*hz;i++){
      const heading=a.heading,previous=animalGap(a,hero);
      care.tick(1/hz,hero);
      stepFauna(animals,floor,open,hero,1/hz,{hero});
      assert.ok(animalGap(a,hero)>=Math.min(previous,0)-1e-6);
      assert.ok(Math.abs(angle(a.heading-heading))<=2.65/hz+1e-7);
      assert.equal(Math.hypot(a.x,a.z),0);
      if(a.care!.elapsed>=0){
        assert.ok(animalGap(a,hero)>=-1e-7);
        placed??=a.heading;
        assert.equal(a.heading,placed);
      }
    }
    assert.notEqual(placed,undefined);
  }
});

test('grain, guidance, release and settling keep priority over a crossing',()=>{
  for(const kind of ['chicken','donkey'] as const){
    const {a,care,animals,use,home}=fixture(kind);
    const hero=at(0,-1.53,0,2.5);
    const step=()=>{care.tick(.05,hero);stepFauna(animals,plain,open,hero,.05,{hero});};
    use(kind==='chicken'?'grain':'water',hero);
    for(let i=0;i<90;i++){
      step();assert.equal(a.sideStep,undefined);assert.equal(a.speed,0);
    }
    assert.equal(kind==='chicken'?home.bag.grain:home.bag.water,0);
    use('lead',hero);
    hero.vz=-care.walkSpeed!;
    for(let i=0;i<370;i++){
      hero.z+=hero.vz*.05;step();
      assert.ok(a.care?.leading);assert.ok(animalGap(a,hero)>0);
      assert.equal(a.sideStep,undefined);
    }
    assert.ok(a.z<-10&&a.z-hero.z<a.radius+1.45);
    use('release',hero);
    const z=a.z;
    for(let i=0;i<17;i++)step();
    assert.equal(a.z,z);assert.equal(a.homeZ,z);assert.equal(care.walkSpeed,null);
  }
});

test('a recall leaves a walk to the saddle through three grain lures, even for a large donkey',()=>{
  for(const scale of [.85,1.15])for(const hz of [12,60]){
    const {a,animals,home,care,use}=fixture('donkey',scale,-1.06);
    a.z=a.homeZ=5.7;
    use('lead',at(0,4.2));
    const hens=[[.63,.15],[-.8,.5],[.4,1.3]].map(([x,z],i)=>{
      const b=fixture('chicken',[.85,1.15,1][i],i-1).a;
      b.id+='-'+i;b.x=b.homeX=x;b.z=b.homeZ=z;
      animals.push(b);
      return b;
    });
    const ride=new Riding({walkSpeed:2.5});
    const world=ridingWorld({physics:home.physics,obstacles:[],blocked:open,occupied:open,shore:open,animals:()=>animals});
    const hero=at(0,0),h=1/hz;
    const advance=(calling:boolean)=>{
      const last=hens.map(b=>({x:b.x,z:b.z,heading:b.heading}));
      care.tick(h,hero);
      stepFauna(animals,plain,open,hero,h,{hero:calling?{...hero,clearFor:a}:hero});
      hens.forEach((b,i)=>{
        assert.ok(animalGap(b,hero)>=0);
        for(const other of animals)if(b!==other)
          assert.ok(Math.hypot(b.x-other.x,b.z-other.z)>=b.radius+other.radius+.03-1e-6);
        if(!b.sideStep?.donkey)return;
        assert.ok(Math.abs(angle(b.heading-last[i].heading))<=2.6*h+1e-6);
        const dx=b.x-last[i].x,dz=b.z-last[i].z;
        assert.ok(Math.hypot(dx,dz)<=.535*b.scale*h+1e-6);
        if(b.moving)assert.ok(Math.abs(angle(Math.atan2(dx,-dz)-b.heading))<1e-6);
      });
    };
    for(let i=0;i<7*hz&&Math.hypot(a.x,a.z)>1.722;i++)advance(true);
    assert.ok(Math.hypot(a.x,a.z)<=1.722);
    use('release',hero);
    for(let i=0;i<hz;i++)advance(true);
    const preview=()=>ride.previewMount({...a,...ridingBody(a.scale),approved:true,visualReady:true},hero,world);
    assert.ok(preview(),'both the animal and the approach must be clear');
    const positions=hens.map(b=>[b.x,b.z]);
    for(let i=0;i<hz*2;i++)advance(false);
    assert.deepEqual(hens.map(b=>[b.x,b.z]),positions);
    assert.ok(preview());
    for(let i=0;i<hz*2;i++)advance(false);
    assert.ok(hens.every(b=>!b.sideStep));
    assert.ok(hens.some((b,i)=>Math.hypot(b.x-positions[i][0],b.z-positions[i][1])>.08));
  }
});

test('a recall cannot push a confined hen or interrupt her grain handoff',()=>{
  const {a,animals,care,use}=fixture('chicken');
  const mount=fixture('donkey').a;
  mount.z=mount.homeZ=4;animals.push(mount);
  const hero={...at(0,-1.3),clearFor:mount};
  use('grain',hero);
  const h=.05;
  for(let i=0;i<40;i++){
    care.tick(h,hero);stepFauna(animals,plain,open,hero,h,{hero});
    assert.equal(a.sideStep,undefined);assert.equal(a.speed,0);
  }
  let attempts=0;
  for(let i=0;i<60;i++){
    care.tick(h,hero);stepFauna(animals,plain,open,hero,h,{hero,
      occupied:(x,z)=>{if(z>2)return false;attempts++;return true;}});
  }
  assert.ok(attempts>0&&attempts<70);
  assert.equal(Math.hypot(a.x,a.z),0);
  assert.equal(a.moving,false);
});

test('5 · a loose donkey takes a forward step clear of a runner, with no sliding or snap',()=>{
  function crossing(hz:number,scale:number){
    const {a,animals,care}=fixture('donkey',scale);
    const dt=1/hz;
    for(let i=0;i<Math.ceil(.54*hz);i++){
      const hero=at(-4.2+i*5.2*dt,0,5.2);
      const {x,z,heading}=a;
      care.tick(dt,hero);stepFauna(animals,plain,open,hero,dt,{hero});
      assert.ok(animalGap(a,hero)>=-1e-7);
      assert.ok(Math.abs(angle(a.heading-heading))<=2.6*dt+1e-7);
      assert.ok(Math.hypot(a.x-x,a.z-z)<=1.45*scale*dt+1e-7);
      if(a.moving)assert.ok(Math.abs(angle(Math.atan2(a.x-x,z-a.z)-a.heading))<1e-7);
    }
    assert.ok(a.z<-.28&&a.z>-.95,'one short stride, '+a.z);
    return [a.x,a.z,a.heading];
  }
  for(const hz of [12,30,60,120])for(const scale of [.85,1,1.15])
    assert.deepEqual(crossing(hz,scale),crossing(hz,scale));
});

test('5 · the saddle remains accessible beside a person, behind a partition and during a recall',()=>{
  for(const scenario of ['walk','wall','neighbour','recall','held','beside','above','away']){
    const {a,animals,care}=fixture('donkey');
    const hero=at(scenario==='beside'?-.92:-2.61,0,scenario==='walk'?2.5:scenario==='away'?-5.2:5.2);
    if(scenario==='above')hero.y+=3;
    a.seed=1500;
    const blocked=(x:number)=>scenario==='wall'&&Math.abs(x+1.3)<.2;
    const occupied=()=>scenario==='neighbour';
    const passed={...hero,clearFor:scenario==='recall'?a:undefined,id:scenario==='held'?a.id:undefined};
    for(let i=0;i<18;i++){
      care.tick(.05,hero);stepFauna(animals,plain,blocked,hero,.05,{hero:passed,occupied});
    }
    assert.equal(Math.hypot(a.x,a.z),0,scenario);
  }
});
