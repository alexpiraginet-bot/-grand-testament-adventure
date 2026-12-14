/**
 * Private, local-only R16 Tripo derivation. No remote I/O. Invoke at repo root:
 * node tools/npc/prepare_fishermen.mjs assets-src/cast-sources
 * Builds the private assets-src/installed/models/elenco-r16 directory and a public hash ledger.
 * Common-ancestor normalization follows the local André R17 preparation.
 */
import {readFileSync,writeFileSync,mkdirSync,existsSync,lstatSync} from 'node:fs';
import {createHash} from 'node:crypto';
import path from 'node:path';
import {pathToFileURL} from 'node:url';
import assert from 'node:assert/strict';
import sharp from 'sharp';
import validator from 'gltf-validator';
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js';
import {AnimationMixer,Box3,Vector3} from 'three';

const inputSpec={
  andre:{height:1.76,triangles:11476,sha:'962e167a0be9b4939d37734bfdcaafebdaa82e4d02f6e5be1294cd633e8fa50d'},
  tiago:{height:1.81,triangles:11446,sha:'63f1174938c2c8da5219caaf4338e6f9667e4d4fb146e41c30e36e1577ee7e3c'},
  joao:{height:1.71,triangles:11856,sha:'a58efd80e647a2ef4c403a331e3d76d3e61514d1574bbf42d3cc25014dfa8ae8'},
};
const folder='models/elenco-r16';
const hash=bytes=>createHash('sha256').update(bytes).digest('hex');

export function unpack(bytes){
  assert.equal(bytes.toString('ascii',0,4),'glTF');
  assert.equal(bytes.readUInt32LE(4),2);
  assert.equal(bytes.readUInt32LE(8),bytes.length);
  assert.equal(bytes.readUInt32LE(16),0x4e4f534a);
  const end=20+bytes.readUInt32LE(12);
  assert.equal(bytes.readUInt32LE(end+4),0x4e4942);
  assert.equal(end+8+bytes.readUInt32LE(end),bytes.length);
  const json=JSON.parse(bytes.toString('utf8',20,end));
  const bin=bytes.subarray(end+8);
  assert.equal(json.buffers.length,1);
  assert.equal(json.buffers[0].uri,undefined);
  assert.ok(bin.length-json.buffers[0].byteLength>=0&&bin.length-json.buffers[0].byteLength<4);
  for(const v of json.bufferViews){
    assert.equal(v.buffer,0);
    assert.ok((v.byteOffset??0)>=0&&(v.byteOffset??0)+v.byteLength<=json.buffers[0].byteLength);
  }
  for(const img of json.images??[])assert.ok(!img.uri);
  return {json,bin};
}

export function pack(json,bin){
  const text=Buffer.from(JSON.stringify(json));
  const pad=(n,code=0)=>Buffer.alloc((4-n%4)%4,code);
  const space=pad(text.length,32),zero=pad(bin.length);
  const header=Buffer.alloc(20),chunk=Buffer.alloc(8);
  header.write('glTF');header.writeUInt32LE(2,4);
  header.writeUInt32LE(28+text.length+space.length+bin.length+zero.length,8);
  header.writeUInt32LE(text.length+space.length,12);header.writeUInt32LE(0x4e4f534a,16);
  chunk.writeUInt32LE(bin.length+zero.length);chunk.writeUInt32LE(0x4e4942,4);
  return Buffer.concat([header,text,space,chunk,bin,zero]);
}
function view({json,bin},index){
  const v=json.bufferViews[index],offset=v.byteOffset??0;
  return bin.subarray(offset,offset+v.byteLength);
}
export async function readPose(data){
  const j=structuredClone(data.json);
  for(const key of ['textures','materials','images','extensionsRequired','extensionsUsed'])delete j[key];
  for(const m of j.meshes)for(const p of m.primitives)delete p.material;
  const b=pack(j,data.bin);
  const object=await new GLTFLoader().parseAsync(b.buffer.slice(b.byteOffset,b.byteOffset+b.length),'');
  const mixer=new AnimationMixer(object.scene);
  const clips=Object.fromEntries(object.animations.map(clip=>[clip.name,clip]));
  const sample=(name,at)=>{
    mixer.stopAllAction();
    mixer.clipAction(clips[name]).reset().play();mixer.setTime(at);
    object.scene.updateMatrixWorld(true);
    return new Box3().setFromObject(object.scene,true);
  };
  return {object,clips,sample,dispose(){
    mixer.stopAllAction();mixer.uncacheRoot(object.scene);
    object.scene.traverse(o=>{o.geometry?.dispose();o.skeleton?.dispose();o.material?.dispose();});
  }};
}
async function normalize(id,data,height){
  const scene=await readPose(data);
  const idle=scene.sample('idle',0);
  const point=name=>scene.object.scene.getObjectByName('mixamorig'+name).getWorldPosition(new Vector3());
  for(const side of ['Left','Right']){
    assert.ok(point(side+'ToeBase').z>point(side+'Foot').z,'Expected +Z forward');
  }
  const scale=height/(idle.max.y-idle.min.y);
  const root=structuredClone(data.json);
  assert.equal(root.scenes.length,1);
  const nodes=root.scenes[0].nodes;
  const index=root.nodes.length;
  const name=id==='andre'?'AndreR17MetricRoot':id+'MetricRoot';
  root.nodes.push({name,children:nodes,translation:[0,-idle.min.y*scale,0],rotation:[0,1,0,0],scale:[scale,scale,scale]});
  root.scenes[0].nodes=[index];
  scene.dispose();
  return root;
}
async function mobile({json,bin}){
  const doc=structuredClone(json);
  const color=doc.textures[doc.materials[0].pbrMetallicRoughness.baseColorTexture.index].source;
  const images=new Map();
  for(const [i,image] of doc.images.entries()){
    const encoded=await sharp(view({json,bin},image.bufferView)).resize(512,512).webp({quality:92,lossless:i!==color,effort:5}).toBuffer();
    images.set(image.bufferView,encoded);image.mimeType='image/webp';
  }
  for(const t of doc.textures){
    t.extensions={...t.extensions,EXT_texture_webp:{source:t.source}};delete t.source;
  }
  for(const key of ['extensionsUsed','extensionsRequired'])doc[key]=[...new Set([...(doc[key]??[]),'EXT_texture_webp'])];
  const parts=[];let length=0;
  for(const [i,v] of doc.bufferViews.entries()){
    const pad=Buffer.alloc((4-length%4)%4);parts.push(pad);length+=pad.length;
    const bytes=images.get(i)??view({json,bin},i);
    v.byteOffset=length;v.byteLength=bytes.length;parts.push(bytes);length+=bytes.length;
  }
  doc.buffers[0].byteLength=length;
  return {json:doc,bin:Buffer.concat(parts)};
}

async function check(source,data,bytes,spec,size){
  const report=await validator.validateBytes(new Uint8Array(bytes),{maxIssues:50});
  assert.equal(report.issues.numErrors,0,JSON.stringify(report.issues.messages.slice(0,6)));
  assert.equal(data.json.skins.length,1);
  assert.equal(data.json.skins[0].joints.length,65);
  assert.equal(data.json.images.length,3);
  assert.equal(data.json.accessors[data.json.meshes[0].primitives[0].indices].count,spec.triangles*3);
  assert.deepEqual(data.json.nodes.slice(0,-1),source.json.nodes);
  for(const key of ['skins','animations','meshes','materials','accessors'])assert.deepEqual(data.json[key],source.json[key]);
  const imageIndices=new Set(data.json.images.map(i=>i.bufferView));
  for(const i of data.json.bufferViews.keys()){
    const bytes=view(data,i);
    if(imageIndices.has(i)){
      const info=await sharp(bytes).metadata();assert.equal(info.width,size);assert.equal(info.height,size);
    }
    if(!imageIndices.has(i)||size===2048)assert.ok(bytes.equals(view(source,i)));
  }
  const pose=await readPose(data);
  const idle=pose.sample('idle',0);
  assert.ok(Math.abs(idle.min.y)<1e-5&&Math.abs(idle.max.y-spec.height)<1e-5);
  assert.ok(Math.abs(pose.clips.walk.duration-7/3)<1e-5&&Math.abs(pose.clips.idle.duration-46/3)<1e-5);
  for(const name of ['walk','idle']){
    for(let t=0;t<12;t++){
      const bounds=pose.sample(name,t/12*pose.clips[name].duration);
      assert.ok([...bounds.min,...bounds.max].every(Number.isFinite));
      assert.ok(Math.abs(bounds.min.y)<.19);
    }
  }
  pose.dispose();
  return {warnings:report.issues.numWarnings,keptBufferViews:data.json.bufferViews.length-imageIndices.size};
}

export async function prepare(dir){
  const ledger={schemaVersion:1,localOnly:true,license:'Private Tripo assets of Alex, separate from the MIT source license.',
    units:'meters',nativeForward:'-Z',groundY:0,actors:{}};
  const staged=[];
  for(const [id,spec] of Object.entries(inputSpec)){
    const filename=id+'-r16-idle-walk-source.glb';
    const input=path.join(dir,filename);
    assert.ok(lstatSync(input).isFile());
    const bytes=readFileSync(input);
    assert.equal(hash(bytes),spec.sha);
    const original=unpack(bytes);
    const json=await normalize(id,original,spec.height);
    const full={json,bin:original.bin};
    const profiles={};
    for(const [tier,size] of [['desktop',2048],['mobile',512]]){
      const data=tier==='desktop'?full:await mobile(full);
      const packed=pack(data.json,data.bin),sha256=hash(packed);
      const scan=await check(original,unpack(packed),packed,spec,size);
      assert.ok(packed.length<(tier==='desktop'?2_800_000:1_600_000));
      const url=folder+'/'+id+'-'+size+'-'+sha256.slice(0,12)+'.glb';
      profiles[tier]={url,sha256,expectedBytes:packed.length,textureMaxSize:size,...scan};
      staged.push([url,packed]);console.log(id,tier,packed.length,scan);
    }
    ledger.actors[id]={sourceSha256:spec.sha,height:spec.height,triangles:spec.triangles,joints:65,profiles};
    assert.equal(hash(readFileSync(input)),spec.sha);
  }
  const dest=path.join('assets-src','installed',folder);
  mkdirSync(dest,{recursive:true});
  for(const [url,bytes] of staged){
    const file=path.join('assets-src','installed',url);
    if(existsSync(file))assert.ok(readFileSync(file).equals(bytes));
    else writeFileSync(file,bytes,{flag:'wx'});
  }
  writeFileSync('src/data/fishermen-r16.json',JSON.stringify(ledger,null,2)+'\n');
}
if(process.argv[1]&&import.meta.url===pathToFileURL(process.argv[1]).href){
  assert.ok(process.argv[2],'Supply the private source folder.');
  sharp.concurrency(1);
  await prepare(process.argv[2]);
}
