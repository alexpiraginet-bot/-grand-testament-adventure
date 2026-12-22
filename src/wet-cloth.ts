import * as THREE from 'three/webgpu';
import {bufferAttribute,fract,materialColor,materialRoughness,mix,uint,uniformArray,varying,vec4} from 'three/tsl';

const {clamp,smoothstep}=THREE.MathUtils;
const body=18,sleeve=6,bands=body+2*sleeve;
const point=()=>new THREE.Vector3();
const empty={
  update(_dt:number,_inWater:boolean,_surfaceY?:number){},
  amountAt(_vertex:number){return 0;},
  diagnostics:()=>({available:false,vertices:0,probes:0,peak:0,hem:0,waist:0,chest:0,left:0,right:0}),
  dispose(){},
};

/** The supplied GLB packs the face, hands, sandals and clothing into one
 * atlas. Classify only this skin in its standing pose, before the first
 * animation update. Never sample the image or change a shared geometry. */
export function createWetCloth(root:THREE.Group){
  if(root.userData.character&&root.userData.character.role!=='hero')return empty;
  const mesh=root.getObjectByProperty('isSkinnedMesh',true) as THREE.SkinnedMesh|undefined;
  if(!mesh||mesh.skeleton?.bones.length!==65||mesh.geometry.index?.count!==17481*3)return empty;
  const original=mesh.material as THREE.MeshStandardMaterial;
  const {position,skinIndex,skinWeight}=mesh.geometry.attributes;
  if(!original?.isMeshStandardMaterial||'isNodeMaterial' in original||!skinIndex||!skinWeight||position?.count!==13003)return empty;
  root.updateMatrixWorld(true);
  const inverse=root.matrixWorld.clone().invert(),p=point();
  const bones=mesh.skeleton.bones,names=bones.map(b=>b.name.replace(/^mixamorig:?/,''));
  const joint=(name:string)=>bones[names.indexOf(name)]?.getWorldPosition(point()).applyMatrix4(inverse);
  const lf=joint('LeftFoot'),rf=joint('RightFoot'),lk=joint('LeftLeg'),rk=joint('RightLeg');
  if(!lf||!rf||!lk||!rk)return empty;
  // One immutable attribute on the material, not the mesh. X is a
  // fractional band number and Y the amount of textile at this vertex.
  const region=new Float32Array(position.count*2);
  const sites=new Int32Array(bands*4).fill(-1);
  const best=new Float32Array(sites.length).fill(Infinity);
  let vertices=0,probes=0;
  for(let i=0;i<position.count;i++){
    let k=0;
    for(let j=1;j<4;j++)if(skinWeight.getComponent(i,j)>skinWeight.getComponent(i,k))k=j;
    const name=names[skinIndex.getComponent(i,k)];
    const arm=name?.endsWith('Arm');
    if(!arm&&!/^(Hips|Spine[12]?|(Left|Right)(UpLeg|Leg|Shoulder))$/.test(name))continue;
    mesh.getVertexPosition(i,p).applyMatrix4(mesh.matrixWorld).applyMatrix4(inverse);
    const {x,y,z}=p,left=name.startsWith('Left');
    // Keep the V-neck and the forearms below the rolled cuffs uncovered.
    let mask=arm?smoothstep(y,1.026,1.055):
      Math.max(1-smoothstep(y,1.38,1.417),smoothstep(Math.abs(x),.13,.17));
    if(y<.31){
      // The lower leg bones drive both the tunic folds and the exposed
      // ankles inside them. Measure distance from the shin in the XZ plane.
      const a=left?lf:rf,b=left?lk:rk,t=(y-a.y)/(b.y-a.y);
      const radius=Math.hypot(x-a.x-(b.x-a.x)*t,z-a.z-(b.z-a.z)*t);
      mask*=smoothstep(y,.12,.157)*Math.max(smoothstep(radius,.078,.094),smoothstep(y,.27,.31));
    }
    if(mask<=0)continue;
    const start=arm?1.035:.16,step=arm ? .073 : .079;
    const offset=arm?body+(left?0:sleeve):0;
    const index=clamp((y-start)/step,0,(arm?sleeve:body)-1.001);
    region[2*i]=offset+index;region[2*i+1]=mask;
    vertices++;
    // Track four actual skinned points around a section. This follows
    // the shoulders and kicking legs when the swimmer tips forwards.
    const nearest=Math.round(index),cy=start+nearest*step;
    for(let j=0;j<4;j++){
      const id=(nearest+offset)*4+j;
      const cx=arm?(left?-.24:.24)+(j<2?.051:-.051):(j<2?.125:-.125);
      const cz=(j%2?1:-1)*(arm ? .06 : .125);
      const distance=(x-cx)**2+8*(y-cy)**2+(z-cz)**2+.013*(1-mask);
      if(distance<best[id]){
        if(sites[id]<0)probes++;
        best[id]=distance;sites[id]=i;
      }
    }
  }
  if(!vertices)return empty;

  // Preserve all source PBR maps. Only this material uses the additional
  // vertex input and the short uniform array, on both WebGL2 and WebGPU.
  const material=new THREE.MeshStandardNodeMaterial({
    color:original.color,map:original.map,roughness:original.roughness,roughnessMap:original.roughnessMap,
    metalness:original.metalness,metalnessMap:original.metalnessMap,normalMap:original.normalMap,
    normalScale:original.normalScale.clone(),normalMapType:original.normalMapType,side:original.side,
    aoMap:original.aoMap,aoMapIntensity:original.aoMapIntensity,alphaTest:original.alphaTest,
    opacity:original.opacity,transparent:original.transparent,vertexColors:original.vertexColors,
    emissive:original.emissive,emissiveMap:original.emissiveMap,emissiveIntensity:original.emissiveIntensity,
  });
  material.name=original.name+' · tecido';
  const moisture=Array<number>(bands).fill(0);
  const values=uniformArray<'float'>(moisture,'float');
  const cloth=bufferAttribute<'vec2'>(new THREE.BufferAttribute(region,2),'vec2');
  const lo=uint(cloth.x);
  const damp=varying(mix(values.element(lo),values.element(lo.add(uint(1))),fract(cloth.x)).mul(cloth.y));
  const shade=damp.mul(.32).oneMinus();
  material.colorNode=materialColor.mul(vec4(shade,shade,shade,1));
  // Damp linen darkens and smooths a little. Leave the atlas's already
  // smooth texels alone so they cannot turn into small mirror flashes.
  material.roughnessNode=materialRoughness.sub(materialRoughness.sub(.43).max(0).mul(.19).mul(damp));
  mesh.material=material;
  let peak=0,disposed=false;
  function update(dt:number,inWater:boolean,surfaceY=0){
    if(disposed||!(dt>0)||!Number.isFinite(dt+surfaceY)||(!inWater&&peak===0))return;
    // SkinnedMesh.updateMatrixWorld refreshes bindMatrixInverse as well
    // as the bones. Without it, translating the hero is counted twice.
    if(inWater)root.updateMatrixWorld(true);
    const absorption=1-Math.exp(-8.2*dt),drying=Math.exp(-.025*dt);
    peak=0;
    for(let i=0;i<bands;i++){
      let contact=0;
      if(inWater)for(let j=4*i;j<4*i+4;j++){
        const id=sites[j];if(id<0)continue;
        mesh!.getVertexPosition(id,p).applyMatrix4(mesh!.matrixWorld);
        contact+=smoothstep(surfaceY-p.y,-.013,.025)*.42;
      }
      const target=Math.min(1,contact),last=moisture[i];
      const value=target>last?last+(target-last)*absorption:Math.max(target,(last+.45)*drying-.45);
      moisture[i]=value;peak=Math.max(peak,value);
    }
  }
  function amountAt(i:number){
    if(disposed||!Number.isInteger(i)||i<0||i>=position.count)return 0;
    const band=region[2*i],a=Math.floor(band),f=band-a;
    return region[2*i+1]*(moisture[a]*(1-f)+moisture[a+1]*f);
  }
  function diagnostics(){
    return {available:!disposed,vertices,probes,peak,hem:moisture[1],waist:moisture[11],
      chest:moisture[15],left:moisture[body+1],right:moisture[body+sleeve+1]};
  }
  function dispose(){
    if(disposed)return;
    disposed=true;
    if(mesh!.material===material)mesh!.material=original;
    material.dispose();
  }
  return {update,amountAt,diagnostics,dispose};
}
