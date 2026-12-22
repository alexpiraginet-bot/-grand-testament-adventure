import {installedHost,directFrames,httpFrame} from './neural-shared.ts';
import type {gpuReader} from './neural-gpu.ts';
import {DataUtils} from 'three/webgpu';
import {velocityEncoder,type LocalFrame} from './neural-format.ts';

/** Images on their way at once. More adds delay without more frames. */
const DEPTH=4;
export function localDisplay(canvas:HTMLCanvasElement,format:LocalFrame,velocity:()=>Promise<Uint16Array>,
  makeReader?:()=>ReturnType<typeof gpuReader>) {
  const {width,height,endpoint}=format;
  const host=installedHost(window);
  const direct=endpoint==='shared'&&host?directFrames(host,format):null;
  const preference='gta:dlss5-v1';
  // CPU readback validates the GPU path on its first frame and is also a
  // fallback. Avoid retaining a second full-size surface and motion buffer
  // for the rest of a verified GPU session.
  let encode:ReturnType<typeof velocityEncoder>|undefined;
  let src:OffscreenCanvasRenderingContext2D|undefined;
  const releaseFallback=()=>{src=undefined;encode=undefined;};
  const surface=document.createElement('canvas');
  surface.width=width;surface.height=height;
  surface.id='neural-image';surface.hidden=true;
  surface.setAttribute('aria-hidden','true');
  // Preserve the input belonging to the accepted reply. The live renderer
  // can already be producing N+1 while the bridge is returning N.
  const native=document.createElement('canvas');native.id='neural-native';
  native.hidden=true;native.setAttribute('aria-hidden','true');
  let left:CanvasRenderingContext2D|null=null,paired:ImageData|null=null;
  function drawPair(){
    if(!paired)return;
    if(!left){
      native.width=width;native.height=height;
      left=native.getContext('2d',{alpha:false})!;
    }
    left.putImageData(paired,0,0);
  }
  canvas.after(native,surface);
  const out=surface.getContext('2d',{alpha:false})!;
  const badge=document.createElement('button');
  badge.type='button';badge.id='neural-badge';badge.hidden=true;
  badge.title='Alternar imagem (F8) · Comparar (F9)';
  document.getElementById('hud')!.append(badge);
  const divider=document.createElement('input');
  divider.type='range';divider.min='0';divider.max='100';divider.value='50';
  divider.id='neural-split';divider.hidden=true;divider.setAttribute('aria-label','Comparar a imagem nativa à esquerda e o perfil experimental à direita');
  const seam=document.createElement('div');
  seam.id='neural-seam';seam.hidden=true;
  seam.setAttribute('aria-hidden','true');
  seam.innerHTML='<span>Nativo</span><span>NR · teste</span>'+
    '<svg viewBox="0 0 48 48" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="m18 17-7 7 7 7m12-14 7 7-7 7"/></svg>';
  badge.after(seam,divider);
  const move=()=>{
    const point=Math.min(96,Math.max(4,+divider.value));
    surface.style.clipPath=divider.hidden?'none':'inset(0 0 0 '+point+'%)';
    seam.hidden=divider.hidden;
    // Keep the captions inside the viewport even at the extremes of
    // the slider. The handle is still reachable in a narrow window.
    seam.classList.toggle('at-start',point*innerWidth/100<143);
    seam.classList.toggle('at-end',(100-point)*innerWidth/100<143);
    document.body.style.setProperty('--split',point+'%');
  };
  divider.oninput=move;
  window.addEventListener('resize',move);
  let index=-1,epoch=0,enabled=false,verified=false,failed=false,reset=true,split=false;
  // Keep the existing local key, but only an explicit opt-in enables processing.
  try{enabled=localStorage.getItem(preference)==='on';}catch{/* Native by default. */}
  let lastTime=0,service=0,displayed=0,rate=0,interval=0,presented=0;
  let stages:Record<string,number>={};
  let listener:(()=>void)|undefined;
  const paint=()=>{
    badge.hidden=false;
    surface.hidden=!enabled||!verified;
    divider.hidden=surface.hidden||!split;
    native.hidden=divider.hidden;
    if(!native.hidden)drawPair();
    if(!enabled)paired=null;
    document.body.classList.toggle('comparing',!divider.hidden);
    badge.textContent=failed?'Nativo · NR indisponível':!enabled?'Nativo · F8':!verified?'Verificando NR…':
      split?'Sair da comparação  ·  F9':'NR · teste  '+height+'p · F8';
    move();listener?.();
  };
  const toggle=()=>{
    if(failed)return;
    enabled=!enabled;epoch++;verified=false;reset=true;split=false;rate=0;paint();
    try{localStorage.setItem(preference,enabled?'on':'off');}catch{/* This session only. */}
  };
  const compare=()=>{if(verified&&enabled){split=!split;paint();}};
  badge.onclick=()=>{if(split)compare();else toggle();badge.blur();};
  addEventListener('keydown',e=>{
    if(e.repeat||e.altKey||e.ctrlKey||e.metaKey||badge.hidden||document.querySelector('dialog[open]'))return;
    if(e.key==='F8'||e.key==='F9'){e.preventDefault();if(e.key==='F8')toggle();else compare();}
  });
  const fail=(e:unknown)=>{
    epoch++;
    console.warn('Renderização neural local indisponível.',e);
    failed=true;enabled=false;verified=false;split=false;paint();
  };
  let reader:ReturnType<typeof gpuReader>|undefined;
  let useGpu=!!makeReader&&!!direct,gpuChecked=false,backlog=0,reading=false;
  let audit:{colors:number;motion:number;maxError:number}|undefined;
  const retire=()=>{reader?.dispose();reader=undefined;useGpu=false;};
  // First frame is checked against the established canvas path on this machine.
  // Only the rasterized input and device velocity, never the processed output,
  // are compared here. Half precision may round by one unit.
  // turn: the image before was handed over and the one before that was shown,
  // so the next shared slot is free.
  const capture=async(turn:Promise<void>)=>{
    if(useGpu&&gpuChecked&&verified&&reader){
      try{
        const request=reader.begin();reading=false;
        if(!request)return null;
        await request.mapped;
        const readback=performance.now();
        await turn;
        const gpu=request.take(paired?.data,direct?.nextMotion(),split?undefined:direct?.nextColour());
        return {raw:new ImageData(gpu.pixels,width,height),kept:split,vectors:gpu.vectors,readback,received:performance.now()};
      }catch(e){console.warn('Leitura pela CPU.',e);retire();return null;}
    }
    let accelerated:Promise<Awaited<ReturnType<NonNullable<typeof reader>['read']>>|null>|undefined;
    if(useGpu){
      try{
        reader??=makeReader!();
        const slot=gpuChecked&&verified?direct?.nextMotion():undefined;
        accelerated=reader.read(paired?.data,slot).catch(e=>{console.warn('Leitura pela CPU.',e);retire();return null;});
      }catch(e){console.warn('Leitura pela CPU.',e);retire();}
    }
    if(accelerated&&gpuChecked){
      const gpu=await accelerated;
      if(gpu){
        const readback=performance.now();
        return {raw:new ImageData(gpu.pixels,width,height),kept:true,vectors:gpu.vectors,readback,received:readback};
      }
      return null; // try a fresh render next tick
    }
    src??=new OffscreenCanvas(width,height).getContext('2d',{willReadFrequently:true,alpha:false})!;
    encode??=velocityEncoder(width,height,DataUtils);
    const flow=velocity();
    src.drawImage(canvas,0,0,width,height);
    const raw=src.getImageData(0,0,width,height);
    const readback=performance.now();
    const result=await flow,received=performance.now();
    // A prior read can outlive shutdown. No new request will use its result.
    if(!encode)return null;
    const vectors=encode(result);
    if(accelerated){
      const gpu=await accelerated;
      if(gpu){
        let colors=0,motion=0,maxError=0;
        for(let i=0;i<gpu.pixels.length;i++)if(gpu.pixels[i]!==raw.data[i])colors++;
        for(let j=0;j<vectors.length;j++)if(gpu.vectors[j]!==vectors[j]){
          const u=DataUtils.fromHalfFloat(gpu.vectors[j]),v=DataUtils.fromHalfFloat(vectors[j]);
          const diff=Math.abs(u-v);
          if(!Number.isFinite(diff)||diff>Math.max(.001,Math.abs(v)*.0011))motion++;
          maxError=Math.max(maxError,diff);
        }
        audit={colors,motion,maxError};
        if(colors||motion)retire();else{gpuChecked=true;releaseFallback();}
      }
    }
    return {raw,kept:true,vectors,readback,received};
  };
  // Images overlap: one or two being drawn and read back, two with the host.
  // They are handed over and shown strictly in order.
  let previous=Promise.resolve(),older=Promise.resolve(),handed=Promise.resolve(),asked=0;
  const full=()=>reading||backlog>=(direct&&verified?useGpu&&gpuChecked?DEPTH:2:1);
  const send=async(warmup=false)=>{
    if(badge.hidden)paint();
    if(!enabled||failed)return true;
    if(full())return false;
    const token=epoch,predecessor=previous,before=older,order=handed;
    let finished!:()=>void,passed!:()=>void;
    older=previous;
    previous=new Promise<void>(resolve=>{finished=resolve;});
    handed=new Promise<void>(resolve=>{passed=resolve;});
    // A single exchange area only frees up when the predecessor is done.
    const turn=Promise.all([order,before]).then(()=>direct?.slots()===2?undefined:predecessor);
    backlog++;reading=true;
    try{
      const now=performance.now();
      let frame:Awaited<ReturnType<typeof capture>>;
      try{frame=await capture(turn);}finally{reading=false;}
      const prepared=performance.now();
      await turn;
      if(epoch!==token||!frame)return false;
      const {raw,kept,vectors,readback,received}=frame;
      const startTransfer=performance.now();
      const first=asked===0,clear=reset||asked<2||now-lastTime>450;
      lastTime=now;reset=false;
      const reply=direct?direct(clear,first,raw.data,vectors):httpFrame(endpoint,clear,first,raw.data,vectors);
      asked++;passed();
      const {data,offset=0,head,bodyMs,pipeMs}=await reply;
      await predecessor;
      const answer=performance.now();
      const capacity=width*height*(direct?8:4)+16;
      const dual=direct&&data.byteLength===capacity*2;
      if((!dual&&data.byteLength!==capacity)||(offset!==0&&(!dual||offset!==capacity)))throw Error('Imagem incompleta.');
      const header=new DataView(data,offset,16);
      if(header.getUint32(0,true)!==0x4e525831)throw Error('Imagem incompleta.');
      const n=header.getUint32(4,true);
      if(index>=0&&n!==index+1)throw Error('Ordem de imagem inválida.');
      index=n;
      if(epoch!==token)return false;
      if(header.getUint32(8,true)!==1){
        if(index>23||verified)throw Error('A avaliação neural não foi confirmada.');
        return false;
      }
      service=header.getUint32(12,true)/1000;
      if(warmup||(!verified&&answer-now>500)){reset=true;return false;}
      out.putImageData(new ImageData(new Uint8ClampedArray(data,offset+16,width*height*4),width,height),0,0);
      // Without the comparison open the input was lent to the host and is gone.
      paired=kept?raw:null;if(split)drawPair();
      const ready=performance.now();
      stages={draw:readback-now,velocity:received-readback,encode:prepared-received,
        wait:startTransfer-prepared,send:head-startTransfer,read:answer-head,present:ready-answer,total:ready-now,
        serverBody:bodyMs,pipe:pipeMs,service,dual:dual?1:0,
        directMotion:dual&&vectors.buffer===data&&vectors.byteOffset===offset+16+width*height*4?1:0};
      if(!verified){verified=true;paint();interval=ready;displayed=0;}
      if(ready-interval>=1000){rate=1000*displayed/(ready-interval);interval=ready;displayed=0;}
      displayed++;presented++;return true;
    }catch(error){fail(error);return false;}finally{backlog--;passed();finished();}
  };
  return {send,toggle,compare,dispose:()=>{epoch++;retire();releaseFallback();window.removeEventListener('resize',move);},subscribe:(cb:()=>void)=>{listener=cb;},reset:()=>{reset=true;epoch++;},get busy(){return full()&&enabled&&verified;},
    get enabled(){return enabled;},get image(){return enabled&&verified?surface:canvas;},get verified(){return verified;},get presented(){return presented;},
    stats:()=>({transport:direct?'shared':'loopback',index,enabled,verified,busy:!!backlog,backlog,capture:useGpu&&gpuChecked?'gpu':'cpu',presented,audit,cpuBuffers:!!src||!!encode,failed,split,width,height,serviceMs:service,rate,stages})};
}
