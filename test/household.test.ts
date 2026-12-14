import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {buildingPoint,missionRoutes,settlementLayout} from '../src/world-layout.ts';
import {planDwelling} from '../src/dwelling-plan.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {Household,fixturePoint} from '../src/household.ts';
import {candidates,headingTo} from '../src/interactions.ts';
import {RUNTIME_MODELS} from '../src/runtime-models.ts';

const read=(file:string)=>JSON.parse(readFileSync(new URL('../public/world/'+file+'.json',import.meta.url),'utf8'));
const t=new Terrain(read('cafarnaum'),decodeHeights(read('cafarnaum-heights')));
const homes=settlementLayout(t,missionRoutes(t)).map((p,i)=>planDwelling(t,p,i));
const make=()=>new Household(new VillagePhysics(t,homes,[]));
const p={x:-9,z:35};

test('every furnished station has a reachable, unobstructed hand interaction',()=>{
  const life=make(),physics=life.physics;
  physics.restore(homes.map(h=>h.id));
  let total=0;
  for(const h of homes){
    const b=h.plan;
    for(const f of h.fixtures){
      const target=fixturePoint(h,f),id=f.kind+':'+h.id;
      let ok=false;
      for(let i=0;i<12&&!ok;i++){
        const v=i*Math.PI/6;
        const pos=buildingPoint(b,f.x+Math.sin(v)*.96,f.z+Math.cos(v)*.96);
        if(physics.blocked(pos.x,pos.z)||physics.at(pos.x,pos.z)!==h)continue;
        const choice=candidates(life.targets(pos),{pos,heading:headingTo(pos,target),height:b.y},
          {clearLine:(p,q)=>physics.clearLine(p,q),deepWater:()=>false});
        if(choice.some(t=>t.id===id))ok=true;
      }
      assert.ok(ok,id);total++;
    }
  }
  assert.equal(total,632);
});

test('the inside rail can be reached from behind an open leaf in narrow courts',()=>{
  const life=make(),world=life.physics;
  world.restore([]);
  for(const id of [35,48,58,66,92]){
    const h=homes[id],b=h.plan,door=world.doors.get(id)!;
    const place=(x:number,z:number)=>buildingPoint(b,h.gate.x+x,b.d/2+z);
    const outside=place(0,.62),center=place(0,-1.45),safe=place(.84,-1.45);
    let pos=outside;
    const move=(to:typeof pos)=>world.moveBody(pos,to.x-pos.x,to.z-pos.z,world.heightAt(pos.x,pos.z),true);
    function walk(to:typeof pos){
      pos=move(to);
      assert.ok(Math.hypot(pos.x-to.x,pos.z-to.z)<.01,'unreachable position in house '+id);
    }
    function use(look:typeof pos,open:boolean){
      const hero={pos,heading:headingTo(pos,look),height:world.heightAt(pos.x,pos.z)};
      const available=candidates(life.targets(pos),hero,{clearLine:(a,b)=>world.clearLine(a,b),deepWater:()=>false});
      const target=available.find(t=>t.id==='door:'+id);
      assert.ok(target,'missing door action in house '+id);
      assert.equal(target.label,open?'Abrir porta':'Fechar porta');
      assert.equal(life.use(target.id,pos),true);
      assert.ok(!life.targets(pos).some(t=>t.id===target.id));
      world.step(1,pos);
      assert.equal(door.moving,false);
      assert.equal(door.open,open);
    }
    use(center,true);walk(center);walk(safe);use(outside,false);
    walk(place(-1.2,-1.06));use(outside,true);
    // The open leaf hides the original jamb and still blocks a direct walk.
    assert.equal(world.clearLine(pos,place(.07,-.412)),false);
    const blocked=move(center);
    assert.ok(Math.hypot(blocked.x-center.x,blocked.z-center.z)>.7);
    use(door.leaf,false);walk(safe);use(outside,true);walk(center);walk(outside);
  }
});

test('a full meal consumes resources just once, respects pause and persists independently of the story',()=>{
  const values=new Map<string,string>();
  const slot={getItem:(k:string)=>values.get(k)??null,setItem:(k:string,v:string)=>{values.set(k,v);}};
  const life=make();
  life.bind('first',slot);
  assert.equal(life.use('oven:5',p),false);
  life.use('grain:44',p);life.use('water:5',p);
  assert.equal(life.use('mill:44',p),true);
  assert.equal(life.use('mill:44',p),false);
  assert.equal(life.bag.grain,4);
  const left=life.job!.remaining;
  life.tick(0,p);assert.equal(life.job!.remaining,left);
  life.tick(.5,p);life.persist();life.bind('first',slot);
  assert.equal(life.job!.remaining,left-.5);
  life.tick(2,p);assert.equal(life.bag.flour,1);
  life.use('oven:5',p);life.tick(4,p);life.tick(4,p);
  assert.deepEqual(life.bag,{grain:4,water:5,flour:0,bread:1});
  life.use('mat:5',p);life.use('lamp:5',p);
  assert.equal(life.bag.bread,0);
  life.bind('second',slot);
  assert.equal(life.period,'morning');assert.equal(life.lamps.has(5),false);
  life.bind('first',slot);assert.equal(life.period,'sunset');assert.equal(life.lamps.has(5),true);
});

test('future or invalid household state does not overwrite data and storage failure does not stop play',()=>{
  let writes=0;
  const life=make();
  for(const bad of ['{','{"v":2}',JSON.stringify({...life.snapshot(),bag:{grain:-3}}),JSON.stringify({...life.snapshot(),lamps:['x']})]){
    life.bind('slot',{getItem:()=>bad,setItem:()=>{writes++;}});
    life.use('lamp:5',p);assert.equal(life.local,false);
  }
  assert.equal(writes,0);
  life.bind('no-space',{getItem:()=>null,setItem:()=>{throw Error('quota');}});
  life.setPeriod('night');assert.equal(life.period,'night');assert.equal(life.local,false);
});

test('loading counts and downloads exclude the superseded closed facades',()=>{
  assert.equal(RUNTIME_MODELS.length,11);
  assert.ok(RUNTIME_MODELS.includes('heroi'));assert.ok(!RUNTIME_MODELS.some(id=>id.startsWith('casa-basalto-')));
});
