import {test} from 'node:test';
import assert from 'node:assert/strict';
import * as THREE from 'three/webgpu';
import {streamPipelines,streamsPipeline,revealScene,BUILD_BUDGET_MS} from '../src/pipeline-stream.ts';

// The parts of three 0.186.1 the module relies on, with compilation under the test's control.
function fake(webgpu=true){
  const data=new Map<any,any>(),keys=new Map<any,any>(),drawn:string[]=[],finish:(()=>void)[]=[],modes:string[]=[];
  const pipelines={
    get(o:any){if(!data.has(o))data.set(o,{});return data.get(o);},
    getForRender(o:any,promises:Promise<unknown>[]|null=null){
      const d=this.get(o);if(d.pipeline)return d.pipeline;
      const until=performance.now()+(o.object.cost??0);while(performance.now()<until);
      d.pipeline={ready:!promises};modes.push(promises?'async':'sync');
      promises?.push(new Promise<void>(done=>finish.push(()=>{d.pipeline.ready=true;done();})));
      return d.pipeline;
    },
    isReady(o:any){return !!this.get(o).pipeline?.ready;},
  };
  const renderer:any={backend:{isWebGPUBackend:webgpu},_pipelines:pipelines,_currentRenderContext:{},
    _objects:{getChainMap:()=>({get:([object]:any[])=>keys.get(object)}),
      get(object:any){if(!keys.has(object))keys.set(object,{object});return keys.get(object);}},
    _renderObjectDirect(object:any){
      const o=this._objects.get(object);this._pipelines.getForRender(o);
      if(data.get(o).pipeline.ready)drawn.push(object.name);
    }};
  return {renderer,drawn,finish,modes,draw:(o:any)=>renderer._renderObjectDirect(o)};
}

test('a new object waits for its shader without stopping the frame, then appears',async()=>{
  const f=fake(),stream=streamPipelines(f.renderer)!,house={name:'house'};
  f.draw(house);
  assert.deepEqual([f.modes,f.drawn,stream.pending],[['async'],[],1]);
  assert.equal(await stream.settled(5),false);
  f.finish[0]();assert.equal(await stream.settled(500),true);
  f.draw(house);assert.deepEqual(f.drawn,['house']);assert.equal(stream.requested,1);
});

test('full-screen passes and objects already on screen stay synchronous',()=>{
  const f=fake();streamPipelines(f.renderer);
  f.draw({name:'post',isQuadMesh:true});
  assert.deepEqual([f.modes,f.drawn],[['sync'],['post']]);
  assert.equal(streamsPipeline({object:{} as never,camera:{} as never},true),false);
});

test('past the frame budget only new objects are postponed',()=>{
  const f=fake(),stream=streamPipelines(f.renderer)!,old={name:'old'};
  f.draw(old);f.finish[0]();
  stream.frame(BUILD_BUDGET_MS);
  f.draw({name:'heavy',cost:BUILD_BUDGET_MS+2});
  const late={name:'late'};f.draw(late);f.draw(old);f.draw({name:'post',isQuadMesh:true});
  assert.equal(stream.deferred,1);assert.deepEqual(f.drawn,['old','post']);
  stream.frame(BUILD_BUDGET_MS);f.draw(late);
  assert.equal(stream.deferred,0);assert.equal(stream.requested,3);
});

test('WebGL2 and an unknown three version keep the original renderer',()=>{
  assert.equal(streamPipelines(fake(false).renderer),null);
  const f=fake();delete f.renderer._objects;assert.equal(streamPipelines(f.renderer),null);
});

test('dispose restores the original functions',()=>{
  const f=fake(),before=f.renderer._pipelines.getForRender,stream=streamPipelines(f.renderer)!;
  assert.notEqual(f.renderer._pipelines.getForRender,before);
  stream.dispose();assert.equal(f.renderer._pipelines.getForRender,before);
});

test('the loading pass reveals distant places, never hidden lights, and restores all of it',()=>{
  const scene=new THREE.Scene(),pier=new THREE.Group(),boat=new THREE.Mesh(),lamp=new THREE.Group(),sky=new THREE.Mesh();
  pier.visible=false;pier.add(boat);lamp.visible=false;lamp.add(new THREE.PointLight(),new THREE.Mesh());
  sky.frustumCulled=false;scene.add(pier,lamp,sky);
  const restore=revealScene(scene);
  assert.deepEqual([pier.visible,boat.frustumCulled,lamp.visible],[true,false,false]);
  restore();
  assert.deepEqual([pier.visible,boat.frustumCulled,lamp.visible,sky.frustumCulled],[false,true,false,false]);
});

// three ships these without types.
const three=async(path:string):Promise<any>=>(await import(`three/src/renderers/common/${path}.js`)).default;
const RenderObjects=await three('RenderObjects'),Bindings=await three('Bindings'),BindGroup=await three('BindGroup');

// three's own bookkeeping: every object of a pass counts as a user of the same shared uniform buffer.
function shared(){
  const f=fake(),r=f.renderer,destroyed:string[]=[],info={createUniformBuffer(){},destroyUniformBuffer(){}};
  const camera={isUniformBuffer:true,name:'camera',groupNode:{shared:true},release(){}};
  const group=[new BindGroup('render',[camera])];
  const nodes={getCacheKey:()=>0,delete(){},getForRender:()=>({createBindings:()=>group})};
  const backend={createUniformBuffer(){},createBindings(){},deleteBindGroupData(){},destroyUniformBuffer:(b:any)=>destroyed.push(b.name)};
  r._pipelines.delete=()=>{};
  const bindings=new Bindings(backend,nodes,{},{},r._pipelines,info);
  r.contextNode={getCacheKey:()=>0,id:0,version:0};r.shadowMap={};r._currentSourceMaterial=null;
  r._objects=new RenderObjects(r,nodes,{},r._pipelines,bindings,info);
  r._renderObjectDirect=function(object:any,material:any,scene:any,cam:any,lights:any,_g:any,clip:any,pass:any){
    const o=this._objects.get(object,material,scene,cam,lights,this._currentRenderContext,clip,pass);
    bindings.getForRender(o);this._pipelines.getForRender(o);if(this._pipelines.isReady(o))f.drawn.push(object.name);
  };
  const scene=new THREE.Scene(),view=new THREE.PerspectiveCamera(),lights={};
  const mesh=(name:string,cost=0)=>Object.assign(new THREE.Mesh(new THREE.BufferGeometry(),new THREE.MeshBasicMaterial()),{name,cost});
  return {...f,destroyed,mesh,draw:(m:THREE.Mesh)=>r._renderObjectDirect(m,m.material,scene,view,lights,null,null)};
}

test('discarding a postponed object never releases the buffers the visible world uses',()=>{
  const f=shared(),stream=streamPipelines(f.renderer)!,town=f.mesh('town'),late=f.mesh('late');
  f.draw(town);f.finish[0]();
  stream.frame(0);f.draw(late);assert.equal(stream.deferred,1);
  (late.material as THREE.Material).dispose();
  assert.deepEqual(f.destroyed,[]);
  stream.frame();f.draw(town);assert.deepEqual(f.drawn,['town']);
});

test('a visible object keeps its image while its material changes',()=>{
  const f=shared(),stream=streamPipelines(f.renderer)!,door=f.mesh('door');
  f.draw(door);f.finish[0]();f.draw(door);
  const material=door.material as THREE.MeshBasicMaterial;material.fog=false;material.needsUpdate=true;
  stream.frame(0);f.draw(door);
  assert.deepEqual([f.modes,f.drawn],[['async','sync'],['door','door']]);
});
