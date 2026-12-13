// Build independent full and street detail levels. The browser reads just
// the clothing material tier it needs. No Tripo asset enters this tool.
import fs from 'node:fs/promises';
import path from 'node:path';
import {createHash} from 'node:crypto';
import {gzipSync} from 'node:zlib';
import sharp from 'sharp';
import {NodeIO} from '@gltf-transform/core';
import {MeshoptSimplifier} from 'meshoptimizer';
import {readPiece,reduce} from './export.mjs';
import {restoreCharts} from './chart.mjs';
import {alignTunic} from './linen.mjs';

const [base,...names]=process.argv.slice(2);
const out='residents-hd',artifact='src/data/portraits.json';
await fs.mkdir('public/'+out,{recursive:true});
const hash=data=>createHash('sha256').update(data).digest('hex');
const io=new NodeIO();
async function file(name,type,data){
  const sha256=hash(data),url=out+'/'+name+'-'+sha256.slice(0,12)+'.'+type;
  await fs.writeFile('public/'+url,data);
  return {url,bytes:data.length,sha256};
}

function pack(part,type){
  const {pos,idx,uv,normal,joints,weights}=part,n=pos.length/3;
  const bytes=Buffer.alloc(8+n*22+idx.byteLength);
  bytes.writeUInt32LE(n,0);bytes.writeUInt32LE(idx.length,4);
  for(let i=0;i<n;i++){
    const off=8+i*22;
    for(let k=0;k<3;k++){
      bytes.writeInt16LE(Math.round(pos[i*3+k]*12000),off+k*2);
      bytes.writeInt8(Math.round(normal[i*3+k]*127),off+10+k);
    }
    for(let k=0;k<2;k++){
      const st=Math.max(0,Math.min(1,uv[i*2+k]));
      bytes.writeUInt16LE(Math.round((k===1?1-st:st)*65535),off+6+k*2);
    }
    let sum=0;
    for(let k=0;k<4;k++){
      bytes[off+13+k]=joints[i*4+k];
      const quantized=Math.round(weights[i*4+k]*255);
      sum+=quantized;bytes[off+17+k]=quantized;
    }
    bytes[off+17]+=255-sum;
    bytes[off+21]=type;
  }
  bytes.set(new Uint8Array(idx.buffer,idx.byteOffset,idx.byteLength),8+n*22);
  return {n,faces:idx.length/3,bytes};
}

async function levels(id,body,head,goals,lod){
  const repair=lod==='street'?restoreCharts(body):null;
  const list=goals.flatMap(([b,h])=>{
    let cloth=reduce(body,b);
    if(repair&&b<20000)cloth=repair(cloth);
    if(id==='cordoeiro')alignTunic(cloth);
    return [pack(cloth,0),pack(reduce(head,h),1)];
  });
  const raw=Buffer.concat(list.map(c=>c.bytes));
  const entry=await file(id+'-'+lod,'mesh',gzipSync(raw,{level:9}));
  return {...entry,decodedBytes:raw.length,surfaces:list.map(({n,faces})=>({vertices:n,faces}))};
}
async function image(id,tag,src,size,quality=91){
  const bytes=await sharp(src).resize(size,size,{kernel:'lanczos3'}).webp({quality,effort:4,smartSubsample:true}).toBuffer();
  return {...await file(id+'-'+tag+'-'+size,'webp',bytes),size};
}

await MeshoptSimplifier.ready;
const catalog=[];
for(const name of names){
  const directory=path.join(base,'makers',name);
  const id=name.split('-')[0];
  const rig=JSON.parse(await fs.readFile(path.join(directory,'rig.json')));
  const body=await readPiece(directory,'body',rig),head=await readPiece(directory,'head',rig);
  const full=await levels(id,body,head,[[Infinity,Infinity]],'portrait');
  // Use seam-aware reprojection even in the nearest street tier of
  // the double-shell tunic. Otherwise most faces stay locked in its hem.
  const streetBudget=id==='cordoeiro'?19500:26500;
  const street=await levels(id,body,head,[[streetBudget,5100],[7060,1230],[1640,359]],'street');
  const face=path.join(directory,'face.png'),cloth=path.join(directory,'body.png');
  const sourceFile=path.join(base,'generated',name+'.glb');
  const original=await io.read(sourceFile);
  const mat=original.getRoot().listMaterials()[0];
  const maps={
    face:await image(id,'face',face,1024,96),
    smallFace:await image(id,'face',face,512,93),
    light:await image(id,'body',cloth,1024,87),
    high:await image(id,'body',cloth,2048,91),
    ultra:await image(id,'body',cloth,4096,93),
    normal:await image(id,'normal',mat.getNormalTexture().getImage(),2048,92),
    orm:await image(id,'orm',mat.getMetallicRoughnessTexture().getImage(),1024,90),
  };
  catalog.push({id,rig,full,street,maps,sourceSha256:hash(await fs.readFile(sourceFile))});
  console.log(id,street.bytes,full.bytes,street.surfaces.map(s=>s.faces),Object.values(maps).map(t=>t.bytes));
}
if(!catalog.length)throw Error('Specify at least one finished scan');
await fs.writeFile(artifact,JSON.stringify(catalog,null,2)+'\n');
