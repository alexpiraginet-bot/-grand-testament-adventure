import {abortable} from './asset-loading.ts';

/** A failed startup is terminal. Own both ready resources and values resolving after cancellation. */
export class StartupLifecycle {
  private controller=new AbortController();
  private disposers=new Set<()=>void>();
  readonly signal=this.controller.signal;
  check(){this.signal.throwIfAborted();}
  cancel(reason:unknown):boolean {
    if(this.signal.aborted)return false;
    this.controller.abort(reason);
    for(const dispose of this.disposers){try{dispose();}catch(error){console.warn('Resource cleanup failed',error);}}
    this.disposers.clear();return true;
  }
  /** A timed-out optional resource must stop reading its response, even
   * when startup itself can continue with a smaller map. */
  async optional<T>(start:(signal:AbortSignal)=>Promise<T>,ms:number,message:string):Promise<T>{
    this.check();
    const child=new AbortController();
    const cancel=()=>child.abort(this.signal.reason);
    this.signal.addEventListener('abort',cancel,{once:true});
    const timer=setTimeout(()=>child.abort(new Error(message)),ms);
    try{return await abortable(start(child.signal),child.signal);}
    catch(error){child.abort(error);throw error;}
    finally{clearTimeout(timer);this.signal.removeEventListener('abort',cancel);}
  }
  track<T>(task:Promise<T>,dispose:(resource:T)=>void):Promise<T>{
    const tracked=task.then(resource=>{
      if(this.signal.aborted){dispose(resource);this.check();}
      this.disposers.add(()=>dispose(resource));return resource;
    });
    return abortable(tracked,this.signal);
  }
}
