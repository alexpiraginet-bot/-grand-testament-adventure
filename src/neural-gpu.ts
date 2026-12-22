import type {Texture,WebGPURenderer} from 'three/webgpu';

// The DOM package defines WebGPU object types but omits the constant namespaces.
declare const GPUBufferUsage:Record<'MAP_READ'|'COPY_DST'|'COPY_SRC'|'STORAGE',number>;
declare const GPUTextureUsage:Record<'COPY_DST'|'COPY_SRC'|'TEXTURE_BINDING',number>;
declare const GPUMapMode:{READ:number};

// Texture bindings are backend-specific. The browser editions never touch
// these APIs: this is an acceleration path for the paired local renderer.
type Backend={device:GPUDevice;context:GPUCanvasContext;get(t:Texture):{texture:GPUTexture}};
export type ChannelPair={pixels:Uint8ClampedArray<ArrayBuffer>;vectors:Uint16Array<ArrayBuffer>};

/**
 * The display can keep the last accepted input for F9 and have a second
 * input in flight while a third is read. No other reader holds references.
 * A reset may discard any number of captures, so rotating blindly through
 * three slots would overwrite the accepted image. Check its actual backing
 * buffer on every capture. Only the most recent motion can be in flight.
 */
export function readbackPool(bytes:number){
  const colors:Uint8ClampedArray<ArrayBuffer>[]=[],motion:Uint16Array<ArrayBuffer>[]=[];
  let previous:ChannelPair|undefined;
  return (mapped:ArrayBuffer,displayed?:Uint8ClampedArray,slot?:Uint16Array<ArrayBuffer>,colour?:Uint8ClampedArray<ArrayBuffer>):ChannelPair=>{
    if(mapped.byteLength!==2*bytes)throw Error('Leitura de imagem incompleta.');
    if(slot&&colour){
      // Nobody compares this input later, so it can go straight to the host.
      if(slot.byteLength!==bytes||colour.byteLength!==bytes||slot.buffer!==colour.buffer||slot.buffer===mapped)throw Error('Área de imagem incompatível.');
      colour.set(new Uint8ClampedArray(mapped,0,bytes));slot.set(new Uint16Array(mapped,bytes,bytes/2));
      return {pixels:colour,vectors:slot};
    }
    let pixels=colors.find(p=>p!==previous?.pixels&&p.buffer!==displayed?.buffer);
    if(!pixels){pixels=new Uint8ClampedArray(bytes);colors.push(pixels);}
    if(slot){
      if(slot.byteLength!==bytes||slot.buffer===mapped)throw Error('Área de movimento incompatível.');
      motion.length=0;
    }
    let vectors=slot??motion.find(v=>v!==previous?.vectors);
    if(!vectors){vectors=new Uint16Array(bytes/2);motion.push(vectors);}
    pixels.set(new Uint8ClampedArray(mapped,0,bytes));
    vectors.set(new Uint16Array(mapped,bytes,bytes/2));
    previous={pixels,vectors};
    return previous;
  };
}

/** Read the full post-tonemap presentation texture and the velocity attachment
 * in one queue submission. The canvas has COPY_SRC but no TEXTURE_BINDING.
 * A load from a BGRA view returns RGBA in WGSL, including on Windows.
 * Packing on the device avoids an RGBA16F staging copy and a JS half-float
 * lookup for every pixel. Rows are top-down. Several captures may be outstanding,
 * so the next image can be drawn while the previous one is still on its way.
 */
export function gpuReader(renderer:WebGPURenderer,getMotion:()=>Texture,width:number,height:number){
  const backend=renderer.backend as unknown as Backend;
  const {device}=backend;
  const bytes=width*height*4;
  if(!device||!backend.context||!Number.isSafeInteger(bytes)||bytes<=0)throw Error('WebGPU indisponível.');
  const name='Cafarnaum · imagem e movimento';
  const module=device.createShaderModule({label:name,code:`
    @group(0) @binding(0) var colorMap: texture_2d<f32>;
    @group(0) @binding(1) var flowMap: texture_2d<f32>;
    @group(0) @binding(2) var<storage,read_write> words: array<u32>;
    @compute @workgroup_size(8,8)
    fn main(@builtin(global_invocation_id) p: vec3<u32>) {
      let dims=textureDimensions(colorMap,0);
      if (any(p.xy>=dims)) { return; }
      let i=p.y*dims.x+p.x;
      let v=textureLoad(flowMap,p.xy,0).xy;
      let valid=select(vec2f(0.),clamp(v,vec2f(-2.),vec2f(2.)),abs(v)<=vec2f(65504.));
      let c=textureLoad(colorMap,p.xy,0);
      words[i]=pack4x8unorm(vec4f(c.rgb,1.));
      words[dims.x*dims.y+i]=pack2x16float(valid*vec2f(dims)*vec2f(-0.5,0.5));
    }`});
  const pipeline=device.createComputePipeline({label:name,layout:'auto',compute:{module,entryPoint:'main'}});
  const fields=device.createBuffer({label:name,size:2*bytes,usage:GPUBufferUsage.STORAGE|GPUBufferUsage.COPY_SRC});
  const staging=[0,1,2,3].map(()=>device.createBuffer({label:name,size:2*bytes,usage:GPUBufferUsage.MAP_READ|GPUBufferUsage.COPY_DST}));
  let color:GPUTexture|undefined,motion:GPUTexture|undefined,bindings:GPUBindGroup|undefined;
  let disposed=false;
  const dispose=()=>{
    if(disposed)return;
    disposed=true;fields.destroy();for(const s of staging)s.destroy();color?.destroy();
  };
  const copy=readbackPool(bytes);
  /** Queue the copy of the image just drawn. `mapped` resolves when it has
   * arrived. Then call exactly one of take() or release(). */
  const begin=()=>{
    if(disposed)throw Error('Leitura de imagem indisponível.');
    const target=staging.find(s=>s.mapState==='unmapped');
    if(!target)return null; // every buffer is still on its way: skip this image
    const src=backend.context.getCurrentTexture();
    const flow=backend.get(getMotion()).texture;
    if(!flow||flow.width!==width||flow.height!==height||src.width!==width||src.height!==height||
      !['bgra8unorm','rgba8unorm'].includes(src.format)||!(src.usage&GPUTextureUsage.COPY_SRC)||
      !(flow.usage&GPUTextureUsage.TEXTURE_BINDING)||flow.sampleCount!==1)throw Error('Formato da imagem neural incompatível.');
    if(!color)color=device.createTexture({label:name,format:src.format,size:[width,height],usage:GPUTextureUsage.COPY_DST|GPUTextureUsage.TEXTURE_BINDING});
    if(!bindings||motion!==flow){
      motion=flow;
      bindings=device.createBindGroup({label:name,layout:pipeline.getBindGroupLayout(0),entries:[
        {binding:0,resource:color.createView()},
        {binding:1,resource:flow.createView()},
        {binding:2,resource:{buffer:fields}},
      ]});
    }
    const cmd=device.createCommandEncoder({label:name});
    cmd.copyTextureToTexture({texture:src},{texture:color},[width,height]);
    const pass=cmd.beginComputePass({label:name});
    pass.setPipeline(pipeline);pass.setBindGroup(0,bindings);
    pass.dispatchWorkgroups(Math.ceil(width/8),Math.ceil(height/8));pass.end();
    cmd.copyBufferToBuffer(fields,0,target,0,2*bytes);
    device.queue.submit([cmd.finish()]);
    const mapped=target.mapAsync(GPUMapMode.READ);
    const release=()=>{if(!disposed)target.unmap();};
    return {mapped,release,take(displayed?:Uint8ClampedArray,slot?:Uint16Array<ArrayBuffer>,colour?:Uint8ClampedArray<ArrayBuffer>):ChannelPair{
      try{return copy(target.getMappedRange(),displayed,slot,colour);}finally{release();}
    }};
  };
  const read=async(displayed?:Uint8ClampedArray,slot?:Uint16Array<ArrayBuffer>):Promise<ChannelPair>=>{
    const request=begin();
    if(!request)throw Error('Leitura de imagem indisponível.');
    await request.mapped;
    return request.take(displayed,slot);
  };
  return {read,begin,dispose};
}
