// Offline import. Expected inputs per asset are <id>.json from /files/<id>,
// <id>-info.json from /info/<id> and the original 1k JPGs named in that index.
import fs from 'node:fs/promises';
import path from 'node:path';
import {createHash} from 'node:crypto';
import sharp from 'sharp';

const source=process.argv[2],dir='textures/dwellings',out='public/'+dir;
if(!source)throw Error('Usage: node tools/prepare_dwelling_materials.mjs <source directory>');
await fs.mkdir(out,{recursive:true});
const read=name=>fs.readFile(path.join(source,name));
const digest=(raw,type='sha256')=>createHash(type).update(raw).digest('hex');
const manifest={license:'CC0-1.0',licenseUrl:'https://polyhaven.com/license',
  derivation:'1k JPG to WebP. Base color sRGB, OpenGL normals and roughness linear. Mobile 512, desktop 1024. Roughness at half resolution. Color grading in the scene.',
  assets:[],originals:[],profiles:{mobile:[],desktop:[]}};
for(const [key,id] of Object.entries({stone:'stone_wall',earth:'rough_plaster_broken',paving:'cobblestone_floor_02',reed:'thatch_roof_angled'})){
  const index=JSON.parse(await read(id+'.json')),info=JSON.parse(await read(id+'-info.json'));
  manifest.assets.push({key,id,name:info.name,authors:info.authors,url:'https://polyhaven.com/a/'+id});
  for(const [role,channel] of Object.entries({map:'Diffuse',normalMap:'nor_gl',roughnessMap:'Rough'})){
    const {url,md5,size}=index[channel]['1k'].jpg;
    const raw=await read(path.basename(url));
    if(raw.length!==size||digest(raw,'md5')!==md5)throw Error('Unexpected source JPG '+url);
    manifest.originals.push({id,channel,url,md5,sha256:digest(raw),bytes:raw.length});
    for(const [profile,res] of [['mobile',512],['desktop',1024]]){
      const width=role==='roughnessMap'?res/2:res;
      const buf=await sharp(raw).resize(width,width).webp({quality:role==='normalMap'?92:86,effort:6}).toBuffer();
      const sha256=digest(buf),name=[key,role,width,sha256.slice(0,12)].join('-')+'.webp';
      await fs.writeFile(path.join(out,name),buf);
      manifest.profiles[profile].push({key,role,url:dir+'/'+name,width,bytes:buf.length,sha256});
    }
  }
}
const json=data=>JSON.stringify(data,null,2)+'\n';
await fs.writeFile(path.join(out,'SOURCES.json'),json(manifest));
const {originals,derivation,...runtime}=manifest;
await fs.writeFile('src/data/dwelling-materials.json',json(runtime));
for(const [profile,entries] of Object.entries(runtime.profiles))console.log(profile,entries.reduce((n,e)=>n+e.bytes,0),'bytes');
