import {buildCourts} from './quarter-house.ts';
import type {Dwelling} from './dwelling-plan.ts';

// One small, static sector per message. The main thread owns all GPU state.
self.onmessage=(event:MessageEvent<Dwelling[]>)=>{
  const work=buildCourts(event.data);
  let result=work.next();
  while(!result.done)result=work.next();
  const transfer=result.value.flatMap(p=>[
    p.position.buffer,p.color.buffer,p.normal.buffer,p.uv.buffer,p.index.buffer,
  ] as ArrayBuffer[]);
  self.postMessage(result.value,{transfer});
};
