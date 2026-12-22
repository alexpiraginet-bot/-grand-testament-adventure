import {test} from 'node:test';
import assert from 'node:assert/strict';
import {newWorldState,WorldStateStore,recordStage,savedStage} from '../src/world-state.ts';
import {anilPin,anchorOffer,useAnchor,anchorStage,saveAnchor,anchorGoal,afterAnchor,ANCHOR_ID,FLOAT_ID,CEDRO,CEDRO_LABEL} from '../src/anchor-story.ts';
import {fisherMarkers} from '../src/fisher-markers.ts';
import {DIVE_PIN} from '../src/worldmap-dive.ts';
import {BASKET_ID} from '../src/lake-basket.ts';
import {WaterActionBuffer} from '../src/context-action.ts';
const lake={pos:{x:-3.65,z:400.5},bed:{x:-5,y:-4.032,z:403},rootY:-2.65,diving:true,offset:1.4,remaining:26.2};
const person={pos:{x:2.4,z:407},owner:{id:'crew:8',kind:'talk' as const,available:true,
 anchor:{x:4,z:410},height:.2,label:'Cumprimentar'}};
const fresh=()=>newWorldState('local','cafarnaum-r15');

for(const ask of [true,false])test('a persistent lake marker with '+(ask?'prior conversation':'discovery first'),()=>{
 const kv=new Map<string,string>();
 const store=new WorldStateStore({getItem:k=>kv.get(k)??null,setItem:(k,v)=>{kv.set(k,v)},removeItem:k=>{kv.delete(k)}});
 let record=recordStage(fresh(),BASKET_ID,'accepted',9);
 let tick=10;
 const steps=ask?['ask','look','tell','tie']:['look','tell','tie'];
 for(const step of steps){
  const c=['look','tie'].includes(step)?lake:person;
  const s=anchorStage(record),id='anchor:'+step;
  assert.equal(anchorOffer(s,c)?.id,id);
  const line=useAnchor(s,id,c)!;
  record=saveAnchor(record,line.next,tick++);
  assert.equal(store.write(record),true);
  record=store.load('local','cafarnaum-r15',tick);
  assert.equal(anchorStage(record),line.next);
  assert.equal(savedStage(record,BASKET_ID),'accepted');
  assert.equal(savedStage(record,FLOAT_ID),step==='tie'?'completed':null);
 }
 assert.equal(anchorStage(record),'marked');
 assert.equal(savedStage(record,ANCHOR_ID),'completed');
 assert.equal(anchorStage(store.load('other','cafarnaum-r15',999)),null);
 assert.equal(anchorOffer('marked',person),null);
 assert.equal(anchorOffer('marked',lake)?.step,'look');
 assert.equal(useAnchor('marked','anchor:tie',lake),null);
 assert.equal(saveAnchor(record,'accepted',20),record);
 assert.equal(saveAnchor(record,'marked',21),record);
 assert.equal(anchorStage(saveAnchor(fresh(),'marked',30)),null);
});

test('only a current visible sailor can listen to the discovery',()=>{
 for(const owner of [null,{...person.owner,id:'crew:5'},{...person.owner,available:false},
     {...person.owner,anchor:{x:100,z:20}},{...person.owner,anchor:{x:NaN,z:1}},{...person.owner,height:NaN}]){
  assert.equal(useAnchor('returned','anchor:tell',{...person,owner}),null);
  assert.equal(anchorOffer(null,{...person,owner}),null);
 }
 assert.equal(useAnchor(null,'anchor:tell',person),null);
 assert.equal(useAnchor('accepted','anchor:ask',person),null);
 assert.equal(useAnchor('completed','anchor:tell',person),null);
 assert.equal(useAnchor('returned','anchor:tell',lake),null);
});

test('a tired swimmer, a shallow pass, or stale labels cannot place the marker',()=>{
 for(const c of [{rising:true},{diving:false},{bed:undefined},{pos:{x:-5,z:399.34}},{offset:.8},{rootY:-.4},
    {rootY:NaN},{remaining:.5},{offset:NaN}]){
  assert.equal(anchorOffer(null,{...lake,...c}),null);
  assert.equal(anchorOffer('completed',{...lake,...c}),null);
 }
 assert.equal(anchorOffer('completed',{...lake,remaining:5.9}),null);
 assert.equal(anchorOffer('completed',{...lake,remaining:6})?.step,'tie');
 assert.equal(useAnchor('completed','anchor:tie',{...lake,remaining:1.8},true)?.next,'marked');
 assert.equal(useAnchor('completed','anchor:tie',{...lake,rising:true},true),null);
 assert.equal(useAnchor('returned','anchor:tie',lake),null);
});

test('track the moving person even with another helm, respect independent waypoints',()=>{
 const other={x:42,z:40,label:'Entrega · Pão'};
 const crew={mapPoint:(id:number)=>id===CEDRO?person.owner.anchor:null};
 const markers=fisherMarkers(crew,{helm:null,loan:{id:7}},null,undefined,true);
 const live=anchorGoal('returned',()=>crew.mapPoint(8));
 assert.equal(markers.length,1);assert.equal(markers[0].role,'anil');assert.equal(markers[0].label,CEDRO_LABEL);
 assert.equal(anilPin(live),true);assert.equal(anilPin(other),false);
 assert.equal(anchorGoal('accepted',()=>null),DIVE_PIN);
 assert.equal(anchorGoal('completed',()=>null),DIVE_PIN);
 assert.equal(anchorGoal('marked',()=>null),null);
 assert.equal(afterAnchor(other,false,'returned',live),other);
 assert.equal(afterAnchor(null,true,'returned',live),null);
 assert.equal(afterAnchor(DIVE_PIN,false,'returned',live),live);
 assert.equal(afterAnchor(DIVE_PIN,false,'returned',null),DIVE_PIN);
 assert.equal(afterAnchor(live,false,'completed',DIVE_PIN),DIVE_PIN);
 assert.equal(afterAnchor(DIVE_PIN,false,'marked',null),null);
 assert.equal(afterAnchor(other,false,'marked',null),other);
});

test('loss of a moving fisherman cannot turn a press into a trip to shore or a dive',()=>{
 const buffer=new WaterActionBuffer();
 for(const id of ['anchor:ask','anchor:tell']){
  buffer.painted({to:'target',id,label:'Pescador'},3);
  for(const dest of ['shore:return','shore:dive','ride:moor']){
   const item={to:'target' as const,id:dest,label:'Viajar'};
   assert.equal(buffer.filter(item,3.6,null).to,'none');
   assert.equal(buffer.filter(item,3.6,dest),item);
  }
  const surface={to:'target' as const,id:'shore:rise',label:'Voltar à superfície'};
  assert.equal(buffer.filter(surface,3.5,null),surface);
 }
});
