import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {GALILEE,GalileeField} from '../src/galilee-field.ts';
import {galileeLand} from '../src/galilee-land.ts';
import {CORE,FINE,HALF,PATCH,SCENERY,STRIDE} from '../src/galilee-land-grid.ts';
import {roadField} from '../src/galilee-land-surface.ts';
import {renderedGroundHeight} from '../src/village-house-placement.ts';

const bytes=(file:string)=>readFileSync(new URL('../public/'+file,import.meta.url));
const json=(file:string)=>JSON.parse(bytes('world/'+file+'.json').toString());
const terrain=new Terrain(json('cafarnaum'),decodeHeights(json('cafarnaum-heights')));
const field=new GalileeField(bytes(GALILEE.url),terrain);
terrain.extend(field);
const maps=()=>({albedo:new THREE.Texture(),roughness:new THREE.Texture(),normal:new THREE.Texture(),
  dirtAlbedo:new THREE.Texture(),dirtNormalRoughness:new THREE.Texture(),
  sandAlbedo:new THREE.Texture(),sandNormalRoughness:new THREE.Texture()});
type Mesh=THREE.Mesh<THREE.BufferGeometry,THREE.MeshStandardNodeMaterial>;
type Land=ReturnType<typeof galileeLand>;

function town(){
  // A non-uniform, known colour on the original 257 x 257 grid makes any
  // transposition or accidental reprojection of a rim vertex observable.
  const geo=new THREE.PlaneGeometry(terrain.size,terrain.size,terrain.n-1,terrain.n-1);
  geo.rotateX(-Math.PI/2);
  const p=geo.attributes.position;
  const colors=new THREE.BufferAttribute(new Float32Array(p.count*3),3);
  const tint=new THREE.BufferAttribute(new Uint8Array(p.count*4),4,true);
  for(let i=0;i<p.count;i++){
    const x=p.getX(i),z=p.getZ(i);
    p.setY(i,terrain.heightAt(x,z));
    colors.setXYZ(i,(x+CORE)/terrain.size,.33,(z+CORE)/terrain.size);
    tint.setXYZW(i,.12,(i%251)/251,.26,.56);
  }
  geo.computeVertexNormals();geo.setAttribute('color',colors);geo.setAttribute('hillside',tint);
  return new THREE.Mesh(geo,new THREE.MeshBasicMaterial());
}

function settle(land:Land,p:{x:number;z:number}){
  let frames=0;
  while(land.diagnostics().pending>0){
    land.update(p);
    assert.ok(++frames<160,'LOD queue did not drain');
  }
}

/** Check every rendered triangle, including both sides of the changing LOD
 * interfaces, rather than merely comparing nominal patch resolutions. */
function topology(root:THREE.Group,core:THREE.BufferGeometry){
  const segments=new Set<number>();
  const scenery=new Map<string,{data:THREE.TypedArray;offset:number}>();
  const border=new Map<number,{data:THREE.TypedArray;offset:number}>();
  const row=2*HALF/FINE+1,max=row*row+1;
  let measured=0,total=0,triangles=0;
  const edge=(a:number,b:number)=>{
    if(!a||!b)return;
    const opposite=b*max+a;
    if(!segments.delete(opposite)){
      assert.ok(!segments.has(a*max+b),'overlap on an interface');
      segments.add(a*max+b);
    }
  };
  for(const {geometry:g} of root.children as Mesh[]){
    const p=g.attributes.position.array,ix=g.index!.array;
    const ids=new Int32Array(g.userData.vertices);
    const box=g.boundingBox!;
    assert.ok(g.drawRange.count<=ix.length);
    for(let i=0;i<ids.length;i++){
      const off=i*STRIDE,x=p[off],y=p[off+1],z=p[off+2];
      const target=y+p[off+15];
      assert.ok(x>=box.min.x-.001&&x<=box.max.x+.001&&z>=box.min.z-.001&&z<=box.max.z+.001);
      assert.ok(Math.min(y,target)>=box.min.y&&Math.max(y,target)<=box.max.y);
      const radius=Math.max(Math.abs(x),Math.abs(z));
      if(radius>HALF){
        const key=x+','+z;
        const previous=scenery.get(key);
        if(previous){
          for(let k=0;k<STRIDE;k++)assert.equal(p[off+k],previous.data[previous.offset+k],'inconsistent scenic ring');
        }else scenery.set(key,{data:p,offset:off});
        continue;
      }
      assert.ok(radius>=CORE,'regional mesh overlaps town');
      assert.equal(y,Math.fround(terrain.heightAt(x,z)));
      if(x%PATCH&&z%PATCH)continue;
      const id=1+(x+HALF)/FINE+(z+HALF)/FINE*row;
      ids[i]=id;
      if(radius===CORE){
        const n=(x+CORE)/FINE+(z+CORE)/FINE*terrain.n;
        assert.equal(p[off+1],core.attributes.position.getY(n));
        assert.equal(p[off+15],0,'town edge must never morph');
        for(const [name,index] of [['normal',3],['color',8],['hillside',11]] as const){
          const attr=core.attributes[name];
          for(let c=0;c<attr.itemSize;c++)assert.equal(p[off+index+c],Math.fround(attr.getComponent(n,c)));
        }
      }
      const old=border.get(id);
      if(old){
        for(let k=0;k<STRIDE;k++)assert.equal(p[off+k],old.data[old.offset+k],'inconsistent edge attribute');
      }else border.set(id,{data:p,offset:off});
    }
    for(let i=0;i<g.drawRange.count;i+=3){
      const a=ix[i],b=ix[i+1],c=ix[i+2];
      assert.ok(Math.max(a,b,c)<ids.length);
      const x=p[a*STRIDE],z=p[a*STRIDE+2],u=p[b*STRIDE],v=p[b*STRIDE+2],s=p[c*STRIDE],t=p[c*STRIDE+2];
      const area=((v-z)*(s-x)-(u-x)*(t-z))/2;
      assert.ok(area>0,'degenerate or down-facing triangle');
      total+=area;triangles++;
      if(Math.max(Math.abs(x+u+s),Math.abs(z+v+t))>3*HALF)continue;
      measured+=area;
      edge(ids[a],ids[b]);edge(ids[b],ids[c]);edge(ids[c],ids[a]);
    }
  }
  let coreEdges=0,exterior=0;
  for(const pair of segments){
    const a=Math.floor(pair/max)-1,b=pair%max-1;
    const x=a%row*FINE-HALF,z=Math.floor(a/row)*FINE-HALF;
    const u=b%row*FINE-HALF,v=Math.floor(b/row)*FINE-HALF;
    const same=x===u?Math.abs(x):z===v?Math.abs(z):0;
    const length=Math.hypot(u-x,v-z);
    if(same===CORE){assert.equal(length,FINE);coreEdges++;}
    else{assert.equal(same,HALF,'unmatched edge in measured terrain');exterior+=length;}
  }
  assert.equal(coreEdges,8*CORE/FINE);
  assert.equal(exterior,8*HALF);
  assert.equal(measured,4*(HALF*HALF-CORE*CORE));
  assert.ok(Math.abs(total-4*((HALF+SCENERY)**2-CORE**2))<.01);
  return triangles;
}

test('the extended Galilee mesh covers the measured annulus and keeps both sides of every rim welded',()=>{
  const scene=new THREE.Scene(),center=town(),before=field.h.slice(),coreBefore=terrain.h.slice();
  scene.add(center);
  const textures=maps(),land=galileeLand(scene,terrain,textures,false);
  const root=scene.children[1] as THREE.Group;
  const start=land.diagnostics();
  assert.equal(start.rim,1024);assert.equal(root.children.length,100);
  assert.deepEqual(start.levels.map(x=>x.step),[12,24,48,96,192]);
  assert.equal(start.levels.reduce((n,v)=>n+v.patches,0),1584);
  assert.ok(start.triangles<180000&&start.geometryBytes<9e6);
  assert.equal(topology(root,center.geometry),start.triangles);
  const edge={x:-HALF+76,z:HALF-66};
  land.update(edge);
  assert.ok(land.diagnostics().pending>0);
  assert.equal(topology(root,center.geometry),land.diagnostics().triangles);
  settle(land,edge);
  assert.equal(topology(root,center.geometry),land.diagnostics().triangles);
  assert.deepEqual(field.h,before);assert.deepEqual(terrain.h,coreBefore);
  land.dispose();center.geometry.dispose();center.material.dispose();
});

for(const mobile of [false,true]){
  test('the first frame after a jump matches renderedGroundHeight in both triangles, mobile '+mobile,()=>{
    const scene=new THREE.Scene(),land=galileeLand(scene,terrain,maps(),mobile);
    const root=scene.children[0] as THREE.Group;
    const ray=new THREE.Raycaster(new THREE.Vector3(),new THREE.Vector3(0,-1,0));
    const start=land.diagnostics();
    assert.equal(start.levels[0].patches,0);
    if(mobile)assert.ok(start.triangles<100000&&start.geometryBytes<6e6);
    for(const p of [{x:5219,z:-3253},{x:-2692,z:11960},{x:7680,z:-9984},{x:-1539,z:2},{x:15276,z:15280}]){
      land.update(p);
      root.updateMatrixWorld(true);
      for(let k=0;k<25;k++){
        const x=p.x+Math.sin(k*12.53)*65+.37,z=p.z+Math.cos(k*2.91)*65+.51;
        if(Math.max(Math.abs(x),Math.abs(z))<CORE)continue;
        ray.ray.origin.set(x,2000,z);
        const hit=ray.intersectObject(root,true)[0];
        assert.ok(hit);
        assert.ok(Math.abs(hit.point.y-renderedGroundHeight(terrain,x,z))<.00012);
      }
      settle(land,p);
      const a=land.diagnostics();
      for(let i=0;i<80;i++)land.update({x:p.x+(i%6),z:p.z});
      const b=land.diagnostics();
      assert.equal(a.pending,0);assert.equal(b.selections,a.selections);
      assert.equal(b.rebuilt,a.rebuilt);assert.equal(b.changes,a.changes);
      assert.ok(a.geometryBytes<26e6&&a.triangles<320000);
      assert.ok((root.children as Mesh[]).every(m=>m.receiveShadow));
      assert.ok((root.children as Mesh[]).some(m=>m.castShadow));
    }
    land.dispose();
  });
}

test('the sparse road atlas filters across page boundaries without painting roads outside the field',()=>{
  const outside={points:[{x:-16200,z:-700},{x:-16450,z:1500}]};
  assert.equal(roadField([outside,{points:[{x:7,z:4},{x:7,z:4}]}],false),null);
  const invalid={points:[{x:NaN,z:10},{x:6,z:7}]};
  const route={width:6,points:[{x:-2600,z:0},{x:2100,z:0}]};
  for(const mobile of [false,true]){
    const r=roadField([route,invalid,outside],mobile)!;
    assert.equal(r.segments,1);
    assert.ok(r.size<=(mobile?2048:4096));
    const table=r.lookup.image,atlas=r.atlas.image.data!;
    const pixel=(x:number,z:number)=>{
      const page=r.res*r.step,tx=(x+HALF)/page,tz=(z+HALF)/page;
      const n=2*(Math.floor(tx)+Math.floor(tz)*table.width);
      const left=table.data![n]*r.stride,top=table.data![n+1]*r.stride;
      const border=(r.stride-r.res)/2;
      const i=left+border+Math.floor((tx-Math.floor(tx))*r.res);
      const j=top+border+Math.floor((tz-Math.floor(tz))*r.res);
      return atlas[i+j*r.size];
    };
    for(const x of [-CORE-.01,-CORE+.01,-.01,.01,CORE-.01,CORE+.01]){
      assert.ok(pixel(x,-.01)>245&&pixel(x,.01)>245);
      assert.equal(pixel(x,15),0);
    }
    assert.equal(pixel(3000,0),0);r.dispose();
  }
});

test('road replacement, disposal and invalid input preserve borrowed maps and scene objects',()=>{
  const scene=new THREE.Scene(),textures=maps(),borrowed=new THREE.Group();
  scene.add(borrowed);
  const local=new Terrain(json('cafarnaum'),decodeHeights(json('cafarnaum-heights')));
  assert.throws(()=>galileeLand(scene,local,textures,false));
  let mapsDisposed=0,geometryDisposed=0,roadDisposed=0;
  for(const texture of Object.values(textures))texture.addEventListener('dispose',()=>mapsDisposed++);
  const land=galileeLand(scene,terrain,textures,true),root=scene.children[1] as THREE.Group;
  for(const mesh of root.children as Mesh[])mesh.geometry.addEventListener('dispose',()=>geometryDisposed++);
  land.update({x:NaN,z:0});assert.equal(land.diagnostics().frames,0);
  const road={points:[{x:-1800,z:2},{x:0,z:20},{x:1800,z:2}]};
  const first=land.setRoads([road])!;
  first.atlas.addEventListener('dispose',()=>roadDisposed++);
  first.lookup.addEventListener('dispose',()=>roadDisposed++);
  assert.equal(land.setRoads([]),null);assert.equal(roadDisposed,2);
  assert.ok(land.setRoads([road]));
  land.dispose();land.dispose();land.update({x:1,z:2});
  assert.equal(land.setRoads([road]),null);
  assert.equal(geometryDisposed,100);assert.equal(mapsDisposed,0);
  assert.equal(scene.children.length,1);assert.equal(scene.children[0],borrowed);
  assert.equal(land.diagnostics().geometryBytes,0);
  assert.equal(land.diagnostics().stagingBytes,0);
  assert.equal(land.diagnostics().pool.bytes,0);
});


test('repeated fast travel can interrupt the queue without retaining abandoned high resolution patches',()=>{
  const scene=new THREE.Scene(),land=galileeLand(scene,terrain,maps(),false);
  for(let i=0;i<24;i++){
    // A different patch corner on every frame, without draining the LOD queue.
    land.update({x:(i*331%39-19)*PATCH,z:(i*121%37-18)*PATCH});
    const d=land.diagnostics();
    assert.ok(d.levels[0].patches<=12);
    assert.ok(d.geometryBytes<20*1024*1024&&d.stagingBytes<20*1024*1024);
    assert.ok(d.pool.bytes<=6*1024*1024);
  }
  assert.ok(land.diagnostics().pool.hits>0);
  land.dispose();
  assert.equal(land.diagnostics().pool.bytes,0);
});
