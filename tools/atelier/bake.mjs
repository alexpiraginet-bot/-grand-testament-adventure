// Offline UV baking: transfer the original material at the seam of the
// replacement skin, with separately registered face details on its interior.
import sharp from 'sharp';
import path from 'node:path';
import fs from 'node:fs/promises';
import * as T from 'three';
import {surface,finishBody} from './finish.mjs';
import {NodeIO} from '@gltf-transform/core';

export const array=(b,Type)=>new Type(b.buffer.slice(b.byteOffset,b.byteOffset+b.length));
const clamp=(x,low=0,high=1)=>Math.max(low,Math.min(high,x));
const raw=(width,height=width)=>({raw:{width,height,channels:3}});
async function source(input){
  const {data,info:{width,height}}=await sharp(input).removeAlpha().raw().toBuffer({resolveWithObject:true});
  return (u,v,p)=>{
    const x=clamp(u*width-.5,0,width-1.001),y=clamp(v*height-.5,0,height-1.001);
    const a=x|0,b=y|0,fx=x-a,fy=y-b;
    const k=3*(a+b*width),l=k+width*3;
    for(let c=0;c<3;c++)p[c]=(1-fy)*((1-fx)*data[k+c]+fx*data[k+c+3])+fy*((1-fx)*data[l+c]+fx*data[l+c+3]);
  };
}
function raster(size,values,stride,visit){
  for(let i=0;i<values.length;i+=stride*3){
    const j=i+stride,k=j+stride;
    const x=values[i]*size,y=values[i+1]*size;
    const u=values[j]*size,v=values[j+1]*size;
    const s=values[k]*size,t=values[k+1]*size;
    const d=(u-x)*(t-y)-(v-y)*(s-x);
    if(Math.abs(d)<1e-9)continue;
    const loX=Math.max(0,Math.floor(Math.min(x,u,s))),hiX=Math.min(size-1,Math.ceil(Math.max(x,u,s)));
    const loY=Math.max(0,Math.floor(Math.min(y,v,t))),hiY=Math.min(size-1,Math.ceil(Math.max(y,v,t)));
    for(let q=loY;q<=hiY;q++)for(let r=loX;r<=hiX;r++){
      const a=((r+.5-x)*(t-y)-(q+.5-y)*(s-x))/d;
      const b=((q+.5-y)*(u-x)-(r+.5-x)*(v-y))/d;
      const c=1-a-b;
      if(c<-.0001||a<-.0001||b<-.0001)continue;
      visit(r+q*size,values[i+2]*c+values[j+2]*a+values[k+2]*b,
        values[i+3]*c+values[j+3]*a+values[k+3]*b,values[i+4]*c+values[j+4]*a+values[k+4]*b);
    }
  }
}

export async function bakeAlbedo(root,name,dir,head,material,paint){
  const {reference,eyes}=JSON.parse(await fs.readFile(path.join(dir,'spec.json')));
  const project=await source(path.join(root,'sources/orig',reference+'.png'));
  const sample=await source(material.getBaseColorTexture().getImage());
  const scanner=array(await fs.readFile(path.join(dir,'boundary.bin')),Float32Array);
  const size=1024,count=size*size;
  const data=Buffer.alloc(count*3),tone=Buffer.alloc(count*3);
  const depth=new Float32Array(count);depth.fill(-1);
  const rgb=[0,0,0];
  raster(size,scanner,5,(i,z,s,t)=>{
    if(z>depth[i]){
      depth[i]=z;sample(s,t,rgb);tone.set(rgb,i*3);
    }
  });
  // Pad over the UV boundary so bilinear filtering does not expose a seam.
  for(let j=0;j<18;j++)for(let i=0;i<count;i++){
    if(depth[i]===-1)for(const d of [-1,1,-size,size]){
      if(depth[i+d]>=0||depth[i+d]===-2-j+1&&j){
        const k=(i+d)*3,l=i*3;depth[i]=-2-j;
        for(let c=0;c<3;c++)tone[l+c]=tone[k+c];
        break;
      }
    }
  }
  const alpha=new Float32Array(count),corners=new Float32Array(head.idx.length*3);
  head.idx.forEach((idx,i)=>{
    corners[3*i]=head.uv[2*idx];corners[3*i+1]=head.uv[2*idx+1];corners[3*i+2]=head.mask[idx];
  });
  raster(size,corners,3,(i,a)=>{alpha[i]=a;});
  const pts=new Float32Array(head.idx.length*5),xyz=new Float32Array(count*3);
  head.idx.forEach((j,i)=>{
    pts[5*i]=head.uv[2*j];pts[5*i+1]=head.uv[2*j+1];
    for(let k=0;k<3;k++)pts[5*i+k+2]=head.pos[3*j+k];
  });
  raster(size,pts,5,(i,x,y,z)=>{xyz[i*3]=x;xyz[i*3+1]=y;xyz[i*3+2]=z;});
  const warm=reference.includes('pescador')?[.90,.88,.86]:[.91,.90,.88];
  for(let i=0;i<count;i++){
    const k=3*i,u=(i%size+.5)/size,v=((i/size|0)+.5)/size;
    project(u,v,rgb);
    const w=depth[i]===-1?1:alpha[i];
    for(let c=0;c<3;c++)rgb[c]=rgb[c]*warm[c]*w+tone[k+c]*(1-w);
    if(xyz[k+1]>.8&&alpha[i]<.998)paint(xyz[k],xyz[k+1],xyz[k+2],rgb);
    for(let c=0;c<3;c++)data[k+c]=clamp(Math.round(rgb[c]),0,255);
  }
  // Border extension in the final atlas is necessary on the smaller UV
  // islands near receding jaws. Otherwise mip filtering pulls in background.
  if(/cordoeiro|tecela|escriba|viajante|hortela|anciao/.test(reference)){
    const coverage=new Uint8Array(count);
    for(let i=0;i<count;i++)if(xyz[i*3+1]>.8)coverage[i]=1;
    for(let gap=1;gap<=16;gap++)for(let i=size;i<count-size;i++){
      if(coverage[i])continue;
      for(const d of [1,-1,size,-size])if(coverage[i+d]===gap){
        coverage[i]=gap+1;
        for(let k=0;k<3;k++)data[i*3+k]=data[(i+d)*3+k];
        break;
      }
    }
  }
  const png=await sharp(data,raw(size)).png().toBuffer();
  await fs.writeFile(path.join(dir,'face.png'),png);
  return png;
}

export async function piece(dir,name){
  const v=array(await fs.readFile(path.join(dir,name+'.v')),Float32Array);
  const idx=array(await fs.readFile(path.join(dir,name+'.f')),Uint32Array);
  const pos=new Float32Array(v.length/2),uv=new Float32Array(v.length/3),mask=new Float32Array(v.length/6);
  for(let i=0;i<v.length/6;i++){
    pos.set(v.subarray(i*6,i*6+3),3*i);uv.set(v.subarray(i*6+3,i*6+5),2*i);
    mask[i]=v[i*6+5];
  }
  const normal=array(await fs.readFile(path.join(dir,name+'.n')),Float32Array);
  return {pos,uv,idx,mask,normal};
}

export async function prepare(root,name){
  const io=new NodeIO();
  const doc=await io.read(path.join(root,'generated',name+'.glb'));
  const dir=path.join(root,'makers',name);
  const body=await piece(dir,'body'),head=await piece(dir,'head');
  const prim=doc.getRoot().listMeshes()[0].listPrimitives()[0];
  const paint=await surface(root,name);
  const png=await bakeAlbedo(root,name,dir,head,prim.getMaterial(),paint);
  await finishBody(body,prim.getMaterial(),paint,raster,dir);
  prim.setAttribute('TANGENT',null);
  prim.getMaterial().setNormalScale(.30).setOcclusionStrength(.52).setMetallicFactor(0);
  const mat=doc.createMaterial('Pele').setDoubleSided(true).setBaseColorTexture(doc.createTexture('Detalhe').setMimeType('image/png').setImage(png)).setRoughnessFactor(.83).setMetallicFactor(0);
  const attr=(value,type)=>doc.createAccessor().setType(type).setArray(value).setBuffer(doc.getRoot().listBuffers()[0]);
  for(const item of [body,head]){
    const {pos,uv,idx}=item;
    const geo=new T.BufferGeometry().setAttribute('position',new T.BufferAttribute(pos,3)).setIndex(new T.BufferAttribute(idx,1));
    geo.computeVertexNormals();
    const obj=item===body?prim:doc.createPrimitive().setMaterial(mat);
    if(item===head)doc.getRoot().listMeshes()[0].addPrimitive(obj);
    obj.setAttribute('POSITION',attr(pos,'VEC3')).setAttribute('TEXCOORD_0',attr(uv,'VEC2'))
      .setAttribute('NORMAL',attr(item.normal,'VEC3')).setIndices(attr(idx,'SCALAR'));
  }
  await io.write(path.join(root,'generated',name+'-face.glb'),doc);
}
if(process.argv[1]&&process.argv[1].endsWith('bake.mjs')){
  for(const name of process.argv.slice(3))await prepare(process.argv[2],name);
}
