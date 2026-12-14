import {test} from 'node:test';
import assert from 'node:assert/strict';
import * as THREE from 'three/webgpu';
import {roofLadderArt} from '../src/roof-ladder-art.ts';
import {LEAN,PARAPET,RUNG_RADIUS,type RoofLadder} from '../src/roof-access.ts';

const set=()=>({map:new THREE.Texture(),normalMap:new THREE.Texture(),roughnessMap:new THREE.Texture()});
const maps={wood:set(),stone:set(),paving:set(),earth:set(),reed:set()};
type Art=ReturnType<typeof roofLadderArt>;
const meshes=(a:Art)=>a.group.children as THREE.InstancedMesh[];
function ladder(id:number,x:number,z:number):RoofLadder{
  const angle=id*1.171,dx=Math.sin(angle),dz=Math.cos(angle),count=11+id%5,step=.289+id%6*.003;
  const y=23+id%29*.14,rise=step*count+RUNG_RADIUS-PARAPET,run=step*count*LEAN;
  return {id,home:31+id,x,y,z,dx,dz,count,step,run,rise,
    start:{x:x-.47*dx,y,z:z-.47*dz},end:{x:x+(run+.83)*dx,y:y+rise,z:z+(run+.83)*dz}};
}

test('remote towns share a local capacity and only the departure and arrival sites are read on jumps',()=>{
  const observed=new Set<number>();
  const site=(i:number)=>({x:(i%12-6)*960,z:(Math.floor(i/12)-3)*1170});
  const town=(i:number)=>[-47,-7,-2,3,8,42].map((d,j)=>{
    const p=site(i),base=ladder(j,p.x+d,p.z);
    return {...base,id:i*6+j,home:i*6+j+10,get x(){observed.add(i);return base.x;}};
  });
  const plan=Array.from({length:144},(_,i)=>town(i)).flat();
  for(const low of [true,false]){
    const one=roofLadderArt(town(0),maps,low),all=roofLadderArt(plan,maps,low);
    assert.equal(all.stats.bufferBytes,one.stats.bufferBytes);
    let prior=-1;
    for(let n=0;n<144;n++){
      const id=n*67%144;
      observed.clear();all.update(site(id));
      assert.ok(observed.has(id));
      assert.ok([...observed].every(i=>i===id||i===prior),'unexpected visit to a remote base');
      assert.equal(all.stats.near,4);assert.equal(all.stats.far,2);
      assert.equal(all.stats.drawn,4);
      for(const m of meshes(all))assert.ok(m.count>0&&m.count<=m.instanceMatrix.count);
      prior=id;
    }
    observed.clear();all.update({x:-4200,z:-13000});assert.equal(all.stats.drawn,0);
    observed.clear();all.update({x:-4100,z:-13000});assert.equal(observed.size,0);
    all.dispose();one.dispose();
  }
});

function rows(m:THREE.InstancedMesh){
  const bytes=(a:THREE.InstancedBufferAttribute)=>Buffer.from(a.array.buffer,a.array.byteOffset,a.array.byteLength);
  const matrix=bytes(m.instanceMatrix),color=bytes(m.instanceColor!);
  return Array.from({length:m.count},(_,i)=>matrix.toString('base64',i*64,i*64+64)+color.toString('base64',i*12,i*12+12));
}

test('mixed rung counts keep every matrix and colour across cell edges, threshold reversals and teleports',()=>{
  for(const mobile of [true,false]){
    const near=mobile?10:16,far=mobile?76:116,r=far+6;
    const plan=Array.from({length:18},(_,i)=>ladder(i,-48*r+(i%6-2)*17,83*r+(Math.floor(i/6)-1)*16));
    const art=roofLadderArt(plan,maps,mobile);
    // Each isolated reference contains just one complete ladder. Their
    // union should survive compaction even when slot order changes.
    const records=plan.map(l=>{
      const single=roofLadderArt([l],maps,mobile);
      single.update(l);
      const close=meshes(single).map(rows);
      single.update({x:l.x+44,z:l.z});
      const distant=meshes(single).map(rows);
      single.dispose();return {l,close,distant,level:0};
    });
    for(const d of [0,-1,-4,-8,-15,-43,-78,-116,-157,-206,28,13,8,3,1,0,-1,2,17,58,127,-221,0]){
      const p={x:-48*r+d,z:83*r+Math.sin(d*.1)*12};
      art.update(p);
      const expected=meshes(art).map(()=>[] as string[]);
      for(const e of records){
        const distance=Math.hypot(p.x-e.l.x,p.z-e.l.z);
        e.level=distance<near+(e.level===2?2.5:0)?2:distance<far+(e.level?6:0)?1:0;
        if(e.level)for(const [i,parts] of (e.level===2?e.close:e.distant).entries())expected[i].push(...parts);
      }
      for(const [i,m] of meshes(art).entries()){
        assert.deepEqual(rows(m).sort(),expected[i].sort());
        assert.equal(m.visible,m.count>0);
        // Conservative whole-assembly bounds must include every corner,
        // even for a sloped rail or the tip of a tall hand post.
        const g=m.geometry;g.computeBoundingBox();
        const matrix=new THREE.Matrix4(),box=new THREE.Box3();
        for(let j=0;j<m.count;j++){
          m.getMatrixAt(j,matrix);box.copy(g.boundingBox!).applyMatrix4(matrix);
          assert.ok(m.boundingBox!.containsBox(box));
          assert.ok(m.boundingSphere!.containsPoint(box.min)&&m.boundingSphere!.containsPoint(box.max));
        }
      }
    }
    art.dispose();
  }
});

test('a skyline change leaves nearby buffers untouched and hidden transfers survive until the next render',()=>{
  for(const low of [true,false]){
    const range=low?76:116;
    const plan=[0,range-2,32,49].map((x,i)=>ladder(i,x,0));
    const a=roofLadderArt(plan,maps,low);
    const attrs=meshes(a).flatMap(m=>[m.instanceMatrix,m.instanceColor!].map(attr=>({
      m,attr,mirror:new Float32Array(attr.array.length),
    })));
    for(const {attr} of attrs)assert.equal(attr.usage,THREE.StaticDrawUsage);
    const render=()=>{
      for(const {m,attr,mirror} of attrs){
        if(!m.visible)continue;
        for(const {start,count} of attr.updateRanges)mirror.set(attr.array.subarray(start,start+count),start);
        const n=m.count*attr.itemSize;
        assert.deepEqual(mirror.subarray(0,n),attr.array.subarray(0,n));
        attr.clearUpdateRanges();
      }
    };
    a.update(plan[0]);render();
    const versions=()=>attrs.slice(0,6).map(({attr})=>attr.version);
    const initial=versions();
    a.update({x:-9,z:0});
    assert.equal(a.stats.near,1);assert.equal(a.stats.far,2);
    assert.deepEqual(versions(),initial);
    for(const {attr} of attrs.slice(6)){
      assert.equal(attr.updateRanges.length,1);
      assert.ok(attr.updateRanges[0].count<=(plan[1].count+5)*attr.itemSize);
    }
    // No render between leaving the horizon and appending the same
    // ladder. Both writes must reach the simulated device together.
    a.update(plan[0]);render();
    for(let i=0;i<90;i++){
      a.update({x:23+range*Math.sin(i*.21),z:2.1*Math.cos(i*.13)});
      if(i%5===4)render();
    }
    a.dispose();
  }
});
