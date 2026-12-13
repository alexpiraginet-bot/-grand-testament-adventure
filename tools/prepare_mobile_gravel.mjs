// Offline CC0 derivatives of the shipped 2K Rocky Gravel maps. Run after
// prepare_ground.mjs if refreshing the originals. No runtime canvas, transcode
// or network access is required to generate the mobile files from this tree.
import {createHash} from 'node:crypto';
import {mkdir,readFile,writeFile} from 'node:fs/promises';
import sharp from 'sharp';

const root=new URL('../',import.meta.url);
const dest=new URL('public/textures/ground/mobile/',root);
const {asset,source,license,licenseUrl,authors,maps}=JSON.parse(
  await readFile(new URL('../LICENSE.json',dest),'utf8'));
const catalog={asset,source,license,licenseUrl,authors,derivedFrom:'../LICENSE.json',
  generator:'tools/prepare_mobile_gravel.mjs',maps:{}};
const hash=bytes=>createHash('sha256').update(bytes).digest('hex');
const linear=Array.from({length:256},(_,i)=>{
  const s=i/255;
  return s<=.04045?s/12.92:((s+.055)/1.055)**2.4;
});
const srgb=c=>Math.round(255*(c<=.0031308?12.92*c:1.055*c**(1/2.4)-.055));

// Use complete 2x2 / 4x4 footprints. Their boundaries coincide with the
// tile boundaries, so no duplicated edge samples enter the filtered result.
function reduce(role,pixels,n,side){
  const out=Buffer.alloc(side*side*3),scale=n/side,weight=1/(scale*scale);
  for(let y=0,k=0;y<side;y++)for(let x=0;x<side;x++,k+=3){
    let r=0,g=0,b=0;
    for(let j=0;j<scale;j++)for(let i=0;i<scale;i++){
      const p=3*((y*scale+j)*n+x*scale+i);
      if(role==='albedo'){
        r+=linear[pixels[p]];g+=linear[pixels[p+1]];b+=linear[pixels[p+2]];
      }else if(role==='normal'){
        r+=pixels[p]-127.5;g+=pixels[p+1]-127.5;b+=pixels[p+2]-127.5;
      }else{
        g+=pixels[p+1]; // Three samples the green channel of roughness maps.
      }
    }
    if(role==='normal'){
      // Average in tangent space, renormalize, then use lossless WebP to
      // avoid introducing a second 4:2:0 chroma subsampling pass.
      if(!r&&!g&&!b)b=1;
      const unit=127.5/Math.hypot(r,g,b);
      out[k]=Math.round(127.5+r*unit);
      out[k+1]=Math.round(127.5+g*unit);
      out[k+2]=Math.round(127.5+b*unit);
    }else if(role==='albedo'){
      out[k]=srgb(r*weight);out[k+1]=srgb(g*weight);out[k+2]=srgb(b*weight);
    }else out[k]=out[k+1]=out[k+2]=Math.round(g*weight);
  }
  return out;
}

await mkdir(dest,{recursive:true});
for(const [role,width] of Object.entries({albedo:1024,normal:1024,roughness:512})){
  const original=maps[role],input=await readFile(new URL(original.path,root));
  if(hash(input)!==original.sha256)throw Error('Unexpected Rocky Gravel source '+role);
  const {data,info}=await sharp(input).raw().toBuffer({resolveWithObject:true});
  if(info.channels!==3||info.width!==2048||info.height!==2048)throw Error('Invalid source dimensions '+role);
  const path='rocky-gravel-'+role+'.webp';
  const bytes=await sharp(reduce(role,data,info.width,width),{raw:{width,height:width,channels:3}})
    .webp(role==='albedo'?{quality:90,effort:5}:{lossless:true,effort:5}).toBuffer();
  await writeFile(new URL(path,dest),bytes);
  catalog.maps[role]={path,width,height:width,bytes:bytes.length,colorSpace:role==='albedo'?'srgb':'linear',
    sourceSha256:original.sha256,sha256:hash(bytes)};
  console.log(path,width,bytes.length);
}
await writeFile(new URL('manifest.json',dest),JSON.stringify(catalog,null,2)+'\n');
