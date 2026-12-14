import * as THREE from 'three/webgpu';
import {abortable,encodedImageSize,readAssetBody} from './asset-loading.ts';
import {prepareCaustics} from './dive-caustics.ts';
import type {AoMode,FxLevel} from './postfx.ts';
import type {ShadowMode} from './look.ts';

// The regional ground with road data, three cascades and indirect AO
// already fills all 16 guaranteed samplers on WebGL 2 / WebGPU.
export function needsAnalyticBed(regional:boolean,shadow:ShadowMode,fx:FxLevel,ao:AoMode){
  return regional && shadow==='csm' && fx!=='off' && ao==='indireta';
}

export const lightMap={
  src:'textures/water/galilee-caustics.webp',
  bytes:331030,sha256:'5d6da195b7f42b48ca8d9333a689100c609e5af2e23ee98d588171740a2ff449',
  width:1280,height:960,
} as const;

/** Optional light map. Loss of the asset leaves an analytic model on
 * the floor, so a slow network can never prevent the player from diving.
 * Decode top row first, unlike a standard material in the GLB. */
export async function loadDiveLighting(parent:AbortSignal,limit=6500):Promise<THREE.Texture|null>{
  const controller=new AbortController(),signal=controller.signal;
  const stop=()=>controller.abort();
  parent.throwIfAborted();
  parent.addEventListener('abort',stop,{once:true});
  const timer=setTimeout(stop,limit);
  try{
    const response=await fetch((import.meta.env?.BASE_URL??'./')+lightMap.src,{signal,credentials:'same-origin'});
    const bytes=await readAssetBody(response,lightMap.bytes,()=>{},signal);
    const size=encodedImageSize(new Uint8Array(bytes));
    if(size?.width!==lightMap.width||size.height!==lightMap.height)return null;
    const digest=await crypto.subtle.digest('SHA-256',bytes);
    if(Array.from(new Uint8Array(digest),n=>n.toString(16).padStart(2,'0')).join('')!==lightMap.sha256)return null;
    signal.throwIfAborted();
    const image=new Image(),url=URL.createObjectURL(new Blob([bytes],{type:'image/webp'}));
    try{
      await abortable(new Promise<void>((yes,no)=>{
        image.onload=()=>yes();image.onerror=()=>no(Error('Lake light map decode failed'));image.src=url;
      }),signal);
      signal.throwIfAborted();
      if(image.naturalWidth!==size.width||image.naturalHeight!==size.height)return null;
      const tex=prepareCaustics(new THREE.Texture(image));
      tex.name='Fundo de pedra · luz refratada';
      return tex;
    }finally{image.onload=image.onerror=null;URL.revokeObjectURL(url);if(signal.aborted)image.src='';}
  }catch{
    parent.throwIfAborted();
    return null;
  }finally{
    clearTimeout(timer);
    parent.removeEventListener('abort',stop);
  }
}
