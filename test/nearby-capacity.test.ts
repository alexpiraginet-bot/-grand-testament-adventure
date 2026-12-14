import {test} from 'node:test';
import assert from 'node:assert/strict';
import * as THREE from 'three/webgpu';
import {homes,maps,terrain} from '../tools/quarter/fixture.ts';
import {nearbyCapacity} from '../src/nearby-capacity.ts';
import {districtKit} from '../src/quarter-kit.ts';
import {settlementDetails} from '../src/settlement-details.ts';
import {missionRoutes} from '../src/world-layout.ts';

test('empty viewer cells, exact radii, negative territory and coincident points all count',()=>{
  assert.equal(nearbyCapacity([],20),0);
  const items=[{x:10,z:0},{x:10,z:0},{x:-10,z:0},{x:0,z:10},{x:0,z:-10}];
  assert.equal(nearbyCapacity(items,10),5);
  for(const p of [{x:0,z:0},{x:-800,z:200},{x:120,z:910}]){
    const far=items.map(a=>({x:a.x+p.x,z:a.z+p.z}));
    assert.equal(nearbyCapacity(far,10),5);
  }
});

test('the street kit keeps all placements, tints and the original cap at every viewpoint',()=>{
  for(const low of [false,true])for(const cap of [4,240]){
    const group=new THREE.Group(),kit=districtKit(group,low);
    const part=kit.register('Compact',new THREE.BoxGeometry(),new THREE.MeshBasicMaterial(),19,cap);
    const sites=Array.from({length:121},(_,i)=>({x:5*(i%11)+Math.floor(i/33)*1000-1000,y:0,z:6*Math.floor(i/11)-30,rot:i}));
    for(const [i,p] of sites.entries())part.at(p,new THREE.Color(i/128,.5,.3));
    kit.fit();
    const mesh=group.children[0] as THREE.InstancedMesh;
    assert.equal(mesh.instanceMatrix.count,mesh.instanceColor!.count);
    assert.ok(mesh.instanceMatrix.count<40);
    for(const p of sites){
      kit.update(p,0);
      const expected=sites.filter(a=>Math.hypot(p.x-a.x,p.z-a.z)<=(low?.66*19:19));
      assert.equal(mesh.count,Math.min(cap,expected.length));
      assert.equal(kit.stats.truncated,expected.length-mesh.count);
      assert.ok(mesh.count<=mesh.instanceMatrix.count);
      const touched=new Set<number>();
      for(let j=0;j<mesh.count;j++){
        const i=mesh.instanceColor!.array[j*3]*128;
        assert.ok(expected.includes(sites[i])&&!touched.has(i));touched.add(i);
        assert.equal(mesh.instanceMatrix.array[j*16+12],sites[i].x);
        assert.equal(mesh.instanceMatrix.array[j*16+14],sites[i].z);
      }
    }
  }
});

test('switching detail tiers and quality profiles cannot overflow a courtyard pool',()=>{
  const plans=homes.map(h=>h.plan);
  const blocks=plans.map(p=>({...p,hx:p.w/2,hz:p.d/2}));
  const scene=settlementDetails(terrain,plans,missionRoutes(terrain),blocks,null,maps);
  const meshes=scene.group.children as THREE.InstancedMesh[];
  assert.ok(meshes.length>=5);
  assert.ok(meshes[0].instanceMatrix.count<scene.counts.jars);
  for(const p of plans)for(const mobile of [true,false]){
    scene.sync(p,mobile);
    for(const mesh of meshes){
      assert.notEqual(mesh.instanceMatrix.usage,THREE.DynamicDrawUsage);
      assert.ok(mesh.count<=mesh.instanceMatrix.count);
      if(mesh.instanceColor)assert.equal(mesh.instanceColor.count,mesh.instanceMatrix.count);
    }
  }
});

test('moved yard jars can all share a gate without reserving the entire village upfront',()=>{
  const plans=homes.map(h=>h.plan);
  const town=settlementDetails(terrain,plans,missionRoutes(terrain),
    plans.map(p=>({...p,hx:p.w/2,hz:p.d/2})),null,maps);
  const meshes=town.group.children as THREE.InstancedMesh[];
  const clay=meshes[0].material;
  const origin={x:10,z:-50};
  assert.ok(town.looseJars.length>meshes[0].instanceMatrix.count);
  for(const jar of town.looseJars)
    jar.paint!({position:{...origin,y:1},rotation:{x:0,y:0,z:0,w:1}});
  for(const offset of [0,32,0,80,32,0]){
    town.sync({x:origin.x+offset,z:origin.z},false);
    const jars=meshes.filter(m=>m.material===clay);
    assert.equal(jars.reduce((n,m)=>n+m.count,0),offset===80?0:town.looseJars.length);
    for(const m of jars){
      assert.ok(m.count<=m.instanceMatrix.count);
      assert.equal(m.instanceMatrix.count,m.instanceColor!.count);
      for(let i=0;i<m.count;i++){
        assert.equal(m.instanceMatrix.array[16*i+12],origin.x);
        assert.equal(m.instanceMatrix.array[16*i+14],origin.z);
      }
    }
  }
});

