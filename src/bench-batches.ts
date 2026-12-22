import * as THREE from 'three/webgpu';

/** One explicit debug sample. Count mesh submissions in camera space before
 * occlusion and compare the draw bounds with each instance's own sphere.
 * This estimates wasted geometry, not GPU time or postprocessing work. */
export function meshBatches(scene:THREE.Scene,camera:THREE.Camera){
  const planes=new THREE.Frustum().setFromProjectionMatrix(
    new THREE.Matrix4().multiplyMatrices(camera.projectionMatrix,camera.matrixWorldInverse),
    camera.coordinateSystem,camera.reversedDepth);
  const matrix=new THREE.Matrix4(),bounds=new THREE.Sphere();
  const list:{label:string;triangles:number;instances:number;inside:number;shadow:boolean}[]=[];
  scene.traverseVisible(o=>{
    if(!(o instanceof THREE.Mesh)||!o.layers.test(camera.layers))return;
    const geo=o.geometry;
    if(!geo?.attributes.position||o.frustumCulled&&!planes.intersectsObject(o))return;
    const n=o instanceof THREE.InstancedMesh?o.count:1;
    if(!n)return;
    const size=geo.index?.count??geo.attributes.position.count;
    const triangles=n*Math.floor(Math.min(size-geo.drawRange.start,geo.drawRange.count)/3);
    let inside=n;
    if(o instanceof THREE.InstancedMesh){
      if(!geo.boundingSphere)geo.computeBoundingSphere();
      inside=0;
      for(let i=0;i<n;i++){
        o.getMatrixAt(i,matrix);matrix.premultiply(o.matrixWorld);
        if(planes.intersectsSphere(bounds.copy(geo.boundingSphere!).applyMatrix4(matrix)))inside++;
      }
    }
    const label=o.name||geo.name||o.parent?.name||o.type+' #'+o.id;
    list.push({label,triangles,instances:n,inside,shadow:o.castShadow});
  });
  return list.sort((a,b)=>b.triangles-a.triangles);
}
