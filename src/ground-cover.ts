import * as THREE from 'three/webgpu';
import {attribute,positionGeometry,positionLocal,smoothstep,uniform,vec3} from 'three/tsl';
import type {Terrain} from './terrain.ts';
import {softTexture} from './village-furnishings.ts';
import {groundShape} from './ground-cover-shapes.ts';
import {COVER_SPREAD,COVER_TILE,coverKinds,createCoverField,type CoverKind,type CoverOptions,type CoverSample} from './ground-cover-layout.ts';

type Batch=CoverKind|'contact';
const capacities:Record<Batch,number>={stone:1260,straw:560,leaf:720,grass:1050,herb:475,contact:1620};
const plant=(kind:Batch)=>kind==='grass'||kind==='herb';

/**
 * Refresh changed slots only. A new arrival fills a departure before any
 * other instance is moved, keeping the temporal velocity buffer stable.
 */
function batch(group:THREE.Group,kind:Batch,geo:THREE.BufferGeometry,mat:THREE.Material,
  range:number,low:boolean,ultra:boolean){
  const shade=kind==='contact';
  const size=Math.ceil(capacities[kind]*(low?.3:ultra?1:.76));
  const mesh=new THREE.InstancedMesh(geo,mat,size);
  const matrix=new THREE.Matrix4(),color=new THREE.Color();
  mesh.name='ground-cover-'+kind;
  mesh.count=0;mesh.visible=false;
  // Three r186 uploads dynamic attributes on every visible frame. These
  // buffers change only when slots enter, leave or move within a batch.
  if(!shade){
    mesh.setColorAt(0,color);
    mesh.castShadow=!low&&(plant(kind)||kind==='stone');
    mesh.receiveShadow=true;
  }else mesh.renderOrder=-2;
  group.add(mesh);
  const targets=new Set<CoverSample>();
  const slots:CoverSample[]=[];
  const holes:number[]=[];
  const triangles=geo.index!.count/3;
  let first=size,last=-1;
  function write(i:number,p:CoverSample){
    const c=Math.cos(p.heading),s=Math.sin(p.heading);
    const stone=p.kind==='stone',tuft=plant(p.kind);
    const width=p.width*(!shade?1:stone?.162:tuft?.349:.17);
    const depth=p.depth*(!shade?1:stone?.125:tuft?.277:.103);
    // Horizontal columns lie exactly on the rendered DEM triangle. The
    // vertical column stays upright, including on the road down to the lake.
    matrix.set(
      width*c,0,depth*s,p.x,
      width*(p.dx*c-p.dz*s),p.height,depth*(p.dx*s+p.dz*c),p.y+(shade?.002:0),
      -width*s,0,depth*c,p.z,
      0,0,0,1,
    );
    mesh.setMatrixAt(i,matrix);
    if(!shade)mesh.setColorAt(i,color.setHex(p.hex).multiplyScalar(p.value));
    slots[i]=p;first=Math.min(i,first);last=Math.max(i,last);
  }
  function sync(){
    const omitted=Math.max(0,targets.size-size);
    first=size;last=-1;holes.length=0;
    for(let i=0;i<slots.length;i++)if(!targets.delete(slots[i]))holes.push(i);
    for(const p of targets){
      const index=holes.pop()??slots.length;
      if(index===size)break;
      write(index,p);
    }
    targets.clear();
    // Remaining holes are sorted. Don't copy a departing tail into a hole.
    for(let k=0;k<holes.length;k++){
      while(k<holes.length&&holes[holes.length-1]===slots.length-1){
        slots.pop();holes.pop();
      }
      if(k<holes.length)write(holes[k],slots.pop()!);
    }
    const changed=last>=first||slots.length!==mesh.count;
    mesh.visible=slots.length>0;mesh.count=slots.length;
    if(mesh.visible&&changed){
      mesh.computeBoundingSphere();
      if(last>=first)for(const attr of [mesh.instanceMatrix,mesh.instanceColor]){
        if(!attr)continue;
        // A culled batch can miss several draws. Merge its pending edits
        // into one bounded interval until Three actually consumes them.
        let start=first*attr.itemSize,end=(last+1)*attr.itemSize;
        for(const pending of attr.updateRanges){
          start=Math.min(start,pending.start);
          end=Math.max(end,pending.start+pending.count);
        }
        attr.clearUpdateRanges();attr.addUpdateRange(start,end-start);
        attr.needsUpdate=true;
      }
    }
    return omitted;
  }
  return {kind,mesh,targets,sync,triangles,reach:(range+1.65)**2};
}

// A receding pressure line leaves the stem compressed for a fraction of a
// second after a step. It uses game time and clears discontinuities such as
// save restoration, so a long jump cannot flatten the intervening roadway.
export function updateWake(tail:THREE.Vector2,x:number,z:number,dt:number){
  const dx=x-tail.x,dz=z-tail.y;
  if(dt<=0||dt>.28||dx*dx+dz*dz>4)tail.set(x,z);
  else{
    const follow=1-Math.exp(-dt/.155);
    tail.set(tail.x+dx*follow,tail.y+dz*follow);
  }
}

export function groundCover(terrain:Terrain,options:CoverOptions){
  const low=options.low,ultra=options.ultra&&!low;
  const field=createCoverField(terrain,options);
  const group=new THREE.Group();
  group.name='As margens do caminho';
  const clock=uniform(0),centre=uniform(new THREE.Vector2()),tail=uniform(new THREE.Vector2());
  const leafRange=low?8.5:ultra?17:13.5,gravelRange=low?6.5:ultra?12.5:10;
  const shadeRange=gravelRange-1.5;
  const radius=leafRange+1.65+COVER_SPREAD;
  const d=positionLocal.xz.sub(centre).length();
  function fragment(range:number,wind:boolean){
    const m=new THREE.MeshStandardNodeMaterial({roughness:wind?.898:.976,
      side:THREE.DoubleSide,vertexColors:true,metalness:0});
    m.name=wind?'ground-cover-foliage':'ground-cover-dry';
    // The outer ring settles into the soil before its slots can be reused.
    const sink=smoothstep(range-(wind?3.2:2.7),range,d).mul(wind?.68:.09);
    const resting=positionLocal.sub(vec3(0,sink,0));
    if(wind&&!low){
      const x=positionLocal.x,z=positionLocal.z;
      const swell=x.mul(.27).add(z.mul(.31)).add(clock.mul(1.34)).sin();
      const gust=x.mul(1.44).sub(z.mul(2.82)).add(clock.mul(3.32)).sin();
      const flex=swell.mul(.55).add(gust.mul(.29)).add(.43);
      const offset=vec3(flex,flex.mul(-.13),flex.mul(.49).add(gust.mul(.16)));
      // Closest point on the short, receding path from the player to the
      // last footfall. Only the flexible upper part bends or compresses.
      const swath=centre.sub(tail);
      const delta=positionLocal.xz.sub(centre);
      const along=delta.dot(swath).negate().div(swath.dot(swath).add(.018)).clamp(0,1);
      const side=delta.add(swath.mul(along));
      const pressure=smoothstep(.061,.36,side.length()).oneMinus().mul(along.mul(.68).oneMinus());
      const brush=side.mul(7.4).add(swath.mul(.94));
      const flow=offset.mul(pressure.mul(.72).oneMinus()).add(vec3(brush.x,0,brush.y).mul(pressure));
      const flatten=positionGeometry.y.max(0).mul(.157).mul(pressure);
      m.positionNode=resting.add(flow.mul(attribute('bend','float'))).sub(vec3(0,flatten,0));
    }else m.positionNode=resting;
    return m;
  }
  const dry=fragment(gravelRange,false),sprays=fragment(leafRange,true);
  const pools=coverKinds.map(kind=>batch(group,kind,groundShape(kind,low),plant(kind)?sprays:dry,
    plant(kind)?leafRange:gravelRange,low,ultra));
  const lookup=Object.fromEntries(pools.map(b=>[b.kind,b])) as Record<CoverKind,typeof pools[number]>;
  const contact=low?null:new THREE.MeshBasicNodeMaterial({color:0x241604,map:softTexture(),transparent:true,
    opacity:.47,depthWrite:false,polygonOffset:true,polygonOffsetFactor:-1,polygonOffsetUnits:-1,toneMapped:false});
  if(contact){
    contact.name='ground-cover-contact';
    contact.positionNode=positionLocal.sub(vec3(0,smoothstep(shadeRange-2,shadeRange,d).mul(.005),0));
  }
  const shadow=contact?batch(group,'contact',new THREE.PlaneGeometry(1,1).rotateX(-Math.PI/2),contact,
    shadeRange,low,ultra):null;
  if(shadow)pools.push(shadow);

  type Tile={seen:number;points:CoverSample[]};
  const tiles=new Map<number,Tile>();
  const stats={profile:low?'light':ultra?'ultra':'high',tiles:0,updates:0,generated:0,triangles:0,
    dropped:0,draws:0,stone:0,straw:0,leaf:0,grass:0,herb:0,contact:0};
  let lastX=Infinity,lastZ=Infinity,disposed=false;
  function update(x:number,z:number,t:number){
    if(disposed||!Number.isFinite(x+z+t))return;
    if(!low)updateWake(tail.value,x,z,t-clock.value);
    clock.value=t;centre.value.set(x,z);
    if((x-lastX)**2+(z-lastZ)**2<1.45**2)return;
    lastX=x;lastZ=z;stats.updates++;
    stats.generated=stats.triangles=stats.draws=stats.dropped=0;
    const right=Math.floor((x+radius)/COVER_TILE),back=Math.floor((z+radius)/COVER_TILE);
    const left=Math.floor((x-radius)/COVER_TILE),front=Math.floor((z-radius)/COVER_TILE);
    for(let iz=front;iz<=back;iz++)for(let ix=left;ix<=right;ix++){
      const dx=Math.max(0,Math.abs(x-(ix+.5)*COVER_TILE)-COVER_TILE*.5);
      const dz=Math.max(0,Math.abs(z-(iz+.5)*COVER_TILE)-COVER_TILE*.5);
      if(dx*dx+dz*dz>radius*radius)continue;
      const key=ix+iz*65536;
      let tile=tiles.get(key);
      if(!tile){
        tile={seen:0,points:field.tile(ix,iz)};
        tiles.set(key,tile);stats.generated++;
      }
      tile.seen=stats.updates;
      for(const p of tile.points){
        const pool=lookup[p.kind],dist=(p.x-x)**2+(p.z-z)**2;
        if(dist<=pool.reach)pool.targets.add(p);
        if(shadow&&dist<=shadow.reach&&p.kind!=='straw')shadow.targets.add(p);
      }
    }
    // One ring of history avoids regenerating cells on a quick change of
    // direction. Neither the terrain dimensions nor play time grow the cache.
    for(const [id,tile] of tiles)if(tile.seen<stats.updates-1)tiles.delete(id);
    stats.tiles=tiles.size;
    for(const pool of pools){
      stats.dropped+=pool.sync();
      stats[pool.kind]=pool.mesh.count;
      stats.triangles+=pool.mesh.count*pool.triangles;
      if(pool.mesh.visible)stats.draws++;
    }
  }
  function dispose(){
    if(disposed)return;
    disposed=true;
    group.removeFromParent();
    for(const p of pools){p.mesh.dispose();p.mesh.geometry.dispose();}
    group.clear();tiles.clear();field.dispose();
    dry.dispose();sprays.dispose();contact?.map?.dispose();contact?.dispose();
  }
  return {group,update,dispose,stats};
}
