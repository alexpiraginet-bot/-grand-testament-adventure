import {test} from 'node:test';
import assert from 'node:assert/strict';
import {homes,boxes,terrain} from '../tools/quarter/fixture.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {roofFootprint,roofLadders} from '../src/roof-access.ts';
import {distance,doorPin,floorAt} from '../src/cartography.ts';
import {canWalk,type WalkMesh} from '../src/cartography-route.ts';
import {accessTrails,marketSquare} from '../src/galilee-access.ts';
import {RegionalGuide} from '../src/galilee-roads-guide.ts';
import {matchesPlace} from '../src/worldmap.ts';
import {terraceStops} from '../src/worldmap-terraces.ts';

const outside=boxes.slice(homes.length);
const ladders=roofLadders(homes,new VillagePhysics(terrain,homes,outside));
// Reserve the entire ladder footprint, even under the higher rungs.
const physics=new VillagePhysics(terrain,homes,[...outside,...ladders.map(roofFootprint)]);
const street={
  inside:(x:number,z:number)=>terrain.inside(x,z,60),
  blocked:(x:number,z:number)=>physics.blocked(x,z),
  heightAt:(x:number,z:number)=>physics.heightAt(x,z),
};
const stops=terraceStops(ladders,marketSquare,street);
const find=(q:string)=>stops.filter(t=>matchesPlace(q,t.terms)).map(t=>t.home+1).sort((a,b)=>a-b);

test('street search folds accents and finds numbered houses, landmarks and only the two jump pairs',()=>{
  assert.equal(stops.length,15);
  assert.equal(find('TERRAÇO').length,15);
  assert.deepEqual(find('terracos'),find('  ESCADA  '));
  assert.deepEqual(find('cafarnaum terraço'),find('escadas'));
  assert.deepEqual(find('escada da padaria'),[8,47]);
  assert.deepEqual(find('PAO mesa'),[8,47]);
  assert.deepEqual(find('praia'),[41]);
  assert.deepEqual(find('oleiros patio'),[98]);
  assert.deepEqual(find('poco praca'),[237]);
  assert.deepEqual(find('feira pescadores'),[434]);
  assert.deepEqual(find('Casa 8'),[8]);
  assert.deepEqual(find('casa 33'),[]);
  assert.deepEqual(find('SALTO'),[338,339,397,398]);
  assert.deepEqual(find('dupla do alto'),[338,339]);
  assert.deepEqual(find('planicie pular'),[397,398]);
  assert.deepEqual(find('dupla da planície'),[397,398]);
  assert.deepEqual(find('salto praia'),[]);
  for(const [a,b] of [[338,339],[397,398]]){
    const one=stops.find(t=>t.home===a-1)!,two=stops.find(t=>t.home===b-1)!;
    assert.ok(one.note.endsWith('Salto até a Casa '+b));
    assert.ok(two.note.endsWith('Salto até a Casa '+a));
  }
});

test('each saved terrace pin ends on walkable ground at the ladder, in order from the player',()=>{
  const env:WalkMesh={...street,homes,clearLine:(a,b)=>physics.clearLine(a,b),gateOpen:id=>!!physics.doors.get(id)?.open};
  const guide=new RegionalGuide(env,accessTrails());
  let last=0;
  for(const {pin,home} of stops){
    const l=ladders.find(l=>l.home===home)!,h=homes.find(h=>h.id===home)!;
    assert.deepEqual(pin,{label:'Terraço · '+doorPin(h).label,x:l.start.x,z:l.start.z});
    assert.equal(street.heightAt(pin.x,pin.z),l.start.y);
    assert.ok(!floorAt(pin,homes)&&!street.blocked(pin.x,pin.z));
    assert.ok(distance(marketSquare,pin)>=last);
    last=distance(marketSquare,pin);
    guide.sync(marketSquare,pin,0);guide.advance(Infinity);
    assert.ok(guide.usable,pin.label);
    assert.equal(guide.gate,null);
    assert.ok(distance(guide.points.at(-1)!,pin)<.01,pin.label);
    for(let i=1;i<guide.points.length;i++)assert.ok(canWalk(env,guide.points[i-1],guide.points[i]),pin.label);
  }
  assert.equal(terraceStops(ladders,ladders.at(-1)!.start,street)[0].home,ladders.at(-1)!.home);
});

test('without a second valid access there is no jump hint, even when the first ladder remains',()=>{
  const pair=ladders.filter(l=>l.home===337||l.home===338);
  const [a,b]=pair;
  assert.deepEqual(terraceStops(undefined,marketSquare,street),[]);
  for(const env of [
    {...street,blocked:(x:number)=>x===b.start.x},
    {...street,inside:(x:number)=>x!==b.start.x},
    {...street,heightAt:(x:number,z:number)=>x===b.start.x?b.end.y:street.heightAt(x,z)},
  ]){
    const only=terraceStops(pair,marketSquare,env);
    assert.deepEqual(only.map(t=>t.home),[a.home]);
    assert.ok(!only[0].pair&&!matchesPlace('salto',only[0].terms));
    assert.doesNotMatch(only[0].note,/salto/i);
  }
  assert.deepEqual(terraceStops([{...a,start:{...a.start,y:NaN}}],marketSquare,street),[]);
});
