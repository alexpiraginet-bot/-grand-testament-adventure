import * as THREE from 'three/webgpu';
import {texture} from 'three/tsl';
import {GLTFLoader,type GLTF} from 'three/addons/loaders/GLTFLoader.js';
import {abortable,readAssetBody} from './asset-loading.ts';
import {LimitedTextureLoader} from './limited-textures.ts';
import {footPlacement,type SupportHeight} from './foot-placement.ts';
import {castEnabled,castProfile,checkCastPackage,type CastId,type CastProfile} from './cast-assets.ts';
import type {Vec2} from './missions.ts';
export {CAST_IDS,castEnabled,type CastId} from './cast-assets.ts';
export type CastActor=ReturnType<typeof castActor>;

const clamp=THREE.MathUtils.clamp;
const v=()=>new THREE.Vector3(),q=()=>new THREE.Quaternion();
const pose={
  andre:{idle:0,walk:.21,side:'Right',reach:.89},
  tiago:{idle:4.8,walk:1.22,side:'Right',reach:.99},
  joao:{idle:9.3,walk:.62,side:'Left',reach:.81}
} as const;

// A short hand movement and acknowledgement use the already animated bones.
// Rebuild from the native idle pose on each tick. Never accumulate a rotation.
function acknowledgment(root:THREE.Group,id:CastId){
  const {side,reach}=pose[id],sign=side==='Left'?-1:1;
  const bone=(name:string)=>{
    const obj=root.getObjectByName('mixamorig'+name) as THREE.Bone|undefined;
    if(!obj?.isBone)throw Error('Missing cast joint');
    return obj;
  };
  const arm=bone(side+'Arm'),elbow=bone(side+'ForeArm'),hand=bone(side+'Hand'),head=bone('Head');
  const original=[arm,elbow,head].map(j=>({j,rotation:j.quaternion.clone()}));
  const local=q(),parent=q(),change=q(),facing=q(),direction=v(),target=v(),pos=v();
  let applied=false,elapsed=0;
  const aim=(a:THREE.Bone,b:THREE.Bone,x:number,y:number,z:number,t:number)=>{
    direction.setFromMatrixPosition(b.matrixWorld).sub(pos.setFromMatrixPosition(a.matrixWorld)).normalize();
    target.set(x*sign,y,z).normalize().applyQuaternion(facing);
    change.setFromUnitVectors(direction,target);
    a.parent!.getWorldQuaternion(parent);
    local.copy(parent).invert().multiply(change).multiply(parent).multiply(a.quaternion);
    a.quaternion.slerp(local,t);a.updateWorldMatrix(false,true);
  };
  return {
    restore(){
      if(applied)for(const item of original)item.j.quaternion.copy(item.rotation);
      applied=false;
    },
    apply(amount:number,dt:number){
      if(amount<.002){elapsed=0;return;}
      elapsed+=dt;
      for(const item of original)item.rotation.copy(item.j.quaternion);
      applied=true;
      root.updateMatrixWorld(true);
      root.getWorldQuaternion(facing);
      aim(arm,elbow,.23,-.89,-.38,amount*reach);
      aim(elbow,hand,-.38,.48,-.79,amount*reach);
      // These rigs' local X points almost forward. Pitch about the actor's
      // right axis instead, with a single nod when the encounter begins.
      const nod=Math.sin(Math.PI*clamp((elapsed-.12)*reach*1.23,0,1))**2;
      head.parent!.getWorldQuaternion(parent);
      direction.set(1,0,0).applyQuaternion(facing).applyQuaternion(parent.invert());
      head.quaternion.premultiply(change.setFromAxisAngle(direction,-amount*(.042+.146*nod)));
    }
  };
}

/** Takes exclusive ownership of a newly parsed asset, never Simão's skeleton.
 * Its common metric parent preserves the armature and mesh bind transforms.
 * Rendering and collision become possible only after the first placement.
 */
export function castActor(gltf:Pick<GLTF,'scene'|'animations'>,spec:CastProfile,release:()=>void){
  const {id}=spec,root=new THREE.Group(),visual=new THREE.Group(),scene=gltf.scene;
  const phase=pose[id];
  if(scene.parent)throw Error('Cast scene already has an owner');
  root.name='character:'+id;
  root.userData.character={id,role:'npc',source:'elenco-r16/'+spec.sha256};
  root.visible=false;
  const meshes:THREE.SkinnedMesh[]=[];
  scene.traverse(o=>{
    const m=o as THREE.SkinnedMesh;
    if(!m.isMesh)return;
    if(!m.isSkinnedMesh||m.skeleton.bones.length!==65||m.geometry.index?.count!==3*spec.triangles||
       !m.geometry.hasAttribute('skinIndex')||!m.geometry.hasAttribute('skinWeight'))throw Error('Unexpected cast skin');
    meshes.push(m);m.frustumCulled=false;m.castShadow=m.receiveShadow=true;
    const mat=m.material as THREE.MeshStandardMaterial;
    if(!mat.isMeshStandardMaterial||!mat.map||!mat.normalMap||!mat.roughnessMap)throw Error('Missing cast material');
    for(const tex of [mat.map,mat.normalMap,mat.roughnessMap]){
      const image=tex.image as {width:number;height:number}|undefined;
      if(image?.width!==spec.textureMaxSize||image.height!==spec.textureMaxSize)throw Error('Unexpected cast texture');
      tex.anisotropy=spec.tier==='mobile'?2:4;
    }
    // The exported roughness contains near-mirror texels on skin and linen.
    // Keep the texture variation but suppress isolated white flashes in sun.
    const skin=new THREE.MeshStandardNodeMaterial({map:mat.map,normalMap:mat.normalMap,
      roughnessMap:mat.roughnessMap,normalScale:new THREE.Vector2(.68,.68),metalness:0,side:mat.side});
    skin.roughnessNode=texture(mat.roughnessMap).g.max(.49);
    skin.name='elenco-r16/'+id;m.material=skin;mat.dispose();
  });
  if(meshes.length!==1)throw Error('Cast requires one reviewed mesh');
  const clip=(key:string,duration:number)=>{
    const c=gltf.animations.find(x=>x.name===key);
    if(!c||!Number.isFinite(c.duration)||Math.abs(c.duration-duration)>1e-4||c.tracks.length!==195)
      throw Error('Unexpected cast animation');
    return c;
  };
  const idleClip=clip('idle',46/3),walkClip=clip('walk',7/3);
  root.add(visual);visual.add(scene);
  const mixer=new THREE.AnimationMixer(scene);
  const idle=mixer.clipAction(idleClip).setEffectiveWeight(1).play();
  const walk=mixer.clipAction(walkClip).setEffectiveWeight(0).play();
  mixer.update(0);
  let ground:SupportHeight|undefined,disposed=false,placed=false,grounded=false,weight=0,greeting=0;
  const feet=footPlacement(root,visual,scene,(x,z)=>ground?.(x,z)??root.position.y);
  if(!feet)throw Error('Cast feet do not match reviewed skeleton');
  const action=acknowledgment(root,id);
  idle.time=phase.idle;walk.time=phase.walk;mixer.update(0);
  return {
    root,id,
    setGround(surface:SupportHeight){ground=surface;},
    place(pos:Vec2,y:number,heading:number){
      if(disposed)return;
      placed=[pos.x,pos.z,y,heading].every(Number.isFinite);
      if(!placed){root.visible=false;return;}
      root.position.set(pos.x,y,pos.z);root.rotation.y=-heading;
      // A follower can first arrive under a paused menu. Anchor both feet
      // before publishing it without advancing its animation clock.
      if(!grounded){feet.apply(0,0,0,walk.time);grounded=true;}
    },
    update(dt:number,speed:number,visible:boolean,paused=false,gesture=0){
      if(disposed)return;
      root.visible=visible&&placed;
      if(!root.visible||paused||dt<=0||!Number.isFinite(dt))return;
      dt=Math.min(dt,.1);
      const pace=Number.isFinite(speed)?clamp(speed,0,2.5):0;
      weight=THREE.MathUtils.damp(weight,pace>.06?1:0,12,dt);
      const salute=Number.isFinite(gesture)?clamp(gesture,0,1)*(1-weight):0;
      greeting=THREE.MathUtils.damp(greeting,salute,6,dt);
      idle.setEffectiveWeight(1-weight);
      walk.setEffectiveWeight(weight).setEffectiveTimeScale(feet.cadence(pace));
      action.restore();feet.restore();visual.position.y=0;
      mixer.update(dt);
      action.apply(greeting,dt);
      feet.apply(pace,dt,weight,walk.time);
    },
    diagnostics(){return {id,visible:root.visible,weight,idleTime:idle.time,walkTime:walk.time,mixerTime:mixer.time,
      clips:{idle:idle.getClip().name,walk:walk.getClip().name},profile:spec.tier,gesture:greeting,feet:feet.diagnostics(),
      textureLimit:spec.textureMaxSize,bytes:spec.expectedBytes,sha256:spec.sha256};},
    dispose(){
      if(disposed)return;
      disposed=true;root.visible=false;root.removeFromParent();
      mixer.stopAllAction();mixer.uncacheRoot(scene);root.clear();release();
    }
  };
}

/** Only the installed host and explicitly opted-in loopback QA can fetch this
 * private cast. Each identity owns its GLB, textures, joints and abort path. */
export async function loadCastActor(id:CastId,mobile:boolean,signal:AbortSignal):Promise<CastActor>{
  signal.throwIfAborted();
  if(typeof window==='undefined'||!castEnabled(window))throw Error('Cast pack is local only');
  const profile=castProfile(id,mobile,import.meta.env.BASE_URL);
  const owner=new AbortController();
  const abort=AbortSignal.any([signal,owner.signal,AbortSignal.timeout(22000)]);
  const manager=new THREE.LoadingManager();
  let failed=false,asset:GLTF|undefined;
  manager.onError=()=>{failed=true;};
  const limited=new LimitedTextureLoader(manager,profile.textureMaxSize,abort);
  const disposed=new WeakSet<object>();
  function release(model?:GLTF){
    const resources=new Set<{dispose():void}>(limited.pendingTextures);
    const images=new Set<{close?:()=>void}>();
    model?.scene.traverse(o=>{
      const m=o as THREE.SkinnedMesh;
      if(!m.isMesh)return;
      resources.add(m.geometry);
      if(m.isSkinnedMesh)resources.add(m.skeleton);
      for(const mat of Array.isArray(m.material)?m.material:[m.material]){
        resources.add(mat);
        for(const value of Object.values(mat))if(value?.isTexture){
          resources.add(value);if(value.image)images.add(value.image);
        }
      }
    });
    for(const tex of limited.pendingTextures)if(tex.image)images.add(tex.image);
    for(const img of images)if(!disposed.has(img)){img.close?.();disposed.add(img);}
    for(const r of resources)if(!disposed.has(r)){r.dispose();disposed.add(r);}
    limited.pendingTextures.clear();
  }
  try{
    const response=await abortable(fetch(profile.url,{signal:abort,mode:'same-origin',credentials:'omit',redirect:'error'}),abort);
    const bytes=await readAssetBody(response,profile.expectedBytes,()=>{},abort);
    checkCastPackage(bytes,profile);
    const digest=await abortable(crypto.subtle.digest('SHA-256',bytes),abort);
    const sha=Array.from(new Uint8Array(digest),x=>x.toString(16).padStart(2,'0')).join('');
    if(sha!==profile.sha256)throw Error('Cast GLB integrity mismatch');
    const loader=new GLTFLoader(manager);
    loader.register(parser=>{
      parser.textureLoader=limited as unknown as THREE.TextureLoader;
      return {name:'GTA_local_cast_budget'};
    });
    const parsing=loader.parseAsync(bytes,'');
    void parsing.then(m=>{if(abort.aborted)release(m);},()=>{});
    asset=await abortable(parsing,abort);
    abort.throwIfAborted();
    if(failed)throw Error('Failed cast texture');
    return castActor(asset,profile,()=>release(asset));
  }catch(e){owner.abort(e);manager.abort();release(asset);throw e;}
}
