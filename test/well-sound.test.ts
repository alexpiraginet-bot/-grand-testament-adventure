import {test} from 'node:test';
import assert from 'node:assert/strict';
import {WellSound,wellSamples,ROPE_RATE as R} from '../src/well-sound.ts';
import {wellFrame,releaseWell} from '../src/well-winch.ts';

type Take={start:number;duration:number;speed:number;end:()=>void};
function dummy(){
  const starts:Take[]=[];
  const level={setValueAtTime(){},linearRampToValueAtTime(){},cancelScheduledValues(){},setTargetAtTime(){}};
  const silent={connect(){},disconnect(){}};
  const ctx={currentTime:0,state:'running',
    createBuffer:(_:number,n:number)=>({getChannelData:()=>new Float32Array(n)}),
    createGain:()=>({context:ctx,gain:level,...silent}),
    createBufferSource:()=>({
      onended(){},stop(){},...silent,
      playbackRate:{value:1,setValueAtTime(s:number){this.value=s;}},
      start(_:number,start:number,duration:number){
        starts.push({start,duration,speed:this.playbackRate.value,end:this.onended});
      },
    }),
  };
  const sound=new WellSound();sound.connect(ctx as unknown as AudioContext,{} as GainNode);
  return {ctx,starts,sound};
}

test('Local rope, pouring and impact have headroom, with silence between gestures',()=>{
  const pcm=wellSamples('draw');
  assert.equal(pcm,wellSamples('draw'));assert.equal(pcm.length,6.4*R);
  for(const s of [pcm,wellSamples('splash')]){
    assert.ok(s.every(x=>Number.isFinite(x)&&Math.abs(x)<.2));
    assert.ok(s.some(x=>Math.abs(x)>.05));
  }
  for(const [a,b] of [[0,.51],[3.25,3.6],[4.85,5.2]])
    assert.ok(pcm.slice(a*R,b*R).every(x=>Math.abs(x)<1e-8));
});
test('Audio on a slow machine never restarts at every tick or pours ahead of the visual',()=>{
  const {ctx,starts,sound}=dummy();
  for(let i=0;i<65;i++){
    const t=i/10;
    ctx.currentTime+=.97;
    sound.update(wellFrame(t),true,true);
    starts.at(-1)?.end(); // Wall time may have outpaced the current gesture.
  }
  assert.deepEqual(starts.map(t=>t.start),[.6,1.9,3.7,5.2]);
  starts.forEach((s,i)=>assert.ok(Math.abs(s.start+s.duration-[1.86,3.13,4.91,6.40][i])<1e-8));
  assert.equal(starts[1].speed,1.15);assert.equal(starts[2].speed,1);
  assert.deepEqual(sound.diagnostics(),{cues:4,playing:false,impact:false});
});
test('Pausing, returning, cancelling mid-pour and muting stay separate',()=>{
  const {starts,sound,ctx}=dummy(),pour=wellFrame(3.92);
  sound.update(pour,true,false);assert.equal(starts.length,1);
  sound.update(pour,false,false);assert.equal(sound.diagnostics().playing,false);
  ctx.currentTime+=30;sound.update(pour,true,false);
  starts[0].end();assert.ok(sound.diagnostics().playing);assert.equal(starts[1].start,3.92);
  for(let i=1;i<100;i++)sound.update(releaseWell(pour,i/60),true,false);
  assert.equal(starts.length,3);
  assert.ok(starts[2].start<.02);
  sound.update(null,false,false);assert.ok(!sound.diagnostics().playing);
  ctx.state='suspended';sound.update(pour,true,false);assert.equal(starts.length,3);
  sound.dispose();sound.update(pour,true,false);assert.equal(starts.length,3);
});
