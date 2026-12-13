// Offline geometry checks. Sample both feet through a complete walking cycle.
import fs from 'node:fs/promises';
import path from 'node:path';
import * as THREE from 'three';
import {validateBytes} from 'gltf-validator';
import {emptyPose,initRig,readPiece} from './export.mjs';
import {poseBody} from '../../src/portrait-pose.ts';

const [root,...who]=process.argv.slice(2);
for(const id of who){
 const dir=path.join(root,'makers',id),rig=JSON.parse(await fs.readFile(path.join(dir,'rig.json')));
 const report=await validateBytes(new Uint8Array(await fs.readFile(path.join(root,'generated',id+'-rig.glb'))),{maxIssues:56});
 const {numErrors,numWarnings,messages}=report.issues;
 console.log(id,'glTF',numErrors,numWarnings,[...new Set(messages.map(m=>m.code))]);
 if(numErrors){console.log(messages[0]);process.exitCode=1;}
 const body=await readPiece(dir,'body',rig),bones=initRig(rig);
 const inverse=bones.map(b=>b.matrixWorld.clone().invert());
 const {pos,joints,weights}=body;
 const loc=new THREE.Vector3(),p=new THREE.Vector3(),target=new THREE.Vector3();
 const frames=[];
 for(let j=0;j<52;j++){
   const u=j/52,t=2*Math.PI*u;
   poseBody(bones,rig,{...emptyPose(),stride:t,move:1,time:u});
   bones[0].updateMatrixWorld(true);
   const skin=bones.map((b,i)=>b.matrixWorld.clone().multiply(inverse[i]));
   const feet=[1,1];
   let min=1,upper=-1;
   for(let i=0;i<pos.length/3;i++){
     if(pos[i*3+1]>.14*rig.height&&pos[i*3+1]<.9*rig.height)continue;
     loc.fromArray(pos,3*i);target.set(0,0,0);
     for(let k=0;k<4;k++){
       const w=weights[4*i+k];
       if(w>0)target.addScaledVector(p.copy(loc).applyMatrix4(skin[joints[4*i+k]]),w);
     }
     const side=loc.x>0?0:1;
     min=Math.min(min,target.y);
     upper=Math.max(upper,target.y);
     feet[side]=Math.min(feet[side],target.y);
     if(!Number.isFinite(target.y))throw Error('Bad deformation');
   }
   frames.push([...feet,min,upper].map(v=>Math.round(v*1000)));
 }
 console.log('min/max in mm',frames[0].map((_,i)=>[Math.min(...frames.map(f=>f[i])),Math.max(...frames.map(f=>f[i]))]));
 console.log('contacts',frames.filter((_,i)=>i%4===0).map(f=>f.slice(0,2).join('/')).join(' '));
 await fs.writeFile(path.join(dir,'report.json'),JSON.stringify({numErrors,numWarnings,frames,report:report.info}));
}
