import {test} from 'node:test';
import assert from 'node:assert/strict';
import {world} from '../tools/region-fixture.ts';
import {roofCrossings} from '../src/roof-crossings.ts';
import {registerRoofAccess,roofLadders} from '../src/roof-access.ts';
import {matchesPlace} from '../src/worldmap.ts';
import {roofTownAt,terraceStops} from '../src/worldmap-terraces.ts';
import {distance} from '../src/cartography.ts';
import {marketSquare} from '../src/galilee-access.ts';

const {city,physics,env,terrain}=world();
physics.addMarketCovers(city.market);
for(const t of city.work)physics.addBody(t.box);
const ladders=roofLadders(city.homes,physics),pairs=roofCrossings(ladders);
registerRoofAccess(physics,ladders);
const first=city.towns[0].homes[0].id;
const cities=[{name:'Cafarnaum',center:marketSquare,homes:city.homes.slice(0,first)},...city.towns];
const street={...env,inside:(x:number,z:number)=>terrain.inside(x,z,60)};
const plain=(s:string)=>s.normalize('NFD').replace(/\p{M}/gu,'').toLowerCase();
test('the visited town matches the actual house and stairs for every place, with or without accents',()=>{
 let count=0;
 for(const t of cities){
  const addresses=new Set(t.homes.map(h=>h.id));
  for(const h of t.homes)assert.equal(roofTownAt(h.plan),t.name);
  const list=terraceStops(ladders,t.center,street);
  assert.equal(list.length,ladders.length);
  const names=list.filter(s=>matchesPlace('escada de '+plain(t.name),s.terms));
  assert.ok(names.length>0);count+=names.length;
  for(const [i,s] of names.entries()){
   assert.equal(s.town,t.name);assert.ok(addresses.has(s.home));
   assert.equal(s.across,pairs.get(s.home));
   if(s.across!==undefined)assert.ok(addresses.has(s.across));
   if(i)assert.ok(distance(t.center,names[i-1].pin)<=distance(t.center,s.pin));
   assert.deepEqual(names.filter(l=>matchesPlace('terraço '+(s.home+1),l.terms)),[s]);
  }
  const jumps=list.filter(s=>matchesPlace('salto '+t.name,s.terms));
  assert.ok(jumps.length>=2);
  assert.deepEqual(jumps,names.filter(s=>s.pair));
 }
 assert.equal(count,ladders.length);
});
test('every regional pin leads to street level. Hiding one side never advertises a one-way jump',()=>{
 const chart=terraceStops(ladders,marketSquare,street);
 const starts=new Map(ladders.map(l=>[l.home,l.start]));
 for(const s of chart){
  const ground=starts.get(s.home)!;
  assert.equal(distance(ground,s.pin),0);
  assert.ok(Math.abs(street.heightAt(s.pin.x,s.pin.z)-ground.y)<.05);
  if(s.across===undefined)continue;
  assert.equal(pairs.get(s.across),s.home);
  const local=ladders.filter(l=>l.home===s.across||l.home===s.home);
  const visible=terraceStops(local,marketSquare,{...street,inside:(x,z)=>Math.hypot(x-ground.x,z-ground.z)<.1});
  assert.equal(visible.length,1);assert.ok(!visible[0].pair);
  assert.ok(!matchesPlace('salto',visible[0].terms));
 }
});
