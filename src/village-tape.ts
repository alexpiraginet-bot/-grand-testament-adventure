import {readAssetBody} from './asset-loading.ts';
import {VILLAGE_CUES,VILLAGE_TAPE} from './foley-atlas.ts';
import type {Foley} from './foley.ts';

/** The edited local asset is a canonical mono PCM16 WAV. Keeping 24 kHz
 * avoids resampling the entire clip bank to a device rate on mobile. */
export async function villagePCM(raw:ArrayBuffer){
  if(raw.byteLength!==VILLAGE_TAPE.bytes)throw Error('Unexpected village sound size');
  const view=new DataView(raw);
  if(view.getUint32(0)!==0x52494646||view.getUint32(8)!==0x57415645||
    view.getUint32(12)!==0x666d7420||view.getUint16(20,true)!==1||view.getUint16(22,true)!==1||
    view.getUint32(24,true)!==VILLAGE_TAPE.rate||view.getUint16(34,true)!==16||
    view.getUint32(36)!==0x64617461||view.getUint32(40,true)!==raw.byteLength-44)
    throw Error('Invalid village PCM header');
  if(globalThis.crypto?.subtle){
    const hash=new Uint8Array(await crypto.subtle.digest('SHA-256',raw));
    if(Array.from(hash,v=>v.toString(16).padStart(2,'0')).join('')!==VILLAGE_TAPE.sha256)
      throw Error('Village PCM integrity mismatch');
  }
  return view;
}

export class VillageTape {
  private ctx:AudioContext;
  private pending:AbortController|null=null;
  private buffer:AudioBuffer|null=null;
  private failed:string|null=null;
  private played=0;
  private cursor=new Map<Foley,{next:number;pair:number;order:number[]}>();
  private request?:typeof fetch;
  constructor(ctx:AudioContext,request?:typeof fetch){
    this.ctx=ctx;
    this.request=request??(typeof window!=='undefined'?window.fetch?.bind(window):undefined);
  }
  get stats(){return {ready:!!this.buffer,pending:!!this.pending,error:this.failed,played:this.played};}
  get bytes(){return (this.buffer?.length??0)*4;}
  /** First unmuted gameplay tick only. No provider requests or autoplay. */
  start(){
    if(this.pending||this.buffer||this.failed||!this.request||this.ctx.state!=='running')return;
    const owner=this.pending=new AbortController();
    void this.load(this.request,owner);
  }
  pause(){this.pending?.abort();this.pending=null;}
  private async load(request:typeof fetch,owner:AbortController){
    const timer=setTimeout(()=>owner.abort(Error('Village PCM load timeout')),15000);
    try{
      const base=import.meta.env?.BASE_URL??'/';
      const r=await request(base+'audio/vila/'+VILLAGE_TAPE.file,{signal:owner.signal});
      const raw=await readAssetBody(r,VILLAGE_TAPE.bytes,()=>{},owner.signal);
      const data=await villagePCM(raw);
      owner.signal.throwIfAborted();
      const b=this.ctx.createBuffer(1,(raw.byteLength-44)/2,VILLAGE_TAPE.rate),channel=b.getChannelData(0);
      for(let i=0;i<channel.length;i++)channel[i]=data.getInt16(44+i*2,true)/32768;
      this.buffer=b;
    }catch(error){
      // A pause can be retried. A bad file falls back to procedural Foley.
      if(this.pending===owner)this.failed=String(error);
    }finally{
      clearTimeout(timer);
      if(this.pending===owner)this.pending=null;
    }
  }
  next(kind:Foley){
    const cues=VILLAGE_CUES[kind];
    if(!this.buffer||!cues?.length)return null;
    let cursor=this.cursor.get(kind);
    if(!cursor){
      cursor={next:0,pair:1,order:cues.map((_,i)=>i)};
      this.cursor.set(kind,cursor);
    }
    const order=cursor.order,[offset,duration]=cues[order[cursor.next++]];
    if(cursor.next===order.length){
      cursor.next=0;
      // Rotate one adjacent swap through each set of footsteps. All
      // takes still play once per set, and the last one can't jump to
      // the front. The four-step loop now spans forty-eight footfalls.
      if(order.length>=3){
        const i=cursor.pair,first=order[i];
        order[i]=order[i+1];order[i+1]=first;
        cursor.pair=(i+1)%(order.length-1);
      }
    }
    this.played++;
    return {buffer:this.buffer,offset:offset/VILLAGE_TAPE.rate,duration:duration/VILLAGE_TAPE.rate};
  }
}
