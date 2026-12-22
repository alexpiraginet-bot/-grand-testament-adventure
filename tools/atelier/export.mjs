// Export the editable rig with portable glTF materials, skeleton and clips.
// No glTF container or third-party archive is shipped in the public tree.
import {Document,NodeIO} from '@gltf-transform/core';
import {MeshoptSimplifier} from 'meshoptimizer';
import fs from 'node:fs/promises';
import path from 'node:path';
import sharp from 'sharp';
import * as THREE from 'three';
import {poseBody} from '../../src/portrait-pose.ts';
import {array,piece} from './bake.mjs';

export async function readPiece(dir,id,rig){
  const part=await piece(dir,id);
  const buffer=array(await fs.readFile(path.join(dir,id+'.rig')),Float32Array);
  const n=part.pos.length/3;
  const weights=new Float32Array(n*4),joints=new Uint16Array(n*4);
  for(let i=0;i<n;i++){
    part.pos.set(buffer.subarray(11*i,11*i+3),3*i);
    joints.set(buffer.subarray(11*i+3,11*i+7),4*i);
    weights.set(buffer.subarray(11*i+7,11*i+11),4*i);
    let sum=0;
    for(let j=4*i;j<4*i+4;j++){
      if(weights[j]<1e-5){weights[j]=0;joints[j]=0;}
      sum+=weights[j];
    }
    for(let j=4*i;j<4*i+4;j++)weights[j]/=sum;
    const k=i*3;
    const vec=new THREE.Vector3().fromArray(part.normal,k);
    vec.y+=rig.lean*vec.z;
    vec.normalize().toArray(part.normal,k);
  }
  return {...part,weights,joints};
}

export function reduce(part,budget=Infinity){
  let {idx,pos,uv,normal,weights,joints}=part;
  const n=pos.length/3;
  if(idx.length/3>budget){
    const attrs=new Float32Array(n*8);
    for(let i=0;i<n;i++){
      attrs.set(uv.subarray(2*i,2*i+2),i*8);
      attrs.set(normal.subarray(3*i,3*i+3),i*8+2);
      attrs[i*8+5]=joints[4*i];attrs[i*8+6]=weights[4*i];attrs[i*8+7]=weights[4*i+1];
    }
    [idx]=MeshoptSimplifier.simplifyWithAttributes(idx,pos,3,attrs,8,[.012,.012,.002,.002,.002,.00086,.011,.009],
      null,Math.floor(budget)*3,.19,budget>=20000?['RegularizeLight']:['Permissive','Prune','RegularizeLight']);
  }else idx=idx.slice();
  const [remap,count]=MeshoptSimplifier.compactMesh(idx);
  function copy(data,d){
    const out=new data.constructor(count*d);
    for(let i=0;i<n;i++){
      const j=remap[i];if(j>=count)continue;
      for(let c=0;c<d;c++)out[j*d+c]=data[i*d+c];
    }
    return out;
  }
  return {idx:count<65535?new Uint16Array(idx):idx,pos:copy(pos,3),normal:copy(normal,3),uv:copy(uv,2),weights:copy(weights,4),joints:copy(joints,4)};
}
const v3=(a)=>new THREE.Vector3().fromArray(a);
export function initRig(rig){
  const bones=[];
  for(const j of rig.joints){
    const b=new THREE.Bone();b.name=j.name;
    b.position.fromArray(j.pivot);
    if(j.parent>=0){
      b.position.sub(v3(rig.joints[j.parent].pivot));
      bones[j.parent].add(b);
    }
    bones.push(b);
  }
  bones[0].updateMatrixWorld();
  return bones;
}
export const clips=[
  ['Repouso',3.8,{}],['Caminhar',1.02,{move:1}],['Trabalhar',2.8,{work:1}],['Cumprimentar',3.04,{greeting:1,talk:1}],
  ['Entregar',3.4,{serve:1}],['Transportar',1.13,{carry:1,move:1}],['Conversar',4.2,{talk:1}],
];
export const emptyPose=()=>({move:0,stride:0,time:0,look:0,carry:0,work:0,serve:0,talk:0,greeting:0});

function exportClips(doc,rig,nodes,attr){
  for(const [name,duration,deltas] of clips){
    const bones=initRig(rig);
    const clip=doc.createAnimation(name),steps=Math.round(duration*30);
    const times=Float32Array.from({length:steps+1},(_,i)=>i/steps*duration);
    const frames=attr(times,'SCALAR');
    const rotations=bones.map(()=>[]),hips=[];
    for(const t of times){
      const w=t/duration,fade=Math.max(0,Math.min(1,Math.min(w,1-w)*5)),p=emptyPose();
      Object.assign(p,deltas);
      p.stride=w*Math.PI*2;p.time=t;
      if(p.greeting||p.serve||p.talk){
        p.greeting*=fade;p.serve*=fade;p.talk*=fade;
      }
      poseBody(bones,rig,p);
      hips.push(...bones[0].position.toArray());
      for(const [i,b] of bones.entries())rotations[i].push(b.quaternion.clone());
    }
    const channel=(index,path,values,type)=>{
      const sampler=doc.createAnimationSampler().setInput(frames).setOutput(attr(new Float32Array(values),type)).setInterpolation('LINEAR');
      clip.addSampler(sampler).addChannel(doc.createAnimationChannel().setTargetNode(nodes[index]).setTargetPath(path).setSampler(sampler));
    };
    hips.splice(-3,3,...hips.slice(0,3));channel(0,'translation',hips,'VEC3');
    for(const [i,r] of rotations.entries()){
      // Correction over the last part of the clip for the breathing and
      // gaze oscillator, without slowing down the gait at the loop point.
      const correction=r[steps].clone().invert().multiply(r[0]);
      const data=[];
      for(const [j,q] of r.entries()){
        const f=Math.max(0,(j/steps-.7)/.3);
        q.multiply(new THREE.Quaternion().slerp(correction,f*f*(3-2*f)));
        data.push(...q.normalize().toArray());
      }
      channel(i,'rotation',data,'VEC4');
    }
  }
}

export async function exportGlb(root,id){
  const dir=path.join(root,'makers',id);
  const rig=JSON.parse(await fs.readFile(path.join(dir,'rig.json')));
  const io=new NodeIO(),doc=new Document();
  const buffer=doc.createBuffer(),attr=(v,kind)=>doc.createAccessor().setType(kind).setArray(v).setBuffer(buffer);
  const source=await io.read(path.join(root,'generated',id+'.glb'));
  const surface=source.getRoot().listMaterials()[0];
  const label={cordoeiro:'Cordoeiro',tecela:'Tecelã',oleiro:'Oleiro',feirante:'Feirante',
    pescador:'Pescador',padeira:'Padeira',escriba:'Escriba',viajante:'Viajante',hortela:'Horticultora',
    anciao:'Ancião'}[id.split('-')[0]];
  if(!label)throw Error('Missing actor name for '+id);
  const scene=doc.createScene('Cafarnaum').setName('Cafarnaum');doc.getRoot().setDefaultScene(scene);
  const skin=doc.createSkin('Esqueleto');
  const inverse=[],joints=[];
  for(const j of rig.joints){
    const joint=doc.createNode(j.name);
    const p=v3(j.pivot);
    inverse.push(...new THREE.Matrix4().makeTranslation(p.clone().multiplyScalar(-1)).toArray());
    if(j.parent<0){
      scene.addChild(joint);skin.setSkeleton(joint);
    }else{
      joints[j.parent].addChild(joint);p.sub(v3(rig.joints[j.parent].pivot));
    }
    joint.setTranslation(p.toArray());
    joints.push(joint);skin.addJoint(joint);
  }
  skin.setInverseBindMatrices(attr(new Float32Array(inverse),'MAT4'));
  const mesh=doc.createMesh(label);
  scene.addChild(doc.createNode(label).setMesh(mesh).setSkin(skin));
  for(const name of ['body','head']){
    const data=reduce(await readPiece(dir,name,rig));
    const {idx,pos,uv,normal,weights,joints}=data;
    const tex=async(key,bytes)=>doc.createTexture(key).setMimeType('image/jpeg').setImage(await sharp(bytes).jpeg({quality:96,chromaSubsampling:'4:4:4'}).toBuffer());
    const mat=doc.createMaterial(name==='body'?'Linho e pele':'Rosto').setDoubleSided(true).setMetallicFactor(0)
      .setRoughnessFactor(name==='body'?.93:.77).setBaseColorTexture(await tex(name,path.join(dir,name==='body'?'body.png':'face.png')));
    if(name==='body'){
      mat.setNormalTexture(await tex('Normal',surface.getNormalTexture().getImage())).setNormalScale(.36);
      const orm=await tex('ORM',surface.getMetallicRoughnessTexture().getImage());
      mat.setMetallicRoughnessTexture(orm).setOcclusionTexture(orm).setOcclusionStrength(.43);
    }
    const prim=doc.createPrimitive().setMaterial(mat).setIndices(attr(idx,'SCALAR'))
      .setAttribute('POSITION',attr(pos,'VEC3')).setAttribute('NORMAL',attr(normal,'VEC3'))
      .setAttribute('TEXCOORD_0',attr(uv,'VEC2')).setAttribute('JOINTS_0',attr(joints,'VEC4')).setAttribute('WEIGHTS_0',attr(weights,'VEC4'));
    if(name==='body'){
      const geo=new THREE.BufferGeometry().setAttribute('position',new THREE.BufferAttribute(pos,3))
        .setAttribute('uv',new THREE.BufferAttribute(uv,2)).setAttribute('normal',new THREE.BufferAttribute(normal,3)).setIndex(new THREE.BufferAttribute(idx,1));
      geo.computeTangents();
      const tangent=geo.attributes.tangent.array;
      const v=new THREE.Vector3(),n=new THREE.Vector3();
      for(let i=0;i<pos.length/3;i++){
        n.fromArray(normal,i*3);
        v.fromArray(tangent,i*4);
        if(!(v.lengthSq()>.5)){
          v.set(...(Math.abs(n.y)<.95?[0,1,0]:[1,0,0])).cross(n).normalize().toArray(tangent,i*4);
          tangent[i*4+3]=1;
        }
      }
      prim.setAttribute('TANGENT',attr(tangent,'VEC4'));
    }
    mesh.addPrimitive(prim);
  }
  exportClips(doc,rig,joints,attr);
  doc.getRoot().getAsset().generator='Cafarnaum | Grand Testament Adventure';
  const output=path.join(root,'generated',id+'-rig.glb');
  await io.write(output,doc);
  console.log(output,(await fs.stat(output)).size,rig.joints.length,clips.length);
}
if(process.argv[1]&&process.argv[1].endsWith('export.mjs')){
  await MeshoptSimplifier.ready;
  for(const id of process.argv.slice(3))await exportGlb(process.argv[2],id);
}
