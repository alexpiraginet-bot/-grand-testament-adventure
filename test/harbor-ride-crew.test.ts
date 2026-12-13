import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {BOATS,SKIFF,boatPose} from '../src/harbor-fleet.ts';
import {fishingCrew,WATCH} from '../src/harbor-ride-crew.ts';
import {lakeSampler} from '../src/lake-surface.ts';
import {PORTRAITS,Portrait,decodePortrait} from '../src/portrait-geometry.ts';

const read=(name:string)=>JSON.parse(readFileSync(new URL('../public/world/'+name+'.json',import.meta.url),'utf8'));
const t=new Terrain(read('cafarnaum'),decodeHeights(read('cafarnaum-heights')));

function kit(){
  const models=new Map<string,Portrait>();
  for(const name of ['pescador','oleiro']){
    const spec=PORTRAITS.find(s=>s.id===name)!;
    const read=(archive:typeof spec.street)=>decodePortrait(readFileSync(new URL('../public/'+archive.url,import.meta.url)),spec,archive);
    const levels=[...read(spec.full),...read(spec.street)];
    models.set(name,new Portrait(spec,levels,new THREE.Texture(),new THREE.Texture()));
  }
  return {portraits:{models}};
}

test('only selected hulls have crew, never the skiff, and missing assets stay invisible',()=>{
  const group=new THREE.Group(),crew=fishingCrew(group,true,lakeSampler(t,true));
  const controller=new AbortController();
  assert.equal(WATCH.some(([id])=>Number(id)===SKIFF),false);
  assert.equal(new Set(WATCH.map(([id])=>id)).size,WATCH.length);
  assert.ok(WATCH.every(([id])=>BOATS[id].drift||id===5));
  crew.attach({portraits:{models:new Map()}},controller.signal);
  crew.update(3,BOATS[5]);crew.update(5,BOATS[5]);
  assert.equal(crew.snapshot().onDeck.length,0);assert.equal(group.children.length,0);
  controller.abort();
});

test('deck crew use real skinned feet, follow the exact six-axis hull pose and share no material edits',()=>{
  const original=kit(),point=new THREE.Vector3();
  for(const mobile of [true,false]){
    const group=new THREE.Group(),sample=lakeSampler(t,mobile);
    const crew=fishingCrew(group,mobile,sample);
    const controller=new AbortController();
    crew.attach(original,controller.signal);
    let seconds=0,checks=0;
    for(const [id,name] of WATCH){
      const ship=BOATS[id];
      const place=(gap:number)=>{
        const pose=boatPose(ship,seconds,id,sample);
        crew.update(seconds,{x:pose.x+gap,z:pose.z});
        group.updateMatrixWorld(true);return pose;
      };
      for(const d of [60,28,16,6.8,3.9]){
        for(let k=0;k<6;k++){seconds+=.2;place(d);}
        const pose=place(d);
        const f=group.children.find(o=>Math.hypot(o.position.x-pose.x,o.position.z-pose.z)<1e-6)!;
        assert.ok(f?.visible);
        const boat=new THREE.Matrix4().compose(
          new THREE.Vector3(pose.x,pose.y,pose.z),
          new THREE.Quaternion().setFromEuler(new THREE.Euler(pose.roll,pose.yaw,pose.pitch,'YXZ')),
          new THREE.Vector3().setScalar(ship.scale));
        for(let i=0;i<16;i++)assert.ok(Math.abs(boat.elements[i]-f.matrixWorld.elements[i])<1e-6);
        const inv=boat.invert(),actor=f.children[0],mesh=actor.children.find(o=>(o as THREE.Mesh).isMesh) as THREE.SkinnedMesh;
        assert.equal(actor.name,name);
        const material=mesh.material as THREE.MeshStandardMaterial;
        const source=original.portraits.models.get(name)!.surfaces[0];
        assert.notEqual(material,source);assert.equal(material.map,source.map);
        assert.equal(material.alphaHash,true);assert.equal(source.alphaHash,false);
        assert.equal(source.opacity,1);
        const verts=mesh.geometry.getAttribute('position'),soles=[Infinity,Infinity];
        for(let i=0;i<verts.count;i++)if(verts.getY(i)<.095){
          mesh.getVertexPosition(i,point).applyMatrix4(mesh.matrixWorld).applyMatrix4(inv);
          const leg=point.z>0?1:0;
          soles[leg]=Math.min(point.y,soles[leg]);
          assert.ok(point.x> -2.32&&point.x< -1.26);
          assert.ok(Math.abs(point.z)<.4);
        }
        for(const y of soles)assert.ok(Math.abs(y-.176)<.006,`boat ${id}, ${d} m, shoe ${y} m`);
        checks++;
      }
    }
    assert.equal(checks,35);
    crew.update(seconds+1,{x:21,z:9});
    assert.equal(crew.snapshot().onDeck.length,0);
    controller.abort();assert.equal(group.children.length,0);
    crew.update(seconds+2,BOATS[5]);assert.equal(group.children.length,0);
  }
  for(const model of original.portraits.models.values())model.dispose();
});

test('crew fade, greet once on approach, and keep a finite working line between their hands',()=>{
  const original=kit(),group=new THREE.Group(),sample=lakeSampler(t,false);
  const crew=fishingCrew(group,false,sample),controller=new AbortController();
  const ship=BOATS[5],p={x:ship.x,z:ship.z-9};
  const status=()=>crew.snapshot().onDeck.find(a=>a.id===5);
  crew.attach(original,controller.signal);
  crew.update(1,p);assert.equal(status(),undefined);
  crew.update(1.4,p);
  assert.equal(status()!.pose,'greet');
  assert.ok(status()!.fade>.1&&status()!.fade<.85);
  crew.update(1.9,p);crew.update(2.4,p);assert.equal(status()!.fade,1);
  let work=0;
  for(let k=0;k<190;k++){
    crew.update(3+k*.1,p);
    assert.notEqual(status()!.pose,'greet');
    const line=group.children.find(o=>Math.abs(o.position.x-ship.x)<.01)?.getObjectByName('Recolha da linha de pesca') as THREE.Mesh;
    if(status()!.pose==='work'&&line?.visible){
      work++;
      assert.ok(line.geometry.drawRange.count>0);
      assert.ok(line.geometry.attributes.position.array.every(Number.isFinite));
    }
  }
  assert.ok(work>32);
  crew.update(23,{x:p.x,z:p.z-28});
  crew.update(24,p);assert.equal(status()!.pose,'greet');
  controller.abort();
  for(const model of original.portraits.models.values())model.dispose();
});
