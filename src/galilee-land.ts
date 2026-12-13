import * as THREE from 'three/webgpu';
import type {Terrain} from './terrain.ts';
import type {GroundTextures} from './ground-surface.ts';
import {landBands,landBuffers,landGrid,landVertex,townRim,patchDistance,makePatch,landGeometry,
  edgeCode,neighbour,STEPS,CORE,FINE,PATCH,HALF,type Patch} from './galilee-land-grid.ts';
import {landSurface,roadField,type GalileeRoad} from './galilee-land-surface.ts';
export type {GalileeRoad} from './galilee-land-surface.ts';

type Point={x:number;z:number};
type Group={tiles:Patch[];mesh:THREE.Mesh<THREE.BufferGeometry,THREE.MeshStandardNodeMaterial>};

/** Install after groundMesh, in place of the former scenery-only farMesh.
 * Geometry is sampled in the same unscaled, centre-relative metres as physics.
 * Both the map textures and the existing town mesh remain caller-owned. */
export function galileeLand(scene:THREE.Scene,terrain:Terrain,maps:GroundTextures,mobile:boolean){
  if(terrain.extent!==2*HALF||terrain.size!==2*CORE||terrain.step!==FINE)
    throw Error('A malha regional requer o relevo da Galileia e a grade de Cafarnaum.');
  const root=new THREE.Group();
  root.name='Galileia • terreno regional';
  const grid=landGrid(),pool=landBuffers(mobile),bands=landBands(mobile),rim=townRim(scene,terrain);
  const write=landVertex(terrain,bands,rim);
  const tiles=grid.filter((t):t is Patch=>!!t),groups=new Map<number,Group>();
  let roads:ReturnType<typeof roadField>=null;
  let material:THREE.MeshStandardNodeMaterial|null=landSurface(maps,roads);
  let x=0,z=0,disposed=false,changes=0,rebuilt=0,frames=0,selected=0;
  let queued:Patch[]=[],cursor=0;
  const touched=new Set<Patch>(),dirty=new Set<number>();
  function level(distance:number){
    for(let i=0;i<bands.length;i++)if(distance<bands[i].load)return i;
    return bands.length;
  }
  const sections=new Map<number,Patch[]>();
  for(const tile of tiles){
    tile.level=tile.next=level(patchDistance(tile,0,0));
    if(!sections.has(tile.group))sections.set(tile.group,[]);
    sections.get(tile.group)!.push(tile);
  }
  for(const tile of tiles)tile.data=makePatch(tile,edgeCode(grid,tile),write,pool);
  for(const [id,list] of sections){
    const mesh=new THREE.Mesh(landGeometry(list,pool),material);
    mesh.name='Galileia • setor '+id;mesh.receiveShadow=true;
    mesh.castShadow=list.some(t=>t.level<=1);
    groups.set(id,{tiles:list,mesh});
    root.add(mesh);
  }
  scene.add(root);

  function change(tile:Patch){
    const old=tile.level;
    tile.level=tile.next;
    if(old===tile.level)return;
    changes++;
    touched.add(tile);
    dirty.add(tile.group);
    if(tile.data){pool.retire(tile.data.vertices);pool.retire(tile.data.indices);}
    tile.data=undefined;
    for(let k=0;k<4;k++){
      const other=grid[neighbour(tile,k)];
      if(other)touched.add(other);
    }
  }
  function commit(){
    if(!touched.size)return;
    for(const tile of touched){
      const sides=edgeCode(grid,tile);
      if(tile.data?.sides===sides)continue;
      const old=tile.data;
      tile.data=makePatch(tile,sides,write,pool);
      if(old){pool.retire(old.vertices);pool.retire(old.indices);}
      dirty.add(tile.group);
      rebuilt++;
    }
    // Replace both sides of each changed interface before the frame renders.
    for(const id of dirty){
      const {mesh,tiles}=groups.get(id)!;
      const previous=mesh.geometry;
      mesh.geometry=landGeometry(tiles,pool,previous);
      mesh.castShadow=tiles.some(t=>t.level<=1);
      if(previous!==mesh.geometry){
        previous.dispose();
        pool.retire(previous.attributes.position.array);pool.retire(previous.index!.array);
      }
    }
    touched.clear();dirty.clear();
  }
  function select(p:Point){
    x=p.x;z=p.z;selected++;
    queued=[];cursor=0;
    for(const tile of tiles){
      const d=patchDistance(tile,x,z);
      tile.next=level(d);
      if(tile.next===tile.level)continue;
      if(tile.next>tile.level&&d<bands[tile.level].load+96)continue;
      // A jump to a distant settlement still gives the player exact contact
      // before the first frame. Walking preloads this band well in advance.
      // Consecutive jumps can replace the queue before it reaches its tail.
      // Retire abandoned fine patches that skipped a complete LOD band now,
      // so they cannot accumulate at every previously visited destination.
      if(d<160||(tile.level<2&&tile.next>=tile.level+2)){change(tile);continue;}
      queued.push(tile);
    }
    const priority=(tile:Patch)=>{
      const d=patchDistance(tile,x,z);
      if(tile.next<tile.level)return d;
      return tile.next>=tile.level+2?-d:100000-d;
    };
    queued.sort((a,b)=>priority(a)-priority(b));
  }
  function update(p:Point){
    if(disposed||!Number.isFinite(p.x)||!Number.isFinite(p.z))return;
    frames++;
    if((x-p.x)**2+(z-p.z)**2>=16**2)select(p);
    // The queue holds one current target per patch. Spread work over frames;
    // a stationary viewpoint does no terrain work once it has settled.
    let budget=mobile?550:980;
    while(cursor<queued.length){
      const tile=queued[cursor];
      const cost=(PATCH/STEPS[tile.next]+1)**2;
      if(touched.size&&cost>budget)break;
      change(tile);cursor++;budget-=cost;
    }
    commit();
  }
  function setRoads(lines:readonly GalileeRoad[]){
    if(disposed||!material)return null;
    const field=roadField(lines,mobile);
    if(!field&&!roads)return null;
    const next=landSurface(maps,field),old=material;
    roads=field;material=next;
    for(const {mesh} of groups.values())mesh.material=next;
    old.dispose();
    return field;
  }
  function diagnostics(){
    const levels=STEPS.map(step=>({step,patches:0}));
    let triangles=0,vertices=0,bytes=0,stagingBytes=0;
    for(const tile of tiles)if(tile.data){
      levels[tile.level].patches++;
      stagingBytes+=tile.data.vertices.byteLength+tile.data.indices.byteLength;
    }
    for(const {mesh} of groups.values()){
      const geo=mesh.geometry;
      triangles+=geo.drawRange.count/3;
      vertices+=geo.userData.vertices;
      bytes+=geo.attributes.position.array.byteLength+geo.index!.array.byteLength;
    }
    return {size:2*HALF,inner:2*CORE,mobile,levels,sectors:groups.size,rim:rim.size,
      triangles,vertices,geometryBytes:bytes,stagingBytes,pool:pool.stats(),frames,selections:selected,changes,rebuilt,
      pending:queued.length-cursor,roads:roads?{segments:roads.segments,pages:roads.pages,
        bytes:roads.bytes,metresPerTexel:roads.step}:null,disposed};
  }
  function dispose(){
    if(disposed)return;
    disposed=true;root.removeFromParent();
    for(const {mesh} of groups.values())mesh.geometry.dispose();
    material?.dispose();material=null;roads=null;
    for(const tile of tiles)tile.data=undefined;
    root.clear();groups.clear();rim.clear();pool.clear();queued=[];cursor=0;
  }
  return {update,setRoads,diagnostics,dispose};
}
