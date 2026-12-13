import {test} from 'node:test';
import assert from 'node:assert/strict';
import {existsSync,readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js';
import {animatedActor} from '../src/animated-actor.ts';
import {gripLayer} from '../src/handwork-pose.ts';
import {DomesticPose} from '../src/domestic-pose.ts';
import {MILL_PIN,gripHeight,millAngle,millJoint,restingLever} from '../src/domestic-pose-mill.ts';
import {fixturePoint,Household,WORK_SECONDS} from '../src/household.ts';
import {furnishings} from '../src/village-furnishings.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {boxes,homes,maps,terrain} from '../tools/quarter/fixture.ts';
import {GALILEE,GalileeField} from '../src/galilee-field.ts';
import {galileeRoads} from '../src/galilee-roads.ts';
import {galileeTowns} from '../src/galilee-towns.ts';

const asset=new URL('../public/models/tripo-r1/heroi-2fe504810710.glb',import.meta.url);
const approved={skip:!existsSync(asset)?'Load the licensed actor with npm run assets.':false};
const h=homes[46],station=h.fixtures.find(f=>f.kind==='mill')!;
const center=fixturePoint(h,station),level=h.plan.y,action='mill:'+h.id;
const turn=h.plan.rot+Math.atan2(-station.x,-station.z);
const physics=()=>new VillagePhysics(terrain,homes,boxes.slice(homes.length));
const vec=()=>new THREE.Vector3();
const landmark=(side:string)=>side==='Left'?new THREE.Vector3(.003,.1251,-.0458):new THREE.Vector3(.003,.1232,.0467);
const matrix=(group:THREE.Group,name:string)=>{
  const m=group.getObjectByName('Casa / '+name) as THREE.InstancedMesh;
  assert.equal(m.count,1);
  const result=new THREE.Matrix4();
  m.getMatrixAt(0,result);return result;
};

// Actual deformed fingertips provide a check independent of any calibrated
// wrist landmark. Group vertices by the joint with the largest influence.
function handSkin(root:THREE.Group,side:string){
  const mesh=root.getObjectByProperty('isSkinnedMesh',true) as THREE.SkinnedMesh;
  const {skinIndex,skinWeight}=mesh.geometry.attributes;
  const groups=new Map<string,number[]>();
  const prefix='mixamorig'+side+'Hand';
  for(let i=0;i<skinIndex.count;i++){
    let pick=0;
    for(let k=1;k<4;k++)if(skinWeight.getComponent(i,k)>skinWeight.getComponent(i,pick))pick=k;
    const name=mesh.skeleton.bones[skinIndex.getComponent(i,pick)].name;
    if(!name.startsWith(prefix))continue;
    const key=name.slice(prefix.length).replace(/\d+$/,'')||'palm';
    if(!groups.has(key))groups.set(key,[]);
    groups.get(key)!.push(i);
  }
  assert.equal(groups.size,6);
  const point=vec();
  return (lever:THREE.Matrix4,grip:number)=>{
    const local=lever.clone().invert().multiply(mesh.matrixWorld);
    for(const [part,vertices] of groups){
      let nearest=Infinity;
      for(const i of vertices){
        mesh.getVertexPosition(i,point).applyMatrix4(local);
        if(Math.abs(point.y-grip)<.13)nearest=Math.min(nearest,Math.hypot(point.x,point.z));
      }
      assert.ok(Math.abs(nearest-MILL_PIN.gripRadius)<.0015,side+' '+part+' radial distance '+nearest);
    }
  };
}
async function actorFixture(life=new Household(physics())){
  // Read the approved skinned geometry and animations. Strip texture
  // references in memory for Node without touching the downloaded GLB.
  const bytes=readFileSync(asset),n=bytes.readUInt32LE(12);
  const source=JSON.parse(bytes.toString('utf8',20,20+n));
  delete source.images;delete source.textures;source.materials=[{}];
  for(const mesh of source.meshes)for(const part of mesh.primitives)part.material=0;
  const json=JSON.stringify(source);
  assert.ok(Buffer.byteLength(json)<=n);bytes.fill(32,20,20+n);bytes.write(json,20,'utf8');
  const data=bytes.buffer.slice(bytes.byteOffset,bytes.byteOffset+bytes.byteLength) as ArrayBuffer;
  const {scene,animations}=await new GLTFLoader().parseAsync(data,'');
  const actor=animatedActor(scene,animations),root=actor.root;
  actor.setGround(()=>level);
  const layer=new DomesticPose(root,life),tools=gripLayer(root);
  const joint=(id:string)=>root.getObjectByName('mixamorig'+id) as THREE.Bone;
  const place=(d:number,relative:number)=>{
    const yaw=Math.atan2(center.x+4.089,47.944-center.z);
    const p={x:center.x-d*Math.sin(yaw),z:center.z+d*Math.cos(yaw)};
    layer.restore();layer.update(.05,0,true);
    root.position.set(p.x,level,p.z);root.rotation.y=-yaw-relative;
    for(let i=0;i<100;i++)actor.update(0,.05);root.updateMatrixWorld(true);
    return p;
  };
  return {actor,root,life,layer,tools,joint,place};
}

test('the wooden lever and the moving stone share a socket, rest position and game clock',()=>{
  const life=new Household(physics());
  const {group,update}=furnishings([h],life,maps,false);
  const player={x:-4.089,z:47.944};
  assert.ok(life.use(action,player));
  for(const progress of [0,.125,.175,.42,.5,.772,.825,1]){
    life.job!.remaining=WORK_SECONDS.mill*(1-progress);
    update(player,100+progress);
    const angle=millAngle(turn,progress),socket=millJoint({...center,y:level},angle,vec());
    const lever=matrix(group,'lever'),rotor=matrix(group,'rotor');
    assert.ok(socket.distanceTo(vec().setFromMatrixPosition(lever))<.00001);
    assert.ok(socket.distanceTo(new THREE.Vector3(MILL_PIN.radius,MILL_PIN.base,0).applyMatrix4(rotor))<.00001);
    assert.ok(lever.determinant()>.99999&&lever.determinant()<1.00001);
    assert.ok(restingLever(turn,vec()).distanceTo(new THREE.Vector3(0,1,0).transformDirection(lever))<.00001);
    update(player,250);
    assert.deepEqual(matrix(group,'lever'),lever);
  }
  assert.equal(millAngle(turn,.175),turn);
  assert.ok(Math.abs(millAngle(turn,.5)-turn-Math.PI)<1e-10);
  assert.equal(millAngle(turn,.825),turn+2*Math.PI);
  const absent=new DomesticPose(new THREE.Group(),life);
  absent.start(action);absent.update(.05,0,false);
  assert.equal(absent.diagnostics().available,false);assert.equal(absent.lever,null);
});

test('left and right palms follow the actual instance with a fixed root, feet and link lengths',approved,async()=>{
  const {actor,root,life,layer,tools,joint,place}=await actorFixture();
  const {group,update}=furnishings([h],life,maps,false);
  const feet=['LeftFoot','RightFoot','LeftToeBase','RightToeBase'].map(joint);
  const pose=(side:string)=>['Arm','ForeArm','Hand'].map(id=>joint(side+id));
  for(const [d,turn] of [[.85,.37],[1.151705,-.066],[1.2,-.46]]){
    const who=turn>.19?'Left':'Right',arms=pose(who);
    const verifySkin=handSkin(root,who);
    const p=place(d,turn);
    const rootBase=root.matrixWorld.clone(),base=feet.map(f=>f.getWorldPosition(vec()));
    const links=arms.map(a=>({p:a.position.clone(),s:a.scale.clone()}));
    life.job=null;life.bag.grain=2;
    assert.ok(life.use(action,p));layer.start(action);
    let contact=0,previous:THREE.Vector3|null=null;
    for(let frame=0;frame<61;frame++){
      layer.restore();
      if(frame)life.tick(1/30,p);
      actor.update(0,1/30);tools.update(null,1/30);
      layer.update(1/30,0,false);
      update(p,frame/30,layer.lever);
      const check=layer.diagnostics();
      assert.deepEqual(root.matrixWorld,rootBase);
      for(const [i,foot] of feet.entries())assert.ok(foot.getWorldPosition(vec()).distanceTo(base[i])<.00001);
      for(const [i,arm] of arms.entries()){
        assert.deepEqual(arm.position,links[i].p);assert.deepEqual(arm.scale,links[i].s);
        assert.ok(Math.abs(arm.quaternion.length()-1)<1e-6);
      }
      const hand=arms[2],wrist=hand.getWorldPosition(vec());
      if(previous)assert.ok(previous.distanceTo(wrist)<.147);
      previous=wrist;
      if(!check.engaged)continue;
      assert.equal(check.hand,who.toLowerCase());
      assert.ok(check.contactError!==null&&check.contactError<.00001);
      const palm=landmark(who).applyQuaternion(hand.getWorldQuaternion(new THREE.Quaternion())).add(wrist);
      const lever=matrix(group,'lever');
      const handle=new THREE.Vector3(0,gripHeight(d),0).applyMatrix4(lever);
      assert.ok(palm.distanceTo(handle)<.00001);
      verifySkin(lever,gripHeight(d));
      contact++;
    }
    assert.ok(contact>=35);
  }
});

test('every regional mill preserves the grip after conversion to a float32 instance matrix',approved,async t=>{
  const previous=terrain.region;
  t.after(()=>{terrain.region=previous;});
  terrain.extend(new GalileeField(readFileSync(new URL('../public/'+GALILEE.url,import.meta.url)),terrain));
  const towns=galileeTowns(terrain,galileeRoads(terrain),homes.length);
  const all=[...homes,...towns.flatMap(town=>town.homes)];
  // Interior walls, furniture and doors, without traffic or outdoor stalls.
  const space=new VillagePhysics(terrain,all,[]);
  const {actor,root,layer,life,joint}=await actorFixture(new Household(space));
  const view=furnishings(all,life,maps,false);
  const handles=view.group.getObjectByName('Casa / lever') as THREE.InstancedMesh;
  const matrix=new THREE.Matrix4(),point=vec(),axis=vec();
  const stages=process.env.GTA_MILL_SWEEP==='1'?[.176,.29,.426,.50,.60,.75,.824]:[.5];
  const feet=['LeftFoot','RightFoot','LeftToeBase','RightToeBase'].map(joint);
  let mills=0,cases=0,maximum=0,drift=0,floor=0;
  actor.setGround(()=>floor);
  for(const room of all){
    const f=room.fixtures.find(item=>item.kind==='mill');
    if(!f)continue;
    const target=fixturePoint(room,f),id='mill:'+room.id;
    const front=Math.atan2(room.plan.x-target.x,room.plan.z-target.z);
    floor=room.plan.y;
    mills++;
    for(const side of [-.48,0,.48])for(const d of [.9,1.2]){
      const x=target.x+d*Math.sin(front+side),z=target.z+d*Math.cos(front+side);
      assert.ok(space.at(x,z)===room&&!space.blocked(x,z)&&space.clearLine({x,z},target),id);
      layer.update(0,0,true);
      root.position.set(x,floor,z);
      root.rotation.y=-Math.atan2(target.x-x,z-target.z)-(side>0 ? .32 : -.09);
      actor.update(0,1/30);root.updateMatrixWorld(true);
      const start=feet.map(foot=>foot.getWorldPosition(vec()));
      life.job=null;life.bag.grain=1;
      assert.ok(life.use(id,{x,z}));layer.start(id);
      const arm=side>0?'Left':'Right',hand=joint(arm+'Hand');
      for(const stage of stages){
        life.job!.remaining=WORK_SECONDS.mill*(1-stage);
        layer.update(1/60,0,false);
        assert.ok(layer.diagnostics().engaged,id);
        const palm=landmark(arm).applyQuaternion(hand.getWorldQuaternion(new THREE.Quaternion())).add(hand.getWorldPosition(vec()));
        view.update({x,z},stage,layer.lever);
        let error=Infinity;
        for(let i=0;i<handles.count;i++){
          handles.getMatrixAt(i,matrix);
          point.set(0,gripHeight(d),0).applyMatrix4(matrix);
          error=Math.min(error,point.distanceTo(palm));
        }
        maximum=Math.max(maximum,error);
        for(const [j,foot] of feet.entries())drift=Math.max(drift,foot.getWorldPosition(axis).distanceTo(start[j]));
        cases++;
      }
    }
  }
  assert.ok(mills>homes.length/2&&cases===mills*6*stages.length);
  assert.ok(maximum<.002&&drift<1e-6);
  t.diagnostic(JSON.stringify({mills,cases,maximum,drift}));
});

test('a single input releases the handle, a paused release is stable and the job continues',approved,async()=>{
  const {actor,root,life,layer,tools,place}=await actorFixture();
  const p=place(1.15,-.06);
  assert.ok(life.use(action,p));layer.start(action);
  const frame=(dt:number,speed=0,blocked=false)=>{
    layer.restore();actor.update(speed,dt);tools.update(null,dt);
    life.tick(dt,p);layer.update(dt,speed,blocked);
  };
  const sample=()=>[...actor.diagnostics().skeleton,...(layer.lever?.axis.toArray()??[])];
  for(let i=0;i<18;i++)frame(1/30);
  assert.ok(layer.diagnostics().engaged);
  const testPause=()=>{
    const initial=sample(),weight=layer.diagnostics().weight;
    for(let i=0;i<30;i++)frame(0);
    assert.equal(layer.diagnostics().weight,weight);
    for(const [i,c] of sample().entries())assert.ok(Math.abs(c-initial[i])<1e-6);
  };
  testPause();frame(1/30,.1);
  assert.equal(layer.diagnostics().engaged,false);
  testPause();
  for(let i=0;i<6;i++)frame(1/30);
  assert.equal(layer.lever,null);assert.equal(layer.diagnostics().action,null);
  assert.equal(life.job?.kind,'mill');
  assert.equal(root.position.y,level);
  for(let i=0;i<40;i++)frame(1/30);
  assert.equal(life.job,null);assert.equal(life.bag.flour,1);
});

test('other gestures have precedence and an unreachable mill does not claim hand contact',approved,async()=>{
  const {actor,life,layer,tools,place}=await actorFixture();
  const p=place(1.15,0);layer.start(action);
  assert.equal(layer.diagnostics().action,null);
  assert.ok(life.use(action,p));layer.start(action);
  life.tick(.8,p);layer.update(.05,0,false);assert.ok(layer.diagnostics().engaged);
  layer.restore();actor.update(0,.05);tools.update('jar',.05);
  const carrying=actor.diagnostics().skeleton;
  layer.update(.05,0,true);
  assert.deepEqual(actor.diagnostics().skeleton,carrying);
  assert.equal(layer.lever,null);assert.equal(layer.diagnostics().action,null);
  place(1.43,0);layer.start(action);layer.update(.05,0,false);
  assert.equal(layer.diagnostics().engaged,false);
  assert.equal(layer.lever,null);
  place(1.11,Math.PI);layer.start(action);
  assert.equal(layer.diagnostics().action,null);
});

test('turning against an obstacle or leaving the house lets go even without a reported walk speed',approved,async()=>{
  const {root,life,layer,place}=await actorFixture();
  const p=place(.9,0);
  assert.ok(life.use(action,p));
  const start=()=>{
    life.job!.remaining=.9;
    layer.start(action);layer.update(1/60,0,false);
    assert.ok(layer.diagnostics().engaged);
  };
  start();
  root.rotation.y+=.13;
  layer.update(1/60,0,false);assert.equal(layer.diagnostics().engaged,false);
  for(let i=0;i<11;i++)layer.update(1/60,0,false);
  assert.equal(layer.lever,null);
  start();
  root.position.x+=2;
  layer.update(1/60,0,false);
  assert.equal(layer.diagnostics().action,null);assert.equal(layer.lever,null);
});

test('the swinging door never flips the hand between the two faces of the leaf',approved,async()=>{
  const {actor,root,life,layer,joint}=await actorFixture();
  const door=life.physics.doors.get(5)!;
  const at={...door.leaf},c=Math.cos(at.rot),s=Math.sin(at.rot);
  // Near the moving tip, the character can cross the infinite plane of
  // the door even though the physical sweep is clear on the whole arc.
  for(const [u,v,open] of [[.83,-.87,0],[.83,-1.21,1],[.02,.357,1],[0,.87,0]]){
    life.physics.restore(open?[5]:[]);
    const x=at.x+c*u+s*v,z=at.z-s*u+c*v,level=life.physics.heightAt(x,z);
    assert.ok(!life.physics.blocked(x,z));
    root.position.set(x,level,z);root.rotation.y=-Math.atan2(at.x-x,z-at.z);
    actor.setGround(()=>level);
    for(let i=0;i<30;i++)actor.update(0,.05);
    assert.ok(life.use('door:5',{x,z}));layer.start('door:5');
    const {hand}=layer.diagnostics();assert.ok(hand);
    const wrist=joint(hand==='right'?'RightHand':'LeftHand');
    let previous=wrist.getWorldPosition(vec());
    for(let i=0;i<48;i++){
      layer.restore();actor.update(0,1/60);life.tick(1/60,{x,z});layer.update(1/60,0,false);
      const here=wrist.getWorldPosition(vec());
      assert.ok(here.distanceTo(previous)<.10);
      previous=here;
    }
    assert.equal(door.open,!open);assert.equal(door.moving,false);
    assert.equal(layer.diagnostics().action,null);
  }
});

test('lamp, water, grain, oven and rest direct the gaze and restore the animated skeleton',approved,async()=>{
  const {actor,root,life,layer,joint}=await actorFixture();
  const points=[
    {id:'water:46',x:-4.394,z:44.458,yaw:.005},
    {id:'lamp:46',x:-.912,z:44.103,yaw:-.087},
    {id:'oven:5',x:-14.029,z:31.831,yaw:-.18},
    {id:'grain:0',x:-17.783,z:.182,yaw:.643},
    {id:'mat:46',x:-1.458,z:47.627,yaw:2.53},
  ];
  life.bag.flour=1;
  for(const {id,x,z,yaw} of points){
    actor.setGround(()=>life.physics.heightAt(x,z));
    root.position.set(x,life.physics.heightAt(x,z),z);root.rotation.y=-yaw;
    actor.update(0,.05);root.updateMatrixWorld(true);
    const base=actor.diagnostics().skeleton;
    const before=joint('Head').getWorldQuaternion(new THREE.Quaternion());
    const hands=['LeftHand','RightHand'].map(joint),neutral=hands.map(h=>h.getWorldPosition(vec()));
    assert.ok(life.use(id,{x,z}));layer.start(id);
    for(let i=0;i<14;i++)layer.update(1/30,0,false);
    assert.equal(layer.diagnostics().action,id);
    const after=joint('Head').getWorldQuaternion(new THREE.Quaternion());
    assert.ok(after.angleTo(before)>.12);
    const reaches=hands.some((h,i)=>h.getWorldPosition(vec()).distanceTo(neutral[i])>.15);
    assert.equal(reaches,!id.startsWith('mat:'));
    layer.restore();assert.deepEqual(actor.diagnostics().skeleton,base);
    layer.update(.05,0,true);
  }
});
