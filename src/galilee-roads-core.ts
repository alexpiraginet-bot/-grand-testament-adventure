import {MeshStandardNodeMaterial,type Mesh,type Node} from 'three/webgpu';
import type {GroundTextures} from './ground-surface.ts';
import {blendRoads,type roadField} from './galilee-land-surface.ts';

type Field=ReturnType<typeof roadField>;
type Binding={
  color:Node<'vec3'>;roughness:Node<'float'>;
  field:Field;maps:GroundTextures;
};
const bindings=new WeakMap<MeshStandardNodeMaterial,Binding>();

/** Layer the regional trails over Cafarnaum's existing mission paths and hill
 * colouring. Both meshes sample the same world-space atlas. Only highlands
 * owns its textures. Rebind after replacing its field, or pass null to detach. */
export function connectCoreRoads(ground:Mesh,maps:GroundTextures,field:Field|undefined){
  const m=ground.material;
  if(!(m instanceof MeshStandardNodeMaterial)||!m.colorNode||!m.roughnessNode)return;
  const old=bindings.get(m);
  if(!field){
    if(!old)return;
    m.colorNode=old.color;
    m.roughnessNode=old.roughness;
    bindings.delete(m);
  }else{
    if(old?.field===field&&old.maps===maps)return;
    const color=old?.color??m.colorNode as Node<'vec3'>;
    const roughness=old?.roughness??m.roughnessNode as Node<'float'>;
    const mixed=blendRoads(field,maps,color,roughness);
    m.colorNode=mixed.color;
    m.roughnessNode=mixed.roughness;
    bindings.set(m,{field,maps,color,roughness});
  }
  m.needsUpdate=true;
}
