import {test} from 'node:test';
import assert from 'node:assert/strict';
import * as THREE from 'three/webgpu';
import {WELL_DRAW as W,wellFrame,releaseWell} from '../src/well-winch.ts';
import {wellWater} from '../src/well-water.ts';

function scene(){
  const water=wellWater();
  const [pail,jar,jet,pool,drops]=water.group.children as THREE.Mesh[];
  return {...water,pail,jar,jet,pool,drops:drops as THREE.InstancedMesh};
}

const positions=(m:THREE.Mesh)=>m.geometry.attributes.position;
const flight=W.filled-W.endFlow;

// Independent numerical integration of the horizontal section using
// the ceramic and wooden profiles. Distances and capacities are SI.
function volume(profile:number[][],tilt:number,height:number){
  const s=Math.abs(Math.sin(tilt)),c=Math.cos(tilt);
  let result=0;
  for(let j=1;j<profile.length;j++){
    const [r0,y0]=profile[j-1],[r1,y1]=profile[j];
    const n=1600;
    for(let i=0;i<n;i++){
      const u=(i+.5)/n,y=y0+(y1-y0)*u,r=r0+(r1-r0)*u;
      const q=Math.max(-1,Math.min(1,(y*c-height)/(Math.max(s,1e-10)*r)));
      result+=(y1-y0)*r*r*(Math.acos(q)-q*Math.sqrt(1-q*q))/n;
    }
  }
  return result;
}

test('the pail cuts the tilted staves and floor at the correct volume',()=>{
  const {update,pail,jar,dispose}=scene();
  const profile=[[W.bucketFoot,W.bucketBottom],[W.bucketInside,W.bucketHeight]];
  const capacity=volume(profile,0,1);
  let cuts=0;
  for(let i=0;i<=160;i++){
    const f=wellFrame(1.48+i*.027),c=Math.cos(f.tilt),s=Math.sin(f.tilt);
    update(f);
    assert.ok(pail.visible);
    const p=positions(pail);
    // The side contact includes a 0.84 mm meniscus. The surface has
    // no elevation oscillation along the contact ring.
    const line=p.getY(p.count-24)-f.bucket.y-.00084;
    assert.ok(Math.abs(volume(profile,f.tilt,line)/capacity-f.fill)<.0008);
    for(let j=0;j<p.count;j++){
      const x=p.getX(j)-f.bucket.x,y=p.getY(j)-f.bucket.y,z=p.getZ(j)-f.bucket.z;
      const h=c*y+s*z,r=Math.hypot(x,c*z-s*y);
      assert.ok(h>=W.bucketBottom-1e-6&&h<=W.bucketHeight+1e-6);
      assert.ok(r<=W.bucketFoot+(W.bucketInside-W.bucketFoot)*(h-W.bucketBottom)/(W.bucketHeight-W.bucketBottom)+1e-6);
      assert.ok(Math.abs(y-line)<.0023);
      if(h<W.bucketBottom+.00001)cuts++;
    }
  }
  assert.ok(cuts>50);
  const end=wellFrame(W.filled);
  update(end);
  assert.ok(jar.visible);
  const profileJar=[[.03,.012],[.048,.017],[.06,.042],[.064,.07],[.064,.098]];
  const level=positions(jar).getY(positions(jar).count-1)-end.jar.y-.0011;
  const received=volume(profileJar,0,level);
  assert.ok(Math.abs(received-capacity*(wellFrame(W.startFlow).fill-end.fill))<.000001);
  dispose();
});

test('the accelerating jet clears the mouth and the inner neck on uneven ground',()=>{
  const {jet,update,dispose}=scene();
  let through=0;
  for(const floor of [-.33,0,.03]){
    for(let i=0;i<155;i++){
      const f=wellFrame(W.startFlow+i/120,floor);
      update(f);
      if(!jet.visible)continue;
      const p=positions(jet),idx=jet.geometry.index!;
      let contact=false;
      for(let k=0;k<idx.count;k+=3){
        for(let j=0;j<3;j++){
          const a=idx.getX(k+j),b=idx.getX(k+(j+1)%3);
          const y=p.getY(a)-f.mouth.y,d=p.getY(b)-p.getY(a);
          const x=p.getX(a)-f.mouth.x,z=p.getZ(a)-f.mouth.z;
          if(y<=0&&y>=-.041)assert.ok(Math.hypot(x,z)<W.jarInside-.009);
          for(const h of [0,-.041]){
            const u=(h-y)/d;
            if(!(u>=0&&u<=1))continue;
            const dx=x+u*(p.getX(b)-p.getX(a)),dz=z+u*(p.getZ(b)-p.getZ(a));
            assert.ok(Math.hypot(dx,dz)<W.jarInside-.009);
            if(!h)contact=true;
          }
        }
      }
      if(contact)through++;
      if(f.t<W.startFlow+flight-.015)assert.equal(contact,false);
    }
  }
  assert.ok(through>315);

  const f=wellFrame(4.11);
  update(f);
  const p=positions(jet),center=new THREE.Vector3(),tmp=new THREE.Vector3();
  // Fit the sections away from the folded apron. At peak constant
  // discharge equal time steps must trace a parabola under gravity.
  const samples:number[]=[];
  for(let j=10;j<=22;j++){
    center.set(0,0,0);
    for(let i=0;i<18;i++)center.add(tmp.fromBufferAttribute(p,j*18+i));
    center.multiplyScalar(1/18);
    const age=(center.z-f.lip.z)/(f.mouth.z-f.lip.z)*flight;
    const start=f.lip.y+.0154;
    const byGravity=start+(f.mouth.y-start)*age/flight+4.905*age*(flight-age);
    assert.ok(Math.abs(center.y-byGravity)<.002);
    samples.push(center.y);
  }
  assert.ok(samples[0]-samples[1]<samples[11]-samples[12]);
  dispose();
});

test('letting go closes the spout without erasing liquid in flight',()=>{
  const {jet,pail,update,dispose}=scene();
  const start=wellFrame(4.008,-.21);
  update(start);
  const open=positions(jet).array.slice();
  update(releaseWell(start,0)!);
  assert.deepEqual(positions(jet).array,open);
  update(releaseWell(start,.103)!);
  assert.ok(jet.visible&&pail.visible);
  const p=positions(jet);
  for(let i=0;i<p.count;i++)assert.ok(p.getY(i)<start.lip.y-.021);
  update(releaseWell(start,.3)!);
  assert.ok(!jet.visible);
  update(releaseWell(wellFrame(3.39),.26)!);
  assert.ok(!jet.visible);
  dispose();
});

test('drops and waves track the pool on both the controlled and released descent',()=>{
  const {pool,drops,update,dispose}=scene();
  const heights=[1.63,1.65,1.67].map(t=>{
    update(wellFrame(t));
    assert.ok(drops.visible);
    return drops.instanceMatrix.array[13];
  });
  const g=(2*heights[1]-heights[0]-heights[2])/.02**2;
  assert.ok(Math.abs(g-9.81)<.001);
  for(const t of [2.5,3.9,5.44]){
    const start=wellFrame(t),impact=releaseWell(start,0)!.splashAt!;
    for(const age of [-.025,.085]){
      const f=releaseWell(start,impact-t+age)!;
      update(f);
      if(age<0){assert.ok(!pool.visible);continue;}
      assert.ok(pool.visible&&drops.visible);
      const p=positions(pool);
      let peak=-Infinity;
      for(let i=0;i<p.count;i++){
        assert.ok(Math.hypot(p.getX(i),p.getZ(i))<.57);
        assert.ok(p.getY(i)>=W.water);
        peak=Math.max(peak,p.getY(i)-W.water);
      }
      assert.ok(peak>.004&&peak<.023);
    }
  }
  dispose();
});

test('seeks and pauses are deterministic and the same small GPU buffers are reused',()=>{
  const {group,update,dispose}=scene(),items=group.children as THREE.Mesh[];
  const buffers=items.map(m=>positions(m).array);
  const snap=()=>items.map(m=>m.visible?
    m instanceof THREE.InstancedMesh?Array.from(m.instanceMatrix.array.slice(0,16*m.count)):
      Array.from(positions(m).array):[]);
  const frame=wellFrame(4.506,-.22);
  update(frame);
  const initial=snap();
  update(frame);
  assert.deepEqual(snap(),initial);
  for(let i=0;i<=384;i++){
    update(wellFrame(i/60));
    let draws=0,triangles=0;
    items.forEach((m,j)=>{
      assert.equal(positions(m).array,buffers[j]);
      if(!m.visible)return;
      draws++;
      const count=m instanceof THREE.InstancedMesh?m.count:1;
      triangles+=(m.geometry.index?.count??positions(m).count)*count/3;
      assert.ok(count>0);
      if(m instanceof THREE.InstancedMesh)assert.ok(count<=m.instanceMatrix.count);
      for(const a of Object.values(m.geometry.attributes))assert.ok(a.array.every(Number.isFinite));
    });
    assert.ok(draws<=5&&triangles<=1650);
    if(i===0||i===384)assert.equal(draws,0);
  }
  update(frame);
  assert.deepEqual(snap(),initial);
  new THREE.Group().add(group);
  let freed=0;
  const mark=()=>freed++;
  for(const m of items){
    m.geometry.addEventListener('dispose',mark);
    (m.material as THREE.Material).addEventListener('dispose',mark);
    if(m instanceof THREE.InstancedMesh)m.addEventListener('dispose',mark);
  }
  const expected=items.length*2+1;
  dispose();
  assert.equal(freed,expected);
  assert.equal(group.parent,null);
  assert.equal(group.children.length,0);
});
