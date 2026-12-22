import {test} from 'node:test';
import assert from 'node:assert/strict';
import {existsSync,readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js';
import {requireHero} from '../src/character-quality.ts';
import {createTraversalPose} from '../src/traversal-pose.ts';
import {roofDuration,sampleRoofAscent} from '../src/roof-ascent.ts';
import {END_FORWARD,HAND_POST,LEAN,PARAPET,RAIL_HALF,RAIL_RADIUS,RUNG_RADIUS,START_BACK,type RoofLadder} from '../src/roof-access.ts';

const file=new URL('../public/models/tripo-r1/heroi-2fe504810710.glb',import.meta.url);
const real={skip:!existsSync(file)?'Prepare the native hero GLB first.':false};

function ladder(count:number,step:number,slope:number,yaw:number):RoofLadder{
  const x=1150,y=4,z=-705,dx=Math.sin(yaw),dz=-Math.cos(yaw);
  const run=count*step*LEAN,rise=count*step+RUNG_RADIUS-PARAPET;
  return {id:1,home:1,x,y,z,dx,dz,rise,run,count,step,
    start:{x:x-dx*START_BACK,y:y+slope,z:z-dz*START_BACK},
    end:{x:x+dx*(run+END_FORWARD),y:y+rise,z:z+dz*(run+END_FORWARD)}};
}

test('the real hero eases onto the wood and clears the parapet in both directions',real,async()=>{
  // Remove texture references only in memory. Use the same skin repair as the game.
  const bytes=readFileSync(file),length=bytes.readUInt32LE(12);
  const gltf=JSON.parse(bytes.toString('utf8',20,20+length));
  delete gltf.images;delete gltf.textures;gltf.materials=[{}];
  for(const m of gltf.meshes)for(const p of m.primitives)p.material=0;
  bytes.fill(32,20,20+length);bytes.write(JSON.stringify(gltf),20,length,'utf8');
  const asset=await new GLTFLoader().parseAsync(bytes.buffer.slice(bytes.byteOffset,bytes.byteOffset+bytes.byteLength) as ArrayBuffer,'');
  const actor=requireHero(asset),root=actor.root,pose=createTraversalPose(root);
  actor.setGround(()=>root.position.y);
  const mesh=root.getObjectByProperty('isSkinnedMesh',true) as THREE.SkinnedMesh;
  const {bones}=mesh.skeleton,{skinIndex}=mesh.geometry.attributes;
  const bone=(name:string)=>mesh.skeleton.getBoneByName('mixamorig'+name)!;
  const hands=['Left','Right'].map((side,i)=>{
    const hand=bone(side+'Hand'),vertices:number[]=[];
    for(let j=0;j<skinIndex.count;j++)if(bones[skinIndex.getX(j)].name.includes(side+'Hand'))vertices.push(j);
    assert.ok(vertices.length>0);
    return {hand,vertices,sign:i?1:-1,last:new THREE.Vector3(),rotation:hand.quaternion.clone()};
  });
  const shoes:number[]=[];
  for(let j=0;j<skinIndex.count;j++)if(/Foot|Toe/.test(bones[skinIndex.getX(j)].name))shoes.push(j);
  const hips=bone('Hips'),head=bone('Head'),v=new THREE.Vector3(),previous=v.clone(),pivot=v.clone();
  for(const l of [ladder(11,.31,-.043,1.67),ladder(14,.285,.060,-.86)]){
    const duration=roofDuration(l),down=l.count%2===0,hz=30;
    let reach=0,turn=0,speed=0,clearance=Infinity,post=Infinity,floor=Infinity;
    for(let i=0;i<=Math.ceil(duration*hz);i++){
      const time=down?duration-i/hz:i/hz,roof=sampleRoofAscent(l,time);
      pose.restore();root.position.copy(roof);root.rotation.y=-roof.heading;
      actor.update(0,1/hz);
      pose.apply(1/hz,{roof,swim:0,speed:0,stroke:0,air:0,vy:0,land:0,bump:0});
      root.updateMatrixWorld(true);
      const crossing=roof.handL.post===1&&roof.handR.post===1&&Math.min(roof.footL.bar!,roof.footR.bar!)<.99;
      if(i&&crossing)speed=Math.max(speed,head.getWorldPosition(v).distanceTo(previous)*hz);
      head.getWorldPosition(previous);hips.getWorldPosition(pivot);
      for(const {hand,vertices,sign,last,rotation} of hands){
        if(i&&time<.69)reach=Math.max(reach,hand.getWorldPosition(v).distanceTo(last)*hz);
        if(i&&crossing)turn=Math.max(turn,rotation.angleTo(hand.quaternion));
        hand.getWorldPosition(last);rotation.copy(hand.quaternion);
        if(!crossing||roof.blend<1)continue;
        for(const j of vertices){
          mesh.getVertexPosition(j,v).applyMatrix4(mesh.matrixWorld);
          const side=(v.z-pivot.z)*l.dx-(v.x-pivot.x)*l.dz;
          const across=(v.z-l.z)*l.dx-(v.x-l.x)*l.dz;
          const along=(v.x-l.x)*l.dx+(v.z-l.z)*l.dz;
          // The post ends in a flat cap. A finger may pass over it.
          post=Math.min(post,Math.max(Math.hypot(across-sign*RAIL_HALF,along-l.run)-RAIL_RADIUS,
            v.y-l.y-l.count*l.step-HAND_POST));
          if((sign>0?roof.handR:roof.handL).weight<1)clearance=Math.min(clearance,sign*side);
        }
      }
      if(crossing&&roof.blend<1)for(const j of shoes){
        mesh.getVertexPosition(j,v).applyMatrix4(mesh.matrixWorld);
        floor=Math.min(floor,v.y-l.end.y);
      }
    }
    assert.ok(reach>0&&reach<4.25,'initial wrist speed in m/s '+reach);
    assert.ok(turn>0&&turn<.4,'wrist turn per 30 Hz frame '+turn);
    assert.ok(speed>0&&speed<1.55,'head speed over the stone in m/s '+speed);
    assert.ok(Number.isFinite(clearance)&&clearance>.22,'released hand beside the robe '+clearance);
    assert.ok(Math.abs(post)<.004,'grip and release on the upright '+post);
    assert.ok(Math.abs(floor)<.004,'sandals at the end of the blend '+floor);
  }
});
