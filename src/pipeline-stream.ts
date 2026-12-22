// WebGPU stalls the frame when a new material is first drawn: three creates its
// pipeline synchronously, and a new street can bring more than a hundred. three
// already skips an object whose pipeline is not ready, so ask for the pipelines
// asynchronously and let the browser compile them in parallel.
import type * as THREE from 'three/webgpu';

type RenderObject={object:THREE.Object3D&{isQuadMesh?:boolean};camera:THREE.Camera&{isPerspectiveCamera?:boolean}};
type Pipelines={
  get(o:RenderObject):{pipeline?:object};
  getForRender(o:RenderObject,promises?:Promise<unknown>[]|null):unknown;
  isReady(o:RenderObject):boolean;
};
type Backend={isWebGPUBackend?:boolean};
type DrawArguments=[object:RenderObject['object'],material:THREE.Material,scene:THREE.Scene,camera:THREE.Camera,
  lights:unknown,group:unknown,clipping:unknown,pass?:string];
type Inner={
  backend:Backend;_pipelines?:Pipelines;_currentRenderContext:unknown;
  _objects?:{getChainMap(pass?:string):{get(key:unknown[]):RenderObject|undefined}};
  _renderObjectDirect?(...args:DrawArguments):void;
};
/** Writing the shader source of a new material is main-thread work. Past this
 * much of it in one frame, the remaining new objects wait for the next one. */
export const BUILD_BUDGET_MS=6;

/** Full-screen passes stay synchronous: skipping one would show an empty frame.
 * An object that is already on screen also stays synchronous when its material
 * changes, otherwise it would blink out while the replacement compiles. */
export function streamsPipeline(o:RenderObject,hasPipeline:boolean){
  return !o.object.isQuadMesh&&!hasPipeline;
}

/** Show the whole scene to one hidden frame: every direction and the places kept
 * hidden by distance. Branches that hold a hidden light stay hidden, because a
 * different set of lights would prepare shaders the game never uses. */
export function revealScene(scene:THREE.Object3D):()=>void{
  const hidden:THREE.Object3D[]=[],culled:THREE.Object3D[]=[];
  const visit=(o:THREE.Object3D)=>{
    if(!o.visible){
      let light=false;o.traverse(child=>{light||=!!(child as THREE.Light).isLight;});
      if(light)return;
      hidden.push(o);o.visible=true;
    }
    if(o.frustumCulled&&(o as THREE.Mesh).isMesh){culled.push(o);o.frustumCulled=false;}
    for(const child of o.children)visit(child);
  };
  visit(scene);
  return ()=>{for(const o of hidden)o.visible=false;for(const o of culled)o.frustumCulled=true;};
}

export type PipelineStream={
  readonly pending:number;readonly requested:number;readonly deferred:number;
  /** Start a frame. During loading there is no limit; in play pass the budget. */
  frame(budgetMs?:number):void;
  /** Resolves once nothing is compiling, or false after `ms`. */
  settled(ms:number):Promise<boolean>;
  dispose():void;
};

export function streamPipelines(renderer:THREE.WebGPURenderer):PipelineStream|null{
  const inner=renderer as unknown as Inner;
  const pipelines=inner._pipelines,draw=inner._renderObjectDirect,objects=inner._objects;
  // Private three API, pinned to 0.186.1. Without it the game renders as before.
  if(!inner.backend.isWebGPUBackend||typeof pipelines?.getForRender!=='function'||typeof draw!=='function'||typeof objects?.getChainMap!=='function'||
    typeof pipelines.isReady!=='function')return null;
  const original=pipelines.getForRender;
  let pending=0,requested=0,deferred=0,budget=Infinity,spent=0,began=0,onScreen=false;
  pipelines.getForRender=function(this:Pipelines,o,promises=null){
    if(promises!==null||!streamsPipeline(o,onScreen||this.get(o).pipeline!==undefined))
      return original.call(this,o,promises);
    const started:Promise<unknown>[]=[],result=original.call(this,o,started);
    spent+=performance.now()-began;
    for(const task of started){
      pending++;requested++;
      void task.finally(()=>{pending--;});
    }
    return result;
  };
  inner._renderObjectDirect=function(this:Inner,...args){
    const [object,material,,,lights,,,pass]=args;
    // Look the object up without creating it. three counts who uses the shared
    // scene buffers when it first draws an object and discounts when it discards
    // one, so a registered object that never drew would release them for everybody.
    const known=objects.getChainMap(pass).get([object,material,this._currentRenderContext,lights]);
    if(known===undefined&&spent>=budget&&!object.isQuadMesh){deferred++;return;}
    onScreen=known!==undefined&&pipelines.isReady(known);
    began=performance.now();
    try{draw.apply(this,args);}finally{onScreen=false;}
  };
  return {
    get pending(){return pending;},get requested(){return requested;},get deferred(){return deferred;},
    frame(ms=Infinity){budget=ms;spent=0;deferred=0;},
    async settled(ms){
      const end=performance.now()+ms;
      while(pending>0){
        if(performance.now()>=end)return false;
        await new Promise(done=>setTimeout(done,8));
      }
      return true;
    },
    dispose(){pipelines.getForRender=original;inner._renderObjectDirect=draw;},
  };
}
