import {Box3,Group,InstancedMesh,Matrix4,Sphere,type Mesh} from 'three/webgpu';

/** A single island-sized sphere can submit the whole rock field behind
 * the camera. Keep a small reusable pool of spatially coherent ranges so
 * every camera (including reflections and the sun) culls independently.
 * Slots hold original transforms, never simplified or rounded positions. */
export function rockBatches(root:Group,source:Mesh,cell:number,name:string,cast:boolean){
  const batches:InstancedMesh[]=[],cells=new Map<number,Matrix4[]>();
  const bounds=new Box3(),piece=new Box3();
  const geometry=source.geometry;
  if(!geometry.boundingBox)geometry.computeBoundingBox();
  function put(m:Matrix4){
    const a=m.elements,key=Math.floor(a[12]/cell)+65536*Math.floor(a[14]/cell);
    let list=cells.get(key);
    if(!list)cells.set(key,list=[]);
    list.push(m);
  }
  function flush(){
    let slot=0;
    // Eight clusters per draw at most. A dense cell may need a second
    // draw, but a long journey cannot allocate a pool per visited tile.
    const capacity=8;
    for(const list of cells.values())for(let start=0;start<list.length;start+=capacity){
      let batch=batches[slot++];
      if(!batch){
        batch=new InstancedMesh(geometry,source.material,capacity);
        batch.name=name;batch.receiveShadow=true;batch.castShadow=cast;
        batch.boundingSphere=new Sphere();
        batches.push(batch);root.add(batch);
      }
      batch.count=Math.min(capacity,list.length-start);
      batch.visible=true;bounds.makeEmpty();
      for(let i=0;i<batch.count;i++){
        const matrix=list[start+i];
        batch.setMatrixAt(i,matrix);
        bounds.union(piece.copy(geometry.boundingBox!).applyMatrix4(matrix));
      }
      bounds.expandByScalar(.002).getBoundingSphere(batch.boundingSphere!);
      const a=batch.instanceMatrix;
      a.clearUpdateRanges();a.addUpdateRange(0,batch.count*16);a.needsUpdate=true;
    }
    cells.clear();
    for(;slot<batches.length;slot++){
      const b=batches[slot];b.visible=false;b.count=0;
    }
  }
  return {put,flush};
}
