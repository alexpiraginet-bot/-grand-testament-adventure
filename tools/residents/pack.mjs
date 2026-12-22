// Merge the adult faces, brown eyes and linen into compact atlases. No
// proprietary, source or full body textures are distributed with the game.
import fs from 'node:fs/promises';
import path from 'node:path';
import {createHash} from 'node:crypto';
import {gzipSync} from 'node:zlib';
import {MeshoptSimplifier as simplifier} from 'meshoptimizer';
import sharp from 'sharp';

const [dir,makehuman,cloth]=process.argv.slice(2);
if(!cloth)throw Error('Usage: node tools/residents/pack.mjs <prepared> <makehuman git> <1k rough linen JPG>');
const out='residents-r16',file=name=>fs.readFile(path.join(dir,name));
const sha=raw=>createHash('sha256').update(raw).digest('hex');
await fs.mkdir('public/'+out,{recursive:true});
const asset=async(name,ext,bytes)=>{
  const sha256=sha(bytes),url=out+'/'+name+'-'+sha256.slice(0,12)+'.'+ext;
  await fs.writeFile('public/'+url,bytes);
  return {url,sha256,bytes:bytes.length};
};
const clothBytes=await fs.readFile(cloth);
if(sha(clothBytes)!=='04897d7611d7390ddf5b2c6f7273f448dfc48341fdbd1f4f207fa30b331d7f57')throw Error('Linen source changed');
const linen=await sharp(clothBytes).resize(494,494).greyscale().normalise({lower:1,upper:98}).linear(.41,143).png().toBuffer();
const eye=await sharp(path.join(makehuman,'makehuman/data/eyes/materials/brown_eye.png')).resize(250,250).png().toBuffer();
const entries=JSON.parse(await file('entries.json'));
const sources={
  schema:1,license:'CC0-1.0',assetLicense:'https://static.makehumancommunity.org/about/license.html',
  base:'https://github.com/makehumancommunity/makehuman/tree/a8bc2d54ff0ac92e78ff71431b1023eda42bf482/makehuman/data',
  system:'https://files.makehumancommunity.org/asset_packs/makehuman_system_assets/makehuman_system_assets_cc0.zip',
  systemSha256:'b542127a8e25547c7c29c19f2d1d2adb9a664c80396ecd694095dbc8028a0107',
  makeup:'hm08, adult shape targets, low-poly eyes, brown eye, exposed skin. Data Collection AB, Joel Palmius and Jonas Hauquier.',
  linen:{url:'https://polyhaven.com/a/rough_linen',sha256:sha(clothBytes),authors:['colormass','Rico Cilliers'],license:'https://polyhaven.com/license'},
  derivation:'Adult face blend, local clothing, new skin weights and skeletal rest, LOD reduction with meshoptimizer. Face island and eye UVs remapped, linen contrast adjusted. See tools/residents.',
  skins:[...new Map(entries.map(e=>[e.source,e.sha256])).entries()].map(([source,sha256])=>({source,sha256})),
};
const atlasBySource=new Map();
async function atlas(e){
  if(atlasBySource.has(e.source))return atlasBySource.get(e.source);
  const input=await file(e.id+'.source');
  if(sha(input)!==e.sha256)throw Error('Skin mismatch');
  const {width:w,height:h}=await sharp(input).metadata();
  const left=Math.round(w*.635),top=Math.round(h*.17);
  const face=await sharp(input).extract({left,top,width:w-left,height:h-top}).resize(512,1024,{fit:'fill'}).png().toBuffer();
  const raw=await sharp({create:{width:1024,height:1024,channels:3,background:'#ffffff'}})
    .composite([{input:face,top:0,left:512},{input:linen,left:5,top:7},{input:eye,left:238,top:621}]).png().toBuffer();
  const data={};
  for(const size of [512,1024]){
    const bytes=await sharp(raw).resize(size).webp({quality:89,effort:6}).toBuffer();
    data[size===512?'mobile':'desktop']={...await asset('fabric-'+e.id+'-'+size,'webp',bytes),size};
  }
  atlasBySource.set(e.source,data);
  return data;
}

await simplifier.ready;
function simplify(v,idx,target){
  const count=v.length/12,p=new Float32Array(count*3),attributes=new Float32Array(count*6);
  for(let i=0;i<count;i++){
    p.set(v.subarray(i*12,i*12+3),i*3);
    attributes.set(v.subarray(i*12+3,i*12+9),i*6);
  }
  let [index]=simplifier.simplifyWithAttributes(idx,p,3,attributes,6,
    [.022,.022,.014,.019,.019,.022],null,target*3,.12,['Permissive','Prune','RegularizeLight']);
  const [remap,n]=simplifier.compactMesh(index);
  const compact=Buffer.alloc(n*18+index.length*2+8);
  compact.writeUInt32LE(n,0);compact.writeUInt32LE(index.length,4);
  // metres * 12000 (positions), UV16, dye / joint bytes and weight,
  // sRGB tint. One reserved byte keeps the index buffer aligned.
  for(let i=0;i<count;i++){
    const j=remap[i];if(j===undefined||j>=n)continue;
    const offset=8+j*18,k=i*12;
    for(let m=0;m<3;m++)compact.writeInt16LE(Math.round(v[k+m]*12000),offset+m*2);
    for(let m=0;m<2;m++)compact.writeUInt16LE(Math.round(v[k+3+m]*65535),offset+6+m*2);
    compact[offset+10]=v[k+5];compact[offset+11]=v[k+6];compact[offset+12]=v[k+7];
    compact[offset+13]=Math.round(v[k+8]*255);
    for(let m=0;m<3;m++)compact[offset+14+m]=Math.min(255,Math.max(0,Math.round(v[k+9+m]*255)));
  }
  for(let i=0;i<index.length;i++)compact.writeUInt16LE(index[i],8+n*18+i*2);
  return {data:compact,triangles:index.length/3,vertices:n};
}

const catalog=[];
for(const source of entries){
  const {id,female,senior,cut}=source;
  const v=new Float32Array((await file(id+'.verts')).buffer.slice(0));
  const idx=new Uint32Array((await file(id+'.tris')).buffer.slice(0));
  const levels=[13200,3450,1040].map(goal=>simplify(v,idx,goal));
  const packed=Buffer.concat(levels.map(x=>x.data));
  const model=await asset('resident-'+id,'mesh',gzipSync(packed,{level:9}));
  const textures=await atlas(source);
  catalog.push({id,female,senior,cut,model:{...model,decodedBytes:packed.length},textures,
    levels:levels.map(({vertices,triangles})=>({vertices,triangles}))});
  console.log(id,model.bytes,levels.map(x=>x.triangles));
}
await fs.writeFile('src/data/resident-assets.json',JSON.stringify(catalog,null,2)+'\n');
await fs.writeFile('public/'+out+'/SOURCES.json',JSON.stringify({...sources,catalog},null,2)+'\n');
