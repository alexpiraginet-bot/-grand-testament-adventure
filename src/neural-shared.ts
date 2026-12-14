/** Direct transport for the installed x64 WebView2 host.
 * Only the fixed game origin and its synthetic URL fragment enable the host.
 * Only one evaluation runs at a time. On a two-slot host, the CPU may
 * prefill the other slot while the current one is in use. The response
 * overwrites the input color, never the locally kept input for split view. */
import type { LocalFrame } from './neural-format.ts';

type SharedEvent=Event&{getBuffer():ArrayBuffer};
type Bridge={
  postMessage(value:string):void;
  addEventListener(name:'message',cb:(event:MessageEvent)=>void):void;
  addEventListener(name:'sharedbufferreceived',cb:(event:SharedEvent)=>void):void;
};
export function installedHost(win:Window){
  // Match GameWindow.IsGame in tools/windows/Cafarnaum.cs. Both local
  // pages use the same trusted WebView. The public site must stay native.
  const {origin, pathname}=win.location;
  if (origin!=='https://cafarnaum.example'||win.top!==win||
      (pathname!=='/index.html'&&pathname!=='/templo.html')) return null;
  return (win as Window&{chrome?:{webview?:Bridge}}).chrome?.webview??null;
}
export type FrameResult={
  data:ArrayBuffer;offset?:number;head:number;bodyMs:number;pipeMs:number;
};

export function directFrames(view:Bridge,format:LocalFrame){
  const size=format.width*format.height*4,capacity=16+size*2;
  let next=0;
  type Request={offset:number;pixels:Uint8ClampedArray;vectors:Uint16Array;ms:number};
  let staged:Request|undefined;
  let memory:ArrayBuffer|undefined;
  let reserved=false;
  let init:Promise<ArrayBuffer>|undefined;
  let done:((pipeMs:number)=>void)|undefined;
  let problem:((err:Error)=>void)|undefined;
  let accept:((buffer:ArrayBuffer)=>void)|undefined;
  view.addEventListener('sharedbufferreceived',event=>{
    if(!accept)return;
    const buffer=event.getBuffer();
    if(buffer.byteLength!==capacity&&buffer.byteLength!==2*capacity){
      problem?.(Error('Tamanho da memória da janela incompatível.'));
      return;
    }
    const cb=accept;accept=undefined;
    memory=buffer;cb(buffer);
  });
  view.addEventListener('message',({data})=>{
    if(typeof data!=='string')return;
    if(data.startsWith('nr:error:'))problem?.(Error(data.slice(9,200)));
    if(data.startsWith('nr:done:')){
      const duration=Number(data.slice(8));
      if(Number.isFinite(duration)&&duration>=0)done?.(duration);
      else problem?.(Error('Duração inválida no módulo de imagem.'));
    }
  });
  function open(){
    if(!init)init=new Promise<ArrayBuffer>((resolve,reject)=>{
      const timer=setTimeout(()=>reject(Error('A janela não compartilhou a memória.')),8000);
      accept=buffer=>{clearTimeout(timer);resolve(buffer);};
      problem=error=>{clearTimeout(timer);reject(error);};
      view.postMessage(format.height===1440?'nr:open:1440':format.height===720?'nr:open:720':'nr:open');
    });
    return init;
  }
  function copy(data:ArrayBuffer,offset:number,pixels:Uint8ClampedArray,vectors:Uint16Array){
    if(pixels.byteLength!==size||vectors.byteLength!==size)throw Error('Imagem ou vetores incompatíveis.');
    const motionOffset=offset+16+size;
    if(vectors.buffer===data&&vectors.byteOffset!==motionOffset)throw Error('Movimento em outro quadro.');
    new Uint8ClampedArray(data,offset+16,size).set(pixels);
    if(vectors.buffer!==data)new Uint16Array(data,motionOffset,size/2).set(vectors);
  }
  // A reservation is an object identity, never just a buffer identity.
  // The next frame can reuse a pool slot after F8 or a camera cut.
  const preload=(pixels:Uint8ClampedArray,vectors:Uint16Array)=>{
    if(!done||memory?.byteLength!==2*capacity)return;
    const start=performance.now();
    copy(memory,next,pixels,vectors);
    view.postMessage('nr:preload');
    staged={offset:next,pixels,vectors,ms:performance.now()-start};
    return staged;
  };
  const submit=async(clear:boolean,first:boolean,pixels:Uint8ClampedArray,vectors:Uint16Array,request?:Request):Promise<FrameResult>=>{
    // Claim the slot synchronously. The first caller can be awaiting open()
    // before the response callback exists, even with a same-task delivery.
    if(reserved)throw Error('A janela está processando outro quadro.');
    reserved=true;
    try{
      const data=memory??await open();
      const start=performance.now(),offset=next;
      const ready=request&&request===staged&&request.offset===offset&&request.pixels===pixels&&request.vectors===vectors;
      staged=undefined;
      if(!ready)copy(data,offset,pixels,vectors);
      if(data.byteLength===2*capacity)next=capacity-offset;
      const bodyMs=performance.now()-start;
      const pipeMs=await new Promise<number>((resolve,reject)=>{
        const timer=setTimeout(()=>reject(Error('O renderizador não respondeu a tempo.')),first?95000:32000);
        done=t=>{clearTimeout(timer);resolve(t);};
        problem=error=>{clearTimeout(timer);reject(error);};
        view.postMessage((clear?'nr:3':'nr:2')+(ready?'p':''));
      });
      return {data,offset,head:performance.now(),bodyMs,pipeMs};
    }finally{reserved=false;done=undefined;problem=undefined;}
  };
  // One capture at a time. With two slots the next one is never the
  // slot under evaluation. Only lend the motion channel: the host writes
  // its result over color and F9 needs that original input independently.
  const nextMotion=()=>memory?.byteLength===2*capacity&&(!reserved||!!done)
    ?new Uint16Array(memory,next+16+size,size/2):undefined;
  return Object.assign(submit,{preload,nextMotion});
}

export async function httpFrame(endpoint:string,clear:boolean,first:boolean,pixels:Uint8ClampedArray<ArrayBuffer>,vectors:Uint16Array<ArrayBuffer>):Promise<FrameResult>{
  const reply=await fetch(endpoint,{method:'POST',mode:'same-origin',credentials:'omit',cache:'no-store',
    redirect:'error',body:new Blob([Uint8Array.of(clear?3:2),pixels,vectors],{type:'application/octet-stream'}),
    signal:AbortSignal.timeout(first?95000:32000)});
  if(!reply.ok)throw Error('Módulo local não respondeu.');
  const head=performance.now();
  const data=await reply.arrayBuffer();
  const timing=reply.headers.get('Server-Timing')??'';
  return {data,head,bodyMs:Number(timing.match(/body;dur=([.\d]+)/)?.[1]??0),
    pipeMs:Number(timing.match(/pipe;dur=([.\d]+)/)?.[1]??0)};
}
