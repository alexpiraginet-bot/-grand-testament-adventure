import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createFaunaPopulation,type FaunaPopulationOptions} from '../src/fauna-population.ts';
import type {FaunaAgent} from '../src/fauna-simulation.ts';

const point=(x:number,z=40)=>({x,z});
function setup(yards:number[],options:Partial<FaunaPopulationOptions>={}){
  let reads=0;
  const terrain={size:16384,heightAt:()=>{reads++;return 1;},
    inside:(x:number,z:number,m=0)=>Math.max(Math.abs(x),Math.abs(z))<=8192-m};
  const pop=createFaunaPopulation({terrain,buildings:[],routes:[],blocked:()=>false,species:['donkey'],
    sectorSize:64,loadRadius:48,maxLoadedSectors:1,maxCachedSectors:1,maxAgents:1,
    courtyards:yards.map(x=>({id:'yard-'+x,x,z:40,radius:2,preferred:'donkey'})),...options});
  const visit=(x:number,z=40)=>pop.update(point(x,z));
  return {pop,visit,reads:()=>reads};
}
function ride(a:FaunaAgent,x:number,z=40){
  // Mounted animals are accompanied, but not being led by a walker.
  a.care??={response:'quiet',elapsed:0,duration:0,settled:0,sated:0,leading:false,accompanied:true,
    attentive:false,approach:false,path:[],planIn:0,halted:0,offeredFrom:null};
  a.x=x;a.z=z;
}

test('the same donkey survives a long ride, eviction, a walk home and a return to its new yard',()=>{
  const {pop,visit,reads}=setup([40]);
  const a=visit(40).agents[0];
  assert.ok(a);
  for(const x of [53,67,96,130,165,200,230,265]){
    ride(a,x);
    const view=visit(x);
    assert.equal(view.agents.length,1);
    assert.equal(view.agents[0],a);
    assert.equal(pop.diagnostics().cachedSectors,1);
  }
  a.homeX=a.x;a.homeZ=a.z;
  assert.equal(visit(279).agents[0],a);
  assert.deepEqual(visit(400).removed,[a.id]);
  assert.equal(visit(40).agents.length,0);
  const view=visit(265);
  assert.equal(view.agents[0],a);
  assert.deepEqual(view.added,[a]);
  const n=reads(),before=pop.diagnostics();
  for(let i=0;i<600;i++)assert.equal(visit(265).agents,view.agents);
  assert.deepEqual(pop.diagnostics(),before);
  assert.equal(reads(),n);
  assert.deepEqual(pop.clear(),[a.id]);
  assert.equal(pop.diagnostics().relocatedDonkeys,0);
  assert.equal(visit(265).agents.length,0);
  const reset=visit(40).agents;
  assert.deepEqual(reset.map(v=>v.id),[a.id]);
  assert.ok(reset[0]!==a&&reset[0].x===40&&!reset[0].care);
});

test('a bystander can delay a relocated donkey without losing it on a negative sector boundary',()=>{
  let busy=false;
  const {visit}=setup([40],{occupied:()=>busy});
  const a=visit(40).agents[0];
  ride(a,-256,-128);
  assert.equal(visit(-256,-128).agents[0],a);
  a.homeX=a.x;a.homeZ=a.z;
  delete a.care;
  visit(500);
  busy=true;
  assert.equal(visit(-256,-128).agents.length,0);
  busy=false;
  assert.equal(visit(-262,-128).agents[0],a);
  assert.equal(visit(40).agents.length,0);
});

test('a shared destination still enforces body separation, unique IDs and normal slots',()=>{
  const {visit,pop}=setup([40,300],{maxAgents:2});
  const a=visit(40).agents[0];
  ride(a,160);visit(160);
  const b=visit(300).agents[0];
  assert.ok(b.id!==a.id);
  ride(b,160);
  assert.deepEqual(visit(160).agents,[b]);
  ride(b,180);
  const near=visit(180).agents;
  assert.equal(near.length,2);
  assert.deepEqual(new Set(near),new Set([a,b]));
  assert.equal(pop.diagnostics().relocatedDonkeys,2);
  assert.equal(visit(40).agents.length,0);
  assert.equal(visit(300).agents.length,0);
});

test('only an inactive donkey returns to its cached home when the relocation budget fills up',()=>{
  const {visit,pop}=setup([40,300],{maxCachedSectors:16});
  const a=visit(40).agents[0];
  ride(a,160);visit(160);
  const b=visit(300).agents[0];
  ride(b,480);
  assert.equal(visit(480).agents[0],b);
  assert.equal(pop.diagnostics().relocatedDonkeys,1);
  const original=visit(40).agents[0];
  assert.equal(original.id,a.id);
  assert.ok(original.x===40&&original.homeX===40&&!original.care);
  assert.equal(visit(160).agents.length,0);
  assert.equal(visit(300).agents.length,0);
  assert.equal(visit(480).agents[0],b);
});

test('forty transfers respect a three-donkey history and two cached sectors',()=>{
  const xs=Array.from({length:40},(_,i)=>40+128*i);
  const {visit,pop}=setup(xs,{maxAgents:3,maxCachedSectors:2});
  const animals:FaunaAgent[]=[];
  for(const x of xs){
    const a=visit(x).agents[0];
    animals.push(a);
    ride(a,x,350);
    assert.equal(visit(x,350).agents[0],a);
    const d=pop.diagnostics();
    assert.ok(d.cachedSectors<=2&&d.activeAgents<=3&&d.relocatedDonkeys<=3);
  }
  assert.equal(pop.diagnostics().relocatedDonkeys,3);
  for(const a of animals.slice(-3))assert.equal(visit(a.x,350).agents[0],a);
  for(const a of animals.slice(0,-3)){
    assert.equal(visit(a.x,350).agents.length,0);
    assert.equal(visit(a.x).agents[0].id,a.id);
  }
});
