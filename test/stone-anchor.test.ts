import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {stoneAnchor} from '../src/stone-anchor.ts';
import {lakeBedLife} from '../src/lake-bed-life.ts';
import {bufferBytes} from '../src/quarter-lod.ts';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {renderedGroundHeight} from '../src/village-house-placement.ts';

const read=(name:string)=>JSON.parse(readFileSync(new URL('../public/world/'+name+'.json',import.meta.url),'utf8'));
const terrain=new Terrain(read('cafarnaum'),decodeHeights(read('cafarnaum-heights')));
const floor=(x:number,z:number)=>renderedGroundHeight(terrain,x,z);
const textures=()=>({map:new THREE.Texture(),normalMap:new THREE.Texture(),roughnessMap:new THREE.Texture()});
const maps={stone:textures(),earth:textures(),reed:textures(),wood:textures(),paving:textures()};
const vec=(x=0,y=0,z=0)=>new THREE.Vector3(x,y,z);
type Mesh=THREE.Mesh<THREE.BufferGeometry,THREE.Material>;

function specimen(mobile:boolean){
  const anchor=stoneAnchor(floor,maps,mobile);
  anchor.update(0,true);
  const {group}=anchor;
  group.updateMatrixWorld(true);
  const [rock,rope,shadow]=group.children as Mesh[];
  const down=vec(0,-1).transformDirection(group.matrixWorld);
  const above=(u:number,v:number)=>new THREE.Raycaster(vec(u,.42,v).applyMatrix4(group.matrixWorld),down,0,.52);
  return {...anchor,rock,rope,shadow,above};
}

test('the slab is a closed surface with a through-hole clear of the cord',()=>{
  for(const mobile of [true,false]){
    const {rock,rope,above,dispose}=specimen(mobile);
    const p=rock.geometry.attributes.position,index=rock.geometry.index!;
    const edges=new Set<number>();
    for(let i=0;i<index.count;i+=3){
      for(let j=0;j<3;j++){
        const a=index.getX(i+j),b=index.getX(i+(j+1)%3);
        edges.add(a*p.count+b);
      }
    }
    assert.equal(edges.size,index.count);
    for(const pair of edges)assert.ok(edges.has((pair%p.count)*p.count+Math.floor(pair/p.count)));
    assert.equal(p.count-edges.size/2+index.count/3,0);
    for(let j=0;j<16;j++){
      const a=j*Math.PI/8;
      const ray=(r:number)=>above(.214+r*Math.cos(a),-.028+r*Math.sin(a));
      assert.equal(ray(.05).intersectObjects([rock,rope],false).length,0);
      assert.ok(ray(.144).intersectObject(rock,false).length);
    }
    dispose();
  }
});

test('the inspection view shows sand through the eye and two indigo bands across the saffron whipping',()=>{
  for(const mobile of [true,false]){
    const {group,point,rock,rope,dispose}=specimen(mobile);
    const camera=vec(point.x-.27,point.y+1,point.z-.69);
    const sight=(u:number,h:number)=>{
      const direction=vec(u,h,-.028).applyMatrix4(group.matrixWorld).sub(camera).normalize();
      return new THREE.Raycaster(camera,direction,0,2).intersectObjects([rock,rope],false);
    };
    assert.equal(sight(.214,.086).length,0);
    const pattern=Array.from({length:9},(_,i)=>{
      const hit=sight(.339+.0119*i,.19)[0];
      assert.ok(hit&&hit.object===rope&&hit.face);
      const rgb=vec().fromBufferAttribute(rope.geometry.attributes.color,hit.face.a);
      return rgb.z>10*rgb.x?'blue':rgb.x>10*rgb.z?'gold':'other';
    });
    assert.deepEqual(pattern,['gold','gold','blue','gold','gold','gold','blue','gold','gold']);
    const {position,flex}=rope.geometry.attributes;
    assert.ok(flex.array.some(w=>w>0)&&flex.array.every(w=>w>=0&&w<=.00601));
    for(let i=0;i<flex.count;i++)if(flex.getX(i))assert.ok(Math.abs(position.getX(i)-.386)>.052);
    dispose();
  }
});

test('the slab follows the sloping lake bed and clears existing clumps at the encounter',()=>{
  for(const mobile of [true,false]){
    const {group,point,rock,shadow,above,dispose}=specimen(mobile);
    assert.deepEqual(point,{x:-5,y:floor(-5,403)+.15,z:403});
    const width=new THREE.Box3().setFromObject(rock,true).getSize(vec()).x;
    assert.ok(width>=.85&&width<=1.1);
    const q=vec();
    for(const m of group.children as Mesh[]){
      const p=m.geometry.attributes.position;
      let low=Infinity,high=-Infinity;
      for(let i=0;i<p.count;i++){
        q.fromBufferAttribute(p,i).applyMatrix4(m.matrixWorld);
        const h=q.y-floor(q.x,q.z);
        low=Math.min(low,h);high=Math.max(high,h);
      }
      if(m===shadow)assert.ok(low>0&&high<.004);
      else assert.ok(low<-.01&&low>-.06&&high>.15&&high<.30);
    }
    const bed=lakeBedLife(floor,maps,mobile);
    bed.update(point,0,true);
    const plants=bed.group.getObjectByName('lake-bed-plants') as THREE.InstancedMesh;
    const matrix=new THREE.Matrix4(),p=plants.geometry.attributes.position;
    for(let i=0;i<plants.count;i++){
      plants.getMatrixAt(i,matrix);
      q.setFromMatrixPosition(matrix);
      if(Math.hypot(q.x-point.x,q.z-point.z)>1)continue;
      for(let j=0;j<p.count;j++){
        group.worldToLocal(q.fromBufferAttribute(p,j).applyMatrix4(matrix));
        if(q.y<=0)continue;
        const hit=above(q.x,q.z).intersectObject(rock,false)[0];
        assert.ok(!hit||.42-hit.distance<=q.y);
      }
    }
    bed.dispose();dispose();
  }
});

test('fixed buffers, bounded terrain sampling and idempotent disposal preserve shared maps',()=>{
  for(const mobile of [true,false]){
    let reads=0,released=0,shared=0,triangles=0;
    const {group,update,dispose}=stoneAnchor((x,z)=>{reads++;return floor(x,z);},maps,mobile);
    const mark=()=>{shared++;};
    for(const set of Object.values(maps))for(const map of Object.values(set))map.addEventListener('dispose',mark);
    new THREE.Scene().add(group);
    assert.equal(group.children.length,3);
    for(const m of group.children as Mesh[]){
      m.geometry.addEventListener('dispose',()=>{released++;});
      m.material.addEventListener('dispose',()=>{released++;});
      const {index,attributes}=m.geometry;
      assert.ok(index&&index.array.every(i=>i<attributes.position.count));
      for(const a of Object.values(attributes))assert.ok(a.array.every(Number.isFinite));
      triangles+=index.count/3;
    }
    assert.ok(triangles<=(mobile?4200:9600));
    assert.ok(bufferBytes(group)<(mobile?145000:320000));
    assert.equal(group.visible,false);assert.equal(reads,5);
    for(let i=0;i<90;i++)update(i/60,true);
    assert.ok(group.visible);update(3,false);assert.ok(!group.visible);
    update(NaN,true);assert.ok(!group.visible);
    dispose();dispose();update(5,true);
    assert.ok(!group.visible&&!group.parent&&!group.children.length);
    assert.equal(reads,5);assert.equal(released,6);assert.equal(shared,0);
    for(const set of Object.values(maps))for(const map of Object.values(set))map.removeEventListener('dispose',mark);
  }
});
