import {installedHost} from './neural-shared.ts';
import book from './data/fishermen-r16.json' with {type:'json'};

export const CAST_IDS=['andre','tiago','joao'] as const;
export type CastId=typeof CAST_IDS[number];
export type CastProfile=ReturnType<typeof castProfile>;
const sources:Record<CastId,string>={
  andre:'962e167a0be9b4939d37734bfdcaafebdaa82e4d02f6e5be1294cd633e8fa50d',
  tiago:'63f1174938c2c8da5219caaf4338e6f9667e4d4fb146e41c30e36e1577ee7e3c',
  joao:'a58efd80e647a2ef4c403a331e3d76d3e61514d1574bbf42d3cc25014dfa8ae8'
};

export function castEnabled(win:Window){
  if(installedHost(win))return true;
  const {protocol,hostname,search}=win.location;
  const params=new URLSearchParams(search);
  return win.top===win&&['http:','https:'].includes(protocol)&&
    ['127.0.0.1','localhost','[::1]'].includes(hostname)&&params.has('debug')&&params.has('cast');
}

export function castProfile(id:CastId,mobile:boolean,base='/',catalog=book){
  if(!CAST_IDS.includes(id)||catalog.schemaVersion!==1||catalog.localOnly!==true||catalog.units!=='meters'||
    catalog.nativeForward!=='-Z'||catalog.groundY!==0)throw Error('Invalid private cast catalogue');
  const spec=catalog.actors[id],size=mobile?512:2048;
  if(spec.sourceSha256!==sources[id]||spec.joints!==65||spec.height<1.6||spec.height>1.95||
     !Number.isFinite(spec.height)||!Number.isSafeInteger(spec.triangles)||spec.triangles<10_000||spec.triangles>13_000)
    throw Error('Unreviewed cast model');
  const tier=mobile?'mobile':'desktop',p=spec.profiles[tier];
  if(!/^(?:\/|\.\/)(?:[\w-]+\/)*$/.test(base)||!/^[a-f0-9]{64}$/.test(p.sha256)||
     p.url!=='models/elenco-r16/'+id+'-'+size+'-'+p.sha256.slice(0,12)+'.glb')throw Error('Invalid cast profile path');
  if(p.textureMaxSize!==size||!Number.isSafeInteger(p.expectedBytes)||p.expectedBytes<32||
     p.expectedBytes>(mobile?1_600_000:2_800_000))throw Error('Cast profile over budget');
  return {id,tier,height:spec.height,triangles:spec.triangles,...p,url:base+p.url};
}

export function checkCastPackage(bytes:ArrayBuffer,profile:CastProfile){
  const data=new DataView(bytes);
  if(bytes.byteLength!==profile.expectedBytes||data.byteLength<32||data.getUint32(0,true)!==0x46546c67||
    data.getUint32(4,true)!==2||data.getUint32(8,true)!==data.byteLength||
    data.getUint32(16,true)!==0x4e4f534a)throw Error('Invalid cast GLB header');
  const end=20+data.getUint32(12,true);
  if(end%4||end+8>data.byteLength||data.getUint32(end+4,true)!==0x004e4942||
    data.getUint32(end,true)!==data.byteLength-end-8)throw Error('Invalid cast GLB chunks');
  const json=JSON.parse(new TextDecoder().decode(new Uint8Array(bytes,20,end-20)));
  const size=json.buffers?.[0]?.byteLength,pad=data.byteLength-end-8-size;
  if(json.buffers?.length!==1||!Number.isSafeInteger(size)||size<1||pad<0||pad>3||
    json.images?.length!==3||json.skins?.length!==1||json.skins[0].joints?.length!==65||
    json.meshes?.length!==1||json.animations?.length!==2||
    [...json.buffers,...json.images].some(item=>'uri' in item))throw Error('Unexpected cast resources');
}
