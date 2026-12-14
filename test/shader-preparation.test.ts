import {test} from 'node:test';
import assert from 'node:assert/strict';
import {lighterRegion,prepareShaders} from '../src/loading.ts';

test('a slower graphics profile preserves the selected world and hash, without persisting new settings',()=>{
  for(const regional of [true,false]){
    const base='https://game.example/check/?shadow=csm&region=auto&q=ultra&atmo=1&fx=master&lang=pt-BR#altura=1440';
    const url=new URL(lighterRegion(base,regional)),q=url.searchParams;
    assert.equal(url.pathname,'/check/');assert.equal(url.hash,'#altura=1440');
    assert.deepEqual(['lang','region','compat','gl','q','fx','shadow','atmo'].map(k=>q.get(k)),
      ['pt-BR',regional?'galilee':'town','1','1','low','off',null,null]);
    assert.equal(lighterRegion(url.href,regional),url.href);
  }
});

test('a slow but live graphics context can finish its first frame after 45 seconds',async t=>{
  t.mock.timers.enable({apis:['setTimeout']});
  let calls=0;
  let finish!:(result:string)=>void;
  const ready=prepareShaders(new Promise<string>(ok=>{finish=ok;}),()=>calls++);
  t.mock.timers.tick(14000);assert.equal(calls,0);
  t.mock.timers.tick(1000);assert.equal(calls,1);
  t.mock.timers.tick(61000);finish('compiled');
  assert.equal(await ready,'compiled');t.mock.timers.tick(120000);assert.equal(calls,1);
});

test('fast completion and real device errors leave no timer, a dead compiler reaches recovery',async t=>{
  t.mock.timers.enable({apis:['setTimeout']});
  let calls=0;
  await prepareShaders(Promise.resolve(),()=>calls++);
  await assert.rejects(prepareShaders(Promise.reject(new Error('device lost')),()=>calls++),/device lost/);
  t.mock.timers.tick(130000);assert.equal(calls,0);
  let finish!:()=>void;
  const dead=prepareShaders(new Promise<void>(ok=>{finish=ok;}),()=>calls++);
  t.mock.timers.tick(106000);
  await assert.rejects(dead,/modo compatível/);assert.equal(calls,1);
  finish();
});
