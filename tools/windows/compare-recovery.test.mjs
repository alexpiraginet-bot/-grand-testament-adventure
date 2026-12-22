// Pure math checks. These fixtures are never inputs to a hardware report.
import assert from 'node:assert/strict';
import {test} from 'node:test';
import {oldWindow,recovery,stats} from './compare-recovery.mjs';
const same=(n,value=16)=>Array(n).fill(value);
test('FPS is the reciprocal mean time, p50/p95 use nearest rank and invalid samples are rejected',()=>{
  const s=stats([1,9,...same(18,10)]);
  assert.equal(s.fps,1000/9.5);
  assert.equal(s.p50,10);assert.equal(s.p95,10);
  assert.throws(()=>stats([16,0]));assert.throws(()=>stats([NaN]));
});
test('an immediate recovery starts at 0 and can only be confirmed after 90 frames',()=>{
  const r=recovery(same(300),same(480));
  assert.equal(r.at,0);
  assert.equal(r.confirmed,1440);
});
test('two consecutive good blocks do not mask a failed third block or a censored trace',()=>{
  const post=[...same(60),...same(28),23,23,...same(60)];
  const early=recovery(same(300),post);
  assert.equal(early.at,null);assert.equal(early.confirmed,null);
  assert.equal(early.blocks[2].ok,false,'p95 above the limit');
  const r=recovery(same(300),[...post,...same(30)]);
  assert.equal(r.at,90*16+14);assert.equal(r.confirmed,180*16+14);
});
test('the historical window waits 900 ms and discards 24 callbacks, with no padding',()=>{
  const a=oldWindow(same(480,10));
  assert.equal(a.from,114);
  assert.equal(a.n,180);
  assert.equal(a.fromMs,1140);
  assert.throws(()=>oldWindow(same(250,10)));
});
