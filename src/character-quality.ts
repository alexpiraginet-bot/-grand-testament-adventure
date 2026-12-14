// Human presence is a visual quality gate. Narrative participant IDs never create scene objects.
import type * as THREE from 'three/webgpu';
import type {GLTF} from 'three/addons/loaders/GLTFLoader.js';
import {animatedActor} from './animated-actor.ts';

/** The reviewed hero's left fingers share stray weights with one thigh
 * panel. Redirect those slots to the dominant thigh, keeping the supplied
 * weights, neighbouring joints and the rest of the skeleton intact. */
function freeTunic(scene:THREE.Group){
  const mesh=scene.getObjectByName('tripo_node_aaad4507-d7a1-4cc6-a20f-1d2d6cb048e6') as THREE.SkinnedMesh|undefined;
  if(!mesh?.isSkinnedMesh||mesh.skeleton?.bones.length!==65||mesh.geometry.index?.count!==17481*3)return;
  const {skinIndex,skinWeight}=mesh.geometry.attributes;
  if(skinIndex?.count!==13003||skinWeight?.count!==13003||skinIndex.itemSize!==4||skinWeight.itemSize!==4)return;
  const bones=mesh.skeleton.bones,thigh=bones.findIndex(b=>b.name==='mixamorigLeftUpLeg');
  const hand=bones.map(b=>b.name.startsWith('mixamorigLeftHand'));
  const panel:number[]=[];
  for(let i=0;i<skinIndex.count;i++){
    if(skinIndex.getX(i)!==thigh||skinWeight.getX(i)<.75)continue;
    for(let j=1;j<4;j++){
      if(hand[skinIndex.getComponent(i,j)]&&skinWeight.getComponent(i,j)>0){
        panel.push(i);break;
      }
    }
  }
  // Revisions with different skinning, and already repaired assets, pass
  // through. Never edit the source buffers shared by other GLB instances.
  if(panel.length!==515)return;
  const copy=mesh.geometry.clone(),joints=copy.attributes.skinIndex;
  for(const i of panel)for(let j=1;j<4;j++){
    if(hand[joints.getComponent(i,j)])joints.setComponent(i,j,thigh);
  }
  mesh.geometry=copy;
}

/** Missing/rejected hero uses the existing startup retry, never a procedural fallback. */
export function requireHero(asset:Pick<GLTF,'scene'|'animations'>|undefined):ReturnType<typeof animatedActor>{
  if(!asset)throw new Error('O personagem principal não chegou. Confira a conexão e tente novamente.');
  try{
    const walk=asset.animations.find(clip=>clip.name.toLowerCase()==='walk');
    if(!walk||!Number.isFinite(walk.duration)||walk.duration<=0||!walk.tracks.length)
      throw new Error('Missing or invalid reviewed walk clip');
    freeTunic(asset.scene);
    const actor=animatedActor(asset.scene,asset.animations);
    actor.root.name='character:hero';
    actor.root.userData.character={id:'heroi',role:'hero',source:'tripo-r1/hero-native-skeleton'};
    return actor;
  }catch(cause){
    throw new Error('Não foi possível preparar o personagem principal. Tente novamente ou abra no modo compatível.',{cause});
  }
}

/** Inspect attached, visible character roots, not mission/save IDs or catalogue candidates. */
export function characterDiagnostics(scene:THREE.Scene){
  const rendered:{id:string;role:string;source:string;meshes:number;skinnedMeshes:number;primitiveMeshes:number;geometryTypes:string[];position:{x:number;y:number;z:number}}[]=[];
  scene.traverse(root=>{
    const tag=root.userData.character as {id:string;role:string;source:string}|undefined;
    if(!tag)return;
    let visible=true;for(let ancestor:THREE.Object3D|null=root;ancestor;ancestor=ancestor.parent)visible&&=ancestor.visible;
    if(!visible)return;
    let meshes=0,skinnedMeshes=0,primitiveMeshes=0;const geometryTypes=new Set<string>();
    root.traverse(object=>{
      const mesh=object as THREE.Mesh;if(!mesh.isMesh)return;
      meshes++;if((mesh as THREE.SkinnedMesh).isSkinnedMesh)skinnedMeshes++;
      geometryTypes.add(mesh.geometry.type);
      if(mesh.geometry.type!=='BufferGeometry')primitiveMeshes++;
    });
    if(meshes)rendered.push({...tag,meshes,skinnedMeshes,primitiveMeshes,geometryTypes:[...geometryTypes],
      position:{x:root.position.x,y:root.position.y,z:root.position.z}});
  });
  return {rendered,humans:rendered.length,npcs:rendered.filter(actor=>actor.role==='npc').length,
    primitiveHumanMeshes:rendered.reduce((n,actor)=>n+actor.primitiveMeshes,0)};
}
