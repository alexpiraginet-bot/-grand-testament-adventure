import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {decodeHeights,Terrain} from '../src/terrain.ts';
import {insideObstacle,distanceToSegment,missionRoutes,buildingPoint} from '../src/world-layout.ts';
import {renderedGroundHeight} from '../src/village-house-placement.ts';
import {coverKinds,createCoverField,COVER_SPREAD,COVER_TILE,type CoverOptions} from '../src/ground-cover-layout.ts';
import {groundShape} from '../src/ground-cover-shapes.ts';
import {groundCover,updateWake} from '../src/ground-cover.ts';

const read=(name:string)=>JSON.parse(readFileSync(new URL('../public/world/'+name+'.json',import.meta.url),'utf8'));
const terrain=new Terrain(read('cafarnaum'),decodeHeights(read('cafarnaum-heights')));
const wall={x:-22,z:37,hx:3.1,hz:4.2,rot:1.16};
const door={...buildingPoint(wall,0,4.86),hx:.93,hz:.66,rot:wall.rot};
const trunk={x:-19,z:32,r:.38};
const options:CoverOptions={obstacles:[wall],doors:[door],trees:[trunk],routes:missionRoutes(terrain),low:false,ultra:true};

test('roadside scatter respects footprints, public paths and the two triangles of each DEM cell',()=>{
  const high=createCoverField(terrain,options),light=createCoverField(terrain,{...options,low:true});
  const roots=new Set<string>();
  let shore=0,desktop=0,mobile=0,onLane=0;
  const snapshot=terrain.h.slice();
  for(const [x,z] of [[-19,36],[-9,40],[-18,327],[-205,433],[-390,555],[114,6]]){
    for(let i=-3;i<=3;i++)for(let j=-3;j<=3;j++){
      const a=Math.floor(x/COVER_TILE)+i,b=Math.floor(z/COVER_TILE)+j;
      const group=high.tile(a,b);
      assert.deepEqual(high.tile(a,b),group);
      const lower=light.tile(a,b);
      desktop+=group.length;mobile+=lower.length;
      for(const sample of lower)assert.deepEqual(group.find(p=>p.x===sample.x&&p.z===sample.z),sample);
      for(const p of group){
        assert.ok(Math.abs(p.x-(a+.5)*COVER_TILE)<=COVER_TILE*.5+COVER_SPREAD);
        assert.ok(Math.abs(p.z-(b+.5)*COVER_TILE)<=COVER_TILE*.5+COVER_SPREAD);
        assert.ok(terrain.inside(p.x,p.z,1));
        assert.ok(Math.abs(p.y-renderedGroundHeight(terrain,p.x,p.z))<1e-7);
        assert.ok(p.y>=.024);
        assert.ok(!insideObstacle(p.x,p.z,wall));
        assert.ok(!insideObstacle(p.x,p.z,door,.16));
        assert.ok(Math.hypot(p.x-trunk.x,p.z-trunk.z)>trunk.r);
        roots.add(p.kind);
        if(p.y<.26){shore++;assert.ok(p.kind==='stone'||p.kind==='straw');}
        if(options.routes.some(s=>distanceToSegment(p.x,p.z,s)<=s.r)){
          onLane++;
          assert.notEqual(p.kind,'grass');assert.notEqual(p.kind,'herb');
        }
      }
    }
  }
  assert.ok(desktop>1000&&mobile>desktop*.3&&mobile<desktop*.56);
  assert.ok(shore>50&&onLane>5);
  assert.deepEqual(roots,new Set(coverKinds));
  assert.deepEqual(terrain.h,snapshot);
  high.dispose();light.dispose();
});

test('the same strip accumulates more litter under trees and clumps on its shoulders',()=>{
  const road={ax:-384,az:122,bx:-316,bz:122,r:1.6};
  const trees=Array.from({length:8},(_,i)=>({x:-378+i*8,z:129,r:.36}));
  function survey(roots:typeof trees){
    const field=createCoverField(terrain,{...options,obstacles:[],doors:[],routes:[road],trees:roots});
    const points=[];
    for(let x=-96;x<=-80;x++)for(let z=28;z<=33;z++)points.push(...field.tile(x,z));
    field.dispose();
    const beneath=points.filter(p=>p.kind==='leaf'&&trees.some(t=>Math.hypot(t.x-p.x,t.z-p.z)<2.4));
    // Compare equal surface areas. The central strip is 2.4 m wide and
    // the two shoulders are 1.2 m wide apiece.
    const core=points.filter(p=>Math.abs(p.z-122)<1.2);
    const sides=points.filter(p=>Math.abs(Math.abs(p.z-122)-2.2)<.6);
    const plants=sides.filter(p=>p.kind==='grass'||p.kind==='herb');
    const groups=plants.filter(p=>plants.some(q=>q!==p&&Math.hypot(p.x-q.x,p.z-q.z)<.38));
    assert.ok(core.length>0&&core.length<sides.length*.25);
    assert.ok(core.every(p=>p.kind!=='grass'&&p.kind!=='herb'));
    assert.ok(groups.length>plants.length*.75);
    return beneath.length;
  }
  assert.ok(survey(trees)>survey([])*3);
});

test('geometry has indexed normals, buried roots and a motion field with rigid bases',()=>{
  for(const kind of coverKinds)for(const low of [false,true]){
    const geo=groundShape(kind,low),pos=geo.getAttribute('position');
    const normal=geo.getAttribute('normal'),bend=geo.getAttribute('bend');
    const n=new THREE.Vector3();
    const used=new Set(geo.index!.array);
    assert.equal(used.size,pos.count);
    assert.equal(pos.count,normal.count);
    assert.equal(pos.count,bend.count);
    assert.ok(geo.index!.count<=300&&geo.index!.count%3===0);
    let min=1,max=-1,motion=0;
    for(let i=0;i<pos.count;i++){
      assert.ok(Math.abs(n.fromBufferAttribute(normal,i).length()-1)<1e-5);
      const h=pos.getY(i);
      if(h<.001)assert.equal(bend.getX(i),0);
      motion+=bend.getX(i);min=Math.min(min,h);max=Math.max(max,h);
    }
    if(kind==='grass'||kind==='herb')assert.ok(min<0&&max>.065&&motion>0);
    else assert.ok(max<.03);
    geo.dispose();
  }
});

function contents(group:THREE.Group){
  const unique=new Set<string>();
  for(const child of group.children){
    assert.ok(child instanceof THREE.InstancedMesh);
    const a=child.instanceMatrix.array;
    const positions=child.geometry.getAttribute('position');
    for(let i=0;i<child.count;i++){
      const x=a[i*16+12],y=a[i*16+13],z=a[i*16+14];
      const key=[child.name,x,z].join(',');
      assert.ok(!unique.has(key));
      unique.add(key);
      const offset=child.name.endsWith('contact')?.002:0;
      assert.ok(Math.abs(y-offset-renderedGroundHeight(terrain,x,z))<1e-4);
      // Check the visible width as well as the anchor of each neighbour.
      if(offset||Math.abs(x-wall.x)>8||Math.abs(z-wall.z)>8)continue;
      for(let j=0;j<positions.count;j++){
        const u=positions.getX(j),v=positions.getZ(j);
        const px=x+u*a[i*16]+v*a[i*16+8],pz=z+u*a[i*16+2]+v*a[i*16+10];
        assert.ok(!insideObstacle(px,pz,wall));
        assert.ok(!insideObstacle(px,pz,door));
        assert.ok((px-trunk.x)**2+(pz-trunk.z)**2>=trunk.r**2);
      }
    }
  }
  return unique;
}

test('turning in place reuses the same buffers and returning after eviction restores the samples',()=>{
  for(const low of [true,false]){
    const layer=groundCover(terrain,{...options,low}),s=layer.stats;
    layer.update(-8.87,40.66,0);
    const before=contents(layer.group);
    assert.ok(before.size>15);
    const revisions=()=>layer.group.children.map(mesh=>(mesh as THREE.InstancedMesh).instanceMatrix.version);
    const first=revisions();
    layer.update(-8.89,40.68,4);
    assert.deepEqual(revisions(),first);
    assert.equal(s.updates,1);
    for(const [x,z] of [[-19,36],[-17,36],[-14,34],[-11,34],[-12,331],[-373,544],[-3,371],[-9,40],[-8,44],[-206,424]]){
      layer.update(x,z,7);
      assert.ok(s.tiles<=242);
      assert.ok(s.draws<=(low?5:6));
      assert.ok(s.triangles<(low?8000:86000));
      assert.equal(s.dropped,0);
      if(low)assert.equal(s.contact,0);
      contents(layer.group);
    }
    layer.update(-8.87,40.66,9);
    assert.deepEqual(contents(layer.group),before);
    const parent=new THREE.Group();parent.add(layer.group);
    layer.dispose();layer.dispose();
    assert.equal(parent.children.length,0);
    assert.equal(layer.group.children.length,0);
  }
});

test('the pressure trail is frame-independent at rest and never reaches across discontinuities',()=>{
  const slow=new THREE.Vector2(0,0),fast=new THREE.Vector2(0,0);
  for(let i=0;i<3;i++)updateWake(slow,.64,0,1/15);
  for(let i=0;i<24;i++)updateWake(fast,.64,0,1/120);
  assert.ok(slow.distanceTo(fast)<1e-8);
  assert.ok(slow.x>.42&&slow.x<.61);
  updateWake(fast,110,130,1/60);
  assert.deepEqual(fast.toArray(),[110,130]);
  updateWake(fast,110.1,130,0);
  assert.deepEqual(fast.toArray(),[110.1,130]);
});

test('culled batches retain all edits until the renderer consumes their update ranges',()=>{
  const layer=groundCover(terrain,options);
  layer.update(-9,40,0);
  const meshes=layer.group.children as THREE.InstancedMesh[];
  const bindings=meshes.flatMap(mesh=>[mesh.instanceMatrix,mesh.instanceColor].flatMap(attribute=>{
    if(!attribute)return [];
    attribute.clearUpdateRanges();
    return [{mesh,attribute,previous:Float32Array.from(attribute.array)}];
  }));
  // Simulate a long turn away from a sparse patch. Until the next draw the
  // GPU still has the original matrices and tints, even after several edits.
  for(let i=1;i<=6;i++)layer.update(-9+i*1.6,40,.3*i);
  for(const {mesh,attribute,previous} of bindings){
    assert.ok(attribute.updateRanges.length<=1);
    for(const {start,count} of attribute.updateRanges){
      previous.set(attribute.array.subarray(start,start+count),start);
    }
    const end=mesh.count*attribute.itemSize;
    assert.ok(previous.subarray(0,end).every((v,i)=>v===attribute.array[i]),mesh.name);
    assert.notEqual(attribute.usage,THREE.DynamicDrawUsage);
  }
  layer.dispose();
});
