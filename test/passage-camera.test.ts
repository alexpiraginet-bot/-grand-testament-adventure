import assert from 'node:assert/strict';
import test from 'node:test';
import {passageShoulder} from '../src/passage-camera.ts';
import type {Receiver,Target} from '../src/interactions.ts';

const hero={x:-6.2082,z:43.9586};
const current=(id:string):Receiver=>({to:'target',id,label:'Falar'});
const resident=current('resident:164');
const offer:Target={id:'passage:164',anchor:{x:hero.x,z:hero.z-1.54},available:true,
  label:'Pedir passagem',kind:'talk',explicit:true,height:6.91};

test('a stationary visitor can see the person at the bakery before confirming',()=>{
  for(const back of [2,3.16,4,5.4]){
    const side=passageShoulder(hero,0,back,resident,[offer],0,s=>s<0);
    assert.ok(side<0&&side>=-1.39);
    assert.ok(-side*1.54/(back+1.54)>.30);
    assert.equal(passageShoulder(hero,0,back,current(offer.id),[offer],side,()=>true),side);
    assert.equal(passageShoulder(hero,0,back,resident,[offer],0,s=>s>0),-side);
    assert.equal(passageShoulder(hero,0,back,resident,[offer],0,()=>false),0);
    const partial=passageShoulder(hero,0,back,resident,[offer],0,s=>Math.abs(s)<Math.abs(side));
    assert.ok(partial<0&&partial>side);
  }
});

test('manual framing, absent actors and unrelated actions request no shift',()=>{
  const none=()=>{throw Error('unnecessary query')};
  for(const other of [current('resident:4'),current('station:164'),{to:'none'} as const,{to:'mission',label:'Chamar'} as const])
    assert.equal(passageShoulder(hero,0,4,other,[offer],0,none),0);
  assert.equal(passageShoulder(hero,Math.PI,4,resident,[offer],0,none),0);
  assert.equal(passageShoulder(hero,Math.PI/2,4,resident,[offer],0,none),0);
  assert.equal(passageShoulder(hero,0,4,resident,[{...offer,available:false}],0,none),0);
  assert.equal(passageShoulder(hero,0,4,resident,[],0,none),0);
  assert.equal(passageShoulder(hero,0,1.2,resident,[offer],0,none),0);
  const drift={...offer,anchor:{...offer.anchor,x:hero.x+.007}};
  assert.ok(passageShoulder(hero,0,4,resident,[drift],-.6,()=>true)<0);
});

test('Show the actual donkey above its near-side action marker even on a phone, without going through walls',()=>{
  const a={id:'fauna:92471:-1:0:donkey:0',kind:'donkey',x:hero.x,z:hero.z-1.5,heading:0,scale:1};
  for(const id of ['mount:ride:'+a.id,'animal:2lead:'+a.id]){
    const marker={...offer,id,anchor:{x:hero.x,z:hero.z-.56}};
    const dir=(clear:(x:number)=>boolean,animals=[a])=>passageShoulder(hero,0,5.2,current(id),[marker],0,clear,animals);
    assert.ok(dir(()=>true)<-1);assert.ok(dir(s=>s>0)>1);
    assert.equal(dir(()=>false),0);
    assert.equal(dir(()=>true,[]),0);
    assert.equal(dir(()=>true,[{...a,kind:'chicken'}]),0);
    assert.equal(dir(()=>true,[{...a,x:a.x+1.6}]),0);
  }
});
