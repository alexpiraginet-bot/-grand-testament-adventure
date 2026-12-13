import assert from 'node:assert/strict';
import {test} from 'node:test';
import * as THREE from 'three/webgpu';
import {hangingRug,marketShade,tableRunner} from '../src/quarter-cloth.ts';
import {pantryMaterial} from '../src/quarter-pantry.ts';
import {provisions} from '../src/quarter-goods.ts';
import {marketScene} from '../src/market-scene.ts';
import {maps,stations} from '../tools/quarter/fixture.ts';

const layer=(group:THREE.Group,name:string)=>group.getObjectByName('Mercado / '+name) as THREE.InstancedMesh;

test('fabric moves from the rest pose without moving the line or supporting rails',()=>{
  for(const small of [false,true])for(const roof of [false,true]){
    const fabric=roof?marketShade(small):hangingRug(1,small);
    const pos=fabric.geometry.getAttribute('position');
    const rest=pos.array.slice();
    fabric.breeze(3.1);
    const drawn=pos.array.slice();
    let fixed=0,waving=0;
    for(let i=0;i<pos.count;i++){
      const y=rest[i*3+1],z=rest[i*3+2];
      const d=Math.hypot(pos.getX(i)-rest[3*i],pos.getY(i)-y,pos.getZ(i)-z);
      assert.ok(d<.16);
      if(roof?Math.abs(z)<.965:Math.abs(y)<.00001){
        assert.equal(d,0);fixed++;
      }
      if(d>.006)waving++;
    }
    assert.ok(fixed>12&&waving>12);
    fabric.breeze(3.1);
    assert.deepEqual(pos.array,drawn);
    fabric.breeze(50);
    fabric.breeze(3.1);
    assert.deepEqual(pos.array,drawn);
  }
});

test('goods have finite atlas coordinates, a common tabletop and compact mobile silhouettes',()=>{
  const mat=pantryMaterial(false),compact=pantryMaterial(true);
  assert.equal(mat.map?.colorSpace,THREE.SRGBColorSpace);
  assert.equal(mat.normalMap?.colorSpace,THREE.NoColorSpace);
  assert.equal((mat.map?.image as {width:number}).width,512);
  assert.equal((compact.map?.image as {width:number}).width,256);
  for(const service of ['bakery','fish','grains','fruit','potter'] as const){
    const full=provisions(service,false),small=provisions(service,true);
    assert.ok(full.index!.count>=small.index!.count);
    for(const geometry of [full,small]){
      const uv=geometry.getAttribute('uv');
      for(const value of uv.array)assert.ok(value>=0&&value<=1,service+' atlas');
      for(const value of geometry.getAttribute('normal').array)assert.ok(Number.isFinite(value));
      geometry.computeBoundingBox();
      const box=geometry.boundingBox!;
      assert.ok(Math.abs(box.min.y-.864)<.003,service+' table contact');
      assert.ok(box.max.x<1.10&&box.min.x>-1.10&&box.max.z<.43&&box.min.z>-.43);
    }
  }
  const linen=tableRunner(false);
  linen.computeBoundingBox();
  assert.ok(Math.abs(linen.boundingBox!.max.y-.864)<.004);
});

test('well rope stays on the bucket handle throughout the action and sleeps when idle',()=>{
  const well=stations.find(s=>s.kind==='well')!;
  const market=marketScene([well],maps,false);
  const b=layer(market.group,'bucket'),rope=layer(market.group,'rope');
  const matrix=new THREE.Matrix4();
  for(const t of [0,.16,.32,.5,.67,.84,1]){
    market.update(well,well.id,t,t);
    assert.equal(b.count,1);assert.equal(rope.count,1);
    b.getMatrixAt(0,matrix);
    const handle=new THREE.Vector3(0,.421,0).applyMatrix4(matrix);
    rope.getMatrixAt(0,matrix);
    const low=new THREE.Vector3().applyMatrix4(matrix);
    const high=new THREE.Vector3(0,1,0).applyMatrix4(matrix);
    assert.ok(handle.distanceTo(low)<.008);
    assert.ok(Math.abs(high.y-(well.y+2.08))<1e-5);
    assert.ok(Math.abs(handle.y-(well.y+.833+.95*Math.sin(t*Math.PI)))<1e-5);
  }
  market.update(well,null,0,5);
  const version=b.instanceMatrix.version;
  market.update(well,null,0,6);
  assert.equal(b.instanceMatrix.version,version);
  market.update({x:well.x+150,z:well.z},null,0,7);
  assert.equal(b.count,0);assert.equal(rope.count,0);
});

test('market distance changes swap each counter and shade as a single station',()=>{
  const bakery=stations.find(s=>s.kind==='bakery'&&s.canopy)!;
  const state=marketScene([bakery],maps,false);
  const counts=()=>['table','bakery','cloth','canopy','frame','trays','shade'].map(key=>layer(state.group,key).count);
  for(const [distance,expected] of [
    [1,[1,1,1,1,1,0,0]],
    [23,[1,1,1,1,1,0,0]],
    [26,[0,0,0,0,0,1,1]],
    [23,[0,0,0,0,0,1,1]],
    [19,[1,1,1,1,1,0,0]],
    [40,[0,0,0,0,0,1,1]],
    [200,[0,0,0,0,0,0,0]],
    [5,[1,1,1,1,1,0,0]],
  ] as const){
    state.update({x:bakery.x+distance,z:bakery.z},null,0);
    assert.deepEqual(counts(),expected);
  }
});


test('both canopy profiles clear the two timber crossbars beneath the linen',()=>{
  for(const mobile of [true,false]){
    const {geometry,breeze}=marketShade(mobile);
    const p=geometry.getAttribute('position'),idx=geometry.index!;
    for(const t of [0,1.55,2.95,4.44]){
      breeze(t);
      for(const sign of [-1,1]){
        const rail=.94*sign,top=2.293-sign*.113+.069;
        let crossed=0;
        for(let i=0;i<idx.count;i+=3){
          for(let j=0;j<3;j++){
            const a=idx.getX(i+j),b=idx.getX(i+(j+1)%3);
            const z=p.getZ(a),Z=p.getZ(b);
            if((z-rail)*(Z-rail)>=0)continue;
            const k=(rail-z)/(Z-z),y=p.getY(a)*(1-k)+p.getY(b)*k;
            assert.ok(y>top,'an exposed beam broke through the linen');
            crossed++;
          }
        }
        assert.ok(crossed>8);
      }
    }
  }
});
