import {test} from 'node:test';
import assert from 'node:assert/strict';
import {existsSync,readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js';
import {animatedActor} from '../src/animated-actor.ts';
import {gripLayer} from '../src/handwork-pose.ts';
import {createTraversalPose,type TraversalPoseState} from '../src/traversal-pose.ts';
import {Traversal,MOTION,type TravelSpace} from '../src/traversal.ts';

const file=new URL('../public/models/tripo-r1/heroi-2fe504810710.glb',import.meta.url);
const real={skip:!existsSync(file)?'Run assets preparation for the native traversal rig.':false};
const rest:TraversalPoseState={swim:0,speed:0,stroke:0,air:0,vy:0,land:0,bump:0};
const v=()=>new THREE.Vector3();
const close=(a:number,b:number,e=.001)=>assert.ok(Math.abs(a-b)<e,a+' ≠ '+b);

// Parse the shipped skeleton, walk, inverse binds and all skinned vertices
// in Node. Only the textures are omitted from this in-memory copy.
async function fixture(height=(_x:number,_z:number)=>0){
  const bytes=readFileSync(file),length=bytes.readUInt32LE(12);
  const gltf=JSON.parse(bytes.toString('utf8',20,20+length));
  delete gltf.images;delete gltf.textures;gltf.materials=[{}];
  for(const m of gltf.meshes)for(const p of m.primitives)p.material=0;
  const json=JSON.stringify(gltf);assert.ok(Buffer.byteLength(json)<=length);
  bytes.fill(32,20,20+length);bytes.write(json,20,'utf8');
  const buffer=bytes.buffer.slice(bytes.byteOffset,bytes.byteOffset+bytes.byteLength) as ArrayBuffer;
  const {scene,animations}=await new GLTFLoader().parseAsync(buffer,'');
  const actor=animatedActor(scene,animations),root=actor.root,pose=createTraversalPose(root);
  assert.ok(pose.diagnostics().available);
  actor.setGround(height);
  const mesh=scene.getObjectByProperty('isSkinnedMesh',true) as THREE.SkinnedMesh;
  const bone=(name:string)=>root.getObjectByName('mixamorig'+name) as THREE.Bone;
  const at=(name:string)=>bone(name).getWorldPosition(v());
  const local=(name:string)=>root.worldToLocal(at(name));
  const {skinIndex,skinWeight}=mesh.geometry.attributes;
  const groups={foot:[] as number[],hand:[] as number[]};
  for(let i=0;i<skinIndex.count;i++){
    const joint=mesh.skeleton.bones[skinIndex.getComponent(i,0)];
    if(skinWeight.getComponent(i,0)<.25)continue;
    if(/Foot|Toe/.test(joint.name))groups.foot.push(i);
    if(/Hand/.test(joint.name))groups.hand.push(i);
  }
  for(const ids of Object.values(groups))assert.ok(ids.length>100);
  function minimumY(group:keyof typeof groups,inside=(p:THREE.Vector3)=>true){
    const p=v();let min=Infinity;
    for(const i of groups[group]){
      mesh.getVertexPosition(i,p).applyMatrix4(mesh.matrixWorld);
      if(inside(p))min=Math.min(min,p.y);
    }
    return min;
  }
  function tick(action:Partial<TraversalPoseState>={},dt=1/60){
    const s={...rest,...action};
    pose.restore();
    actor.update(s.speed*(1-s.swim)*(1-s.air),dt);
    pose.apply(dt,s);
    root.updateMatrixWorld(true);
  }
  function settle(action:Partial<TraversalPoseState>={}){
    for(let i=0;i<120;i++)tick(action);
  }
  return {actor,pose,root,bone,at,local,tick,settle,minimumY,mesh,animations};
}

test('a missing or unrelated skeleton cannot move the actor root',()=>{
  const root=new THREE.Group();root.add(new THREE.Group());
  const pose=createTraversalPose(root);
  assert.equal(pose.diagnostics().available,false);
  pose.apply(.1,{...rest,swim:1,air:1,climb:.4});
  pose.restore();
  assert.equal(root.position.length(),0);
  assert.equal(root.children[0].position.length(),0);
});

test('the real swimmer reaches, sweeps, recovers, kicks and floats with the head above water',real,async()=>{
  const {root,pose,local,at,tick,settle,bone,minimumY}=await fixture(()=>-6);
  root.position.set(-2544,-MOTION.waterline,11760);root.rotation.y=-1.607;
  const moving={swim:1,speed:1.75,depth:6};
  settle(moving);
  const hand=local('RightHand'),heel=local('RightFoot');
  assert.ok(hand.z<-.72&&Math.abs(hand.x)<.16);
  const previous=bone('LeftForeArm').quaternion.clone();
  for(let i=1;i<=96;i++){
    const stroke=i*Math.PI/48;
    tick({...moving,stroke});
    const y=at('Head').y;
    assert.ok(y>.04&&y<.17,'head stays above the surface');
    const elbow=bone('LeftForeArm').quaternion;
    assert.ok(previous.angleTo(elbow)<.24,'no elbow reversal across keyframes');
    previous.copy(elbow);
    if(i===24)assert.ok(local('RightHand').x-local('LeftHand').x>1,'outward catch');
    if(i===48)assert.ok(local('RightHand').y<1&&local('RightHand').z>-.2,'hands pull down and in');
    if(i===72)assert.ok(local('RightFoot').x>heel.x+.12,'late frog kick');
  }
  assert.ok(local('RightHand').distanceTo(hand)<.0001,'continuous cyclic stroke');
  for(const depth of [.83,.98,1.47,4]){
    root.position.y=-Math.min(depth,MOTION.waterline);
    for(const speed of [0,.7,1.62]){
      settle({swim:1,depth,speed});
      const elbow=local('LeftForeArm');
      for(let i=0;i<12;i++){
        tick({swim:1,depth,speed,stroke:i*Math.PI/6});
        assert.ok(at('Head').y>.029);
        assert.ok(minimumY('foot')>-depth-.008,'sandals clear the lake floor');
        if(i===3)assert.ok(elbow.distanceTo(local('LeftForeArm'))>.025,'active tread / stroke');
      }
    }
  }
  assert.ok(pose.diagnostics().swim===1);
});

test('jump and fall use vertical velocity while touchdown preserves the planted ankles',real,async()=>{
  const {root,local,at,settle,tick,pose}=await fixture();
  settle();
  const motion=new Traversal();
  const body={pos:{x:0,z:0},heading:0};
  const world:TravelSpace={support:()=>0,ceiling:()=>Infinity,move:p=>p};
  motion.reset(body.pos,0);
  let height=0,landed=false,leg=0;
  for(let i=0;i<88;i++){
    motion.update(1/60,body,{x:0,z:0,run:false,jump:i===0},world);
    root.position.y=motion.y;
    tick({vy:motion.vy,air:motion.air,land:motion.land});
    if(motion.air>.9){
      leg||=pose.diagnostics().lead;
      assert.equal(pose.diagnostics().lead,leg,'no lead swap in flight');
    }
    if(Math.abs(motion.vy)<.35&&motion.airborne)height=Math.max(height,local('RightFoot').y);
    if(motion.landed){
      landed=true;
      assert.ok(local('RightFoot').y<.14,'releasing the pose must not repeat the apex');
    }
  }
  assert.ok(landed&&height>.20&&leg!==0);
  const hand=at('RightHand');
  tick({air:1,vy:-8});
  assert.ok(at('RightHand').x>hand.x+.08,'spread for balance');
  tick({air:1,vy:2.6,speed:4.3});
  const midair=local('RightFoot');
  tick({air:1,vy:2.6,speed:0},0);
  assert.ok(local('RightFoot').distanceTo(midair)<1e-6,'pause does not lose the running jump');
  settle();
  const right=at('RightFoot'),left=at('LeftFoot'),head=at('Head');
  tick({land:1});
  assert.ok(head.y-at('Head').y>.12,'the pelvis absorbs the impact');
  assert.ok(at('RightFoot').distanceTo(right)<.001&&at('LeftFoot').distanceTo(left)<.001);
});

test('a leap from the gunwale flows into a stroke as the feet break the surface',real,async()=>{
  const motion=new Traversal(),body={pos:{x:21,z:370},heading:0};
  const {root,tick,settle,local,at,pose}=await fixture(()=>motion.y);
  const world:TravelSpace={support:()=>-3,ceiling:()=>Infinity,move:(p,x,z)=>({x:p.x+x,z:p.z+z})};
  for(const fps of [15,60,120]){
    body.heading=0;
    motion.reset(body.pos,.41,false);
    root.position.set(body.pos.x,.41,body.pos.z);
    settle();
    motion.jumpOverboard(body,.41,Math.PI/2,{x:0,z:-1.6});
    let entered=false,launch=false;
    for(let i=0;i<1.5*fps;i++){
      motion.update(1/fps,body,{x:0,z:0,run:false,jump:false},world);
      root.position.set(body.pos.x,motion.y,body.pos.z);
      root.rotation.y=-body.heading;
      tick({speed:Math.hypot(motion.vx,motion.vz),air:motion.air,vy:motion.vy,land:motion.land,
        depth:motion.depth,swim:motion.swim,stroke:motion.stroke},1/fps);
      if(motion.air===1&&Math.abs(motion.vy)<.44){
        launch=true;
        assert.ok(local('Head').z<local('Hips').z-.19,'leans into the lateral launch');
        assert.ok(Math.abs(local('RightLeg').z-local('LeftLeg').z)>.14,'staggered knees');
      }
      if(motion.wet&&motion.air===0&&!motion.swimming&&motion.y<-.72){
        entered=true;
        assert.ok(pose.diagnostics().swim>.32);
        assert.ok(local('RightHand').z<-.26,'no return to walking during immersion');
      }
      if(motion.swimming)assert.ok(at('Head').y>.025);
    }
    assert.ok(launch&&entered&&motion.swimming);
  }
});

test('the real forearms plant both palms at the lip through the pull and release above it',real,async()=>{
  let support=0;
  const {root,tick,settle,at,local,minimumY,bone}=await fixture(()=>support);
  const yaw=.97,edge={x:-32,z:195};
  const offset=(gap:number)=>({x:edge.x-Math.sin(yaw)*gap,z:edge.z+Math.cos(yaw)*gap});
  for(const [top,floor,boat] of [[.62,.62,false],[.68,.31,true],[1.16,.6,false]] as const){
    const motion=new Traversal(),body={pos:offset(.67),heading:yaw};
    const grip={point:offset(boat?-1.05:-.67),edge,top,floor,heading:yaw,boat};
    const world:TravelSpace={support:()=>-3,ceiling:()=>Infinity,move:p=>p,ledge:()=>grip};
    motion.reset(body.pos,-3);
    root.position.set(body.pos.x,support=motion.y,body.pos.z);
    root.rotation.y=-yaw;
    settle({swim:1,depth:3});
    let contacts=0;
    const forearm=bone('RightForeArm'),last=forearm.quaternion.clone();
    for(let i=1;i<=80;i++){
      const dt=MOTION.climbSeconds/80;
      motion.update(dt,body,{x:0,z:0,run:false,jump:i===1},world);
      root.position.set(body.pos.x,support=motion.y,body.pos.z);
      const s=motion.pose;
      tick({...s,swim:motion.swim,depth:motion.depth},dt);
      assert.ok(last.angleTo(forearm.quaternion)<.65,'no sudden twist when reaching for the higher rail');
      last.copy(forearm.quaternion);
      if(s.climb!=null&&s.climb>=(top>1?.29:.19)&&s.climb<=.63){
        for(const side of ['Left','Right']){
          const wrist=local(side+'Hand');
          close(Math.abs(wrist.x),.256);
          close(wrist.z+s.ledgeZ!,.014);
          close(at(side+'Hand').y,top+.046);
        }
        close(minimumY('hand'),top,.008);contacts++;
      }
      if(top===floor&&i>=58)assert.ok(minimumY('foot',p=>(p.x-edge.x)*Math.sin(yaw)-(p.z-edge.z)*Math.cos(yaw)>0)>=top-.011);
    }
    assert.ok(contacts>=(top>1?26:30));
    assert.ok(local('Head').y>1.5,'upright on deck');
  }
});

test('the dry climb braces against the street and plants both soles within a 40 cm coping',real,async()=>{
  const street=7.5,yaw=2.95,edge={x:8.65,z:39.9};
  let support=street;
  const {root,tick,settle,minimumY}=await fixture(()=>support);
  const dx=Math.sin(yaw),dz=-Math.cos(yaw);
  const at=(d:number)=>({x:edge.x+dx*d,z:edge.z+dz*d});
  const depth=(p:THREE.Vector3)=>(p.x-edge.x)*dx+(p.z-edge.z)*dz;
  for(const stone of [.60,.66,.89]){
    const top=street+stone,body={pos:at(-.30),heading:yaw},motion=new Traversal();
    const grip={point:at(.17),edge,top,floor:top,heading:yaw,stone};
    const world:TravelSpace={support:()=>top,ceiling:()=>Infinity,move:p=>p,ledge:()=>grip};
    motion.reset(body.pos,street);
    root.position.set(body.pos.x,support=street,body.pos.z);
    root.rotation.y=-yaw;
    settle();
    for(let i=0;i<65;i++){
      motion.update(1/60,body,{x:0,z:0,run:false,jump:i===0},world);
      root.position.set(body.pos.x,support=motion.y,body.pos.z);
      tick(motion.pose);
      if(i<24)assert.ok(minimumY('foot')>street-.009,'no toe sinks below the street');
      if(i>=27&&i<=36)close(minimumY('hand'),top,.013);
      assert.ok(minimumY('foot',p=>depth(p)>0&&depth(p)<.40)>top-.014);
    }
    close(minimumY('foot'),top,.008);
    assert.ok(minimumY('foot',p=>depth(p)<0||depth(p)>.40)>top+.01);
  }
});

test('hands stay on the carried object through lift-off, impact and sidesteps',real,async()=>{
  const {actor,root,pose,bone,local,settle}=await fixture();
  root.position.set(36,0,-54);root.rotation.y=1.41;
  const grip=gripLayer(root);
  settle();
  for(const kind of ['jar','basket','yarn','bowl'] as const){
    const dt=1/60;
    for(let i=0;i<20;i++){pose.restore();actor.update(0,dt);grip.update(kind,dt);}
    for(const s of [
      {air:.3,vy:3.68},{air:1,vy:2.42},{air:1,vy:-.13},{air:1,vy:-6.8},
      {air:.26,land:.73},{land:1},{bump:.95},{bump:-.95},
    ]){
      pose.restore();actor.update(3.2*(1-(s.air??0)),dt);grip.update(kind,dt);
      const hands=['LeftHand','RightHand'].map(name=>({name,point:local(name),q:bone(name).getWorldQuaternion(new THREE.Quaternion())}));
      const right=local('RightLeg'),left=local('LeftLeg'),head=local('Head');
      pose.apply(dt,{...rest,...s,speed:3.2,loaded:true});
      for(const {name,point,q} of hands){
        assert.ok(point.distanceTo(local(name))<.001,kind+' wrist position');
        assert.ok(q.angleTo(bone(name).getWorldQuaternion(new THREE.Quaternion()))<.001,kind+' grip angle');
      }
      if(s.air===1&&(s.vy??0)>-.2)assert.ok(Math.max(local('RightLeg').distanceTo(right),local('LeftLeg').distanceTo(left))>.04);
      if(s.land===1)assert.ok(head.y-local('Head').y>.12);
      if(s.bump)assert.ok(Math.abs(head.x-local('Head').x)>.024);
    }
  }
});

test('the standing rower follows both blades without sliding on a pitched deck',real,async()=>{
  const deck=(x:number,z:number)=>.41+.016*x-.021*z;
  const {actor,pose,root,local,at}=await fixture(deck);
  root.position.set(3,deck(3,4),4);root.rotation.y=.75;
  const grip=gripLayer(root);
  const dt=1/60;
  let reach=0,back=0,turn=0;
  for(let i=0;i<192;i++){
    const wave=i*Math.PI/48,drive=Math.cos(wave)*.115,height=1.094+.227*(.5+.5*Math.sin(wave));
    const oars={left:[-.19,height,-.335+drive],right:[.19,height,-.335+(i<96?drive:-drive)]} as const;
    pose.restore();actor.update(0,dt);
    grip.update(null,dt,{reach:.52,lift:.25,oars});
    const anchors=['RightHand','LeftHand','RightFoot','LeftFoot'].map(name=>({name,p:at(name)}));
    const head=local('Head');
    pose.apply(dt,{...rest,oars});
    for(const {name,p} of anchors)assert.ok(at(name).distanceTo(p)<.001,name+' follows its contact');
    if(i<96){
      const dz=head.z-local('Head').z;
      reach=Math.max(reach,dz);back=Math.min(back,dz);
    }else turn=Math.max(turn,Math.abs(local('RightArm').z-local('LeftArm').z));
  }
  assert.ok(reach>.05&&back<-.03,'rocks into the catch and out of the pull');
  assert.ok(turn>.035,'opposing blades rotate the shoulders');
  const oars={left:[-.19,1.12,-.35],right:[.19,1.12,-.35]} as const;
  const motion=new Traversal(),body={pos:{x:3,z:4},heading:-.75};
  let high=0,free=0,landed=false;
  for(let i=0;i<80;i++){
    const floor=deck(3,4)+.025*Math.cos(3*i*dt);
    motion.ride(dt,body,floor,i===4);
    pose.restore();root.position.y=motion.y;
    const held=motion.inMotion||motion.air>0?undefined:{reach:.52,lift:.25,oars};
    actor.update(0,dt);grip.update(null,dt,held);
    const wrist=at('RightHand');
    pose.apply(dt,{...rest,oars:held?.oars,air:motion.air,vy:motion.vy,land:motion.land});
    const distance=at('RightHand').distanceTo(wrist);
    if(motion.air===1){
      high=Math.max(high,motion.y-floor);
      free=Math.max(free,distance);
    }
    if(motion.landed)landed=true;
    if(motion.air===0)assert.ok(distance<.001,'back on the handles after the deck jump');
  }
  assert.ok(high>.78&&free>.08&&landed);
});

test('a brushing shoulder leads the glance and nod back towards the passer-by',real,async()=>{
  const {pose,bone,at,settle}=await fixture();
  settle();
  const head=bone('Head'),base=head.getWorldQuaternion(new THREE.Quaternion()).invert();
  const gaze=()=>v().set(0,0,-1).applyQuaternion(head.getWorldQuaternion(new THREE.Quaternion()).multiply(base));
  const origin=at('Head');
  for(const side of [-1,1]){
    pose.apply(1/60,{...rest,bump:side});
    const first=gaze();
    for(let i=1;i<=8;i++)pose.apply(1/60,{...rest,bump:side*(1-i/30)});
    const nod=gaze();
    assert.ok((at('Head').x-origin.x)*side>.025,'torso moves to the open side');
    assert.ok(nod.x*side<-.2&&Math.abs(nod.x)>Math.abs(first.x),'looks back at the other person');
    assert.ok(nod.y<-.05,'brief head dip');
    pose.apply(0,{...rest,bump:side*(1-8/30)});
    assert.ok(nod.distanceTo(gaze())<1e-7,'pausing freezes the glance');
    pose.apply(1/60,rest);
    assert.ok(at('Head').distanceTo(origin)<1e-7);
  }
});

test('the reversible overlay preserves the mixer, cross-slope stance, rig and local controls',real,async()=>{
  const ground=(x:number,z:number)=>.14*x-.08*z;
  const {root,mesh,animations,pose,tick,settle,local}=await fixture(ground);
  root.position.set(12,ground(12,17),17);root.rotation.y=-1.2;
  settle();
  const original=mesh.skeleton.bones.map(b=>[b.parent,b.position.clone(),b.scale.clone()] as const);
  const clipJSON=JSON.stringify(animations.map(c=>THREE.AnimationClip.toJSON(c)));
  const skeleton=()=>mesh.skeleton.bones.flatMap(b=>b.quaternion.toArray());
  const base=skeleton(),place=root.position.clone(),yaw=root.quaternion.clone(),visual=root.children[0].position.clone();
  const right=local('RightFoot'),left=local('LeftFoot'),head=local('Head');
  tick({bump:.95,land:.8},0);
  assert.ok(local('Head').x>head.x+.024);
  assert.ok(local('RightFoot').distanceTo(right)<.001&&local('LeftFoot').distanceTo(left)<.001);
  const frozen=skeleton();
  for(let i=0;i<8;i++)tick({bump:.95,land:.8},0);
  assert.deepEqual(skeleton(),frozen);
  pose.restore();pose.restore();
  assert.deepEqual(skeleton(),base,'restoration is exact and idempotent');
  assert.ok(root.position.equals(place)&&root.quaternion.equals(yaw)&&root.children[0].position.equals(visual));
  tick({bump:-.95},0);assert.ok(local('Head').x<head.x-.024);
  for(let i=0;i<mesh.skeleton.bones.length;i++){
    const b=mesh.skeleton.bones[i];
    assert.ok(b.parent===original[i][0]&&b.position.equals(original[i][1])&&b.scale.equals(original[i][2]));
  }
  assert.equal(JSON.stringify(animations.map(c=>THREE.AnimationClip.toJSON(c))),clipJSON);
});

test('a deep-water haul trails both feet, leans into the pull and opens space for the leading knee',real,async()=>{
  const motion=new Traversal();
  const {root,tick,settle,at,mesh}=await fixture(()=>motion.y);
  const edge={x:0,z:0},scale=.96;
  const grip={point:{x:0,z:-1.1*scale},edge,top:.71*scale,floor:.176*scale,heading:0,helm:Math.PI/2,boat:true};
  const world:TravelSpace={support:()=>-3,ceiling:()=>Infinity,move:p=>p,ledge:()=>grip};
  const body={pos:{x:0,z:.67},heading:0};
  motion.reset(body.pos,-3);
  root.position.set(0,motion.y,body.pos.z);settle({swim:1,depth:3});
  const {skinIndex,skinWeight}=mesh.geometry.attributes;
  const surface:number[]=[];
  for(let i=0;i<skinIndex.count;i++){
    let j=0;
    for(let k=1;k<4;k++)if(skinWeight.getComponent(i,k)>skinWeight.getComponent(i,j))j=k;
    const bone=mesh.skeleton.bones[skinIndex.getComponent(i,j)];
    if(/Head|Neck|Foot|Toe|Leg/.test(bone.name))surface.push(i);
  }
  const p=v(),dt=MOTION.climbSeconds/100;
  for(let i=1;i<=100;i++){
    motion.update(dt,body,{x:0,z:0,run:false,jump:i===1},world);
    root.position.set(body.pos.x,motion.y,body.pos.z);root.rotation.y=-body.heading;
    tick({...motion.pose,swim:motion.swim,depth:motion.depth},dt);
    if(i===43){
      const hips=at('Hips'),neck=at('Neck');
      assert.ok(hips.y<.32&&at('Spine2').y<grip.top);
      assert.ok(hips.z-neck.z>.3,'the torso should be leaning into the pull');
      assert.ok(at('LeftFoot').y<-.2&&at('RightFoot').y<-.2);
    }
    if(i===63){
      const knee=at('RightLeg');
      assert.ok(knee.x>.29&&knee.y>grip.top+.21);
      assert.ok(knee.y-at('LeftLeg').y>.32,'one knee clears the rail before the other');
    }
    if(i>=25&&i<=84){
      // Conservative envelope of the planking and cap at the gunwale.
      for(const j of surface){
        mesh.getVertexPosition(j,p).applyMatrix4(mesh.matrixWorld);
        if(p.z>-.14&&p.z<.075)assert.ok(p.y>grip.top+.036,'head and legs clear the wood');
      }
    }
  }
  close(root.position.y,grip.floor);close(root.position.z,grip.point.z);
  assert.ok(at('Head').y>grip.floor+1.5);
});
