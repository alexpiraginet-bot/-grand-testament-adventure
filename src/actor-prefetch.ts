// The installed edition reads its actors from the local disk, so they can be
// prepared while the start card is still loading. Recovered from the R40 build.
import {abortable} from './asset-loading.ts';
import {withDeadline} from './loading.ts';

/** How long startup may wait for local actors, in ms. 0 prepares them in the
 * background; null leaves the download for after the journey starts. */
export function prefetchBudget(native:boolean,endpoint:string|undefined,backend:string,mobile:boolean,bench:boolean):number|null{
  if(!native||endpoint!=='native'||mobile||bench)return null;
  return backend==='WebGL2'?10000:backend==='WebGPU'?0:null;
}

/** One owner at a time: the prefetch disposes the resource until take() hands
 * it over. Aborting or discarding also disposes a resource that arrives late. */
export function prefetch<T extends {dispose():void}>(load:()=>Promise<T>,signal:AbortSignal,after:Promise<unknown>=Promise.resolve()){
  let taken=false,discarded=false,held:T|undefined;
  function discard(){
    if(discarded||taken)return;
    discarded=true;signal.removeEventListener('abort',discard);
    held?.dispose();held=undefined;
  }
  signal.addEventListener('abort',discard,{once:true});
  const task=after.then(()=>{
    signal.throwIfAborted();
    if(discarded)throw new DOMException('Unused model','AbortError');
    return load();
  }).then(resource=>{
    if(discarded||signal.aborted){
      resource.dispose();
      throw signal.reason??new DOMException('Unused model','AbortError');
    }
    held=resource;
  });
  return {
    ready:task.catch(()=>signal.removeEventListener('abort',discard)),
    discard,
    async take():Promise<T>{
      await task;signal.throwIfAborted();
      if(!held||discarded||taken)throw Error('Model no longer available');
      taken=true;signal.removeEventListener('abort',discard);
      const resource=held;held=undefined;
      return resource;
    },
  };
}
export type Prefetch<T extends {dispose():void}>=ReturnType<typeof prefetch<T>>;

/** false: the budget ran out and preparation continues in the background. */
export async function waitForActors(tasks:Promise<unknown>[],signal:AbortSignal,ms=10000):Promise<boolean>{
  try{await withDeadline(abortable(Promise.allSettled(tasks),signal),ms,'Local actor preparation still pending');}
  catch{signal.throwIfAborted();return false;}
  return true;
}
