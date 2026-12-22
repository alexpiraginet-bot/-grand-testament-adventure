import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {BASKET_MOORING as anchor,BASKET_HANDLE,FisherBasketDrift,createFisherBasket} from '../src/fisher-basket.ts';
import {BOATS,boatPose,boatGeometry,SKIFF,hull} from '../src/harbor-fleet.ts';
import {harborMaterials} from '../src/harbor-mesh.ts';
import type {HouseMaps} from '../src/facade-materials.ts';
import {lakeSampler} from '../src/lake-surface.ts';
import {harborLayout} from '../src/harbor-pier.ts';
import {FreeBoatWater,FREE_BOATS,type FloatPose} from '../src/free-boat-water.ts';
import {FreeBoatPilot} from '../src/free-boat-pilot.ts';
import {SkiffPilot,GATE} from '../src/harbor-ride-pilot.ts';
import {LakeChart} from '../src/lake-voyage-water.ts';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {GalileeField} from '../src/galilee-field.ts';
import {renderedGroundHeight} from '../src/village-house-placement.ts';
import type {Vec2} from '../src/missions.ts';

const read=(file:string)=>readFileSync(new URL('../public/world/'+file,import.meta.url));
const json=(file:string)=>JSON.parse(read(file+'.json').toString());
const core=()=>new Terrain(json('cafarnaum'),decodeHeights(json('cafarnaum-heights')));
const small=core(),world=core();
world.extend(new GalileeField(read('galilee-r17.bin'),world));
const mats=harborMaterials({} as HouseMaps,false);
const distance=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);

// Independent clearance observation against the actual rim profile.
const rim=Array.from({length:161},(_,i)=>{
  const [x,,z]=hull(i/80-1,1,1);return {x,z};
});
function gap(p:Vec2,b:FloatPose,id:number){
  const c=Math.cos(b.yaw),s=Math.sin(b.yaw),dx=p.x-b.x,dz=p.z-b.z,k=BOATS[id].scale;
  const x=(dx*c-dz*s)/k,z=Math.abs(dx*s+dz*c)/k;
  if(Math.abs(x)>6||z>3)return 1;
  if(z<1.15*Math.max(0,1-(x/4.15)**2)**.66)return -1;
  let m=Infinity;
  for(const r of rim)m=Math.min(m,(x-r.x)**2+(z-r.z)**2);
  return Math.sqrt(m)*k;
}

test('the entire line stays off land, piles and unpiloted hulls on both maps',()=>{
  for(const field of [small,world]){
    for(let i=-22;i<=22;i++)for(let j=-22;j<=22;j++){
      if(i*i+j*j>22**2)continue;
      assert.ok(renderedGroundHeight(field,anchor.x+i/2,anchor.z+j/2)<-2);
    }
    for(const q of harborLayout(field).solids){
      assert.ok(distance(q,anchor)>Math.hypot(q.hx,q.hz)+25);
    }
    const chart=new LakeChart(field,GATE,.475*.93,(x,z)=>field.heightAt(x,z)<-.55);
    for(const p of [GATE,{x:-21,z:363.3}])for(let i=0;i<=90;i++){
      assert.ok(chart.margin(anchor.x+(p.x-anchor.x)*i/90,anchor.z+(p.z-anchor.z)*i/90).margin>1);
    }
  }
  for(const [id,b] of BOATS.entries())for(let i=0;i<=540;i++){
    const q=boatPose(b,i*.25,id,()=>0);
    assert.ok(distance(q,anchor)>4.2*b.scale+20.7);
  }
});

test('the fisherman can see the floating handle over his gunwale throughout the swell',()=>{
  const plan=BOATS[5],model=boatGeometry(plan,mats,true,5),ray=new THREE.Raycaster();
  const sample=lakeSampler(small,false),basket=new FisherBasketDrift();
  for(let i=0;i<=100;i++){
    const t=i*.43,b=boatPose(plan,t,5,sample),p=basket.step(t,.43);
    model.position.set(b.x,b.y,b.z);model.scale.setScalar(plan.scale);
    model.rotation.set(b.roll,b.yaw,b.pitch,'YXZ');model.updateMatrixWorld(true);
    const eye=new THREE.Vector3(-1.79,.174+1.6/plan.scale,0).applyMatrix4(model.matrixWorld);
    const target=new THREE.Vector3(p.x,BASKET_HANDLE.y+sample(p.x,p.z,t),p.z);
    ray.far=target.distanceTo(eye);
    assert.ok(ray.far>24&&ray.far<42);
    ray.set(eye,target.sub(eye).normalize());
    assert.equal(ray.intersectObject(model,true).length,0);
  }
  model.traverse(obj=>{if(obj instanceof THREE.Mesh)obj.geometry.dispose();});
});

test('free drift is continuous, bounded, pause-safe and independent of frame rate',()=>{
  const d=new FisherBasketDrift(),identity=d.point;
  let max=0,min=Infinity,path=0;
  for(let i=0;i<=1800;i++){
    const prior={...d.point},point=d.step(i/30,i?1/30:0);
    assert.equal(point,identity);assert.ok(distance(point,anchor)<1.81);
    max=Math.max(max,point.x);min=Math.min(min,point.x);
    if(i){
      const delta=distance(point,prior);
      path+=delta;assert.ok(delta<.016);
    }else max=point.x;
  }
  assert.ok(max-min>2.5&&path>9);
  const snapshot={...d.point};
  for(const dt of [0,-1,NaN,Infinity])assert.deepEqual(d.step(63,dt),snapshot);
  assert.ok(distance(snapshot,new FisherBasketDrift().step(60,0))<1e-8);
});

test('all nine real helms get within recovery reach while passing the basket at rowing pace',()=>{
  for(const id of [SKIFF,...FREE_BOATS] as const){
    const basket=new FisherBasketDrift(),water=new FreeBoatWater(small,harborLayout(small).solids);
    const pilot=id===SKIFF?new SkiffPilot():new FreeBoatPilot(id,water,{x:-28,z:385,yaw:0});
    if(pilot instanceof SkiffPilot){
      pilot.x=-28;pilot.z=385;pilot.heading=Math.PI/2;pilot.phase='free';
      pilot.bindFleet(water,new Map());
    }
    const pose={x:pilot.x,z:pilot.z,yaw:0},readPose=(k:number)=>k===id?pose:undefined;
    let available=0;
    for(let i=0;i<=720;i++){
      const t=i/30,dt=i?1/30:0;
      water.beginFrame(t,readPose);
      pilot.tick({move:{x:0,y:.46},run:false},dt);
      pose.x=pilot.x;pose.z=pilot.z;pose.yaw=Math.PI/2-pilot.heading;
      const p=basket.step(t,dt,readPose),offset=id===SKIFF?.442:-.4*BOATS[id].scale;
      const seat={x:pose.x+offset*Math.cos(pose.yaw),z:pose.z-offset*Math.sin(pose.yaw)};
      assert.ok(gap(p,pose,id)>.51);
      if(distance(p,seat)<=2.65)available+=dt;
      if(pose.x>anchor.x+9)break;
    }
    assert.ok(available>1,'helm '+id);
  }
});

test('a passing bow or broadside sweeps the basket aside and the slack line restores it',()=>{
  for(const hz of [4,15,60])for(const yaw of [0,Math.PI/2]){
    const m=new FisherBasketDrift(),o=new FisherBasketDrift();
    const q={x:anchor.x-13,z:anchor.z,yaw};
    const move=(id:number)=>id===13?q:null;
    let pushed=0;
    for(let i=0;i<=22*hz;i++){
      const t=i/hz,dt=i?1/hz:0;
      q.x=anchor.x-13+4.3*t;
      const p=m.step(t,dt,move);
      pushed=Math.max(pushed,distance(p,o.step(t,dt)));
      assert.ok(distance(p,anchor)<10);
      assert.ok(gap(p,q,13)>.51);
    }
    assert.ok(pushed>.6);
    assert.ok(distance(m.point,o.point)<.002);
  }
});

test('a cluster already moored across the submerged net cannot swallow the basket on spawn',()=>{
  const d=new FisherBasketDrift(),hulls=new Map<number,FloatPose>();
  for(const [i,id] of [3,6,10,12].entries())hulls.set(id,{x:anchor.x,z:anchor.z+(i-1.5)*2.51,yaw:0});
  for(let j=0;j<=120;j++){
    const p=d.step(j/15,j?1/15:0,id=>hulls.get(id));
    for(const [id,h] of hulls)assert.ok(gap(p,h,id)>.51);
    assert.ok(distance(p,anchor)<=11);
  }
});

test('one shared wicker draw follows the rendered lake and is reusable at a carried socket',()=>{
  for(const mobile of [false,true]){
    const root=new THREE.Group(),strap=new THREE.Group(),sample=lakeSampler(world,mobile);
    const basket=createFisherBasket(root,mats,mobile,sample);
    const visible=()=>root.children.filter(o=>o.visible);
    let materialDisposed=false;
    const dispose=()=>{materialDisposed=true;};
    mats.wicker.addEventListener('dispose',dispose);
    basket.update(1,0,anchor,false);assert.equal(root.children.length,0);
    basket.update(2,1/30,BOATS[5],true);assert.equal(visible().length,1);
    assert.ok(basket.diagnostics().triangles<=550);
    basket.update(3,1/30,anchor,true);assert.equal(visible().length,1);
    const mesh=visible()[0] as THREE.Mesh;
    assert.ok(basket.diagnostics().detail&&basket.diagnostics().triangles<=1950);
    assert.equal(mesh.material,mats.wicker);assert.equal(mesh.castShadow,!mobile);
    assert.equal(basket.afloat,mesh.position);
    assert.ok(Math.abs(mesh.position.y-sample(basket.point.x,basket.point.z,3))<.004);
    const attr=mesh.geometry.getAttribute('position');
    for(let i=0;i<attr.count;i++)assert.ok(Math.hypot(attr.getX(i),attr.getZ(i))<.41);
    basket.update(4,.1,anchor,false);assert.equal(basket.afloat,null);
    const same=basket.model();assert.equal(same,mesh);strap.add(same);same.scale.setScalar(.72);
    basket.update(5,.1,anchor,true);
    assert.equal(same.parent,root);assert.equal(same.scale.x,1);
    basket.update(6,.1,{x:300,z:0},true);assert.equal(visible().length,0);
    basket.dispose();assert.equal(basket.afloat,null);
    assert.equal(root.children.length,0);assert.equal(materialDisposed,false);
    mats.wicker.removeEventListener('dispose',dispose);
  }
});

test('a turning helm among three moored boats does not eject a trapped float across the deck',()=>{
  const water=new FreeBoatWater(small,harborLayout(small).solids),d=new FisherBasketDrift();
  const pilot=new FreeBoatPilot(3,water,{x:-29,z:385.898,yaw:.1762});
  const hulls=new Map<number,FloatPose>([
    [3,pilot],[6,{x:-16.9966,z:381.9819,yaw:1.833}],
    [10,{x:-17.7591,z:388.9703,yaw:.7978}],[12,{x:-20.4917,z:379.1235,yaw:1.3281}],
  ]);
  const readPose=(id:number)=>hulls.get(id);
  const rudder=[0,-.2284,-.9658,.4856,-.9057,-.5759];
  for(let i=0;i<720;i++){
    const t=i/60,j=Math.floor(t/2);
    water.beginFrame(t,readPose);
    pilot.tick({move:{x:rudder[j],y:j===3?-1:1},run:false},1/60);
    const before={...d.point},p=d.step(t,i?1/60:0,readPose);
    if(i)assert.ok(distance(before,p)<.3);
    for(const [id,q] of hulls)assert.ok(gap(p,q,id)>.51);
  }
});
