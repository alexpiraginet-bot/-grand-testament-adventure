import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {AnimalCare,animalYards,CARE} from '../src/animal-care.ts';
import {stepFauna,type FaunaAgent,type FaunaBlocker} from '../src/fauna-simulation.ts';
import {landClear,supportIncline,faunaObstacles} from '../src/fauna-steering.ts';
import {createFaunaPopulation,generateFaunaSector} from '../src/fauna-population.ts';
import {faunaAssetsManifest} from '../src/fauna-assets-manifest.ts';
import {Household} from '../src/household.ts';
import {candidates,headingTo,receiver,switchFocus} from '../src/interactions.ts';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {buildingPoint,insideObstacle,missionRoutes,distanceToSegment,settlementLayout,type Obstacle} from '../src/world-layout.ts';

const read=(file:string)=>JSON.parse(readFileSync(new URL('../public/world/'+file+'.json',import.meta.url),'utf8'));
const meta=read('cafarnaum');
const plain=new Terrain({...meta,n:17,size:1024,step:64},new Int16Array(17*17).fill(250));
const open:FaunaBlocker=()=>false;
const catalog=faunaAssetsManifest(false);
const bodies=Object.fromEntries(catalog.map(s=>[s.kind,s.body]));
function animal(kind:FaunaAgent['kind']='chicken',x=0,z=0):FaunaAgent{
  return {id:'fauna:92471:-1:0:'+kind+':2',kind,x,z,y:2.5,scale:1,heading:0,homeX:x,homeZ:z,
    ...(bodies[kind]??bodies.chicken),moving:false,speed:0,time:0,phase:1,seed:4284};
}
function fixture(a=animal(),extras:Obstacle[]=[]){
  const home=new Household(new VillagePhysics(plain,[],extras));
  const agents=[a],care=new AnimalCare(home,()=>agents);
  const p={x:0,z:-(a.radius+.7)};
  const step=(n:number,blocked=open)=>{
    for(let i=0;i<n;i++){care.tick(.05,p);stepFauna(agents,plain,blocked,p,.05);}
  };
  const target=(label:string)=>{
    const t=care.targets(p).find(t=>t.label===label);assert.ok(t,label);return t;
  };
  return {care,home,p,a,agents,step,target};
}

test('only scene-visible domestics with valid bounds have pins or actions; stale presses spend nothing',()=>{
  const {agents,p,care,home,target}=fixture();
  agents.push(animal('fish'),animal('goat'),animal('sheep'),{...animal('donkey'),halfHeight:NaN});
  assert.deepEqual(care.markers().map(m=>m.name),['Galinha']);
  assert.deepEqual(care.targets(p).map(t=>t.label),['Oferecer grãos','Acalmar galinha','Chamar galinha']);
  const id=target('Oferecer grãos').id;
  assert.equal(care.use(id.replace('grain','water'),p),false);
  assert.equal(care.use(id,{x:45,z:0}),false);
  const grain=home.bag.grain;
  agents.shift();
  assert.deepEqual(care.markers(),[]);
  assert.equal(care.use(id,p),false);assert.equal(home.bag.grain,grain);
});

test('a low bench can block feeding below the eye line; no reaching through walls or raised ground',()=>{
  for(const top of [3.4,5]){
    const {home,p,a,care}=fixture(animal(),[{x:0,z:-.26,hx:1,hz:.08,rot:0,bottom:2.5,top}]);
    assert.equal(home.physics.clearLine(p,a),top<3.5);
    assert.deepEqual(care.targets(p),[]);
  }
  const {a,p,care}=fixture();a.y+=.51;
  assert.deepEqual(care.targets(p),[]);
});

test('E preserves the mission unless Q explicitly picks a different action; calm needs no resources',()=>{
  const {a,p,care,home,step}=fixture(animal('donkey'));
  home.bag.water=0;
  const list=candidates(care.targets(p),{pos:p,height:2.5,heading:headingTo(p,a)},
    {clearLine:(a,b)=>home.physics.clearLine(a,b),deepWater:()=>false});
  assert.deepEqual(list.map(t=>t.label),['Acalmar jumento','Conduzir jumento']);
  const situation={ongoing:null,candidates:list,mission:{label:'Ouvir'}};
  assert.equal(receiver({...situation,chosen:null}).to,'mission');
  const chosen=switchFocus(list,null);
  assert.equal(receiver({...situation,chosen}).to,'target');
  assert.equal(switchFocus(list,chosen),list[1].id);
  assert.equal(care.use(chosen!,p),true);
  assert.equal(care.use(chosen!,p),false);
  assert.equal(care.diagnostics().calmed,1);assert.equal(a.care?.response,'calm');
  step(50);
  assert.deepEqual(care.targets(p).map(t=>t.label),['Conduzir jumento']);
  step(115);assert.ok(care.targets(p).some(t=>t.id===chosen));
});

for(const kind of ['chicken','donkey'] as const){
  const bird=kind==='chicken',supply=bird?'grain':'water',label=bird?'Oferecer grãos':'Dar água ao jumento';
  test(kind+' consumes one matching unit, persists the satchel, turns in place and respects pause and cooldown',()=>{
    const {a,p,care,home,step,target}=fixture(animal(kind));
    let saved:string|null=null;
    const slot={getItem:()=>saved,setItem:(_k:string,v:string)=>{saved=v;}};
    home.bind('test',slot);
    const old={...home.bag},id=target(label).id;
    home.bag[supply]=0;
    assert.equal(care.use(id,p),false);
    home.bag[supply]=old[supply];
    a.heading=Math.PI;
    assert.equal(care.use(id,p),true);assert.equal(care.use(id,p),false);
    assert.deepEqual(home.bag,{...old,[supply]:old[supply]-1});
    const reopened=new Household(new VillagePhysics(plain,[],[]));
    reopened.bind('test',slot);assert.deepEqual(reopened.bag,home.bag);
    assert.ok(a.care!.elapsed<0);assert.ok(care.gesture);
    const before=structuredClone(a);
    for(const dt of [0,-1,NaN,Infinity]){care.tick(dt,p);stepFauna([a],plain,open,p,dt);}
    assert.deepEqual(a,before);
    p.x=4;step(30);
    assert.ok(Math.abs(a.heading)<1e-6);assert.equal(a.care?.offeredFrom?.x,0);
    assert.equal(a.x,0);assert.equal(a.z,0);
    p.x=0;step(80);assert.equal(a.care!.response,'quiet');assert.equal(care.gesture,false);
    home.bag[supply]=1;
    assert.equal(care.use(id,p),false);
    step(CARE.foodDelay*20);assert.equal(care.use(id,p),true);
    assert.equal(home.bag[supply],0);
  });

  test(kind+' can be approached, follows beyond its home radius, and can be released from behind',()=>{
    const {a,p,care,step,target}=fixture(animal(kind));
    p.z=-1.35;step(35);
    assert.ok(Math.hypot(a.x-p.x,a.z-p.z)<1.5);
    const lead=target(bird?'Chamar galinha':'Conduzir jumento');
    assert.ok(care.use(lead.id,p));
    assert.equal(care.walkSpeed,bird?CARE.chickenPace:CARE.donkeyPace);
    for(let i=0;i<600;i++){
      p.z-=.05*care.walkSpeed!;step(1);
      assert.equal(a.care?.leading,true);assert.ok(a.z>p.z);
      assert.ok(a.z-p.z<a.radius+1.45,'animal fell behind the guided walk');
    }
    assert.ok(a.z<-15);
    const stop=target(bird?'Soltar galinha':'Soltar jumento');
    assert.deepEqual(stop.anchor,p);assert.ok(care.use(stop.id,p));
    assert.equal(care.walkSpeed,null);assert.equal(a.homeZ,a.z);
    assert.equal(care.diagnostics().leading,null);
    assert.equal(care.use(stop.id,p),false);
  });
}

test('only one animal can follow and the pace clears if an actor is unloaded or the player runs out of earshot',()=>{
  const {a,agents,p,care,target,step}=fixture(animal('donkey'));
  const hen=animal('chicken',1,p.z);
  agents.push(hen);
  assert.ok(care.use(target('Conduzir jumento').id,p));step(25);
  assert.ok(!care.targets(p).some(t=>t.label==='Chamar galinha'));
  agents.shift();step(1);
  assert.equal(care.walkSpeed,null);assert.equal(a.care?.leading,false);
  assert.ok(care.use(target('Chamar galinha').id,p));
  p.x+=CARE.voiceReach+2;step(1);
  assert.equal(hen.care?.leading,false);assert.equal(care.walkSpeed,null);
});

test('guided donkey detours around a cart, never tunnels through its footprint and waits at a solid wall',()=>{
  for(const wall of [false,true]){
    const {care,p,a,step,target}=fixture(animal('donkey'));
    const blocked=(x:number,z:number)=>Math.abs(z+3)<.31&&(wall||Math.abs(x)<.88);
    assert.ok(care.use(target('Conduzir jumento').id,p));
    p.z=-7;
    for(let i=0;i<260;i++){
      const {x,z}=a;step(1,blocked);
      assert.ok(Math.hypot(a.x-x,a.z-z)<.06);
      assert.ok(landClear(plain,blocked,a.x,a.z,a.radius));
    }
    if(wall){
      assert.ok(a.z>-2);assert.equal(care.walkSpeed,null);
    }else{
      assert.ok(Math.hypot(a.x-p.x,a.z-p.z)<a.radius+1.1,JSON.stringify(a));
      assert.equal(a.care!.leading,true);
    }
  }
});

test('the dry support ring rejects water and cliffs and resolves pitch and roll relative to heading',()=>{
  const a=animal('donkey');
  const slope={inside:()=>true,heightAt:(x:number,z:number)=>3+.08*x+.14*z};
  supportIncline(a,slope);
  assert.ok(Math.abs(a.incline!.pitch+Math.atan(.14))<1e-5);
  assert.ok(Math.abs(a.incline!.roll-Math.atan(.08))<1e-5);
  a.heading=Math.PI/2;supportIncline(a,slope);
  assert.ok(Math.abs(a.incline!.pitch-Math.atan(.08))<1e-5);
  for(const y of [-1,6]){
    assert.ok(!landClear({...slope,heightAt:x=>x>.65?y:3},open,0,0,a.radius));
  }
});

test('the initial market has approved domestics beside the mission route, with all placement guards intact',()=>{
  const t=new Terrain(meta,decodeHeights(read('cafarnaum-heights')));
  const start=t.meta.points.start,courtyards=animalYards(start),routes=missionRoutes(t);
  const options={terrain:t,routes,buildings:settlementLayout(t,routes),courtyards,blocked:open,bodies,
    species:catalog.map(a=>a.kind)};
  const sector={x:-1,z:0},agents=generateFaunaSector(options,sector);
  const close=agents.filter(a=>Math.hypot(a.x-start[0],a.z-start[1])<12);
  for(const spec of catalog)assert.ok(close.some(a=>a.kind===spec.kind),spec.kind);
  for(const a of close)assert.ok(routes.every(r=>distanceToSegment(a.x,a.z,r)>=r.r+a.radius+.5));
  assert.deepEqual(generateFaunaSector({...options,species:[]},sector),[]);
  assert.deepEqual(generateFaunaSector({...options,blocked:()=>true},sector),[]);
});

test('a guided animal keeps its identity when its birth sector is evicted and reloaded',()=>{
  const pop=createFaunaPopulation({terrain:plain,buildings:[],routes:[],blocked:open,bodies,species:['donkey'],
    sectorSize:64,loadRadius:48,maxLoadedSectors:1,maxCachedSectors:1,maxAgents:1,
    courtyards:[{id:'donkey',x:40,z:40,radius:2,preferred:'donkey'}]});
  const p={x:40,z:38.4};
  let view=pop.update(p);
  const a=view.agents[0];
  assert.ok(a);
  const care=new AnimalCare(new Household(new VillagePhysics(plain,[],[])),()=>view.agents);
  assert.ok(care.use(care.targets(p).find(t=>t.label==='Conduzir jumento')!.id,p));
  for(const x of [55,70,90,115,150,120,95,65,43]){
    a.x=p.x=x;view=pop.update(p);care.tick(.05,p);
    assert.equal(view.agents.length,1);assert.equal(view.agents[0],a);
    assert.equal(care.diagnostics().leading,a.id);
  }
  assert.ok(pop.diagnostics().generatedSectors>=3);
});

test('the donkey can pass hens attracted to grain in the starting yard without overlapping them',()=>{
  const start=meta.points.start as [number,number];
  const options={terrain:plain,routes:[],buildings:[],courtyards:animalYards(start),blocked:open,bodies,
    species:catalog.map(a=>a.kind)};
  const agents=generateFaunaSector(options,{x:-1,z:0});
  const donkey=agents.find(a=>a.kind==='donkey')!;
  assert.equal(agents.filter(a=>a.kind==='chicken').length,3);
  const p={x:donkey.x+.46,z:donkey.z-donkey.radius-.71};
  const care=new AnimalCare(new Household(new VillagePhysics(plain,[],[])),()=>agents);
  const lead=care.targets(p).find(t=>t.label==='Conduzir jumento')!;
  assert.ok(care.use(lead.id,p));
  const angle=Math.atan2(start[0]-p.x,start[1]-p.z);
  for(let i=0;i<280;i++){
    if(i<200){p.x+=.05*CARE.donkeyPace*Math.sin(angle);p.z+=.05*CARE.donkeyPace*Math.cos(angle);}
    care.tick(.05,p);stepFauna(agents,plain,open,p,.05);
    for(const hen of agents)if(hen!==donkey){
      assert.ok(Math.hypot(hen.x-donkey.x,hen.z-donkey.z)>=hen.radius+donkey.radius+.03-1e-6);
    }
  }
  assert.equal(care.diagnostics().leading,donkey.id);
  assert.ok(Math.hypot(donkey.x-p.x,donkey.z-p.z)<1.95);
});

test('the body broadphase catches small posts between probes and preserves round corners across cell boundaries',()=>{
  const post={x:.41,z:.22,hx:.035,hz:.032,rot:.32};
  const box={x:-8.02,z:7.96,hx:.7,hz:.23,rot:Math.PI*.32};
  const blocked=faunaObstacles([post,box]);
  assert.ok(!blocked(0,0));
  assert.ok(!landClear(plain,blocked,0,0,.91),'missed a post within the body');
  // A round body needs a round corner, so a point inside the expanded
  // rectangular corner can still be a safe place to stand.
  const openCorner=buildingPoint(box,box.hx+.15+.75,box.hz+.15+.75);
  const closeCorner=buildingPoint(box,box.hx+.15+.55,box.hz+.15+.55);
  assert.equal(blocked.disc!(openCorner.x,openCorner.z,.91),false);
  assert.equal(blocked.disc!(closeCorner.x,closeCorner.z,.91),true);
  assert.ok(blocked.disc!(-10,7.96,2.3),'future body larger than the current grid margin');
  for(let i=-15;i<16;i++)for(let j=-15;j<16;j++){
    const x=box.x+i*.073,z=box.z+j*.09;
    assert.equal(blocked(x,z),insideObstacle(x,z,box,.15));
  }
  let lookups=0;
  const woods=faunaObstacles([],(_x,_z,extra)=>{lookups++;return extra>.6;});
  assert.ok(landClear(plain,woods,5,5,.28));assert.equal(lookups,1);
  assert.ok(!landClear(plain,woods,5,5,.91));assert.equal(lookups,2);
});

test('a pedestrian has priority and a guided animal can walk around their occupied body',()=>{
  const {care,p,a,target}=fixture(animal('donkey'));
  assert.ok(care.use(target('Conduzir jumento').id,p));
  const occupied=(x:number,z:number,r:number)=>Math.hypot(x,z+3.2)<r+.34;
  p.z=-7;
  for(let i=0;i<245;i++){
    care.tick(.05,p);stepFauna([a],plain,open,p,.05,{occupied});
    assert.ok(!occupied(a.x,a.z,a.radius));
  }
  assert.ok(Math.hypot(a.x-p.x,a.z-p.z)<a.radius+1.1);
  assert.equal(care.diagnostics().leading,a.id);
});
