import test from 'node:test';
import assert from 'node:assert/strict';
import {VisitCheckpoint,type VisitPoint} from '../src/visit-checkpoint.ts';
import {GALILEE} from '../src/galilee-field.ts';
import {PORT_SITES} from '../src/lake-voyage-ports.ts';
import {actionCues} from '../src/town-audio.ts';

function storage(){
  const data=new Map<string,string>();
  return {data,getItem:(k:string)=>data.get(k)??null,setItem:(k:string,v:string)=>{data.set(k,v);}};
}
function sample():VisitPoint{
  const {x,z,id}=PORT_SITES[3];
  return {pos:{x,z},heading:1.3,yaw:-.78,pitch:.1,port:id,mark:{x:3,z:4,label:'Pão · Cafarnaum'}};
}
const newVisit=()=>new VisitCheckpoint(GALILEE.size,2);
test('Keep user pins, viewing direction and remote docks outside campaign data',()=>{
  const slot=storage(),a=newVisit(),b=newVisit(),town=new VisitCheckpoint(3072,2);
  slot.setItem('gta:save','untouched');a.bind('marta',slot);
  const p=sample();assert.equal(a.save(p,false),true);
  p.pos.z+=13;p.mark!.label='changed';
  b.bind('marta',slot);assert.deepEqual(b.current,sample());
  b.bind('john',slot);assert.equal(b.current,null);
  town.bind('marta',slot);assert.equal(town.current,null);assert.equal(town.save(p,false),false);
  assert.equal(slot.data.get('gta:save'),'untouched');assert.equal(slot.data.size,2);
});
test('Leaving at sea keeps the actual point of departure until disembarkation',()=>{
  const slot=storage(),a=newVisit(),b=newVisit();
  a.bind('k',slot);a.save(sample(),false);
  assert.equal(a.save({...sample(),pos:{x:0,z:4300},port:PORT_SITES[1].id},true),false);
  b.bind('k',slot);assert.deepEqual(b.current,sample());
  const landing={...sample(),pos:{x:0,z:303},port:null};
  b.save(landing,false);a.bind('k',slot);assert.deepEqual(a.current,landing);
});
test('If an obstacle has moved, only search a short distance within sight',()=>{
  const a=newVisit(),p=sample(),slot=storage();a.bind('k',slot);a.save(p,false);
  const dx=(q:{x:number})=>q.x-p.pos.x;
  assert.equal(a.resolve(()=>false,()=>true),null);
  assert.equal(a.resolve(q=>dx(q)>.02,()=>false),null);
  const r=a.resolve(q=>dx(q)<-.5,(_,b)=>dx(b)<0)!;
  assert.ok(dx(r.pos)<-.5&&dx(r.pos)>=-2.4);
  assert.deepEqual(r.mark,p.mark);assert.equal(r.port,p.port);
  assert.deepEqual(a.current,p);
});
test('Reject invalid saves and safely drop invalid optional fields',()=>{
  const a=newVisit(),slot=storage();a.bind('k',slot);a.save(sample(),false);
  const key=[...slot.data.keys()][0];
  for(const broken of ['no',' ', 'x'.repeat(2049), 'null','[]',JSON.stringify({v:1,...sample(),pos:{x:15550,z:3}}),
    JSON.stringify({v:1,...sample(),heading:'NaN'}),JSON.stringify({v:1,...sample(),pitch:null})]){
    slot.setItem(key,broken);a.bind('k',slot);assert.equal(a.current,null);
  }
  const invalid={...sample(),port:'unlisted',mark:{...sample().mark!,label:'<strong>'}};
  slot.setItem(key,JSON.stringify({v:1,...invalid}));a.bind('k',slot);
  assert.deepEqual(a.current,{...sample(),port:null,mark:null});
  slot.setItem(key,'{"v":2}');a.bind('k',slot);
  assert.equal(a.save(sample(),false),false);assert.equal(slot.getItem(key),'{"v":2}');
});
test('Inaccessible browser storage does not prevent playing or pollute another profile',()=>{
  const a=newVisit(),broken=()=>{throw new Error('unavailable');};
  a.bind('1',{getItem:broken,setItem:broken});assert.equal(a.save(sample(),false),false);
  a.bind('2',null);assert.equal(a.current,null);assert.equal(a.save(sample(),false),false);
  assert.equal(a.save({...sample(),yaw:NaN},false),false);
});
test('Route actions use the sound of the corresponding stall and the change in coins',()=>{
  for(const [service,delta] of [['well',0],['bakery',-1],['grains',3]] as const){
    assert.deepEqual(actionCues('journey:5:1:pickup',service,delta),actionCues('station:5',service,delta));
  }
});
