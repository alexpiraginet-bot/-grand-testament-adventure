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
  assert.equal(crew.target(BOATS[5],5),null);
  assert.equal(crew.mapPoint(5),null);
  assert.equal(crew.greet(5,BOATS[5],5),null);
  controller.abort();
});

test('deck crew use real skinned feet, follow the exact six-axis hull pose and share no material edits',()=>{
  const original=kit(),point=new THREE.Vector3();
  for(const mobile of [true,false]){
    const group=new THREE.Group(),sample=lakeSampler(t,mobile);
    const crew=fishingCrew(group,mobile,sample);
    const controller=new AbortController();
    crew.attach(original,controller.signal);
    crew.update(0,{x:1500,z:1300});
    for(const [id] of WATCH)assert.ok(crew.mapPoint(id));
    assert.equal(crew.mapPoint(SKIFF),null);
    assert.equal(group.children.length,0,'reading distant positions must not build actors');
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

test('a voluntary greeting reaches the visible person on each moving deck and rechecks the displayed boat',()=>{
  const original=kit(),group=new THREE.Group(),sample=lakeSampler(t,false);
  const crew=fishingCrew(group,false,sample),controller=new AbortController();
  const lines=new Set<string>();
  crew.attach(original,controller.signal);
  for(const [id,name] of WATCH){
    const ship=BOATS[id],time=10*id;
    const pose=boatPose(ship,time,id,sample);
    crew.update(time-1,pose);
    crew.update(time,pose);
    const frame=group.children.find(o=>Math.hypot(o.position.x-pose.x,o.position.z-pose.z)<1e-6)!;
    const actor=frame.children[0];
    const feet=actor.getWorldPosition(new THREE.Vector3());
    const behind=(d:number)=>({x:feet.x-d*Math.cos(pose.yaw),z:feet.z+d*Math.sin(pose.yaw)});
    const p=behind(7.35);
    assert.ok(Math.hypot(p.x-pose.x,p.z-pose.z)>8);
    const target=crew.target(p,time)!;
    assert.equal(target.id,'crew:'+id);
    assert.equal(target.label,'Cumprimentar');
    assert.ok(Math.hypot(feet.x-target.anchor.x,feet.y-target.height,feet.z-target.anchor.z)<1e-7);
    assert.equal(crew.greet(SKIFF,p,time),null);
    assert.equal(crew.greet(id,behind(7.61),time),null);
    assert.equal(crew.greet(id,p,NaN),null);
    actor.visible=false;
    assert.equal(crew.greet(id,p,time),null);
    actor.visible=true;
    const model=original.portraits.models.get(name)!;
    original.portraits.models.delete(name);
    assert.equal(crew.target(p,time),null);
    original.portraits.models.set(name,model);
    const answer=crew.greet(id,p,time)!;
    assert.equal(answer.speaker,'Pescador');
    lines.add(answer.line);
    assert.equal(crew.target(p,time),null);
    let side=0;
    for(let i=0;i<100;i++){
      const now=time+i/30,at=boatPose(ship,now,id,sample);
      const cross=.12*Math.sin(i*.37),c=Math.cos(at.yaw),s=Math.sin(at.yaw);
      const beside={x:at.x-6*c+cross*s,z:at.z+6*s+cross*c};
      crew.update(now,beside);
      assert.equal(crew.greet(id,beside,now),null);
      assert.ok(frame.position.distanceTo(new THREE.Vector3(at.x,at.y,at.z))<1e-8);
      assert.ok(Math.abs(frame.rotation.y-at.yaw)<1e-8);
      if(i===20)assert.ok(crew.snapshot().onDeck.some(a=>a.id===id&&a.reply&&a.pose==='greet'));
      if(i>=27&&i<=47){
        const head=actor.getObjectByName('Head')!;
        const view=head.getWorldDirection(new THREE.Vector3())
          .applyQuaternion(frame.getWorldQuaternion(new THREE.Quaternion()).invert());
        if(!side)side=Math.sign(view.z);
        assert.ok(view.z*side>.75&&view.x<.15);
      }
    }
    const nearby=boatPose(ship,time+7,id,sample);
    const q={x:nearby.x+3,z:nearby.z};
    crew.update(time+6.9,q);
    assert.equal(crew.greet(id,q,time+6.9),null);
    assert.equal(crew.target(q,time+7)?.id,target.id);
  }
  assert.equal(crew.snapshot().spoken,WATCH.length);
  assert.equal(lines.size,4);
  controller.abort();
  assert.equal(crew.target(BOATS[5],200),null);
  assert.equal(crew.greet(5,BOATS[5],200),null);
  for(const model of original.portraits.models.values())model.dispose();
});

test('the fisherman lets go, waves and resumes fishing smoothly across LOD changes and pauses',()=>{
  const original=kit(),ship=BOATS[5];
  for(const hz of [14,30,60]){
    const group=new THREE.Group(),controller=new AbortController();
    const crew=fishingCrew(group,hz===14,lakeSampler(t,hz===14));
    crew.attach(original,controller.signal);
    const view=(time:number,r:number)=>{
      const p={x:ship.x+r,z:ship.z};
      crew.update(time,p);
      group.updateMatrixWorld(true);
      return p;
    };
    for(let time=7;time<10;time+=.1)view(time,5.55);
    const p=view(10,5.55);
    const state=()=>crew.snapshot().onDeck.find(a=>a.id===5)!;
    assert.equal(state().pose,'work');
    const frame=group.children.find(o=>Math.abs(o.position.x-ship.x)<.01)!;
    const actor=frame.children[0],line=frame.getObjectByName('Recolha da linha de pesca')!;
    const local=(joint:string)=>actor.worldToLocal(actor.getObjectByName(joint)!.getWorldPosition(new THREE.Vector3()));
    const hand=()=>local('RightHandIndex1');
    const sole=local('RightFoot');
    let prev=hand(),peak=-Infinity;
    assert.ok(line.visible&&crew.greet(5,p,10));
    for(let i=0;i<=hz*3;i++){
      const age=i/hz,range=age<.27?5.55:age<1.51?4.3:5.67;
      view(10+age,range);
      const point=hand();
      if(age>.2&&age<1.92)assert.ok(!line.visible);
      if(age>.65&&age<1.2)assert.ok(actor.getObjectByName('Jaw')!.rotation.x>.005);
      if(i===hz||i===Math.floor(hz*2.2)){
        for(let j=0;j<8;j++)view(10+age,range);
        assert.ok(hand().distanceTo(point)<1e-7);
      }
      assert.ok(local('RightFoot').distanceTo(sole)<1e-7);
      assert.ok(point.distanceTo(prev)*hz<3.1);
      peak=Math.max(peak,point.y-local('RightShoulder').y);
      prev=point;
    }
    assert.ok(peak>.21&&peak<.31);
    assert.ok(line.visible&&state().pose==='work'&&!state().reply);
    controller.abort();
  }
  for(const model of original.portraits.models.values())model.dispose();
});
