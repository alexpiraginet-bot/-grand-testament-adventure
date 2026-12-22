/** Direct transport for the installed x64 WebView2 host.
 * Only the fixed game origin and its synthetic URL fragment enable the host.
 * A two-slot host takes a second image while the first is still being
 * processed. The response overwrites the input color, never the locally kept
 * input for split view. */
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
  let memory:ArrayBuffer|undefined;
  let init:Promise<ArrayBuffer>|undefined;
  let accept:((buffer:ArrayBuffer)=>void)|undefined;
  let refuse:((err:Error)=>void)|undefined;
  // Requests answered in the order they were made, at most one per slot.
  type Waiting={resolve(pipeMs:number):void;reject(err:Error):void};
  const waiting:Waiting[]=[];
  let opening=0;
  const problem=(error:Error)=>{refuse?.(error);for(const w of waiting.splice(0))w.reject(error);};
  view.addEventListener('sharedbufferreceived',event=>{
    if(!accept)return;
    const buffer=event.getBuffer();
    if(buffer.byteLength!==capacity&&buffer.byteLength!==2*capacity){
      problem(Error('Tamanho da memória da janela incompatível.'));
      return;
    }
    const cb=accept;accept=undefined;
    memory=buffer;cb(buffer);
  });
  view.addEventListener('message',({data})=>{
    if(typeof data!=='string')return;
    if(data.startsWith('nr:error:'))problem(Error(data.slice(9,200)));
    if(data.startsWith('nr:done:')){
      const duration=Number(data.slice(8));
      if(Number.isFinite(duration)&&duration>=0)waiting.shift()?.resolve(duration);
      else problem(Error('Duração inválida no módulo de imagem.'));
    }
  });
  function open(){
    if(!init)init=new Promise<ArrayBuffer>((resolve,reject)=>{
      const timer=setTimeout(()=>reject(Error('A janela não compartilhou a memória.')),8000);
      accept=buffer=>{clearTimeout(timer);refuse=undefined;resolve(buffer);};
      refuse=error=>{clearTimeout(timer);reject(error);};
      view.postMessage(format.height===1440?'nr:open:1440':format.height===720?'nr:open:720':'nr:open');
    });
    return init;
  }
  function copy(data:ArrayBuffer,offset:number,pixels:Uint8ClampedArray,vectors:Uint16Array){
    if(pixels.byteLength!==size||vectors.byteLength!==size)throw Error('Imagem ou vetores incompatíveis.');
    const motionOffset=offset+16+size;
    if(vectors.buffer===data&&vectors.byteOffset!==motionOffset)throw Error('Movimento em outro quadro.');
    if(pixels.buffer===data&&pixels.byteOffset!==offset+16)throw Error('Imagem em outro quadro.');
    if(pixels.buffer!==data)new Uint8ClampedArray(data,offset+16,size).set(pixels);
    if(vectors.buffer!==data)new Uint16Array(data,motionOffset,size/2).set(vectors);
  }
  const slots=()=>memory?.byteLength===2*capacity?2:1;
  /** The caller keeps a slot untouched until it has used that slot's answer. */
  const submit=async(clear:boolean,first:boolean,pixels:Uint8ClampedArray,vectors:Uint16Array):Promise<FrameResult>=>{
    if(waiting.length+opening>=slots())throw Error('A janela está processando outro quadro.');
    let data=memory;
    if(!data){opening++;try{data=await open();}finally{opening--;}}
    const start=performance.now(),offset=next;
    copy(data,offset,pixels,vectors);
    if(slots()===2)next=capacity-offset;
    const bodyMs=performance.now()-start;
    const pipeMs=await new Promise<number>((resolve,reject)=>{
      const timer=setTimeout(()=>problem(Error('O renderizador não respondeu a tempo.')),first?95000:32000);
      waiting.push({resolve(t){clearTimeout(timer);resolve(t);},reject(e){clearTimeout(timer);reject(e);}});
      view.postMessage(clear?'nr:3':'nr:2');
    });
    return {data,offset,head:performance.now(),bodyMs,pipeMs};
  };
  const nextMotion=()=>memory&&slots()===2&&waiting.length<2
    ?new Uint16Array(memory,next+16+size,size/2):undefined;
  /** The colour area beside nextMotion(). Only for an input nobody keeps:
   * the host overwrites it with the processed image. */
  const nextColour=()=>{const motion=nextMotion();return motion&&new Uint8ClampedArray(motion.buffer,motion.byteOffset-size,size);};
  return Object.assign(submit,{slots,nextMotion,nextColour});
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
