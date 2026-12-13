import * as THREE from 'three/webgpu';
import type {Terrain} from './terrain.ts';
import type {Vec2} from './missions.ts';
import type {Obstacle} from './world-layout.ts';
import {landBands} from './galilee-land-grid.ts';
import type {Trail} from './galilee-grove-trails.ts';
import {CELL,LOW_STEP,groveLayout,type Stand,type StandKind} from './galilee-grove-layout.ts';
import {groveResources} from './galilee-grove-shapes.ts';
import {regionalFields,FIELD_RANGE,ROW_WIDTH,EDGE_STEP,type Crop,type Shoot} from './galilee-fields-layout.ts';
import {fieldShapes} from './galilee-fields-shapes.ts';

type Surface=[THREE.BufferGeometry,THREE.Material];
type Layer=StandKind|'contact';
type ObjectInView=Stand|Shoot;
const smooth=THREE.MathUtils.smoothstep;
const range2=(p:Vec2,q:Vec2)=>(p.x-q.x)**2+(p.z-q.z)**2;
const code=(ix:number,iz:number)=>ix+iz*65536;

/** Keep stationary instances in their existing slots. Shared transforms for
 * leaves and bark also avoid double writes to the temporal motion buffers. */
function batch(group:THREE.Group,kind:Layer|Crop,tier:number,surfaces:Surface[],limit:number,shadow:boolean,
    morph:{start:number;end:number}){
  const shade=kind==='contact',tree=kind==='olive'||kind==='palm';
  // There is at most one root per 12 m square and one small plant cluster per 4 m square.
  // A field boundary has at most seven stone courses per 96 m square.
  const crop=kind==='grain',edge=kind==='shingle'||kind==='verge'||kind==='rush';
  const pitch=crop?ROW_WIDTH:edge?EDGE_STEP:kind==='course'?CELL:kind==='brush'||kind==='oats'?LOW_STEP:12;
  const capacity=Math.ceil(2*limit/pitch+2)**2*(kind==='course'?7:1);
  const arrivals:ObjectInView[]=[],slots:ObjectInView[]=[];
  const matrices=new THREE.InstancedBufferAttribute(new Float32Array(capacity*16),16);
  const colours=shade?null:new THREE.InstancedBufferAttribute(new Float32Array(capacity*3),3);
  let triangles=0;
  const meshes=surfaces.map(([geo,material],index)=>{
    const mesh=new THREE.InstancedMesh(geo,material,0);
    mesh.name='galilee-'+kind+'-'+tier+'-'+index;
    mesh.visible=false;mesh.count=0;mesh.frustumCulled=false;mesh.instanceMatrix=matrices;
    if(!tree||index===1)mesh.instanceColor=colours;
    if(!shade){mesh.castShadow=shadow;mesh.receiveShadow=true;}
    else mesh.renderOrder=-2;
    triangles+=(geo.index?.count??geo.attributes.position.count)/3;
    group.add(mesh);
    return mesh;
  });

  const cacheY=new Float32Array(capacity),cacheScale=new Float32Array(capacity);
  const matrix=new THREE.Matrix4(),color=new THREE.Color();
  let first=capacity,last=-1;
  function write(i:number,p:ObjectInView,view:Vec2,fresh:boolean){
    const d=Math.sqrt(range2(p,view));
    const y=THREE.MathUtils.lerp(p.y,p.distantY,smooth(d,morph.start,morph.end));
    const scale=Math.max(.015,1-smooth(d,limit*(.78+p.reach*.11),limit));
    if(!fresh){
      const settled=d<=morph.start?Math.fround(p.y)===cacheY[i]:Math.abs(y-cacheY[i])<.013;
      if(settled&&(scale===1?cacheScale[i]===1:Math.abs(scale-cacheScale[i])<.015))return;
    }
    const c=Math.cos(p.yaw),s=Math.sin(p.yaw);
    const cover=shade?(p.kind==='basalt'?3.25:6.45):1;
    const footprint=crop?1:scale*cover;
    const w=p.wide*footprint,b=p.deep*footprint,h=shade?1:p.tall*scale;
    const dx=tree?0:p.dx,dz=tree?0:p.dz;
    matrix.set(
      w*c,0,b*s,p.x,
      w*(dx*c-dz*s),h,b*(dx*s+dz*c),y+(shade?.003:0),
      -w*s,0,b*c,p.z,
      0,0,0,1,
    );
    matrix.toArray(matrices.array,16*i);
    if(colours&&fresh)color.setHex(p.hue).multiplyScalar(p.light).toArray(colours.array,3*i);
    cacheY[i]=y;cacheScale[i]=scale;
    first=Math.min(first,i);last=Math.max(last,i);slots[i]=p;
  }
  function sync(view:Vec2,revision:number){
    if(!slots.length&&!arrivals.length)return 0;
    first=capacity;last=-1;
    const keep=(p:ObjectInView)=>p.seen===revision&&(shade?p.shade:p.level===tier);
    const moving=limit>morph.start||!tree;
    // A stand has only one visible tier and an optional contact patch.
    // Reuse the slots and the arrivals list without rebuilding a Set per step.
    for(let i=0;i<slots.length;i++){
      if(keep(slots[i])){
        if(moving)write(i,slots[i],view,false);
        continue;
      }
      if(arrivals.length)write(i,arrivals.pop()!,view,true);
      else{
        while(slots.length>i&&!keep(slots[slots.length-1]))slots.pop();
        if(slots.length>i)write(i,slots.pop()!,view,true);
      }
    }
    if(slots.length+arrivals.length>capacity)throw Error('Regional grove capacity exceeded');
    while(arrivals.length)write(slots.length,arrivals.pop()!,view,true);
    const count=slots.length;
    for(const m of meshes){m.visible=count>0;m.count=count;}
    if(last>=first)for(const attr of [matrices,colours]){
      if(!attr)continue;
      // A hidden group may retain pending GPU edits. Merge on either side.
      let from=first*attr.itemSize,end=(last+1)*attr.itemSize;
      for(const range of attr.updateRanges){
        from=Math.min(from,range.start);end=Math.max(end,range.start+range.count);
      }
      attr.clearUpdateRanges();attr.addUpdateRange(from,end-from);attr.needsUpdate=true;
    }
    return count;
  }
  return {kind,tier,limit,arrivals,meshes,triangles,sync,slots,
    bytes:matrices.array.byteLength+(colours?.array.byteLength??0),dispose:()=>{
      arrivals.length=slots.length=0;
      for(const m of meshes)m.dispose();
    }};
}

/** A moving window over deterministic groves, never a resident forest for the
 * entire region. Positions of all solid bodies are independent of the LOD. */
export function galileeGrove(scene:THREE.Scene,terrain:Terrain,roads:readonly Trail[],
    obstacles:readonly Obstacle[],mobile:boolean){
  const root=new THREE.Group();root.name='Bosques da Galileia';
  const resources=groveResources(scene,mobile);
  const field=groveLayout(terrain,roads,obstacles,resources.occupied);
  const morph=landBands(mobile)[0];
  const radius=mobile?378:672;
  const fields=!mobile&&terrain.region?regionalFields(terrain,field,roads):null;
  const crops=fields?fieldShapes(resources.shared):null;
  const cropland=new THREE.Group();cropland.name='Campos e margens da Galileia';
  const rows:Record<Crop,number[]>={grain:[28,78,FIELD_RANGE],rush:[63],verge:[58],shingle:[39]};
  const outdoor:ReturnType<typeof batch>[]=[];
  const beds={} as Record<Crop,typeof outdoor>;
  if(crops){
    for(const kind of Object.keys(rows) as Crop[]){
      beds[kind]=rows[kind].map((r,i)=>{
        const end=i===rows[kind].length-1?r:r*1.34;
        const b=batch(cropland,kind,i,crops.parts(kind,i),end,(kind==='grain'&&i===0)||kind==='rush',morph);
        outdoor.push(b);
        return b;
      });
    }
    scene.add(cropland);
  }
  const profiles:Record<Layer,number[]>=mobile?
    {olive:[14,45,119,radius],palm:[16,50,138,radius],basalt:[28,122],brush:[14,78],oats:[38],course:[76],contact:[95]}:
    {olive:[24,79,203,radius],palm:[27,88,226,radius],basalt:[47,206],brush:[27,142],oats:[69],course:[138],contact:[184]};
  const bands:ReturnType<typeof batch>[]=[];
  const pools={} as Record<Layer,typeof bands>;
  for(const kind of Object.keys(profiles) as Layer[]){
    const line=pools[kind]=profiles[kind].map((range,i)=>{
      const tree=kind==='olive'||kind==='palm';
      const parts=tree?resources.tree(kind,i):resources.other(kind,i);
      const shadow=tree?i===0||(!mobile&&i===1):kind==='basalt'?i===0:!mobile&&i===0&&kind!=='contact'&&kind!=='oats';
      // Only the final tier fades. Extra range on the earlier bands prevents
      // shrinking a close canopy while crossing a detail threshold.
      const end=i===profiles[kind].length-1?range:range*1.34;
      return batch(root,kind,i,parts,end,shadow,morph);
    });
    bands.push(...line);
  }
  scene.add(root);

  type Job={ix:number;iz:number;range:number;ground:boolean;cultivate:boolean;edge:boolean};
  const queue:Job[]=[],origin={x:Infinity,z:Infinity},last={x:Infinity,z:Infinity};
  let cursor=0,epoch=0,disposed=false,frames=0,updates=0,changed=false,generated=0;
  const metrics={trees:0,palms:0,rocks:0,shrubs:0,tufts:0,courses:0,shadows:0,draws:0,triangles:0};
  const lowRadius=Math.max(...profiles.brush,...profiles.course);
  const edgeRadius=Math.max(...rows.rush,...rows.verge,...rows.shingle);
  const cropMetrics={grain:0,rush:0,verge:0,shingle:0,draws:0,triangles:0};

  function select(view:Vec2){
    origin.x=view.x;origin.z=view.z;epoch++;cursor=0;queue.length=0;
    const r=radius+58;
    const side=terrain.extent/2/CELL;
    const left=Math.max(-side,Math.floor((view.x-r)/CELL)),right=Math.min(side-1,Math.floor((view.x+r)/CELL));
    const back=Math.max(-side,Math.floor((view.z-r)/CELL)),front=Math.min(side-1,Math.floor((view.z+r)/CELL));
    for(let iz=back;iz<=front;iz++)for(let ix=left;ix<=right;ix++){
      const dx=Math.max(0,Math.abs(view.x-(ix+.5)*CELL)-CELL*.5);
      const dz=Math.max(0,Math.abs(view.z-(iz+.5)*CELL)-CELL*.5);
      const range=Math.sqrt(dx*dx+dz*dz);
      if(range>r)continue;
      const ground=range<lowRadius+48,cultivate=!!fields&&range<FIELD_RANGE+48;
      const edge=!!fields&&range<edgeRadius+40;
      const cached=field.active.get(code(ix,iz));
      if(cached){
        cached.last=epoch;
        if(!ground&&range>lowRadius+96&&cached.low)cached.low=undefined;
        const farm=fields?.get(cached);
        if(farm?.edge&&range>edgeRadius+80)fields!.retire(cached);
        if((!ground||cached.low)&&(!cultivate||farm)&&(!edge||farm?.edge))continue;
      }
      queue.push({ix,iz,range,ground,cultivate,edge});
    }
    for(const [id,c] of field.active)if(c.last!==epoch)field.active.delete(id);
    queue.sort((a,b)=>a.range-b.range);
  }

  function submit(p:Stand,view:Vec2){
    const d=range2(p,view);
    const levels=profiles[p.kind];
    for(let i=0;i<levels.length;i++){
      if(d>=levels[i]*levels[i])continue;
      const present=p.seen===updates-1;
      if(!present||p.level!==i)pools[p.kind][i].arrivals.push(p);
      const shade=p.radius>0&&d<profiles.contact[0]**2;
      if(shade&&(!present||!p.shade))pools.contact[0].arrivals.push(p);
      p.seen=updates;p.level=i;p.shade=shade;
      return;
    }
  }
  function sow(p:Shoot,view:Vec2){
    const d=range2(p,view),levels=rows[p.kind];
    for(let i=0;i<levels.length;i++)if(d<levels[i]*levels[i]){
      if(p.seen!==updates-1||p.level!==i)beds[p.kind][i].arrivals.push(p);
      p.seen=updates;p.level=i;break;
    }
  }
  function update(view:Vec2,t:number){
    if(disposed||!Number.isFinite(view.x+view.z+t)||!terrain.region)return;
    frames++;generated=0;crops?.update(t);
    if(range2(view,origin)>23**2)select(view);
    // Fill nearby gaps immediately after a jump. During travel, generate
    // distant cells in small batches well ahead of the outer fade band.
    const budget=mobile?3:6;
    let lowBudget=mobile?1:2;
    while(cursor<queue.length){
      const job=queue[cursor];
      if(job.range>55&&(generated>=budget||(job.ground&&lowBudget<=0)))break;
      const c=field.cell(job.ix,job.iz,true);c.last=epoch;
      if(job.ground){field.carpet(c);lowBudget--;}
      if(job.cultivate)fields?.prepare(c,job.edge);
      cursor++;generated++;changed=true;
    }
    const moving=range2(view,last)>2.5**2;
    if(!moving&&(!changed||(cursor<queue.length&&frames%4)))return;
    last.x=view.x;last.z=view.z;updates++;changed=false;
    for(const cell of field.active.values()){
      for(const p of cell.roots)submit(p,view);
      const farm=fields?.get(cell);
      if(!cell.low&&!farm)continue;
      const dx=Math.max(0,Math.abs(view.x-(cell.ix+.5)*CELL)-CELL*.5);
      const dz=Math.max(0,Math.abs(view.z-(cell.iz+.5)*CELL)-CELL*.5);
      const d=dx*dx+dz*dz;
      if(cell.low&&d<lowRadius*lowRadius)for(const p of cell.low)submit(p,view);
      if(farm&&d<FIELD_RANGE**2){
        for(const p of farm.rows)sow(p,view);
        if(farm.edge&&d<edgeRadius**2)for(const p of farm.edge)sow(p,view);
      }
    }
    cropMetrics.draws=cropMetrics.triangles=cropMetrics.grain=0;
    cropMetrics.rush=cropMetrics.verge=cropMetrics.shingle=0;
    for(const b of outdoor){
      const count=b.sync(view,updates);
      if(!count)continue;
      cropMetrics[b.kind as Crop]+=count;
      cropMetrics.draws++;cropMetrics.triangles+=b.triangles*count;
    }
    metrics.trees=metrics.palms=metrics.rocks=metrics.shrubs=metrics.tufts=metrics.courses=0;
    metrics.shadows=metrics.draws=metrics.triangles=0;
    for(const b of bands){
      const count=b.sync(view,updates);
      if(!count)continue;
      metrics.draws+=b.meshes.length;
      metrics.triangles+=b.triangles*count;
      switch(b.kind){
        case 'palm':metrics.palms+=count;metrics.trees+=count;break;
        case 'olive':metrics.trees+=count;break;
        case 'basalt':metrics.rocks+=count;break;
        case 'brush':metrics.shrubs+=count;break;
        case 'oats':metrics.tufts+=count;break;
        case 'course':metrics.courses+=count;break;
        case 'contact':metrics.shadows+=count;break;
      }
    }
  }
  const diagnostics=()=>({...metrics,...field.stats(),mobile,frames,updates,generated,disposed,
    pending:queue.length-cursor,radius,instanceBytes:bands.reduce((sum,b)=>sum+b.bytes,0),
    levels:bands.map(b=>({kind:b.kind,tier:b.tier,count:b.slots.length})),
    fields:{enabled:!!fields,...cropMetrics,instanceBytes:outdoor.reduce((sum,b)=>sum+b.bytes,0),
      levels:outdoor.map(b=>({kind:b.kind,tier:b.tier,count:b.slots.length}))}});
  function dispose(){
    if(disposed)return;
    disposed=true;
    root.removeFromParent();
    for(const b of bands)b.dispose();
    for(const b of outdoor)b.dispose();
    cropland.removeFromParent();cropland.clear();fields?.dispose();crops?.dispose();
    resources.dispose();root.clear();field.dispose();queue.length=cursor=0;
  }
  return {update,diagnostics,blocked:(x:number,z:number,r=0)=>!disposed&&field.blocked(x,z,r),
    ready:resources.ready,dispose};
}
