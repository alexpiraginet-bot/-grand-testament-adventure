import * as THREE from 'three/webgpu';
import catalog from './data/facade-materials-r13.json' with {type:'json'};
import dwellings from './data/dwelling-materials.json' with {type:'json'};
import {readAssetBody,encodedImageSize,abortable} from './asset-loading.ts';
import {decodePbrMap} from './ground-materials.ts';

export type FacadeMaps={map:THREE.Texture;normalMap:THREE.Texture;roughnessMap:THREE.Texture};
export type HouseMaps=Record<'wood'|'stone'|'earth'|'paving'|'reed',FacadeMaps>;
export const FACADE_MATERIAL_CREDIT={name:'Rough Wood',author:catalog.author,url:catalog.assetUrl,license:catalog.license};
export const HOUSE_CREDITS=dwellings.assets.map(asset=>({
  name:asset.name,author:Object.keys(asset.authors).join(' e '),url:asset.url,license:dwellings.license,
}));

type Entry={key:string;role:string;url:string;width:number;bytes:number;sha256:string};

/** Same-origin reviewed images, one decode at a time, owned by startup until success. */
export async function loadFacadeMaterials(mobile:boolean,parent?:AbortSignal):Promise<HouseMaps>{
  const controller=new AbortController(),signal=controller.signal,abort=()=>controller.abort(parent?.reason);
  parent?.addEventListener('abort',abort,{once:true});if(parent?.aborted)abort();
  const timer=setTimeout(()=>controller.abort(new DOMException('Facade materials timed out','TimeoutError')),24000);
  const profile=mobile?'mobile':'desktop';
  const entries:Entry[]=[
    ...Object.entries(catalog.profiles[profile]).map(([role,entry])=>({...entry,key:'wood',role,width:entry.size})),
    ...dwellings.profiles[profile],
  ];
  const result={} as HouseMaps;
  try{
    for(const entry of entries){
      signal.throwIfAborted();
      const response=await fetch(import.meta.env.BASE_URL+entry.url,{signal,credentials:'same-origin'});
      const bytes=await readAssetBody(response,entry.bytes,()=>{},signal);
      const digest=await abortable(crypto.subtle.digest('SHA-256',bytes),signal);
      const hash=Array.from(new Uint8Array(digest),x=>x.toString(16).padStart(2,'0')).join('');
      const size=encodedImageSize(new Uint8Array(bytes));
      if(hash!==entry.sha256||size?.width!==entry.width||size.height!==entry.width)throw Error('Facade material integrity mismatch '+entry.url);
      const decoded=await decodePbrMap(new Blob([bytes],{type:'image/webp'}),signal);
      if(signal.aborted){decoded.close();signal.throwIfAborted();}
      if(decoded.image.width!==entry.width||decoded.image.height!==entry.width){
        decoded.close();throw Error('Facade image dimensions differ');
      }
      const map=new THREE.Texture(decoded.image);map.name=entry.key+'-'+entry.role;map.flipY=decoded.flipY;
      map.colorSpace=entry.role==='map'?THREE.SRGBColorSpace:THREE.NoColorSpace;
      map.wrapS=map.wrapT=THREE.RepeatWrapping;map.anisotropy=mobile?2:8;map.needsUpdate=true;
      map.addEventListener('dispose',decoded.close);
      map.userData={sha256:entry.sha256,encodedBytes:entry.bytes,size:entry.width};
      const set=result[entry.key as keyof HouseMaps]??={} as FacadeMaps;
      set[entry.role as keyof FacadeMaps]=map;
    }
    return result;
  }catch(error){
    controller.abort(error);
    for(const set of Object.values(result))for(const map of Object.values(set))map.dispose();
    throw error;
  }finally{clearTimeout(timer);parent?.removeEventListener('abort',abort);}
}
