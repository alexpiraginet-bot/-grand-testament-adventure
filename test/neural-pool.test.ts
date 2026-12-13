import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readbackPool,type ChannelPair} from '../src/neural-gpu.ts';

test('GPU staging preserves the visible input through discarded captures and never overwrites the pending reply',()=>{
  const block=128,source=new ArrayBuffer(block*2);
  const packed=new Uint8Array(source),copy=readbackPool(block);
  const rgb=new Set<ArrayBuffer>(),flow=new Set<ArrayBuffer>();
  let displayed:Uint8ClampedArray|undefined,pending:ChannelPair|undefined;
  let expected:Uint8ClampedArray|undefined,previous:Uint8Array|undefined;
  for(let i=0;i<1000;i++){
    for(let j=0;j<packed.length;j++)packed[j]=(i+3*j)%251;
    const pair=copy(source,displayed);
    const {pixels,vectors}=pair;
    assert.deepEqual(new Uint8Array(pixels.buffer),packed.subarray(0,block));
    assert.deepEqual(new Uint8Array(vectors.buffer),packed.subarray(block));
    rgb.add(pixels.buffer);flow.add(vectors.buffer);
    // Emulate invalidation of the staging mapping immediately after readback.
    const bytes=packed.slice();
    packed.fill(0);
    assert.deepEqual(new Uint8Array(pixels.buffer),bytes.subarray(0,block));
    assert.deepEqual(new Uint8Array(vectors.buffer),bytes.subarray(block));
    assert.deepEqual(displayed,expected);
    if(pending&&previous){
      assert.deepEqual(new Uint8Array(pending.pixels.buffer),previous.subarray(0,block));
      assert.deepEqual(new Uint8Array(pending.vectors.buffer),previous.subarray(block));
      if(i%11===1||i>900){
        // An ImageData wrapper is permitted to reuse the source backing store.
        displayed=new Uint8ClampedArray(pending.pixels.buffer);
        expected=displayed.slice();
      }
    }
    pending=pair;previous=bytes;
  }
  assert.equal(rgb.size,3);assert.equal(flow.size,2);
  assert.throws(()=>copy(new ArrayBuffer(16),displayed),/incompleta/);
});

test('direct motion uses the exact destination and is immune to staging unmap',()=>{
  const bytes=128,source=new ArrayBuffer(bytes*2),seed=new Uint32Array(source);
  for(let k=0;k<seed.length;k++)seed[k]=Math.imul(k,104729);
  const memory=new ArrayBuffer(2*(bytes*2+16)),dest=new Uint16Array(memory,bytes*3+32,bytes/2);
  const expected=new Uint16Array(source,bytes,bytes/2).slice();
  const copy=readbackPool(bytes);
  const old=copy(source);
  const pair=copy(source,old.pixels,dest);
  assert.equal(pair.vectors,dest);
  seed.fill(0);
  assert.deepEqual(dest,expected);
  assert.deepEqual(old.vectors,expected);
  assert.notEqual(pair.pixels.buffer,memory);
  assert.notEqual(pair.pixels.buffer,old.pixels.buffer);
  assert.throws(()=>copy(source,undefined,dest.subarray(1)),/incompatível/);
  assert.throws(()=>copy(source,undefined,new Uint16Array(source,bytes,bytes/2)),/incompatível/);
});

test('both channels are byte-identical for a full 1080p mapping including arbitrary binary16 values',()=>{
  const bytes=1920*1080*4;
  const copy=readbackPool(bytes);
  const packet=new ArrayBuffer(2*bytes),contents=new Uint32Array(packet);
  for(let i=0;i<contents.length;i++)contents[i]=Math.imul(i,0x1234897);
  const pair=copy(packet);
  assert.equal(Buffer.compare(Buffer.from(packet,0,bytes),Buffer.from(pair.pixels.buffer)),0);
  assert.equal(Buffer.compare(Buffer.from(packet,bytes),Buffer.from(pair.vectors.buffer)),0);
});
