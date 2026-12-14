// Metric patch topology. Every shared position is sampled at the same world
// coordinates, including odd half-cells at the original town's 12 m rim.
import * as THREE from 'three/webgpu';
import type {Terrain} from './terrain.ts';
import {sceneryHeight,SCENIC_RINGS} from './galilee-land-scenery.ts';

export const HALF=15360, CORE=1536, PATCH=768, WIDTH=2*HALF/PATCH;
export const GROUP=4, FINE=12, STRIDE=18, SCENERY=3072;
export const STEPS=[12,24,48,96,192] as const;
export type Band={start:number;end:number;load:number};
export const landBands=(mobile:boolean):Band[]=>mobile?
  [{start:172,end:258,load:372},{start:580,end:855,load:1005},{start:1700,end:2250,load:2450},{start:3860,end:4920,load:5200}]:
  [{start:310,end:530,load:656},{start:1040,end:1550,load:1740},{start:2580,end:3750,load:4060},{start:5900,end:7900,load:8300}];

/** Per-installation scratch storage, with a hard CPU memory ceiling. Old
 * buffers enter this cache only after their patch or mesh has been retired.
 * Narrow size classes allow frequent LOD transitions to reuse their storage. */
export function landBuffers(mobile:boolean){
  const limit=(mobile?3:6)*1024*1024;
  const cache=new Map<number,ArrayBuffer[]>();
  let used=0,hits=0;
  function take(size:number){
    const bucket=cache.get(size);
    const buffer=bucket?.pop();
    if(!buffer)return new ArrayBuffer(size);
    used-=size;hits++;
    if(!bucket!.length)cache.delete(size);
    return buffer;
  }
  function retire(array:THREE.TypedArray){
    const size=array.byteLength;
    if(size<300||size>limit/2||size!==array.buffer.byteLength||!(array.buffer instanceof ArrayBuffer))return;
    const bucket=cache.get(size)??[];
    if(bucket.length===4)return;
    // Refresh the size class and evict the oldest complete buckets first.
    cache.delete(size);bucket.push(array.buffer);cache.set(size,bucket);used+=size;
    while(used>limit){
      const old=cache.keys().next().value!;
      used-=old*cache.get(old)!.length;
      cache.delete(old);
    }
  }
  return {take,retire,clear(){cache.clear();used=0;},stats:()=>({bytes:used,hits})};
}
type Buffers=ReturnType<typeof landBuffers>;

export interface PatchData {
  vertices:Float32Array;
  indices:Uint16Array;
  bottom:number;
  top:number;
  sides:number;
}
export interface Patch {
  id:number;
  x:number;
  z:number;
  group:number;
  level:number;
  next:number;
  data?:PatchData;
}
export type Grid=Array<Patch|undefined>;

export function landGrid():Grid{
  const grid:Grid=new Array(WIDTH*WIDTH);
  for(let row=0;row<WIDTH;row++)for(let col=0;col<WIDTH;col++){
    const x=col*PATCH-HALF,z=row*PATCH-HALF,id=row*WIDTH+col;
    if(x>=-CORE&&z>=-CORE&&x<CORE&&z<CORE)continue;
    grid[id]={x,z,id,group:Math.floor(row/GROUP)*(WIDTH/GROUP)+Math.floor(col/GROUP),level:4,next:4};
  }
  return grid;
}

export function patchDistance(tile:Patch,x:number,z:number){
  const dx=Math.max(tile.x-x,x-tile.x-PATCH,0),dz=Math.max(tile.z-z,z-tile.z-PATCH,0);
  return Math.sqrt(dx*dx+dz*dz);
}

/** Neighbours in upward-facing winding: west, south, east, north. A missing
 * interior neighbour belongs to the town. Outside the map there is no split. */
export function neighbour(tile:Patch,side:number){
  const id=tile.id;
  if(side===0)return id%WIDTH?id-1:-1;
  if(side===1)return id<WIDTH*(WIDTH-1)?id+WIDTH:-1;
  if(side===2)return id%WIDTH<WIDTH-1?id+1:-1;
  return id>=WIDTH?id-WIDTH:-1;
}

export function edgeCode(grid:Grid,tile:Patch){
  let packed=0;
  for(let side=0;side<4;side++){
    const id=neighbour(tile,side);
    if(id<0)continue;
    const delta=Math.max(0,tile.level-(grid[id]?.level??0));
    packed|=delta<<(side*3);
  }
  return packed;
}

const smooth=THREE.MathUtils.smoothstep;
const mix=(a:number,b:number,t:number)=>a+(b-a)*t;

/** Copy only the shared rim. The local mesh keeps ownership of its buffers. */
export function townRim(scene:THREE.Scene,terrain:Terrain){
  const result=new Map<number,Float32Array>();
  for(const item of scene.children){
    if(!(item instanceof THREE.Mesh))continue;
    const geo:THREE.BufferGeometry=item.geometry;
    const {position,normal,color,hillside}=geo.attributes;
    if(!position||!hillside||!normal||!color||position.count!==terrain.n**2)continue;
    if(position.getX(0)!==-CORE||position.getZ(0)!==-CORE)continue;
    for(let i=0;i<position.count;i++){
      const x=position.getX(i),z=position.getZ(i);
      if(Math.max(Math.abs(x),Math.abs(z))!==CORE)continue;
      result.set(x+z*65536,new Float32Array([
        normal.getX(i),normal.getY(i),normal.getZ(i),x/3.6,-z/3.6,
        color.getX(i),color.getY(i),color.getZ(i),
        hillside.getX(i),hillside.getY(i),hillside.getZ(i),hillside.getW(i)
      ]));
    }
    break;
  }
  return result;
}

function shade(dst:Float32Array,i:number,x:number,z:number,y:number,dx:number,dz:number,hollow:number){
  const slope2=dx*dx+dz*dz,inv=1/Math.sqrt(1+slope2),slope=Math.sqrt(slope2);
  dst[i+3]=-dx*inv;dst[i+4]=inv;dst[i+5]=-dz*inv;
  dst[i+6]=x/3.6;dst[i+7]=-z/3.6;
  // A hash of the sample coordinates, never of the patch or level.
  let seed=Math.imul(x,0x27d4eb2d)^Math.imul(z,0x85ebca6b);
  seed=Math.imul(seed^(seed>>>15),0x7feb352d);
  const patch=(seed^(seed>>>16))/2147483648;
  const grass=smooth(hollow*.64+dz*.115+.015*patch,-.036,.023);
  const rock=smooth(slope-.1*grass-.47*hollow,.115,.325);
  const high=smooth(y,110,690);
  const dry=smooth(y,1,6);
  const scale=1+patch*.065-Math.min(.18,Math.max(-.16,hollow*2.7));
  dst[i+8]=mix(.57,mix(.428-.168*grass,.115,rock*.85),dry)*scale;
  dst[i+9]=mix(.464,mix(.342-.10*grass,.091,rock*.85),dry)*scale;
  dst[i+10]=mix(.274,mix(.15-.065*grass,.075,rock*.85),dry)*scale;
  dst[i+11]=mix(mix(.19-.024*high,.054,grass),.273,rock)*scale;
  dst[i+12]=mix(mix(.13+.011*high,.08,grass),.206,rock)*scale;
  dst[i+13]=mix(mix(.071-.012*high,.035,grass),.138,rock)*scale;
  dst[i+14]=smooth(y,1.2,4.7+patch*1.6);
}

/** Normals and surface colours on the decorative profiles are recomputed
 * from radial and transverse derivatives. Simply copying the final line
 * would smear its small-scale variation for kilometres. */
function scenicVertex(dst:Float32Array,i:number,base:number,ring:number,edge:number){
  const x=dst[base],y=dst[base+1],z=dst[base+2],d=SCENIC_RINGS[ring],scale=1+d/HALF;
  const side=Math.abs(x)===HALF&&Math.abs(z)===HALF?(x<0?0:2):edge;
  const profile=sceneryHeight(ring,side,x,z);
  const slope=-(dst[base+3]*x+dst[base+5]*z)/(HALF*dst[base+4]);
  const tangent=y+Math.max(-24,Math.min(24,slope*d));
  const height=ring===0?mix(tangent,profile,.7):profile;
  const inner=ring?sceneryHeight(ring-1,side,x,z):y;
  const outer=ring+1<SCENIC_RINGS.length?sceneryHeight(ring+1,side,x,z):profile;
  const prev=d-(SCENIC_RINGS[ring-1]??0),next=(SCENIC_RINGS[ring+1]??(d+prev))-d;
  const alongX=side%2===1;
  const before=sceneryHeight(ring,side,alongX?x-96:x,alongX?z:z-96);
  const after=sceneryHeight(ring,side,alongX?x+96:x,alongX?z:z+96);
  const transverse=(after-before)/(192*scale),radial=(outer-inner)/(prev+next);
  const dx=alongX?transverse:(radial*HALF-z*transverse)/x;
  const dz=alongX?(radial*HALF-x*transverse)/z:transverse;
  const hollow=((after+before-profile*2)/(96*scale)+(outer-profile)/next-(profile-inner)/prev)*.25;
  dst[i]=x*scale;dst[i+1]=height;dst[i+2]=z*scale;
  shade(dst,i,dst[i],dst[i+2],height,dx,dz,hollow);
  dst[i+15]=0;dst[i+16]=0;dst[i+17]=1;
  return height;
}

/** Both sides of an edge use the same normal stencil and morph target, even
 * when the two cells have different sizes. At its birth resolution a point
 * is the midpoint of a coarser edge or of the SW–NE diagonal. */
export function landVertex(t:Terrain,bands:Band[],rim:ReturnType<typeof townRim>){
  const h=(x:number,z:number)=>t.heightAt(x,z);
  return function write(dst:Float32Array,i:number,x:number,z:number){
    const y=h(x,z);
    dst[i]=x;dst[i+1]=y;dst[i+2]=z;
    const boundary=Math.max(Math.abs(x),Math.abs(z))===CORE;
    const local=boundary?rim.get(x+z*65536):undefined;
    const west=h(x-24,z),east=h(x+24,z),north=h(x,z-24),south=h(x,z+24);
    if(local)dst.set(local,i+3);
    else{
      const dx=(east-west)/(Math.abs(x)===HALF?24:48),dz=(south-north)/(Math.abs(z)===HALF?24:48);
      shade(dst,i,x,z,y,dx,dz,(west+east+north+south-4*y)/96);
    }
    const gx=x/FINE,gz=z/FINE,q=gx|gz;
    const b=q&-q;
    if(boundary||b===0||b>=16){
      dst[i+15]=0;dst[i+16]=0;dst[i+17]=1;
    }else{
      const step=b*FINE,band=bands[31-Math.clz32(b)];
      const sx=(gx&b)?step:0,sz=(gz&b)?step:0;
      const parent=step===24&&sz===0?(west+east)*.5:
        step===24&&sx===0?(north+south)*.5:(h(x-sx,z+sz)+h(x+sx,z-sz))*.5;
      dst[i+15]=parent-y;dst[i+16]=band.start;dst[i+17]=band.end;
    }
  };
}

/** A regular cell has exactly the town's two triangles. Only the coarser
 * side of an interface adds edge samples. A centre fan handles arbitrary
 * power-of-two ratios and corner cells with two split sides, without skirts. */
export function makePatch(tile:Patch,sides:number,write:ReturnType<typeof landVertex>,pool:Buffers):PatchData{
  const step=STEPS[tile.level],n=PATCH/step,row=n+1;
  const split=[0,1,2,3].map(k=>1<<((sides>>>(3*k))&7));
  const extra=split.reduce((sum,count)=>sum+(count-1)*n,0);
  const corners=[0,1,2,3].filter(k=>split[k]>1&&split[(k+1)%4]>1).length;
  const centres=split.filter(count=>count>1).length*n-corners;
  const border=[tile.x===-HALF,tile.z+PATCH===HALF,tile.x+PATCH===HALF,tile.z===-HALF];
  const exterior=border.filter(Boolean).length*SCENIC_RINGS.length;
  const vertices=new Float32Array(pool.take((row*row+extra+centres+exterior*row)*STRIDE*4));
  const indices=new Uint16Array(pool.take((n*n*2+extra+centres*2+exterior*n*2)*6));
  let vi=0,ii=0,bottom=Infinity,top=-Infinity;
  function point(x:number,z:number){
    const j=vi*STRIDE;
    write(vertices,j,x,z);
    const y=vertices[j+1],other=y+vertices[j+15];
    bottom=Math.min(bottom,y,other);top=Math.max(top,y,other);
    return vi++;
  }
  // If only a neighbour changed level, its shared edge is the only new
  // information. Keep the old conservative bounds and skip the DEM stencil.
  if(tile.data){
    vi=row*row;
    vertices.set(tile.data.vertices.subarray(0,vi*STRIDE));
    bottom=tile.data.bottom;top=tile.data.top;
  }else{
    for(let z=0;z<=n;z++)for(let x=0;x<=n;x++)point(tile.x+x*step,tile.z+z*step);
  }
  function fan(mid:number,a:number,b:number,count:number,dx:number,dz:number){
    let last=a;
    for(let k=1;k<=count;k++){
      const v=k===count?b:point(vertices[a*STRIDE]+dx*k/count,vertices[a*STRIDE+2]+dz*k/count);
      indices[ii++]=mid;indices[ii++]=last;indices[ii++]=v;
      last=v;
    }
  }
  for(let z=0;z<n;z++)for(let x=0;x<n;x++){
    const a=z*row+x,b=a+1,c=a+row,d=c+1;
    const w=x===0?split[0]:1,s=z===n-1?split[1]:1,e=x===n-1?split[2]:1,u=z===0?split[3]:1;
    if(w+s+e+u===4){
      indices[ii++]=a;indices[ii++]=c;indices[ii++]=b;
      indices[ii++]=c;indices[ii++]=d;indices[ii++]=b;
    }else{
      const mid=point(tile.x+(x+.5)*step,tile.z+(z+.5)*step);
      fan(mid,a,c,w,0,step);fan(mid,c,d,s,step,0);
      fan(mid,d,b,e,0,-step);fan(mid,b,a,u,-step,0);
    }
  }
  // Match the final measured line to scenic profiles from the unused strips
  // of the same DEM tiles. Radial rings close all corners with no playable
  // space or extra draw calls beyond the surveyed square.
  for(let side=0;side<4;side++)if(border[side]){
    const start=[0,n*row,row*row-1,n][side],delta=[row,1,-row,-1][side];
    let inner=start,stride=delta;
    for(let ring=0;ring<SCENIC_RINGS.length;ring++){
      const next=vi;
      for(let k=0;k<=n;k++){
        const base=(start+k*delta)*STRIDE,a=inner+k*stride,b=vi++,i=b*STRIDE;
        const height=scenicVertex(vertices,i,base,ring,side);
        bottom=Math.min(bottom,height);top=Math.max(top,height);
        if(!k)continue;
        indices[ii++]=a;indices[ii++]=a-stride;indices[ii++]=b-1;
        indices[ii++]=a;indices[ii++]=b-1;indices[ii++]=b;
      }
      inner=next;stride=1;
    }
  }
  return {vertices,indices,bottom,top,sides};
}

function allocate(vertices:number,indices:number,pool:Buffers,wide:boolean){
  const geo=new THREE.BufferGeometry();
  const data=new THREE.InterleavedBuffer(new Float32Array(pool.take(vertices*STRIDE*4)),STRIDE);
  const add=(name:string,size:number,offset:number)=>geo.setAttribute(name,new THREE.InterleavedBufferAttribute(data,size,offset));
  add('position',3,0);add('normal',3,3);add('uv',2,6);add('color',3,8);add('hillside',4,11);add('landMorph',3,15);
  geo.setIndex(new THREE.BufferAttribute(vertices<65535&&!wide?new Uint16Array(pool.take(indices*2)):new Uint32Array(pool.take(indices*4)),1));
  geo.boundingBox=new THREE.Box3();geo.boundingSphere=new THREE.Sphere();
  return geo;
}

/** Keep sector buffers stable across most LOD changes. Reallocate on growth,
 * and shrink once a high-resolution region has left the player's vicinity.
 * Only the active prefix is uploaded, drawn and used by the raycaster. */
export function landGeometry(tiles:Patch[],pool:Buffers,previous?:THREE.BufferGeometry){
  let count=0,indices=0,bottom=Infinity,top=-Infinity;
  let minX=Infinity,minZ=Infinity,maxX=-Infinity,maxZ=-Infinity;
  for(const t of tiles){
    const d=t.data!;
    count+=d.vertices.length/STRIDE;indices+=d.indices.length;
    bottom=Math.min(bottom,d.bottom);top=Math.max(top,d.top);
    minX=Math.min(minX,t.x);minZ=Math.min(minZ,t.z);
    maxX=Math.max(maxX,t.x+PATCH);maxZ=Math.max(maxZ,t.z+PATCH);
  }
  const capacity=previous?.attributes.position.count??0;
  const reuse=previous&&count<=capacity&&indices<=previous.index!.count&&capacity<2.4*count;
  const reserve=(size:number)=>{
    if(!previous)return size;
    const unit=2**(29-Math.clz32(size));
    return Math.ceil(size*1.14/unit)*unit;
  };
  const geo=reuse?previous:allocate(reserve(count),reserve(indices),pool,previous?.index?.array.BYTES_PER_ELEMENT===4);
  const data=(geo.attributes.position as THREE.InterleavedBufferAttribute).data;
  const vertices=data.array,index=geo.index!.array;
  let v=0,j=0;
  for(const t of tiles){
    const d=t.data!;
    vertices.set(d.vertices,v*STRIDE);
    for(let i=0;i<d.indices.length;i++)index[j++]=d.indices[i]+v;
    v+=d.vertices.length/STRIDE;
  }
  geo.setDrawRange(0,indices);
  if(reuse){
    data.clearUpdateRanges();data.addUpdateRange(0,v*STRIDE);data.needsUpdate=true;
    geo.index!.clearUpdateRanges();geo.index!.addUpdateRange(0,indices);geo.index!.needsUpdate=true;
  }
  if(minX===-HALF||minZ===-HALF||maxX===HALF||maxZ===HALF){
    const ratio=1+SCENERY/HALF;
    minX=Math.min(minX,minX*ratio);minZ=Math.min(minZ,minZ*ratio);
    maxX=Math.max(maxX,maxX*ratio);maxZ=Math.max(maxZ,maxZ*ratio);
  }
  geo.boundingBox!.min.set(minX,bottom-.02,minZ);
  geo.boundingBox!.max.set(maxX,top+.02,maxZ);
  geo.boundingBox!.getBoundingSphere(geo.boundingSphere!);
  geo.userData.vertices=count;
  return geo;
}
