import assert from 'node:assert/strict';
import {test} from 'node:test';
import * as THREE from 'three/webgpu';
import {marketScene} from '../src/market-scene.ts';
import type {Station} from '../src/market-layout.ts';
import {wellLift} from '../src/well-lift.ts';
import {releaseWell,wellFrame,WELL_DRAW as D,type WellPoint} from '../src/well-winch.ts';

const station:Station={kind:'well',name:'Poço',district:'',canopy:false,colliders:[],merchant:null,
  id:3,x:43,y:2.54,z:-71,rot:1.16,approach:{x:44,z:-71}};
const v=(a:WellPoint)=>new THREE.Vector3().copy(a);
const part=(root:THREE.Group,name:string)=>root.getObjectByName('Well / '+name) as THREE.Mesh;
const positions=(m:THREE.Mesh)=>m.geometry.getAttribute('position') as THREE.BufferAttribute;
const at=(m:THREE.Mesh,i:number)=>new THREE.Vector3().fromBufferAttribute(positions(m),i).applyMatrix4(m.matrixWorld);

test('the rope runs through the bronze eyes and terminates at the rotating bow',()=>{
  const wood=new THREE.MeshStandardMaterial();
  for(const small of [false,true]){
    const lift=wellLift(wood,wood,small),mesh=(name:string)=>part(lift.group,name);
    for(const side of [-1,1] as const)for(const t of [0,.91,1.44,2.24,2.69,3.85,4.69,5.34,6.4]){
      const f=wellFrame(t,-.316);
      lift.update(f,side);lift.group.updateMatrixWorld(true);
      assert.ok(mesh('knot').getWorldPosition(new THREE.Vector3()).distanceTo(v(f.rope[2]))<1e-6);
      assert.ok(mesh('guide').getWorldPosition(new THREE.Vector3()).distanceTo(v(f.guide))<1e-6);
      for(const [key,path,n] of [['tether',f.rope,small?9:12],['line',f.line,9]] as const){
        const p=positions(mesh(key)),eye=v(path[1]),center=new THREE.Vector3(),pt=new THREE.Vector3();
        let error=Infinity;
        for(let i=0;i<p.count;i+=n+1){
          center.set(0,0,0);
          for(let j=0;j<n;j++)center.add(pt.fromBufferAttribute(p,i+j));
          center.divideScalar(n);
          if(i===0)assert.ok(center.distanceTo(v(path[0]))<1e-6);
          if(i+n===p.count-1)assert.ok(center.distanceTo(v(path.at(-1)!))<1e-6);
          error=Math.min(error,eye.distanceTo(center));
          assert.ok(Math.abs(pt.fromBufferAttribute(p,i).distanceTo(center)-D.ropeRadius)<1e-6);
        }
        assert.ok(error<1e-6);
      }
      // Check actual wood at the lip and a complete ring of clay
      // at the spout, including the reversed approach.
      const lip=v(f.lip),mouth=v(f.mouth),jar=mesh('jar'),pail=mesh('pail');
      let nearest=Infinity,inside=Infinity;
      for(let i=0;i<positions(pail).count;i++)nearest=Math.min(nearest,at(pail,i).distanceTo(lip));
      for(let i=0;i<positions(jar).count;i++){
        const p=at(jar,i);
        if(Math.abs(p.y-mouth.y)<1e-6)inside=Math.min(inside,p.distanceTo(mouth));
      }
      assert.ok(nearest<1e-6);
      assert.ok(Math.abs(inside-D.jarInside)<1e-6);
    }
    lift.dispose();
  }
  wood.dispose();
});

test('the draw and interrupted returns clear the stone curb at both geometry levels',()=>{
  const wood=new THREE.MeshStandardMaterial();
  const parts=['pail','bow','rivets','grip','knot','jar','tether','line'];
  for(const small of [true,false]){
    const lift=wellLift(wood,wood,small);
    // Account for the apothem of the inscribed curb, not just the vertex radii.
    const inside=.565*Math.cos(.194/(small?2:4));
    for(const floor of [-.33,.03])for(const t of [.76,1.3,2.36,2.9,3.38,4.09,4.86,5.19,5.467,5.94]){
      const start=wellFrame(t,floor);
      for(const f of [start,releaseWell(start,.36)]){
        if(!f)continue;
        lift.update(f);lift.group.updateMatrixWorld(true);
        for(const key of parts){
          const m=part(lift.group,key);if(!m.visible)continue;
          const p=positions(m),pt=new THREE.Vector3();
          let gap=Infinity;
          for(let i=0;i<p.count;i++){
            pt.fromBufferAttribute(p,i).applyMatrix4(m.matrixWorld);
            const r=Math.sqrt(pt.x*pt.x+pt.z*pt.z);
            gap=Math.min(gap,Math.max(inside-r,r-.858,pt.y-D.rim));
          }
          assert.ok(gap>.002,`${key} at ${t}, floor ${floor}, gap ${gap}`);
        }
      }
    }
    lift.dispose();
  }
  wood.dispose();
});

test('one lift replaces the correct pooled well, sleeps at rest and keeps both approaches continuous',()=>{
  const source=new THREE.Texture(),map={map:source,roughnessMap:source,normalMap:source};
  const market=marketScene([station,{...station,id:4,x:station.x+23}],
    {wood:map,earth:map,stone:map,reed:map,paving:map},true);
  const group=market.group;
  const layer=(name:string)=>group.getObjectByName('Mercado / '+name) as THREE.InstancedMesh;
  const render=(...params:Parameters<typeof market.update>)=>{
    market.update(...params);group.updateMatrixWorld(true);
  };
  render(station,null,0);
  assert.equal(layer('bucket').count,2);assert.equal(layer('waiting').count,0);
  render(station,null,0,0,null);
  assert.equal(layer('bucket').count+layer('rope').count+layer('stand').count,0);
  assert.equal(layer('water').count,2);assert.equal(layer('well').count,1);assert.equal(layer('waiting').count,1);
  const rope=positions(part(group,'tether')),initial=rope.version,batches=layer('water').instanceMatrix.version;
  for(let i=0;i<30;i++)render(station,null,0,i/60,null);
  assert.equal(rope.version,initial);
  render(station,null,0,1,{station,side:1,frame:wellFrame(0)});
  const fixed=['stone','coping','posts','spindle','lever','guide','pail','bow','grip','knot','tether','line','return'];
  const original=fixed.map(name=>{
    const m=part(group,name);
    return Array.from({length:positions(m).count},(_,i)=>at(m,i));
  });
  const f=wellFrame(3.9);
  render(station,null,0,2,{station:{...station},side:-1,frame:f});
  const jar=part(group,'jar'),yaw=station.rot+Math.PI;
  const expected=v(f.jar).applyAxisAngle(new THREE.Vector3(0,1,0),yaw).add(v(station));
  assert.ok(jar.visible&&jar.getWorldPosition(new THREE.Vector3()).distanceTo(expected)<1e-6);
  render(station,null,0,3,{station,side:-1,frame:wellFrame(D.duration)});
  render(station,null,0,4,null);
  assert.equal(layer('water').instanceMatrix.version,batches);
  assert.equal(jar.visible,false);
  for(let k=0;k<fixed.length;k++){
    const name=fixed[k],m=part(group,name==='line'?'return':name==='return'?'line':name);
    assert.ok(original[k].every((p,i)=>p.distanceTo(at(m,i))<1e-6),name);
  }
  const stopped=rope.version;
  render({x:station.x+12,z:station.z},null,0,5,null);
  assert.equal(group.getObjectByName('Well / lift')?.visible,false);
  assert.equal(layer('waiting').count,2);assert.equal(rope.version,stopped);
  render(station,station.id,.5);
  assert.equal(layer('bucket').count,2);assert.equal(layer('waiting').count,0);
  let shared=0,owned=0;
  source.addEventListener('dispose',()=>shared++);
  jar.geometry.addEventListener('dispose',()=>owned++);
  market.dispose();market.dispose();
  assert.equal(shared,0);assert.equal(owned,1);assert.equal(group.children.length,0);
  source.dispose();
});
