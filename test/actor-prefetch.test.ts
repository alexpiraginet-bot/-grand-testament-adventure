import {test} from 'node:test';
import assert from 'node:assert/strict';
import {prefetch,prefetchBudget,waitForActors} from '../src/actor-prefetch.ts';

const model=()=>({disposed:0,dispose(){this.disposed++;}});

test('only the installed desktop edition prepares actors during loading',()=>{
  assert.equal(prefetchBudget(true,'native','WebGPU',false,false),0);
  assert.equal(prefetchBudget(true,'native','WebGL2',false,false),10000);
  assert.equal(prefetchBudget(false,'native','WebGPU',false,false),null);
  assert.equal(prefetchBudget(true,'shared','WebGPU',false,false),null);
  assert.equal(prefetchBudget(true,'native','WebGPU',true,false),null);
  assert.equal(prefetchBudget(true,'native','WebGPU',false,true),null);
});

test('a prepared model is handed over once and then belongs to the caller',async()=>{
  const owner=new AbortController(),m=model(),p=prefetch(async()=>m,owner.signal);
  assert.equal(await p.take(),m);
  await assert.rejects(p.take(),/no longer available/);
  owner.abort();p.discard();
  assert.equal(m.disposed,0);
});

test('aborting disposes a waiting model once, and one that arrives late',async()=>{
  const owner=new AbortController(),waiting=model(),late=model();
  let arrive!:(m:typeof late)=>void;
  const a=prefetch(async()=>waiting,owner.signal);
  const b=prefetch(()=>new Promise<typeof late>(r=>arrive=r),owner.signal);
  await a.ready;owner.abort(Error('left the page'));arrive(late);
  await b.ready;a.discard();
  assert.equal(waiting.disposed,1);assert.equal(late.disposed,1);
  await assert.rejects(b.take(),/left the page/);
});

test('a discarded queue item never starts its download',async()=>{
  let started=0,open!:()=>void;
  const p=prefetch(async()=>{started++;return model();},new AbortController().signal,new Promise<void>(r=>open=r));
  p.discard();open();await p.ready;
  assert.equal(started,0);
});

test('a slow or failed actor never holds the start card past its budget',async()=>{
  const signal=new AbortController().signal;
  assert.equal(await waitForActors([Promise.reject(Error('missing')),Promise.resolve()],signal,50),true);
  assert.equal(await waitForActors([new Promise(()=>{})],signal,5),false);
  const gone=new AbortController();gone.abort(Error('closed'));
  await assert.rejects(waitForActors([new Promise(()=>{})],gone.signal,50),/closed/);
});
