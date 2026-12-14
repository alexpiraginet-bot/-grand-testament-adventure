import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {test} from 'node:test';
import * as THREE from 'three/webgpu';
import {lakeShoal} from '../src/lake-shoal.ts';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {renderedGroundHeight} from '../src/village-house-placement.ts';

const data=(id:string)=>JSON.parse(readFileSync(new URL('../public/world/cafarnaum'+id+'.json',import.meta.url),'utf8'));
const terrain=new Terrain(data(''),decodeHeights(data('-heights')));
const floor=(x:number,z:number)=>renderedGroundHeight(terrain,x,z);
const still={x:-12,y:-4,z:500};
const meshOf=(s:ReturnType<typeof lakeShoal>)=>s.group.children[0] as THREE.InstancedMesh<THREE.BufferGeometry,THREE.MeshStandardNodeMaterial>;
const at=(m:THREE.InstancedMesh,i:number)=>new THREE.Vector3().fromArray(m.instanceMatrix.array,i*16+12);

test('submerged shoal sleeps above water, freezes with the game and releases all GPU resources once',()=>{
  let samples=0;
  const shoal=lakeShoal((x,z)=>{samples++;return floor(x,z);},false);
  const {group,stats,update,dispose}=shoal,m=meshOf(shoal);
  assert.ok(!group.visible&&m.morphTexture);
  for(let i=0;i<100;i++)update(still,1/60,i,false);
  assert.equal(samples,0);assert.equal(stats.calls,0);
  for(let i=0;i<60;i++)update(still,1/60,i/60,true);
  assert.equal(stats.visible,18);assert.equal(stats.calls,1);
  const before=samples,version=m.instanceMatrix.version,beat=m.morphTexture!.version;
  update(still,0,6,true);update(still,1/60,6,false);update(still,1/60,7,false);
  assert.equal(samples,before);assert.equal(m.instanceMatrix.version,version);
  assert.equal(m.morphTexture!.version,beat);assert.equal(group.visible,false);
  let freed=0;
  const release=()=>{freed++;};
  m.geometry.addEventListener('dispose',release);m.material.addEventListener('dispose',release);
  m.material.map!.addEventListener('dispose',release);m.morphTexture!.addEventListener('dispose',release);
  dispose();dispose();update(still,1/60,8,true);
  assert.equal(group.children.length,0);assert.equal(freed,4);assert.equal(m.morphTexture,null);
  assert.equal(samples,before);assert.equal(stats.active,false);
});

for(const mobile of [true,false]){
  const profile=mobile?'mobile':'desktop';
  test(profile+' fish have a travelling tail wave, independent pectorals and a single instanced batch',()=>{
    const shoal=lakeShoal(floor,mobile),m=meshOf(shoal),g=m.geometry;
    assert.equal(shoal.group.children.length,1);
    assert.ok(m.isInstancedMesh&&m.material.map instanceof THREE.DataTexture);
    assert.ok(shoal.stats.triangles<=(mobile?5000:14000));
    assert.ok(g.morphTargetsRelative&&g.morphAttributes.normal!.length===3);
    const [s,c,fin]=g.morphAttributes.position!;
    let tail=0,head=0,left=0,right=0;
    for(let i=0;i<s.count;i++){
      const x=g.attributes.position.getX(i),a=Math.hypot(s.getZ(i),c.getZ(i));
      if(x<-.43)tail=Math.max(tail,a);
      if(x>.31)head=Math.max(head,a);
      if(fin.getZ(i)<0)left++;
      if(fin.getZ(i)>0)right++;
      assert.ok(Math.abs(new THREE.Vector3().fromBufferAttribute(g.attributes.normal,i).length()-1)<1e-5);
      for(const morph of [...g.morphAttributes.position!,...g.morphAttributes.normal!]){
        assert.ok(Number.isFinite(morph.getX(i)+morph.getY(i)+morph.getZ(i)));
      }
    }
    assert.ok(tail>.085&&head<.008&&left>4&&left===right);
    for(let i=0;i<90;i++)shoal.update(still,1/60,i/60,true);
    assert.equal(shoal.stats.visible,mobile?10:18);
    assert.equal(shoal.stats.schools,mobile?2:3);
    const weights=Array.from(m.morphTexture!.image.data!);
    for(let i=0;i<m.count;i++){
      const length=new THREE.Vector3().fromArray(m.instanceMatrix.array,i*16).length();
      assert.ok(length>.15&&length<.235);
    }
    shoal.update(still,1/30,2,true);
    assert.ok(Array.from(m.morphTexture!.image.data!).every((v,i)=>i%4===0||v!==weights[i]));
    shoal.dispose();
  });

  test(profile+' · an approaching stroke opens a gap, then the shoal returns to its own patrol',()=>{
    const pilot=lakeShoal(floor,mobile),quiet=lakeShoal(floor,mobile),moving=lakeShoal(floor,mobile);
    for(let i=0;i<=240;i++)pilot.update(still,1/60,i/60,true);
    const point=at(meshOf(pilot),0),probe=new THREE.Vector3();
    pilot.dispose();
    for(let i=0;i<=540;i++){
      const t=i/60,u=Math.max(0,1-Math.abs(t-4)/1.8);
      probe.copy(still).lerp(point,u);
      quiet.update(still,1/60,t,true);moving.update(probe,1/60,t,true);
      if(i>90)assert.ok(moving.stats.nearest>=1.2399);
      if(i===120||i===240||i===540){
        const control=at(meshOf(quiet),0),fish=at(meshOf(moving),0);
        if(i===120)assert.deepEqual(fish,control);
        if(i===240){assert.deepEqual(control,point);assert.ok(fish.distanceTo(point)>1.5);}
        if(i===540)assert.ok(fish.distanceTo(control)<.08);
      }
    }
    quiet.dispose();moving.dispose();
  });

  test(profile+' · real shallows, open lake and hull clearance through dives, turns and school replacement',()=>{
    const shoal=lakeShoal(floor,mobile),m=meshOf(shoal),fps=mobile?30:60;
    const visible=m.geometry.attributes.visibility,previous=Array(m.count).fill(0);
    const positions=Array.from({length:m.count},()=>new THREE.Vector3());
    let seen=0;
    for(let i=0;i<fps*48;i++){
      const t=i/fps;
      const p=t<22?{x:-19+9*Math.sin(t*.25),z:375+9*Math.cos(t*.16),y:-.85}
        :{x:1.8*(t-22),z:490+5*Math.cos(t*.32),y:-4+3*Math.sin(t*.44)};
      if(i===22*fps)previous.fill(0);
      shoal.update(p,1/fps,t,true);
      for(let j=0;j<m.count;j++){
        const opacity=visible.getX(j),before=previous[j];
        previous[j]=opacity;
        assert.ok(Math.abs(before-opacity)<.11);
        if(!opacity)continue;
        const q=at(m,j);
        if(before)assert.ok(positions[j].distanceTo(q)<3.8/fps);
        positions[j].copy(q);
        assert.ok(q.y<=-1.049&&q.y>=floor(q.x,q.z)+.699);
        assert.ok(q.distanceTo(p)>1.239);
        for(let k=0;k<j;k++)if(previous[k])assert.ok(q.distanceTo(positions[k])>.269);
        seen++;
      }
    }
    assert.ok(seen>fps*220);
    for(let i=0;i<80;i++)shoal.update({x:-3.65,y:-.4,z:350},1/fps,50+i/fps,true);
    assert.equal(shoal.stats.visible,0);
    assert.equal(shoal.group.visible,false);
    shoal.dispose();
  });
}

test('a shoal turns along a steep bank without jumping across the swimmer or another fish',()=>{
  const bank=(x:number)=>Math.sin(x*.5)*1.8-2.1;
  const shoal=lakeShoal(bank,false),m=meshOf(shoal),previous=Array.from({length:m.count},()=>new THREE.Vector3());
  for(let i=0;i<20*60;i++){
    const t=i/60,p={x:3*Math.cos(.25*t),z:500+2*Math.sin(.6*t),y:-.92};
    shoal.update(p,1/60,t,true);
    for(let j=0;j<m.count;j++){
      const q=at(m,j);
      if(m.geometry.attributes.visibility.getX(j)>.02){
        assert.ok(q.y>=bank(q.x)+.699&&q.distanceTo(p)>1.239);
        assert.ok(previous[j].distanceTo(q)<.064);
      }
      previous[j].copy(q);
    }
  }
  shoal.dispose();
});
