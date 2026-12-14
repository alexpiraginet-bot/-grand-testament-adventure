import {test} from 'node:test';
import assert from 'node:assert/strict';
import {FISHER_BOATS,FisherLoan} from '../src/fisher-loan.ts';
import {fisherMarkers} from '../src/fisher-markers.ts';
import {boatName,fisherNames} from '../src/free-boat-play.ts';
import {fisherBearing,matchesFleet} from '../src/worldmap.ts';

test('discovery works before meeting the basket owner without reserving a boat',()=>{
  let reads=0;
  const crew={mapPoint(id:number){reads++;return {x:id,z:2*id};}};
  const ride={loan:new FisherLoan(),helm:null};
  assert.deepEqual(fisherMarkers(crew,{helm:null},null),[]);
  for(const stage of [null,'accepted','returned'] as const){
    const marks=fisherMarkers(crew,ride,stage);
    assert.deepEqual(marks.map(m=>m.id),[7,8,9,11,14,15]);
    assert.ok(marks.every(m=>m.role==='ask'));
  }
  const all=fisherMarkers(crew,ride,'completed');
  assert.equal(new Set(all.map(m=>m.label)).size,FISHER_BOATS.length);
  for(const mark of all){
    assert.ok(mark.label.endsWith(fisherNames[mark.id]));
    assert.equal(mark.vessel,boatName(mark.id));
    assert.ok(mark.vessel.endsWith(fisherNames[mark.id]));
  }
  reads=0;
  for(const label of ['Pescador do cais','Cesto de junco','Barco de pesca','Veleiro Garça','Pescador · Junco']){
    assert.deepEqual(fisherMarkers(crew,ride,null,label),[]);
  }
  assert.equal(reads,0);
  assert.equal(fisherMarkers(crew,ride,null,'Pescador · Brisa')[0].id,7);
  assert.equal(reads,1,'only one stern needs a wave sample for an existing pin');
  assert.equal(ride.loan.id,null);
});

test('one owner stays locatable while the hull moves and after taking the helm',()=>{
  const position={x:6,z:401},crew={mapPoint:(id:number)=>id===8?position:null};
  const loan=new FisherLoan(),ride={loan,helm:null as number|null};
  const ctx={pos:position,basket:null,owner:{id:'crew:8',kind:'talk' as const,label:'Cumprimentar',
    anchor:position,height:1,available:true}};
  const first=fisherMarkers(crew,ride,null)[0];
  assert.ok(loan.use('loan:ask-8',ctx,()=>true));
  for(const helm of [null,8,null]){
    position.x+=20;ride.helm=helm;
    const [mark,...rest]=fisherMarkers(crew,ride,null,first.label);
    assert.equal(rest.length,0);
    assert.equal(mark.role,helm===null?'return':'aboard');
    assert.equal(mark.x,position.x);assert.equal(first.x,6);
  }
  assert.ok(loan.use('loan:return-8',ctx,()=>true));
  assert.equal(fisherMarkers(crew,ride,null)[0].role,'ask');
  assert.deepEqual(fisherMarkers({mapPoint:()=>({x:NaN,z:1})},ride,null),[]);
});

test('cardinal directions follow the map and names work with or without accents',()=>{
  const p={x:120,z:400};
  for(const [i,word] of ['Norte','Nordeste','Leste','Sudeste','Sul','Sudoeste','Oeste','Noroeste'].entries()){
    const a=i*Math.PI/4;
    assert.equal(fisherBearing(p,{x:p.x+10*Math.sin(a),z:p.z-10*Math.cos(a)}),word);
  }
  assert.equal(fisherBearing(p,p),'Ao lado');
  assert.ok(matchesFleet('LiRiO',boatName(11)));
  assert.ok(matchesFleet('emprestimo', 'Pedir o leme · empréstimo'));
});
