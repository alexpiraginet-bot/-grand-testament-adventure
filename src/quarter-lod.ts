import * as THREE from 'three/webgpu';
import {Faces,block,tint} from './village-geometry.ts';
import {GATE_HEIGHT,GATE_WIDTH,WALL,type Dwelling} from './dwelling-plan.ts';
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

// From down the lane a proxy keeps the same street-facing plane, plaster,
// basalt, window openings, doorway and stepped roof as the detailed house.
function silhouette(stone:Faces,earth:Faces,h:Dwelling){
  const b=h.plan,d=b.d/2,height=h.walls.find(w=>w.z===h.gate.z)!.top;
  const {r,rock,plaster}=housePalette(h);
  stone.setFrame(b,r());r();earth.setFrame(b,r());
  stone.box({x:0,z:0,w:b.w,d:b.d,bottom:-b.foundation,top:height+.09},rock,.38,1);
  const roof=h.roofs[0];
  stone.box({...roof,bottom:height,top:b.h+.4},rock,.81,.96);
  if([0,1,3].includes(h.id%5)){
    const low=.376+.101*(h.id%4),x=b.w/2,z=d+.009;
    earth.quad([-x,low,z],[x,low,z],[x,height,z],[-x,height,z],plaster,b.w,height-low,-x,low,[.8,.8,.93,.93]);
  }
  const arch=(x:number,y:number,w:number,h:number,frame:boolean)=>{
    const left=x-w/2,right=x+w/2,z=d+.023;
    const col=tint(frame?0x543d2c:0x342a22);
    stone.quad([left,y,z],[right,y,z],[right,y+h,z],[left,y+h,z],col,w,h,left,y);
    stone.quad([left-.12,y+h,z],[right+.12,y+h,z],[right+.12,y+h+.139,z],[left-.12,y+h+.139,z],
      tint(0x392e27),w+.24,.139,left-.12,y+h);
  };
  arch(h.gate.x,0,GATE_WIDTH,GATE_HEIGHT,true);
  for(const o of h.openings)if(o.kind==='window'&&Math.abs(o.z-d+WALL/2)<.01)
    arch(o.x,o.bottom,o.width,o.top-o.bottom,false);
  const step=h.steps[0];
  if(step){
    const length=h.steps.length*step.d;
    stone.box(block(h.gate.x,-.282,d+length*.5,step.w,.528,length),rock,.36,.8);
  }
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
      const original=index.array.slice();
      bytes+=original.byteLength+bufferBytes(mesh);
      index.setUsage(THREE.DynamicDrawUsage);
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
