import * as THREE from 'three/webgpu';
import {nearbyCapacity} from './nearby-capacity.ts';
import {attribute,diffuseColor,normalWorld,positionLocal,uniform,vec3} from 'three/tsl';
import {textures} from './grove-textures.ts';
import type {Terrain} from './terrain.ts';
import type {Trail} from './galilee-grove-trails.ts';
import type {Obstacle,Segment} from './world-layout.ts';
import {plantVillage,type Plant} from './grove-layout.ts';
import {smallPlant,treeMeshes,type Understory} from './grove-shapes.ts';

function materials(low:boolean){
  const clock=uniform(0),pending:Promise<void>[]=[];
  // Albedo and tangent-space normal remain separate so the latter is linear.
  function load(key:typeof textures[number][0],w:number){
    const width=low?w/2:w;
    const spec=textures.find(s=>s[0]===key&&s[1]===width)!;
    const map=new THREE.Texture();
    if(typeof document!=='undefined'){
      const root=import.meta.env.BASE_URL+'grove/';
      const loader=new THREE.ImageLoader();
      pending.push(loader.loadAsync(root+spec[2]).catch(()=>{
        const fallback=textures.find(s=>s[0]===key&&s[1]!==width)!;
        return loader.loadAsync(root+fallback[2]);
      }).then(image=>{map.image=image;map.needsUpdate=true;}));
    }
    map.name=spec[0];
    if(!key.endsWith('-normal'))map.colorSpace=THREE.SRGBColorSpace;
    if(key!=='leaf')map.wrapS=map.wrapT=THREE.RepeatWrapping;
    map.anisotropy=low?2:4;
    return map;
  }
  const leaf=load('leaf',2048);
  function trunk(key:'olive'|'palm',w:number){
    const bark=new THREE.MeshStandardMaterial({
      map:load(`${key}-colour`,w),normalMap:load(`${key}-normal`,w),
      normalScale:new THREE.Vector2(.72,.72),vertexColors:true,roughness:.924,
    });
    bark.name=key+'-bark';
    return bark;
  }
  function foliage(near:boolean){
    const m=new THREE.MeshStandardNodeMaterial({map:leaf,vertexColors:true,side:THREE.DoubleSide,
      alphaTest:near?.36:.235,roughness:.82,metalness:0});
    m.name=near?'leaf-sprays':'distant-sprays';
    // Approximate filtered daylight on the lower sides of leaf sprays. The
    // underlying leaf colour keeps veins, shadows and amber frond tips intact.
    m.emissiveNode=diffuseColor.rgb.mul(normalWorld.y.negate().max(0).mul(.17).add(.045));
    if(near){
      // positionLocal already contains the instance transform in this node.
      // The same game clock drives all generations of branches and grasses.
      const x=positionLocal.x,z=positionLocal.z;
      const swell=x.mul(.27).add(z.mul(.31)).add(clock.mul(1.34)).sin();
      const wave=x.mul(1.44).sub(z.mul(2.82)).add(clock.mul(3.32)).sin();
      const flutter=x.mul(5.46).add(z.mul(8.51)).sub(clock.mul(6.58)).sin();
      const gust=swell.mul(.55).add(wave.mul(.29)).add(flutter.mul(.11)).add(.48);
      const movement=vec3(gust,wave.mul(.13),gust.mul(.5).add(wave.mul(.25)));
      m.positionNode=positionLocal.add(movement.mul(attribute('sway','float')));
    }
    return m;
  }
  const olive=trunk('olive',1024),palm=trunk('palm',512);
  const close=foliage(true),far=foliage(false);
  return {olive,palm,close,far,clock,ready:Promise.all(pending)};
}

type Band={
  range:number;retain:number;draws:THREE.InstancedMesh[];shadow:boolean;
  active:Uint32Array;count:number;incoming:Uint32Array;arrivals:number;
};
const hysteresis=1.5;
function band(range:number,shadow:boolean,...draws:THREE.InstancedMesh[]):Band{
  const capacity=draws[0].instanceMatrix.count;
  return {range:range**2,retain:(range+hysteresis)**2,draws,shadow,
    active:new Uint32Array(capacity),count:0,incoming:new Uint32Array(capacity),arrivals:0};
}

/** On a grid of cells two visibility radii wide, a plant can be seen from
 * at most four cells. Count all four conservatively, including empty cells
 * between plants. This bounds the size of the instancing buffer even on a
 * teleport to the densest stand. */
function capacity(plants:Plant[],range:number){
  if(plants.length<=350)return Math.max(plants.length,1);
  const cells=new Map<number,number>(),r=range+hysteresis;
  let size=1;
  for(const p of plants){
    const x=Math.floor((p.x+r)/(2*r)),z=Math.floor((p.z+r)/(2*r));
    for(let i=x-1;i<=x;i++)for(let j=z-1;j<=z;j++){
      const id=i+j*65536,n=(cells.get(id)??0)+1;
      cells.set(id,n);if(n>size)size=n;
    }
  }
  return size;
}

/** Reuse slots and their previous-frame transforms. Arrivals first fill
 * empty slots, then append. If fewer plants arrive than leave, fill holes
 * from the back. The other meshes stay in place in the GPU buffer. */
function compact(b:Band,level:number,levels:Uint8Array,packed:Float32Array){
  const buffer=b.draws[0].instanceMatrix,out=buffer.array;
  let n=b.count,first=n,last=-1;
  function place(i:number,id:number){
    b.active[i]=id;
    if(i<first)first=i;if(i>last)last=i;
    for(let k=0;k<16;k++)out[16*i+k]=packed[16*id+k];
  }
  for(let i=0;i<n;i++){
    if(levels[b.active[i]]===level)continue;
    if(b.arrivals)place(i,b.incoming[--b.arrivals]);
    else{
      while(n>i&&levels[b.active[n-1]]!==level)n--;
      if(n>i)place(i,b.active[--n]);
    }
  }
  while(b.arrivals)place(n++,b.incoming[--b.arrivals]);
  if(last>=first){
    // Culling can skip several uploads. Earlier moves in surviving slots
    // must reach the GPU too, even if this step only appends one plant.
    let start=first*16,end=(last+1)*16;
    for(const r of buffer.updateRanges){
      start=Math.min(start,r.start);end=Math.max(end,r.start+r.count);
    }
    buffer.clearUpdateRanges();buffer.addUpdateRange(start,end-start);buffer.needsUpdate=true;
  }
  if(n!==b.count||last>=0||b.draws[0].count!==n){
    b.count=n;
    for(const m of b.draws){
      m.count=n;m.visible=n>0;
      if(n)m.computeBoundingSphere();
    }
  }
}

/** Trunk and foliage share the same instancing buffer. */
function layers(name:string,plants:Plant[],bands:Band[]){
  const pool=new THREE.Group();pool.name='grove-'+name;
  const packed=new Float32Array(plants.length*16);
  const basis=new THREE.Matrix4();
  for(let i=0;i<plants.length;i++){
    const p=plants[i],c=Math.cos(p.angle)*p.size,s=Math.sin(p.angle)*p.size;
    basis.set(c,0,s,p.x,0,p.height,0,p.y,-s,0,c,p.z,0,0,0,1).toArray(packed,i*16);
  }
  for(const b of bands){
    const buffer=b.draws[0].instanceMatrix;
    for(const m of b.draws){
      m.instanceMatrix=buffer;m.count=0;m.visible=false;
      m.receiveShadow=true;m.castShadow=b.shadow;m.name=m.geometry.name;
      pool.add(m);
    }
  }
  const levels=new Uint8Array(plants.length).fill(bands.length);
  let lastX=Infinity,lastZ=Infinity;
  pool.userData.update=(x:number,z:number)=>{
    if((x-lastX)**2+(z-lastZ)**2<5)return;
    lastX=x;lastZ=z;
    for(let i=0;i<plants.length;i++){
      const p=plants[i],d2=(x-p.x)**2+(z-p.z)**2;
      const previous=levels[i];
      let next=0;
      while(next<bands.length&&d2>bands[next].range)next++;
      if(previous===next||(previous<next&&d2<=bands[previous].retain))continue;
      levels[i]=next;
      if(next<bands.length){
        const b=bands[next];
        b.incoming[b.arrivals++]=i;
      }
    }
    for(let i=0;i<bands.length;i++)compact(bands[i],i,levels,packed);
  };
  return pool;
}

export function grove(t:Terrain,streets:Segment[],obstacles:Obstacle[],low:boolean,lanes?:readonly Trail[]){
  const {groups,treeSpots,treeBlocked,trunks,rockSite}=plantVillage(t,streets,obstacles,low,lanes);
  const maps=materials(low),pools:THREE.Group[]=[];
  for(const kind of ['olive','wild','palm'] as const){
    const plants=groups[kind],trunk=kind==='palm'?maps.palm:maps.olive;
    const bands=(['detail','lane','ridge'] as const).map((tier,k)=>{
      const {bark,leaves}=treeMeshes(kind,tier);
      const range=(low?[20,63,350]:[32,105,620])[k];
      // Both trunk and foliage bind this many transforms. Spend nine
      // counts per tree here, keeping the four-cell bound for dense grass.
      const slots=Math.max(1,nearbyCapacity(plants,range+hysteresis));
      return band(range,k===0,
        new THREE.InstancedMesh(bark,trunk,slots),
        new THREE.InstancedMesh(leaves,k===0?maps.close:maps.far,slots));
    });
    pools.push(layers(kind,plants,bands));
  }
  function make(kind:Understory,detail:number,lane:number){
    const plants=groups[kind];
    const near=new THREE.InstancedMesh(smallPlant(kind,'detail'),maps.close,capacity(plants,detail));
    const far=new THREE.InstancedMesh(smallPlant(kind,'lane'),maps.far,capacity(plants,lane));
    const cast=kind==='bush'||kind==='reed';
    pools.push(layers(kind,plants,[band(detail,cast,near),band(lane,false,far)]));
  }
  make('bush',low?17:29,low?73:135);
  make('reed',low?23:40,low?96:165);
  make('grass',low?11:23,low?30:61);
  make('herb',low?9:18,low?28:50);
  const update=(t:number)=>{if(Number.isFinite(t))maps.clock.value=t;};
  const counts={trees:treeSpots.length,palms:groups.palm.length,bushes:groups.bush.length,reeds:groups.reed.length,
    grassTufts:groups.grass.length+groups.herb.length};
  return {pools,treeSpots,treeBlocked,trunks,rockSite,update,counts,ready:maps.ready};
}
