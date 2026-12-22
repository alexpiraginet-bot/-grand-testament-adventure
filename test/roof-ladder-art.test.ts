import assert from 'node:assert/strict';
import {test} from 'node:test';
import * as THREE from 'three/webgpu';
import {HAND_POST,LEAN,PARAPET,RAIL_BURY,RAIL_HALF,RUNG_RADIUS,WALL_GAP,
  rung,type RoofLadder,type RoofPoint} from '../src/roof-access.ts';
import {roofLadderArt} from '../src/roof-ladder-art.ts';

function maps(){
  const set=()=>({map:new THREE.Texture(),normalMap:new THREE.Texture(),roughnessMap:new THREE.Texture()});
  return {wood:set(),earth:set(),reed:set(),paving:set(),stone:set()};
}
function ladder(id:number,angle:number,count:number,x=0):RoofLadder{
  const dx=Math.sin(angle),dz=Math.cos(angle),step=.287+id%5*.005;
  const z=-5,y=2.4,rise=step*count-PARAPET+RUNG_RADIUS,run=step*count*LEAN;
  return {id,home:46+id,x,y,z,dx,dz,count,step,run,rise,
    start:{x:x-.47*dx,y,z:z-.47*dz},end:{x:x+(run+.83)*dx,y:y+rise,z:z+(run+.83)*dz}};
}
const v=()=>new THREE.Vector3();

test('near treads, uprights and bearer follow the climb contacts in every orientation',()=>{
  for(const mobile of [true,false])for(const [i,yaw] of [0,1.47,-2.98,Math.PI/2].entries()){
    const l=ladder(i,yaw,[11,14,15,12][i],i*100-50);
    const art=roofLadderArt([l],maps(),mobile);
    art.update(l.start);art.group.updateMatrixWorld(true);
    const forward=v().set(l.dx,0,l.dz),right=v().set(l.dz,0,-l.dx),down=v().set(0,-1,0);
    const aim=(p:RoofPoint,x:number,y:number,z:number,d:THREE.Vector3,range:number)=>{
      const start=v().copy(p).addScaledVector(right,x).addScaledVector(down,-y).addScaledVector(forward,z);
      return new THREE.Raycaster(start,d,0,range).intersectObjects(art.group.children,false)[0];
    };
    for(let j=1;j<=l.count;j++){
      const p=rung(l,j);
      for(const x of [-.2,0,.2]){
        const hit=aim(p,x,.111,0,down,.17);
        assert.ok(hit&&Math.abs(hit.point.y-p.y-RUNG_RADIUS)<1e-5);
      }
    }
    const last=rung(l,l.count);
    assert.ok(Math.abs(last.y+RUNG_RADIUS-l.end.y-PARAPET)<1e-6);
    assert.ok(aim(last,0,-.12,WALL_GAP+.06,forward.clone().negate(),.07));
    for(const s of [-1,1]){
      const x=s*RAIL_HALF;
      assert.ok(aim(l,x,-RAIL_BURY+.027,-.17,forward,.2));
      assert.ok(aim(last,x,HAND_POST-.08,-.11,forward,.165));
      assert.equal(aim(last,x,HAND_POST+.03,-.11,forward,.22),undefined);
    }
    for(const x of [-.3,0,.3])assert.equal(aim(last,x,.46,-.22,forward,.52),undefined);
    art.dispose();
  }
});

test('ladder prototypes have finite UVs, outward faces and non-degenerate cuts',()=>{
  for(const mobile of [false,true]){
    const art=roofLadderArt([ladder(0,0,13)],maps(),mobile);
    for(const m of art.group.children as THREE.InstancedMesh[]){
      const {index,attributes:a}=m.geometry;
      for(const attr of Object.values(a))assert.ok(attr.array.every(Number.isFinite),m.name);
      assert.ok(index&&index.array.every(i=>i<a.position.count));
      const ab=v(),ac=v(),normal=v(),p=v(),n=v();
      for(let i=0;i<index.count;i+=3){
        const A=index.getX(i),B=index.getX(i+1),C=index.getX(i+2);
        p.fromBufferAttribute(a.position,A);
        ab.fromBufferAttribute(a.position,B).sub(p);ac.fromBufferAttribute(a.position,C).sub(p);
        ab.cross(ac);
        assert.ok(ab.lengthSq()>1e-12,m.name);
        normal.setScalar(0);
        for(const j of [A,B,C]){
          n.fromBufferAttribute(a.normal,j);
          assert.ok(Math.abs(n.lengthSq()-1)<1e-4,m.name);
          normal.add(n);
        }
        assert.ok(ab.dot(normal)>0,m.name);
      }
    }
    art.dispose();
  }
});

test('four batches bound street and skyline costs, avoid uploads on small steps and release shared maps safely',()=>{
  const plan=Array.from({length:15},(_,i)=>ladder(i,.53*i,11+i%5,i*18));
  for(const mobile of [false,true]){
    const textures=maps(),scene=new THREE.Group(),art=roofLadderArt(plan,textures,mobile);
    scene.add(art.group);
    const {stats,update}=art;
    const meshes=art.group.children as THREE.InstancedMesh<THREE.BufferGeometry,THREE.MeshStandardMaterial>[];
    assert.equal(stats.batches,4);
    assert.ok(stats.bufferBytes<(mobile?210000:342000));
    let released=0,materialCount=0,textureCount=0;
    for(const t of Object.values(textures.wood))t.addEventListener('dispose',()=>{textureCount++;});
    for(const m of meshes){
      m.geometry.addEventListener('dispose',()=>{released++;});
      m.addEventListener('dispose',()=>{released++;});
      assert.ok(m.receiveShadow);
      if(m.castShadow){
        assert.equal(m.material.map,textures.wood.map);
        assert.equal(m.material.normalMap,textures.wood.normalMap);
        assert.equal(m.material.roughnessMap,textures.wood.roughnessMap);
      }
    }
    for(const mat of new Set(meshes.map(m=>m.material)))mat.addEventListener('dispose',()=>{materialCount++;});
    for(const l of plan){
      update(l);
      assert.ok(stats.near>=1&&stats.far>0&&stats.drawn===4);
      let triangles=0;
      for(const m of meshes){
        assert.ok(m.count<=m.instanceMatrix.count);
        assert.equal(m.visible,m.count>0);
        triangles+=m.count*m.geometry.index!.count/3;
      }
      assert.equal(stats.triangles,triangles);
      assert.ok(triangles<=(mobile?7900:15200)*stats.near+200*stats.far);
    }
    const end=plan.at(-1)!,updates=stats.updates;
    for(const x of [end.x,end.x+.8,NaN])update({x,z:end.z});
    assert.equal(stats.updates,updates);
    update({x:end.x+43,z:end.z});assert.equal(stats.drawn,1);
    update({x:-999,z:999});assert.equal(stats.drawn,0);
    const changes=stats.updates;
    art.dispose();art.dispose();update(plan[0]);
    assert.equal(stats.updates,changes);
    assert.equal(scene.children.length,0);assert.equal(art.group.children.length,0);
    assert.equal(released,8);assert.equal(materialCount,2);assert.equal(textureCount,0);
  }
});

test('the two tiers switch with hysteresis and retain the same distant silhouette',()=>{
  const l=ladder(5,-1.24,15,37);
  for(const mobile of [true,false]){
    const art=roofLadderArt([l],maps(),mobile),enter=mobile?10:16;
    for(const [offset,near] of [[1.25,0],[-1,1],[1.25,1],[3,0],[1.25,0]]){
      art.update({x:l.x+enter+offset,z:l.z});
      assert.equal(art.stats.near,near);assert.equal(art.stats.far,1-near);
      if(near)continue;
      const far=art.group.children.find(m=>m.visible) as THREE.InstancedMesh;
      assert.equal(far.count,l.count+5);
      const matrix=new THREE.Matrix4();
      for(let i=1;i<=l.count;i++){
        far.getMatrixAt(4+i,matrix);
        const centre=v().set(0,.5,0).applyMatrix4(matrix);
        assert.ok(centre.distanceTo(v().copy(rung(l,i)))<1e-5);
      }
    }
    art.dispose();
  }
});
