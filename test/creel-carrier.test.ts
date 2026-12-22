import {test} from 'node:test';
import assert from 'node:assert/strict';
import * as THREE from 'three/webgpu';
import {VISIT_BOAT} from '../src/visit-boat.ts';
import {createCreelCarrier} from '../src/creel-carrier.ts';
import {BASKET_MOORING,createFisherBasket} from '../src/fisher-basket.ts';
import {boatPose,BOATS,SKIFF} from '../src/harbor-fleet.ts';
import {BASKET_OWNER,type BasketStage} from '../src/lake-basket.ts';
import {PILOT_BOATS} from '../src/free-boat-water.ts';
import {REGIONAL_BOATS,vesselScale,isRegionalBoat} from '../src/regional-boat.ts';
import {harborMaterials} from '../src/harbor-mesh.ts';
import type {HouseMaps} from '../src/facade-materials.ts';

const sample=(x:number,z:number,t:number)=>.072*Math.sin(.54*x+.76*z+1.82*t);
const materials=harborMaterials({} as HouseMaps,false);
const close=(a:number,b:number)=>assert.ok(Math.abs(a-b)<1e-6,`${a} ≉ ${b}`);
function fixture(){
  const group=new THREE.Group(),hero=new THREE.Group();
  const shape=createFisherBasket(group,materials,false,sample);
  const carrier=createCreelCarrier(group,shape,sample,()=>undefined);
  const body=(name:string,y:number)=>{
    const b=new THREE.Bone();b.name='mixamorig'+name;b.position.y=y;hero.add(b);return b;
  };
  body('Hips',.83);body('Neck',1.42);
  let t=0;
  const p:{x:number;z:number}={...BASKET_MOORING};
  const step=(stage:BasketStage,dt=1/60,helm:number|null=null,clear?:((x:number,z:number)=>boolean))=>{
    t+=dt;hero.position.set(p.x,-1.1,p.z);
    const id=helm??SKIFF;
    const plan=id===VISIT_BOAT?{...BOATS[12],scale:1}:isRegionalBoat(id)?{...BOATS[0],scale:vesselScale(id)}:BOATS[id];
    const pose=boatPose(plan,t,id,sample);
    carrier.update(t,dt,p,stage,hero,helm,pose,clear);
    assert.ok(group.children.filter(o=>o.visible&&o.name.startsWith('Cesto de junco')).length<=1);
    return {t,pose,state:carrier.diagnose(),item:shape.afloat};
  };
  return {group,hero,carrier,p,step};
}
test('one creel floats clear of the swimmer, yields before a pier and returns to the same moving socket',()=>{
  const {p,step,hero}=fixture();
  assert.equal(step(null).item,null);
  const first=step('accepted');
  assert.ok(first.item);
  const free=()=>true,blocked=()=>false;
  assert.ok(step('returned',.1,null,free).state.moving);
  for(let f=0;f<240;f++){
    hero.rotation.y=f*.008;p.x+=.009;
    const {state,item,t}=step('returned',1/60,null,free);
    assert.equal(item,first.item);assert.ok(item);
    if(f<25)continue;
    assert.equal(state.location,'tow');
    assert.ok(state.tether&&!state.straps);
    close(Math.hypot(p.x-item.x,p.z-item.z),1.04);
    assert.ok(Math.abs(item.y-sample(item.x,item.z,t))<.007);
  }
  let now=step('returned',.5,null,blocked);
  assert.equal(now.state.location,'back');
  assert.ok(now.state.straps&&!now.state.tether);
  assert.ok(now.item);close(Math.hypot(p.x-now.item.x,p.z-now.item.z),.435);
  now=step('returned',.5,null,free);assert.ok(now.state.tether);
});
test('the creel uses the live deck on public boats and the vacated story hull, then sits next to the fisherman after the handoff',()=>{
  for(const id of [SKIFF,...PILOT_BOATS,...REGIONAL_BOATS,VISIT_BOAT]){
    const {p,step}=fixture();
    const turn=new THREE.Quaternion(),angles=new THREE.Euler();
    for(let j=0;j<30;j++){
      const {state,item,pose}=step('returned',1/24,id);
      assert.equal(state.location,'deck');assert.ok(item);
      turn.setFromEuler(angles.set(pose.roll,pose.yaw,pose.pitch,'YXZ')).invert();
      const local=item.clone().sub(new THREE.Vector3(pose.x,pose.y,pose.z)).applyQuaternion(turn);
      close(local.x,id===VISIT_BOAT?1:vesselScale(id)*1.305);
      close(local.y,(id===VISIT_BOAT?.31:.176*vesselScale(id))+.068);close(local.z,0);
    }
    const plan=BOATS[BASKET_OWNER];p.x=plan.x;p.z=plan.z+3;
    const {t,state,item}=step('completed',1.5);
    assert.equal(state.location,'stern');assert.ok(item&&!state.moving);
    const pose=boatPose(plan,t,BASKET_OWNER,sample);
    turn.setFromEuler(angles.set(pose.roll,pose.yaw,pose.pitch,'YXZ')).invert();
    const local=item.clone().sub(new THREE.Vector3(pose.x,pose.y,pose.z)).applyQuaternion(turn);
    close(local.x,-2.5*plan.scale);close(local.y,.472*plan.scale+.068);
    p.z+=140;assert.equal(step('completed').item,null);
  }
});
test('no duplicate, suspended animation or phantom prop after pause, switching saves, photo mode or a rescue warp',()=>{
  const {hero,step,carrier,group,p}=fixture();
  step('accepted');
  const a=step('returned',.1),begin=a.item!.clone();assert.ok(a.state.moving);
  close(step('returned',0).item!.distanceTo(begin),0);
  p.z+=330;
  assert.equal(step('returned').state.moving,false);
  hero.visible=false;step('returned');assert.ok(!group.children.some(o=>o.visible));
  hero.visible=true;step('returned');assert.ok(group.children.some(o=>o.visible));
  carrier.reset();step(null);assert.ok(!group.children.some(o=>o.visible));
  Object.assign(p,BASKET_MOORING);
  step('accepted');carrier.reset();step(null);assert.ok(!group.children.some(o=>o.visible));
});
