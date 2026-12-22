import {test} from 'node:test';
import assert from 'node:assert/strict';
import {homes} from '../tools/quarter/fixture.ts';
import {doorPin,distance,fixturePin} from '../src/cartography.ts';
import {FIXTURE_NAMES} from '../src/household.ts';
import {homeStop} from '../src/worldmap-home.ts';

const p=doorPin(homes[102]);
test('numbered destinations are real exterior landings, even in a sparse or permuted list',()=>{
  const list=[homes[337],homes[102],homes[42],homes[0]];
  for(const q of ['103','  CASA 103 ', 'casa103','casa nº 103','Casa número 103','Entrada da Casa 103','Porta #0103','Planta 103']){
    const found=homeStop(q,list,p);assert.equal(found?.home,homes[102],q);
    assert.deepEqual(found?.pin,p);assert.equal(found?.nearest,false);
  }
  for(const q of ['','casa 0','casa 8','-103','103.0','103/42','porta 42 103','casa 42 e 1','terraço 103','salto','fundo de pedra','água','padaria','vilarejo','x'.repeat(100)]){
    assert.equal(homeStop(q,list,p),undefined,q);
  }
  assert.equal(homeStop('casa',list,p)?.home,homes[102]);
  assert.equal(homeStop('casas',[],p),undefined);
  assert.equal(homeStop('1',list,{x:NaN,z:1}),undefined);
  assert.deepEqual(homeStop('casa 1679',[{...homes[7],id:1678}],p)?.pin.label,'Casa 1679');
});
test('an address never fabricates a fixture or substitutes a different house',()=>{
  for(const home of homes){
    const door=doorPin(home);
    assert.deepEqual(homeStop(door.label,homes,p)?.pin,door);
    for(const f of home.fixtures){
      const pin=fixturePin(home,f);
      assert.deepEqual(homeStop(pin.label,homes,p)?.pin,pin);
    }
    const available=new Set(home.fixtures.map(f=>FIXTURE_NAMES[f.kind]));
    for(const kind of Object.values(FIXTURE_NAMES))if(!available.has(kind))
      assert.equal(homeStop(kind+' da '+door.label,homes,p),undefined);
  }
});
test('nearby object suggestion is closest to the interaction point in the floor plan',()=>{
  for(const q of ['Moinho','Forno','Cesto de graos','jarro de agua','Lamparina','Esteira']){
    const actual=homeStop(q,homes,p)!;
    assert.ok(actual?.kind&&actual.nearest,q);
    const all=homes.flatMap(h=>h.fixtures.filter(f=>f.kind===actual.kind).map(f=>fixturePin(h,f)));
    assert.equal(distance(p,actual.pin),Math.min(...all.map(f=>distance(f,p))));
    assert.equal(homeStop(q,[...homes].reverse(),p)?.home,actual.home);
  }
});
