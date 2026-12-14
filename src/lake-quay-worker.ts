import {architecture,unpackJob,type Job} from './lake-quay-batches.ts';

self.onmessage=(event:MessageEvent<Job>)=>{
  const work=architecture(unpackJob(event.data),{mobile:event.data.mobile,near:true});
  let result=work.next();
  while(!result.done)result=work.next();
  const transfer=result.value.flatMap(part=>[
    part.position.buffer,part.normal.buffer,part.color.buffer,part.uv.buffer,part.index.buffer,
    ...(part.sway??[]).map(a=>a.buffer),
  ] as ArrayBuffer[]);
  self.postMessage(result.value,{transfer});
};
