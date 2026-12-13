// Original clothed residents built from CC0 source data. No shared identity
// with the named characters in the episode, and no placeholder humans.
import * as THREE from 'three/webgpu';
import {gunzipSync} from 'three/addons/libs/fflate.module.js';
import catalogue from './data/resident-assets.json' with {type:'json'};
import {readAssetBody,encodedImageSize,abortable} from './asset-loading.ts';
import {decodePbrMap} from './ground-materials.ts';

export type ResidentSpec=typeof catalogue[number];
type Asset={url:string;sha256:string;bytes:number};
export const RESIDENT_MODELS=catalogue;
export const JOINTS=13;
export const WARDROBE=[
  [0xebe1c1,0x69757a,0xb4874d],[0xab7952,0xf3ddaf,0x713920],
  [0x6e7c72,0xc5a675,0x533932],[0x9a4b38,0xe5c79c,0x582c29],
  [0xc4b593,0x454640,0xd6b064],[0xdccbb0,0x865643,0xe4a750],
  [0x7f959b,0xddc398,0x3d4448],[0xdfaa61,0x625043,0xf0cb9b],
  [0xd0b68b,0x40616b,0x7d532f],[0x635047,0xd9d0b5,0xbaa374],
  [0x6c555d,0xdab48b,0xe6c27a],[0xa09072,0x783826,0xd9c591],
] as const;
const hair=[0x36241c,0x49352c,0x30251d,0x584337];
export type ResidentLevel={base:THREE.BufferGeometry;dyes:Uint8Array;rgb:Float32Array;variants:Map<number,THREE.BufferGeometry>};
export type ResidentModel={spec:ResidentSpec;levels:ResidentLevel[];surface:THREE.MeshStandardMaterial};

export function decodeResident(bytes:Uint8Array,spec:ResidentSpec):ResidentLevel[]{
  if(bytes.length!==spec.model.bytes||spec.model.decodedBytes>1_000_000)throw Error('Unexpected resident payload');
  const raw=gunzipSync(bytes,{out:new Uint8Array(spec.model.decodedBytes)});
  if(raw.length!==spec.model.decodedBytes)throw Error('Resident length mismatch');
  const view=new DataView(raw.buffer,raw.byteOffset,raw.length);
  let at=0;
  const levels=spec.levels.map(({vertices,triangles})=>{
    if(view.getUint32(at,true)!==vertices||view.getUint32(at+4,true)!==triangles*3)throw Error('Resident header mismatch');
    at+=8;
    const pos=new Float32Array(vertices*3),uv=new Float32Array(vertices*2);
    const joints=new Uint8Array(vertices*4),weights=new Float32Array(vertices*4);
    const dyes=new Uint8Array(vertices),rgb=new Float32Array(vertices*3);
    const tmp=new THREE.Color();
    for(let i=0;i<vertices;i++,at+=18){
      for(let k=0;k<3;k++)pos[i*3+k]=view.getInt16(at+2*k,true)/12000;
      uv[2*i]=view.getUint16(at+6,true)/65535;uv[2*i+1]=view.getUint16(at+8,true)/65535;
      dyes[i]=raw[at+10];joints[4*i]=raw[at+11];joints[4*i+1]=raw[at+12];
      if(dyes[i]>5||joints[4*i]>=JOINTS||joints[4*i+1]>=JOINTS)throw Error('Unknown resident joint or dye');
      weights[i*4+1]=raw[at+13]/255;weights[i*4]=1-weights[i*4+1];
      tmp.setRGB(raw[at+14]/255,raw[at+15]/255,raw[at+16]/255,THREE.SRGBColorSpace);
      tmp.toArray(rgb,i*3);
    }
    const idx=new Uint16Array(triangles*3);
    for(let i=0;i<idx.length;i++,at+=2){
      idx[i]=view.getUint16(at,true);if(idx[i]>=vertices)throw Error('Invalid resident triangle');
    }
    const base=new THREE.BufferGeometry();
    base.setAttribute('position',new THREE.BufferAttribute(pos,3));
    base.setAttribute('skinIndex',new THREE.BufferAttribute(joints,4));
    base.setAttribute('skinWeight',new THREE.BufferAttribute(weights,4));
    base.setAttribute('uv',new THREE.BufferAttribute(uv,2));
    base.setIndex(new THREE.BufferAttribute(idx,1));
    base.computeVertexNormals();base.computeBoundingSphere();
    return {base,dyes,rgb,variants:new Map<number,THREE.BufferGeometry>()};
  });
  if(at!==raw.length)throw Error('Extra resident data');
  return levels;
}

export function dressed(model:ResidentModel,lod:number,palette:number){
  const {base,rgb,dyes,variants}=model.levels[lod],key=palette%WARDROBE.length;
  const shared=variants.get(key);
  if(shared)return shared;
  const colors=[0xffffff,...WARDROBE[key],model.spec.senior?(key%2?0x95877a:0x72665d):hair[key%4],
    0x6e4227].map(c=>new THREE.Color(c));
  for(const k of [1,2,3])colors[k].multiplyScalar(1.46);
  const geo=new THREE.BufferGeometry(),a=new Float32Array(rgb.length);
  const skin=[0xfff6ed,0xfff9f1,0xe8d0bf,0xe0bca4,0xf9e8d9,0xc19479][(model.spec.id+palette)%6];
  colors[0].setHex(skin).multiplyScalar(.98);
  for(let i=0;i<dyes.length;i++){
    const col=colors[dyes[i]],k=3*i;
    a[k]=col.r*rgb[k];a[k+1]=col.g*rgb[k+1];a[k+2]=col.b*rgb[k+2];
  }
  for(const [name,attr] of Object.entries(base.attributes))geo.setAttribute(name,attr);
  geo.setAttribute('color',new THREE.BufferAttribute(a,3));
  geo.setIndex(base.index);
  geo.boundingSphere=base.boundingSphere;variants.set(key,geo);
  return geo;
}

export async function verified(entry:Asset,signal:AbortSignal){
  signal.throwIfAborted();
  const response=await fetch(import.meta.env.BASE_URL+entry.url,{signal,credentials:'same-origin'});
  const buffer=await readAssetBody(response,entry.bytes,()=>{},signal);
  const digest=await abortable(crypto.subtle.digest('SHA-256',buffer),signal);
  const hash=Array.from(new Uint8Array(digest),b=>b.toString(16).padStart(2,'0')).join('');
  if(hash!==entry.sha256)throw Error('Resident integrity mismatch');
  return new Uint8Array(buffer);
}

export async function texture(entry:Asset&{size:number},signal:AbortSignal){
  const bytes=await verified(entry,signal);
  const dim=encodedImageSize(bytes);
  if(dim?.width!==entry.size||dim.height!==entry.size)throw Error('Resident texture dimensions');
  const pixels=await decodePbrMap(new Blob([bytes.buffer as ArrayBuffer],{type:'image/webp'}),signal);
  if(signal.aborted){pixels.close();signal.throwIfAborted();}
  const map=new THREE.Texture(pixels.image);
  map.name=entry.url;map.colorSpace=THREE.SRGBColorSpace;map.flipY=pixels.flipY;map.anisotropy=4;
  map.needsUpdate=true;map.addEventListener('dispose',pixels.close);
  return map;
}

export class ResidentLibrary {
  models=new Map<number,ResidentModel>();
  textures=new Map<string,THREE.Texture>();
  failures=0;
  async load(mobile:boolean,signal:AbortSignal){
    let next=0;
    const loadOne=async()=>{
      while(next<catalogue.length&&!signal.aborted){
        const spec=catalogue[next++],entry=spec.textures[mobile?'mobile':'desktop'];
        const limited=AbortSignal.any([signal,AbortSignal.timeout(30000)]);
        try{
          const bytes=await verified(spec.model,limited);
          let map=this.textures.get(entry.url);
          if(!map){
            const fresh=await texture(entry,limited);
            if(limited.aborted){fresh.dispose();limited.throwIfAborted();}
            const existing=this.textures.get(entry.url);
            if(existing)fresh.dispose();
            map=existing??fresh;this.textures.set(entry.url,map);
          }
          const levels=decodeResident(bytes,spec);
          const surface=new THREE.MeshStandardMaterial({map,vertexColors:true,roughness:.96,side:THREE.DoubleSide});
          surface.name='Morador '+spec.id;
          this.models.set(spec.id,{spec,levels,surface});
        }catch(error){
          if(signal.aborted)return;
          this.failures++;console.warn('Morador indisponível',spec.id,error);
        }
      }
    };
    await Promise.all(Array.from({length:mobile?1:2},loadOne));
  }
  dispose(){
    for(const model of this.models.values()){
      model.surface.dispose();
      for(const l of model.levels){l.base.dispose();for(const geo of l.variants.values())geo.dispose();}
    }
    for(const t of this.textures.values())t.dispose();
    this.models.clear();this.textures.clear();
  }
}
