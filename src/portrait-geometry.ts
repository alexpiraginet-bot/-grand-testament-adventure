import * as THREE from 'three/webgpu';
import {gunzipSync} from 'three/addons/libs/fflate.module.js';
import portraits from './data/portraits.json' with {type:'json'};
import {texture,verified} from './resident-models.ts';

export const PORTRAITS=portraits;
export type PortraitSpec=typeof portraits[number];
export type PortraitLOD=[THREE.BufferGeometry,THREE.BufferGeometry];
type Archive=PortraitSpec['street'];
type Tier='light'|'high'|'ultra';

export function decodePortrait(bytes:Uint8Array,spec:PortraitSpec,archive:Archive){
  if(bytes.length!==archive.bytes||archive.decodedBytes>4_000_000||archive.surfaces.length%2)
    throw Error('Invalid portrait archive');
  const raw=gunzipSync(bytes,{out:new Uint8Array(archive.decodedBytes)});
  const v=new DataView(raw.buffer,raw.byteOffset,raw.byteLength);
  const levels:PortraitLOD[]=[];
  let at=0;
  for(let part=0;part<archive.surfaces.length;part++){
    const {vertices:n,faces}=archive.surfaces[part];
    if(v.getUint32(at,true)!==n||v.getUint32(at+4,true)!==faces*3||!n||n>120_000||faces>150_000)
      throw Error('Invalid portrait topology');
    at+=8;
    const pos=new Float32Array(n*3),normal=new Float32Array(n*3),uv=new Uint16Array(n*2);
    const index=new Uint8Array(n*4),weight=new Uint8Array(n*4);
    for(let i=0;i<n;i++,at+=22){
      for(let k=0;k<3;k++){
        pos[i*3+k]=v.getInt16(at+k*2,true)/12000;
        normal[i*3+k]=v.getInt8(at+10+k)/127;
      }
      uv[i*2]=v.getUint16(at+6,true);uv[i*2+1]=v.getUint16(at+8,true);
      let sum=0;
      for(let k=0;k<4;k++){
        const joint=raw[at+13+k],w=raw[at+17+k];
        if(joint>=spec.rig.joints.length)throw Error('Unknown portrait joint');
        index[i*4+k]=joint;weight[i*4+k]=w;sum+=w;
      }
      if(sum!==255||raw[at+21]!==part%2)throw Error('Invalid skin');
    }
    const wide=n>=65535;
    const idx=wide?new Uint32Array(faces*3):new Uint16Array(faces*3);
    for(let j=0;j<idx.length;j++){
      idx[j]=wide?v.getUint32(at,true):v.getUint16(at,true);
      at+=wide?4:2;
      if(idx[j]>=n)throw Error('Portrait index out of bounds');
    }
    const g=new THREE.BufferGeometry();
    g.setAttribute('position',new THREE.BufferAttribute(pos,3));
    g.setAttribute('normal',new THREE.BufferAttribute(normal,3));
    g.setAttribute('uv',new THREE.BufferAttribute(uv,2,true));
    g.setAttribute('skinIndex',new THREE.BufferAttribute(index,4));
    g.setAttribute('skinWeight',new THREE.BufferAttribute(weight,4,true));
    g.setIndex(new THREE.BufferAttribute(idx,1));
    g.computeBoundingSphere();
    const level=part>>1;
    if(part%2===0)levels.push([g,g]);else levels[level][1]=g;
  }
  if(at!==archive.decodedBytes)throw Error('Unexpected portrait length');
  return levels;
}

export class Portrait {
  spec:PortraitSpec;
  levels:PortraitLOD[];
  surfaces:[THREE.MeshStandardMaterial,THREE.MeshStandardMaterial];
  private variants=new Map<number,THREE.BufferGeometry>();
  constructor(spec:PortraitSpec,levels:PortraitLOD[],body:THREE.Texture,face:THREE.Texture){
    this.spec=spec;
    this.levels=levels;
    this.surfaces=[
      new THREE.MeshStandardMaterial({map:body,vertexColors:true,roughness:.945,side:THREE.DoubleSide}),
      new THREE.MeshStandardMaterial({map:face,roughness:.78,side:THREE.DoubleSide}),
    ];
  }
  dressed(level:number,seed:number){
    const key=level*64+seed;
    let geo=this.variants.get(key);if(geo)return geo;
    const base=this.levels[level][0];
    const male=this.spec.rig.male;
    const shades=male?[0xf8f2de,0xaf7850,0x839087,0xa47d6e,0x778595,0xccc5b2,0x884930,0xc1a766]
      :[0xffb2a4,0xa5e5fd,0xf1c888,0xdbb790,0xccdfbf,0xf3d8b6,0xdbc3d0,0xa0ac89];
    const dye=new THREE.Color(shades[seed%8]).multiplyScalar(male?1.07:1.18);
    const pos=base.getAttribute('position');
    const rgb=new Float32Array(pos.count*3);
    const smooth=THREE.MathUtils.smoothstep;
    for(let i=0;i<pos.count;i++){
      const x=Math.abs(pos.getX(i))/this.spec.rig.height;
      const y=pos.getY(i)/this.spec.rig.height,z=pos.getZ(i)/this.spec.rig.height;
      const sleeves=1-smooth(x,.105,.145)*(1-smooth(y,male?.682:.598,male?.72:.636));
      const collar=(1-smooth(y,male?.795:.776,.832));
      const veil=male?1:smooth(z,-.073,-.046)+(1-smooth(z,-.073,-.046))*(1-smooth(y,.56,.726));
      const strength=smooth(y,male?.304:.11,male?.35:.16)*collar*sleeves*veil;
      rgb[i*3]=1+(dye.r-1)*strength;rgb[i*3+1]=1+(dye.g-1)*strength;rgb[i*3+2]=1+(dye.b-1)*strength;
    }
    geo=new THREE.BufferGeometry();
    for(const [k,v] of Object.entries(base.attributes))geo.setAttribute(k,v);
    geo.setIndex(base.index);geo.setAttribute('color',new THREE.BufferAttribute(rgb,3));
    geo.boundingSphere=base.boundingSphere;
    this.variants.set(key,geo);return geo;
  }
  dispose(){
    for(const lod of this.levels)for(const g of lod)g.dispose();
    for(const g of this.variants.values())g.dispose();
    for(const m of this.surfaces){
      m.map?.dispose();m.normalMap?.dispose();m.roughnessMap?.dispose();m.dispose();
    }
    this.variants.clear();
  }
}

export class PortraitLibrary {
  models=new Map<string,Portrait>();
  failures=0;
  tier:Tier='light';
  async load(tier:Tier,signal:AbortSignal){
    this.tier=tier;
    // Stage all the street silhouettes before prioritizing close-up meshes.
    // A failed detail transfer leaves a fully articulated street resident.
    for(const spec of portraits){
      if(signal.aborted)return;
      const child=AbortSignal.any([signal,AbortSignal.timeout(42000)]);
      const resources:THREE.Texture[]=[];
      try{
        const raw=await verified(spec.street,child);
        const body=await texture(spec.maps[tier],child);resources.push(body);
        const face=await texture(spec.maps[tier==='light'?'smallFace':'face'],child);resources.push(face);
        child.throwIfAborted();
        const [near,mid,far]=decodePortrait(raw,spec,spec.street);
        this.models.set(spec.id,new Portrait(spec,[near,near,mid,far],body,face));
      }catch(error){
        for(const t of resources)t.dispose();
        if(signal.aborted)return;
        this.failures++;console.warn('Retrato indisponível',spec.id,error);
      }
    }
    if(tier==='light'||signal.aborted)return;
    for(const model of this.models.values()){
      const {spec}=model;
      const child=AbortSignal.any([signal,AbortSignal.timeout(48000)]);
      const extra:THREE.Texture[]=[];
      try{
        const bytes=await verified(spec.full,child);child.throwIfAborted();
        model.levels[0]=decodePortrait(bytes,spec,spec.full)[0];
        const normal=await texture(spec.maps.normal,child);extra.push(normal);
        const orm=await texture(spec.maps.orm,child);extra.push(orm);
        child.throwIfAborted();
        normal.colorSpace=orm.colorSpace=THREE.NoColorSpace;
        const m=model.surfaces[0];m.normalMap=normal;m.normalScale.set(.34,-.34);
        m.roughnessMap=orm;m.aoMap=orm;m.aoMapIntensity=.42;m.needsUpdate=true;
      }catch(error){
        for(const t of extra)t.dispose();
        if(signal.aborted)return;
        this.failures++;console.warn('Detalhe de material indisponível',spec.id,error);
      }
    }
  }
  dispose(){
    for(const asset of this.models.values())asset.dispose();
    this.models.clear();
  }
}
