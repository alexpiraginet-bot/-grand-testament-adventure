import type {Mesh,Object3D} from 'three/webgpu';

export type Textile='awning'|'porch'|'shade'|'net'|'mesh'|'edge'|'sail'|'sheet'|'line'|'furled'|'rig';
export type Panel={mesh:Mesh;kind:Textile;revision:number;trim?:()=>number};

// A single catalogue per render group. Lazy high-detail sails join the
// same array after launch. Nothing allocates a solver while in the intro.
const panels=new WeakMap<Object3D,Panel[]>();
export const textiles=(owner:Object3D)=>{
  let list=panels.get(owner);
  if(!list)panels.set(owner,list=[]);
  return list;
};
export function hangPanel(owner:Object3D,mesh:Mesh,kind:Textile,trim?:()=>number){
  const panel={mesh,kind,revision:0,trim};
  textiles(owner).push(panel);
  return ()=>{panel.revision++;};
}
export function clothGroups(scene:Object3D){
  const lists:Panel[][]=[];
  scene.traverse(node=>{
    const list=panels.get(node);
    if(list)lists.push(list);
  });
  return lists;
}
