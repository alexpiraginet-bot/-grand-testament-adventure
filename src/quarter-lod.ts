import * as THREE from 'three/webgpu';
import {Faces,tint} from './village-geometry.ts';
import {WALL,type Dwelling} from './dwelling-plan.ts';
import {buildCourts,housePalette,type CourtMesh} from './quarter-house.ts';
import type {Vec2} from './missions.ts';

type Shell={group:THREE.Group;triangles:number};
type Cell={homes:Dwelling[];minX:number;maxX:number;minZ:number;maxZ:number;
  district:number;full:Shell|null;near:boolean;far:boolean;distance:number;bytes:number};

const span=29;
const districtSpan=4;
const maxBatch=5;

/** The counter measures resident typed arrays, including the immutable
 * source indices of the far pass. A shared material or instance contributes
 * only its own buffers. No inferred texture, driver or GPU costs. */
export function bufferBytes(root:THREE.Object3D){
  const storage=new Set<ArrayBufferLike>();
  root.traverse(obj=>{
    const mesh=obj as THREE.InstancedMesh;
    if(!mesh.isMesh)return;
    for(const attribute of [mesh.geometry.index,...Object.values(mesh.geometry.attributes),
      mesh.instanceMatrix,mesh.instanceColor]){
      if(attribute)storage.add(attribute.array.buffer);
    }
  });
  let sum=0;for(const b of storage)sum+=b.byteLength;
  return sum;
}

function cellsOf(homes:Dwelling[]){
  const bins=new Map<number,Dwelling[]>();
  for(const h of homes){
    const id=Math.floor(h.plan.x/span)*65536+Math.floor(h.plan.z/span);
    const bin=bins.get(id)??[];
    bin.push(h);bins.set(id,bin);
  }
  const cells:Cell[]=[];
  const split=(list:Dwelling[])=>{
    const xx=list.map(h=>h.plan.x),zz=list.map(h=>h.plan.z);
    const minX=Math.min(...xx),maxX=Math.max(...xx),minZ=Math.min(...zz),maxZ=Math.max(...zz);
    if(list.length>maxBatch){
      const axis=maxX-minX>maxZ-minZ?'x':'z';
      list.sort((a,b)=>a.plan[axis]-b.plan[axis]);
      const n=Math.ceil(list.length*.5);
      split(list.slice(0,n));split(list.slice(n));return;
    }
    const width=span*districtSpan;
    const district=Math.floor(minX/width)*65536+Math.floor(minZ/width);
    cells.push({homes:list,minX,maxX,minZ,maxZ,district,full:null,near:false,far:false,distance:Infinity,bytes:0});
  };
  for(const bin of bins.values())split(bin);
  return cells;
}

// Keep the court genuinely open at street-to-hill scale. The distant shell
// contributes only the exposed planes, with a dark return behind each coping.
// Reuse the sector's earth pass for roof clay, paving and wall plaster.
function silhouette(stone:Faces,earth:Faces,h:Dwelling){
  const b=h.plan,d=b.d/2,w=b.w/2,side=w-WALL;
  const front=h.walls.find(p=>p.z===h.gate.z)!.top+.099;
  const roof=h.roofs[0],edge=roof.z+roof.d/2,top=roof.top,lip=top+.235;
  const {r,rock,plaster,uniform}=housePalette(h);
  stone.setFrame(b,r());r();earth.setFrame(b,r());
  const clay=tint(0xe0c098,uniform),base=-b.foundation;
  const wall=(x:number,z:number,X:number,Z:number,lo:number,hi:number,inside=false)=>{
    const dx=X-x,dist=Math.abs(dx)+Math.abs(Z-z);
    stone.quad([x,lo,z],[X,lo,Z],[X,hi,Z],[x,hi,z],rock,dist,hi-lo,
      dx?x*Math.sign(dx):z*Math.sign(Z-z),lo,inside?[.34,.34,.74,.74]:[.42,.42,1,1]);
  };
  const slab=(f:Faces,x:number,X:number,z:number,Z:number,y:number,col:THREE.Color,light?:number[])=>{
    f.quad([x,y,Z],[X,y,Z],[X,y,z],[x,y,z],col,X-x,Z-z,x,-Z,light);
  };
  // Fit surviving plaster between the lower stone course and the roof.
  // Adjacent strips avoid coplanar faces flickering in long shots.
  const outside=(s:number,hi:number,stop:number,rendered:boolean)=>{
    const a=-w*s,b=w*s,z=d*s;
    if(!rendered){wall(a,z,b,z,base,hi);return;}
    const low=.376+.101*(h.id%4);
    wall(a,z,b,z,base,low);
    wall(a,z,b,z,stop,hi);
    earth.quad([a,low,z],[b,low,z],[b,stop,z],[a,stop,z],plaster,2*w,stop-low,-w,low,[.8,.8,.93,.93]);
  };
  const dressed=h.id%5===0||h.id%5===3;
  outside(1,front,front-.099,dressed||h.id%5===1);
  wall(side,d-WALL,-side,d-WALL,0,front,true);
  slab(stone,-w,w,d-WALL,d,front,rock);
  outside(-1,lip,b.h,dressed);
  wall(-side,edge,side,edge,0,top,true);
  wall(-w+.236,-d+.236,w-.236,-d+.236,top,lip,true);
  slab(stone,-w,w,-d,-d+.236,lip,rock);
  for(const s of [-1,1]){
    const outer=w*s,inner=side*s,cap=(w-.236)*s;
    const vertical=(x:number,z:number,Z:number,y:number,Y:number,inside=false)=>{
      const [a,c]=(s===1)!==inside?[Z,z]:[z,Z];
      wall(x,a,x,c,y,Y,inside);
    };
    vertical(outer,-d,edge,base,lip);
    vertical(outer,edge,d,base,front);
    vertical(cap,-d+.236,edge,top,lip,true);
    vertical(inner,edge,d-WALL,0,front,true);
    wall(s<0?outer:inner,edge,s<0?inner:outer,edge,front,top);
    wall(s<0?outer:cap,edge,s<0?cap:outer,edge,top,lip);
    slab(stone,Math.min(cap,outer),Math.max(cap,outer),-d+.236,edge,lip,rock);
    slab(stone,Math.min(inner,outer),Math.max(inner,outer),edge,d-WALL,front,rock);
  }
  slab(earth,-w+.236,w-.236,-d+.236,edge,top,clay,[.95,.95,.72,.72]);
  slab(earth,-side,side,edge,d-WALL,0,tint(0xb89b7b),[.78,.78,.51,.51]);
  if(h.roofs[1]){
    const porch=h.roofs[1],x=porch.x-porch.w/2,X=porch.x+porch.w/2,Z=porch.z+porch.d/2;
    slab(earth,x,X,edge,Z,porch.top,clay,[1,1,.73,.73]);
    const ix=porch.x<0?X:x;
    wall(ix,porch.x<0?Z:edge,ix,porch.x<0?edge:Z,porch.bottom,porch.top,true);
    wall(x,Z,X,Z,porch.bottom,porch.top);
    const p=h.posts[0];
    wall(p.x-.071,p.z,p.x+.071,p.z,0,p.top,true);
    wall(p.x,p.z-.071,p.x,p.z+.071,0,p.top,true);
  }
  for(const o of h.openings){
    if(o.kind==='passage')continue;
    const s=Math.sign(o.z),a=o.x-s*o.width/2,c=o.x+s*o.width/2,z=s*(d+.043);
    const col=tint(o.kind==='gate'?0x543d2c:0x342a22);
    stone.quad([a,o.bottom,z],[c,o.bottom,z],[c,o.top,z],[a,o.top,z],col,o.width,o.top-o.bottom,a*s,o.bottom);
    if(s<0)continue;
    stone.quad([a-.12,o.top,z],[c+.12,o.top,z],[c+.12,o.top+.139,z],[a-.12,o.top+.139,z],
      tint(0x392e27),o.width+.24,.139,a-.12,o.top);
  }
  const step=h.steps[0];
  if(step){
    const length=h.steps.length*step.d,x=h.gate.x-step.w/2,X=x+step.w,Z=d+length;
    // Follow the slope from the sill to the lowest tread at a distance.
    // The detailed mesh still models every riser.
    const toe=h.steps[h.steps.length-1].top,base=step.bottom;
    stone.quad([x,toe,Z],[X,toe,Z],[X,0,d],[x,0,d],rock,step.w,length);
    wall(x,Z,X,Z,base,toe);
    stone.quad([x,base,d],[x,base,Z],[x,toe,Z],[x,0,d],rock,length,-base);
    stone.quad([X,base,Z],[X,base,d],[X,0,d],[X,toe,Z],rock,length,-base);
  }
}

// A whole district shares these static buffers. Distant wall normals and
// basalt tints fit in normalized bytes. Plaster can be brighter than white
// in linear space so its colour stays float, as do metric UVs and positions.
function packSurface(g:THREE.BufferGeometry,stone:boolean){
  const normal=g.getAttribute('normal').array,n=new Int8Array(normal.length);
  for(let i=0;i<n.length;i++)n[i]=Math.round(normal[i]*127);
  g.setAttribute('normal',new THREE.BufferAttribute(n,3,true));
  if(!stone)return;
  const color=g.getAttribute('color').array,rgb=new Uint8Array(color.length);
  for(let i=0;i<rgb.length;i++)rgb[i]=Math.round(Math.min(1,color[i])*255);
  g.setAttribute('color',new THREE.BufferAttribute(rgb,3,true));
}

function distant(cells:Cell[],parent:THREE.Group,rock:THREE.Material,plaster:THREE.Material){
  const bins=new Map<number,Cell[]>();
  for(const c of cells){
    const list=bins.get(c.district)??[];list.push(c);bins.set(c.district,list);
  }
  let bytes=0,triangles=0;
  const painters:(()=>number)[]=[];
  for(const members of bins.values()){
    const stone=new Faces(2.16),earth=new Faces(2.05);
    const sections=members.map(c=>{
      const a=stone.triangles*3,b=earth.triangles*3;
      for(const h of c.homes)silhouette(stone,earth,h);
      return {c,stone:[a,stone.triangles*3],earth:[b,earth.triangles*3],last:false};
    });
    const layers=([['stone',stone,rock],['earth',earth,plaster]] as const).flatMap(([key,f,m])=>{
      if(!f.triangles)return [];
      triangles+=f.triangles;
      const mesh=f.add(parent,m,'Quarteirões distantes / '+key,false);
      const geometry=mesh.geometry,index=geometry.getIndex()!;
      packSurface(geometry,key==='stone');
      const original=index.array.slice();
      bytes+=original.byteLength+bufferBytes(mesh);
      // A dynamic hint would resend the full index on every full refresh.
      // Only sector changes below require an upload.
      mesh.visible=false;geometry.setDrawRange(0,0);
      return [{key,mesh,index,original}];
    });
    let count=0;
    painters.push(()=>{
      if(!sections.some(s=>s.c.far!==s.last))return count;
      count=0;
      for(const {key,mesh,index,original} of layers){
        let n=0;
        for(const s of sections){
          s.last=s.c.far;
          if(!s.last)continue;
          const [first,last]=s[key];
          if(last===first)continue;
          index.array.set(original.subarray(first,last),n);n+=last-first;
        }
        mesh.visible=n>0;mesh.geometry.setDrawRange(0,n);count+=n/3;
        if(!n)continue;
        index.clearUpdateRanges();index.addUpdateRange(0,n);index.needsUpdate=true;
      }
      return count;
    });
  }
  return {bytes,triangles,sync:()=>painters.reduce((n,draw)=>n+draw(),0)};
}

/** A bounded ring around the current player or photo position. Enter and
 * leave thresholds differ, preventing rebuilds if the camera crosses a cell
 * edge repeatedly. Newly reachable sectors are prepared during idle time.
 * A teleport always receives a complete neighbourhood in that frame. */
export function streetSectors(homes:Dwelling[],parent:THREE.Group,mobile:boolean,
  rock:THREE.Material,plaster:THREE.Material,assemble:(parts:CourtMesh[])=>Shell){
  const cells=cellsOf(homes);
  const far=distant(cells,parent,rock,plaster);
  const enter=mobile?23:36,exit=enter+4,prefetch=exit+14,maximum=mobile?320:670;
  const limit=mobile?20:32;
  const stats={sectors:cells.length,near:0,distant:0,highDetail:0,detailedDoors:0,
    visibleTriangles:0,resident:0,residentTriangles:far.triangles,bufferBytes:far.bytes,evictions:0,
    preparedInWorker:0,immediateBuilds:0,workerEnabled:false};
  const resident=new Set<Cell>();
  let working:Cell|null=null,steps:ReturnType<typeof buildCourts>|null=null;
  const load=(cell:Cell,immediate:boolean)=>{
    if(cell.full)return true;
    if(immediate)stats.immediateBuilds++;
    if(working!==cell||!steps){
      working=cell;steps=buildCourts(cell.homes);
    }
    let result=steps.next();
    while(immediate&&!result.done)result=steps.next();
    if(!result.done)return false;
    working=null;steps=null;
    install(cell,result.value);
    return true;
  };
  const install=(cell:Cell,parts:CourtMesh[])=>{
    const batch=assemble(parts);cell.full=batch;
    cell.bytes=bufferBytes(batch.group);
    stats.residentTriangles+=batch.triangles;stats.bufferBytes+=cell.bytes;
    batch.group.visible=cell.near;parent.add(batch.group);
    resident.add(cell);stats.resident=resident.size;
  };
  const prune=()=>{
    if(resident.size<=limit)return;
    const cold=[...resident].filter(c=>!c.near).sort((a,b)=>b.distance-a.distance);
    for(const cell of cold){
      if(resident.size<=limit)break;
      const {group,triangles}=cell.full!;
      parent.remove(group);
      group.traverse(child=>{if((child as THREE.Mesh).isMesh)(child as THREE.Mesh).geometry.dispose();});
      stats.residentTriangles-=triangles;stats.bufferBytes-=cell.bytes;
      resident.delete(cell);cell.full=null;cell.bytes=0;
      stats.resident=resident.size;stats.evictions++;
    }
  };

  let pending:Cell[]=[];
  const prepareOne=()=>{
    const next=pending[0];
    if(next&&load(next,false)){pending.shift();prune();}
  };
  // One transferable response in flight. A late response after a
  // teleport must not overwrite a newly built sector or displace the player.
  let scheduled=false,worker:Worker|null=null,inFlight:Cell|null=null;
  let local=typeof Worker==='undefined'||typeof location==='undefined'||location.protocol==='file:';
  const useLocal=()=>{
    local=true;worker?.terminate();worker=null;stats.workerEnabled=false;
    if(inFlight&&!inFlight.full&&inFlight.distance<prefetch)pending.unshift(inFlight);
    inFlight=null;schedule();
  };
  function schedule(){
    if(scheduled||inFlight||!pending.length)return;
    if(!local){
      try{
        if(!worker){
          worker=new Worker(new URL('./quarter-worker.ts',import.meta.url),{type:'module',name:'Cafarnaum'});
          stats.workerEnabled=true;
          worker.onerror=event=>{event.preventDefault();useLocal();};
          worker.onmessageerror=useLocal;
          worker.onmessage=(event:MessageEvent<CourtMesh[]>)=>{
            const cell=inFlight;inFlight=null;
            if(cell&&!cell.full&&cell.distance<prefetch){
              install(cell,event.data);stats.preparedInWorker++;prune();
            }
            schedule();
          };
        }
        inFlight=pending.shift()!;
        worker.postMessage(inFlight.homes);
      }catch{useLocal();}
      return;
    }
    if(typeof requestIdleCallback!=='function')return;
    scheduled=true;
    requestIdleCallback(time=>{
      scheduled=false;
      if(time.timeRemaining()>2||time.didTimeout)prepareOne();
      schedule();
    },{timeout:80});
  }
  parent.addEventListener('removed',()=>{
    pending=[];inFlight=null;worker?.terminate();worker=null;stats.workerEnabled=false;
  });
  let lastX=Infinity,lastZ=Infinity;
  const active:Dwelling[]=[];
  function sync(p:Vec2){
    if((lastX-p.x)**2+(lastZ-p.z)**2<=2.1**2){
      // Safari and other hosts without requestIdleCallback spread work
      // over quiet frames instead of preparing the entire ring at once.
      if(local&&pending.length&&!scheduled)prepareOne();
      return null;
    }
    lastX=p.x;lastZ=p.z;active.length=0;
    stats.near=stats.distant=stats.highDetail=stats.visibleTriangles=0;
    pending=[];
    for(const c of cells){
      const dx=Math.max(c.minX-p.x,0,p.x-c.maxX),dz=Math.max(c.minZ-p.z,0,p.z-c.maxZ);
      c.distance=Math.sqrt(dx*dx+dz*dz);
      c.near=c.distance<(c.near?exit:enter);
      c.far=!c.near&&c.distance<maximum;
      if(c.full)c.full.group.visible=c.near;
      if(c.far)stats.distant++;
      if(!c.near){
        if(c!==inFlight&&!c.full&&c.distance<prefetch)pending.push(c);
        continue;
      }
      load(c,true);stats.near++;
      active.push(...c.homes);stats.visibleTriangles+=c.full!.triangles;
    }
    stats.highDetail=active.length;
    stats.visibleTriangles+=far.sync();
    prune();
    pending.sort((a,b)=>a===working?-1:b===working?1:a.distance-b.distance);
    if(working&&!pending.includes(working)){working=null;steps=null;}
    // The closest cells take precedence even when the player doubles back.
    pending.length=Math.min(pending.length,Math.max(0,limit-stats.near));
    schedule();
    return active;
  }
  return {stats,sync};
}
