import { Quaternion, Vector3, type BufferGeometry } from 'three/webgpu';

/** The source pile contains elongated stones balanced on a tip. Estimate
 * each centre from its welded vertices and minimise its height over a
 * supporting plane. The plane's normal determines one rigid rotation.
 * Limit tilt to 48° to keep the original face of the stone uppermost. */
function restOnBroadFace(geometry:BufferGeometry,vertices:number[],unique:number[]){
  const p=geometry.getAttribute('position');
  const centre=new Vector3(),v=new Vector3();
  for(const i of unique)centre.add(v.fromBufferAttribute(p,i));
  centre.multiplyScalar(1/unique.length);
  function height(sx:number,sz:number){
    let distance=0;
    for(const i of unique){
      const projection=(centre.x-p.getX(i))*sx+centre.y-p.getY(i)+(centre.z-p.getZ(i))*sz;
      if(projection>distance)distance=projection;
    }
    return distance/Math.sqrt(1+sx*sx+sz*sz);
  }
  const initial=height(0,0);
  let best=initial,x=0,z=0;
  for(let pass=0;pass<5;pass++){
    const cx=x,cz=z,step=.22/4**pass,n=pass===0?5:3;
    for(let ix=-n;ix<=n;ix++)for(let iz=-n;iz<=n;iz++){
      const u=cx+ix*step,w=cz+iz*step;
      if(u*u+w*w>1.1**2)continue;
      const h=height(u,w);
      if(h<best){best=h;x=u;z=w;}
    }
  }
  if(best>=initial*.96)return false;
  const q=new Quaternion().setFromUnitVectors(new Vector3(x,1,z).normalize(),new Vector3(0,1,0));
  for(const i of vertices){
    v.fromBufferAttribute(p,i).sub(centre).applyQuaternion(q).add(centre);
    p.setXYZ(i,v.x,v.y,v.z);
  }
  for(const name of ['normal','tangent']){
    const attribute=geometry.getAttribute(name);if(!attribute)continue;
    for(const i of vertices){
      v.fromBufferAttribute(attribute,i).applyQuaternion(q);
      attribute.setXYZ(i,v.x,v.y,v.z);
    }
    attribute.needsUpdate=true;
  }
  return true;
}

/** Settle the disconnected stones of the reviewed basalt cluster, not arbitrary scenery.
 * sceneryMesh() has already made a private geometry and baked its source transform.
 * UV seams duplicate vertices: weld positions only for finding connectivity, while
 * retaining every original vertex/index/normal/UV. The default only drops
 * stones along Y. Optionally settle each stone on a broad face first. */
export function settleRockIslands(geometry: BufferGeometry,options:{orient?:boolean}={}) {
  const position = geometry.getAttribute('position'), index = geometry.index;
  if (!position || position.itemSize !== 3 || position.count < 3) throw new Error('Rock geometry needs positions');
  const count = position.count, parent = Array.from({ length: count }, (_, i) => i);
  const find = (i: number): number => {
    while (parent[i] !== i) { parent[i] = parent[parent[i]]; i = parent[i]; }
    return i;
  };
  const join = (a: number, b: number) => { parent[find(b)] = find(a); };
  const weld = new Map<string, number>();
  for (let i = 0; i < count; i++) {
    const p = [position.getX(i), position.getY(i), position.getZ(i)];
    if (!p.every(Number.isFinite)) throw new Error('Rock geometry has a non-finite vertex');
    const key = p.map(v => Math.round(v * 1e5)).join(','); // 10 micrometres, below visible geometry precision.
    const other = weld.get(key);
    if (other !== undefined) join(i, other); else weld.set(key, i);
  }
  const triangles = index?.count ?? count;
  if (triangles % 3) throw new Error('Rock geometry needs triangle topology');
  for (let i = 0; i < triangles; i += 3) {
    const ids = [0, 1, 2].map(k => index ? index.getX(i + k) : i + k);
    if (ids.some(v => !Number.isInteger(v) || v < 0 || v >= count)) throw new Error('Rock geometry has an invalid index');
    join(ids[0], ids[1]); join(ids[0], ids[2]);
  }
  let reoriented=0;
  if(options.orient){
    const islands=new Map<number,{vertices:number[];unique:number[]}>();
    for(let i=0;i<count;i++){
      const key=find(i);
      if(!islands.has(key))islands.set(key,{vertices:[],unique:[]});
      islands.get(key)!.vertices.push(i);
    }
    for(const i of weld.values())islands.get(find(i))!.unique.push(i);
    for(const {vertices,unique} of islands.values())if(restOnBroadFace(geometry,vertices,unique))reoriented++;
  }
  const bottoms = new Map<number, number>();
  for (let i = 0; i < count; i++) {
    const key = find(i); bottoms.set(key, Math.min(bottoms.get(key) ?? Infinity, position.getY(i)));
  }
  let maxShift = 0;
  for (let i = 0; i < count; i++) {
    const bottom = bottoms.get(find(i))!;
    position.setY(i, position.getY(i) - bottom); maxShift = Math.max(maxShift, Math.abs(bottom));
  }
  position.needsUpdate = true;
  geometry.computeBoundingBox(); geometry.computeBoundingSphere();
  const evidence = { revision: options.orient?'rock-islands-r16':'rock-islands-r15', islands: bottoms.size, maxShift,
    ...(options.orient?{reoriented}:{}) };
  geometry.userData.grounding = evidence;
  return evidence;
}
