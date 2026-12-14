import {PORT_SITES,pierPlans} from '../src/lake-voyage-ports.ts';
import {regionalBoatId,regionalBoatPlan} from '../src/regional-boat.ts';
import {firstPierAccess} from '../src/first-pier-access.ts';
import {regionalPierSteps,regionalPierSpot} from '../src/regional-pier-access.ts';
import {boatPose} from '../src/harbor-fleet.ts';
import {test} from 'node:test';
import assert from 'node:assert/strict';
import {existsSync,readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js';
import {animatedActor} from '../src/animated-actor.ts';
import {cadence,footPath,gaitFrame,STRIDE_SECONDS} from '../src/foot-gait.ts';
import {gripLayer} from '../src/handwork-pose.ts';

test('stance cancels root travel at walk, lead, sprint and stair speeds',()=>{
  assert.equal(cadence(0),0);
  for(const grade of [0,.38,-.5])for(const speed of [.35,.95,2.5,3.5,5.2]){
    const g=gaitFrame(speed,grade),rate=cadence(speed,grade);
    assert.ok(rate>0&&rate<=2.24);
    const t=.256+.36*g.duty*STRIDE_SECONDS;
    const dt=.012;
    const a=footPath(t,false,g),b=footPath(t+dt*rate,false,g);
    assert.ok(a.stance&&b.stance&&a.lift===0&&b.lift===0);
    assert.ok(Math.abs(b.back-a.back-speed*dt)<1e-8);
    assert.ok(Math.abs(footPath(t+2*STRIDE_SECONDS,false,g).phase-a.phase)<1e-8);
    const end=footPath(.256-1e-6,false,g),start=footPath(.256,false,g);
    assert.ok(Math.abs(end.pitch-start.pitch)<1e-4&&Math.abs(end.back-start.back)<1e-4);
  }
  assert.ok(gaitFrame(2.5,.46).travel<gaitFrame(2.5).travel);
});

const file=new URL('../public/models/tripo-r1/heroi-2fe504810710.glb',import.meta.url);
const real={skip:!existsSync(file)?'Prepare the licensed runtime model for the real-rig tests.':false};
const sides=['Left','Right'] as const;
const vec=()=>new THREE.Vector3();
type Height=(x:number,z:number)=>number;

// Read native skin, clip tracks and bone hierarchy. Drop material images only
// from the in-memory copy to permit CPU skinning in Node without a browser.
async function hero(){
  const bytes=readFileSync(file),size=bytes.readUInt32LE(12);
  const meta=JSON.parse(bytes.toString('utf8',20,20+size));
  delete meta.images;delete meta.textures;meta.materials=[{}];
  for(const mesh of meta.meshes)for(const part of mesh.primitives)part.material=0;
  const json=JSON.stringify(meta);assert.ok(Buffer.byteLength(json)<=size);
  bytes.fill(32,20,20+size);bytes.write(json,20,'utf8');
  const data=bytes.buffer.slice(bytes.byteOffset,bytes.byteOffset+bytes.byteLength) as ArrayBuffer;
  const {scene,animations}=await new GLTFLoader().parseAsync(data,'');
  const actor=animatedActor(scene,animations),root=actor.root;
  root.updateMatrixWorld(true);
  const mesh=scene.getObjectByProperty('isSkinnedMesh',true) as THREE.SkinnedMesh;
  const bone=(name:string)=>scene.getObjectByName('mixamorig'+name) as THREE.Bone;
  const pos=(name:string)=>bone(name).getWorldPosition(vec());
  const at=(index:number,target:THREE.Vector3)=>mesh.getVertexPosition(index,target).applyMatrix4(mesh.matrixWorld);
  const {skinIndex:index,skinWeight:weight}=mesh.geometry.attributes;
  // Check the whole low part of the skin independently of the runtime's
  // sparse probe selection. Include weights shared with the calf.
  const soles=sides.map(side=>{
    const ankle=mesh.skeleton.bones.indexOf(bone(side+'Foot'));
    const toe=mesh.skeleton.bones.indexOf(bone(side+'ToeBase'));
    const ids:number[]=[],p=vec();
    for(let i=0;i<index.count;i++){
      let sum=0;
      for(let k=0;k<4;k++){
        const j=index.getComponent(i,k);
        if(j===ankle||j===toe)sum+=weight.getComponent(i,k);
      }
      if(sum>.1&&at(i,p).y<.147)ids.push(i);
    }
    assert.ok(ids.length>200);
    return ids;
  });
  function gap(side:number,height:Height){
    const v=vec();let min=Infinity;
    for(const i of soles[side]){at(i,v);min=Math.min(min,v.y-height(v.x,v.z));}
    return min;
  }
  function supportTracker(){
    const samples=soles.map(ids=>ids.map(i=>({i,last:vec().setY(Infinity)}))),v=vec();
    return (side:number)=>{
      // Compare the very same piece of leather between frames. Exclude
      // points lifted by heel roll or we would count rotation as sliding.
      let y=Infinity,pair=Infinity,drift=0;
      for(const {i,last} of samples[side]){
        at(i,v);y=Math.min(y,v.y);
        const height=Math.max(last.y,v.y);
        if(height<pair){pair=height;drift=Math.hypot(v.x-last.x,v.z-last.z);}
        last.copy(v);
      }
      return {y,drift:pair<.004?drift:null};
    };
  }
  return {actor,root,bone,pos,gap,animations,mesh,supportTracker};
}

test('running and carrying keep the mixer contact clock while shortening the loaded step',()=>{
  const spm=(load:number)=>120*cadence(5.2,0,load)/STRIDE_SECONDS;
  assert.ok(spm(0)>180&&spm(0)<195&&spm(1)>spm(0)&&spm(1)<205);
  assert.equal(cadence(2.5,0,1),cadence(2.5));
  for(const load of [0,.5,1]){
    const g=gaitFrame(5.2,0,load);
    for(let i=0;i<4;i++){
      const left=i%2===1,contact=.256+i*STRIDE_SECONDS*.5;
      // Splash starts at heel strike. The footprint and sound land in
      // the first loaded portion of this same stance.
      assert.ok(!footPath(contact-.0001,left,g).stance);
      for(const phase of [.0001,.044,.225]){
        const step=footPath(contact+phase*STRIDE_SECONDS,left,g);
        assert.ok(step.stance&&step.lift===0);
      }
      assert.ok(!footPath(contact+.32*STRIDE_SECONDS,left,g).stance);
    }
  }
});

test('the real running gait opposes arms and legs, loads each sandal and has a flight phase',real,async()=>{
  const {actor,root,pos,supportTracker}=await hero();
  actor.setGround(()=>0);
  const grip=gripLayer(root),dt=1/60;
  for(const loaded of [false,true]){
    const support=supportTracker(),gait=gaitFrame(5.2);
    let flight=0,contacts=0,drift=0,rise=0,peakHand=0,maxFlex=0,minFlex=180;
    let high=0,low=Infinity;
    for(let i=0;i<204;i++){
      root.translateZ(-5.2*dt);
      actor.update(5.2,dt,false,loaded);grip.update(loaded?'jar':null,dt);
      root.updateMatrixWorld(true);
      if(i<54)continue;
      const feet=sides.map((_,k)=>{
        const sole=support(k);
        assert.ok(sole.y>-.004);
        if(sole.drift!==null){drift+=sole.drift;contacts++;}
        return sole.y;
      });
      if(Math.min(...feet)>.005)flight++;
      rise=Math.max(rise,...feet);
      const height=pos('Hips').y;
      high=Math.max(high,height);low=Math.min(low,height);
      const hand=pos('RightHand');
      peakHand=Math.max(peakHand,hand.y);
      if(loaded){
        assert.ok(grip.diagnostics().error<.001);
        assert.ok(Math.abs(hand.z-pos('LeftHand').z)<.001);
      }else{
        const elbow=pos('RightForeArm');
        const flex=180-pos('RightArm').sub(elbow).angleTo(hand.sub(elbow))*THREE.MathUtils.RAD2DEG;
        maxFlex=Math.max(maxFlex,flex);minFlex=Math.min(minFlex,flex);
        if(footPath(actor.walkTime,false,gait).phase<.055){
          assert.ok(pos('RightFoot').z<pos('LeftFoot').z);
          assert.ok(pos('RightHand').z>pos('LeftHand').z+.22);
        }
      }
    }
    assert.ok(flight>40&&flight<78&&rise>.21&&rise<.30);
    assert.ok(high-low>.045&&high-low<.095);
    assert.ok(contacts>48&&drift/contacts<.002,'mean horizontal sole slide exceeds 2 mm/frame');
    if(loaded)assert.ok(peakHand<1.1);
    else assert.ok(peakHand>1.15&&minFlex>65&&minFlex<85&&maxFlex>97&&maxFlex<115);
  }
});

test('cadence changes, a quick restart and braking carry the current pose across frame rates',real,async()=>{
  const {actor,root,pos,gap}=await hero();
  const height=()=>0;
  actor.setGround(height);
  const grip=gripLayer(root);
  for(const fps of [15,30,120]){
    const dt=1/fps;
    const feet=sides.map(side=>pos(side+'Foot').sub(root.position));
    let speed=0;
    for(const [target,seconds,carry] of [[2.5,.36,false],[5.2,.72,false],[2.5,.18,false],
      [5.2,.4,true],[0,.23,true],[5.2,.44,true],[0,.9,false]] as const){
      for(let i=0;i<Math.ceil(fps*seconds);i++){
        const limit=(target?24:31)*dt;
        const next=speed+THREE.MathUtils.clamp(target-speed,-limit,limit);
        const pace=(speed+next)*.5;speed=next;
        root.translateZ(-pace*dt);
        actor.update(pace,dt,false,carry);grip.update(carry?'jar':null,dt);
        root.updateMatrixWorld(true);
        for(const [k,side] of sides.entries()){
          const p=pos(side+'Foot').sub(root.position);
          assert.ok(p.distanceTo(feet[k])<9*dt,'foot jumped between gaits');
          feet[k].copy(p);
          assert.ok(gap(k,height)>-.005);
        }
        assert.ok(grip.diagnostics().error<.001);
      }
    }
    const stopped=actor.diagnostics();
    assert.ok(stopped.load<.001&&stopped.feet&&stopped.feet.running<.001);
    assert.ok(stopped.feet.legs.every(leg=>leg.stance&&Math.abs(leg.gap)<.004));
  }
});

test('real sandals conform to a cross-slope and respect pause, invitation and root position',real,async()=>{
  const {actor,root,pos,gap}=await hero();
  const height=(x:number,z:number)=>.16*x-.16*z;
  actor.setGround(height);
  root.position.set(8,height(8,12),12);root.rotation.y=-.67;
  const origin=root.position.clone(),direction=root.quaternion.clone();
  for(let i=0;i<45;i++)actor.update(0,1/60);
  const hand=pos('RightHand'),head=pos('Head'),foot=pos('LeftFoot');
  const d=actor.diagnostics();assert.ok(d.feet?.legs.every(leg=>leg.probes>10));
  for(const i of [0,1])assert.ok(Math.abs(gap(i,height))<.004);
  actor.update(5.2,0,true);
  assert.deepEqual(actor.diagnostics(),d);
  for(let i=0;i<100;i++)actor.update(0,1/60,true);
  assert.ok(pos('RightHand').y-hand.y>.2);
  assert.ok(pos('LeftFoot').distanceTo(foot)<1e-5&&pos('Head').distanceTo(head)<1e-5);
  assert.ok(root.position.equals(origin)&&root.quaternion.equals(direction));
  assert.equal(actor.walkTime,0);
});

test('real planted feet stay still in world space while the opposite foot swings',real,async()=>{
  const {actor,root,gap,pos}=await hero();
  const height=(x:number,z:number)=>.11*x-.13*z;
  actor.setGround(height);
  const dt=1/60;
  for(const speed of [.95,2.5,5.2]){
    const g=gaitFrame(speed),last=sides.map(side=>pos(side+'Foot'));
    let count=0,raised=0;
    for(let i=0;i<110;i++){
      root.position.z-=speed*dt;root.position.y=height(0,root.position.z);
      actor.update(speed,dt);
      for(let j=0;j<2;j++){
        const p=pos(sides[j]+'Foot');
        if(i>39){
          const path=footPath(actor.walkTime,j===0,g),stance=path.phase/g.duty;
          const clearance=gap(j,height);
          assert.ok(clearance>-.005,`penetration at ${speed} m/s: ${clearance}`);
          raised=Math.max(raised,clearance);
          if(stance>.35&&stance<.58){
            assert.ok(clearance<.005);
            assert.ok(p.distanceTo(last[j])<.002,'mid-stance slide exceeds 2 mm/frame');
            count++;
          }
        }
        last[j].copy(p);
      }
    }
    assert.ok(count>=6);
    assert.ok(raised>(speed>4?.155:.056));
  }
});

test('real sprint, steps, stop, sharp turns and cargo preserve native joints, handling and clips',real,async()=>{
  const {actor,root,gap,pos,bone,animations,mesh}=await hero();
  const height=(x:number,z:number)=>x>200?Number.NaN:.11*Math.floor((.1*x-z)/.6);
  const hierarchy=mesh.skeleton.bones.map(b=>[b,b.parent] as const);
  const lengths=sides.map(side=>[pos(side+'UpLeg').distanceTo(pos(side+'Leg')),pos(side+'Leg').distanceTo(pos(side+'Foot'))]);
  const clips=()=>JSON.stringify(animations.map(c=>THREE.AnimationClip.toJSON(c))),before=clips();
  actor.setGround(height);
  const hands=gripLayer(root);
  for(let i=0;i<176;i++){
    const speed=i<52?2.5:i<93?5.2:i<131?0:i<145?2.5:0;
    const dt=i>=131&&i<145?.1:1/60;
    if(i===131)root.position.x=250;
    if(i>=131)root.rotation.y+=.41;
    root.translateZ(-speed*dt);root.position.y=i>=131?2:height(root.position.x,root.position.z);
    const origin=root.position.clone(),rotation=root.quaternion.clone();
    actor.update(speed,dt);
    hands.update(i>=24&&i<95?'jar':null,dt);
    assert.ok(hands.diagnostics().error<.001);
    assert.ok(root.position.equals(origin)&&root.quaternion.equals(rotation));
    for(let j=0;j<2;j++){
      const side=sides[j],hip=pos(side+'UpLeg'),knee=pos(side+'Leg'),ankle=pos(side+'Foot');
      assert.ok(Math.abs(hip.distanceTo(knee)-lengths[j][0])<1e-5);
      assert.ok(Math.abs(knee.distanceTo(ankle)-lengths[j][1])<1e-5);
      if(i<131)assert.ok(gap(j,height)>-.015,'sandal intersects the stair');
      assert.ok(Math.abs(bone(side+'Foot').quaternion.length()-1)<1e-5);
    }
  }
  const stopped=actor.diagnostics();
  assert.ok(stopped.feet?.legs.every(leg=>leg.stance&&Math.abs(leg.gap)<.005));
  for(const [b,parent] of hierarchy)assert.equal(b.parent,parent);
  assert.equal(before,clips());
});

test('a short interruption resumes from the current foot pose',real,async()=>{
  const {actor,root,pos}=await hero();
  actor.setGround(()=>0);
  const dt=1/60;
  const step=(speed:number)=>{root.translateZ(-speed*dt);actor.update(speed,dt);};
  const feet=()=>sides.map(side=>pos(side+'Foot').sub(root.position));
  for(const speed of [2.5,5.2])for(const delay of [1,4,8,10,14]){
    for(let i=0;i<44+delay;i++)step(speed);
    for(let i=0;i<delay;i++)step(0);
    const stopped=feet();
    step(speed);
    for(const [i,p] of feet().entries())assert.ok(p.distanceTo(stopped[i])<.044,'foot snapped to an older stride');
  }
});

test('the boarding foot plants on a heaving cargo tread in both directions',real,async()=>{
  const ports=pierPlans({heightAt:(x,z)=>PORT_SITES.some(p=>p.x===x&&p.z===z)?.25:-2},()=>false,.42);
  const port=ports[1],plan=regionalBoatPlan(port),id=regionalBoatId(port),dt=1/30;
  for(const back of [false,true]){
    const {actor,root,gap,pos}=await hero();
    let pose=boatPose(plan,0,id),state=back?'landing':'tied';
    const access=firstPierAccess({ports,port:()=>port,state:i=>i===id?state:'other',canBoard:i=>i===id,pose:()=>pose,
      launch:()=>{state='channel';return true;},complete:()=>{state='tied';return true;}});
    const start=back?regionalPierSteps(port,pose).at(-1)!:regionalPierSpot(port);
    const body={pos:{x:start.x,z:start.z},heading:back?port.heading:port.heading-Math.PI/2};
    actor.setGround((x,z)=>access.floor(x,z)??start.y,()=>access.tread);
    root.position.set(start.x,start.y,start.z);root.rotation.y=-body.heading;
    for(let i=0;i<20;i++)actor.update(0,dt);
    if(!back)access.use('ride:pier-'+id,body);
    const leg=back?0:1,foot=sides[leg]+'Foot';
    let frames=0,settled=false,previous:number|undefined;
    for(let i=0;i<180;i++){
      pose=boatPose(plan,i*dt,id);access.tick(body,dt);
      const path=access.tread;
      if(!path)break;
      root.position.fromArray(access.diagnostics()!.position);root.rotation.y=-body.heading;
      actor.update(access.speed,dt);
      const h=pos('Head').y;
      if(path.phase>=3.4&&path.phase<=6.42&&previous!==undefined)assert.ok(Math.abs(h-previous)<dt*1.55);
      previous=h;
      if(path.settle>.21)settled=true;
      if(path.phase<4.94||path.phase>5.8)continue;
      const step=path.steps[5],rot=new THREE.Euler(pose.roll,pose.yaw,pose.pitch,'YXZ');
      const up=vec().set(0,1,0).applyEuler(rot);
      const plane=(x:number,z:number)=>step.y-((x-step.x)*up.x+(z-step.z)*up.z)/up.y;
      const separation=gap(leg,plane);
      assert.ok(separation>-.002&&separation<.012,String(separation));
      const p=pos(foot).sub(step).applyQuaternion(new THREE.Quaternion().setFromEuler(rot).invert());
      assert.ok(Math.abs(p.x)<.17&&Math.abs(p.z)<.15);
      frames++;
    }
    assert.ok(frames>=7&&settled);
    assert.equal(state,back?'tied':'channel');
    assert.equal(access.tread,undefined);
  }
});

test('the real sandals follow the edges of the two risers at house 954 without changing the body floor',real,async()=>{
  const {world}=await import('../tools/region-fixture.ts');
  const {shoeFloor}=await import('../src/shoe-floor.ts');
  const {exploration}=await import('../src/traversal-scene.ts');
  const {STEP_RUN,STEP_WIDTH,localPoint}=await import('../src/dwelling-plan.ts');
  const {buildingPoint}=await import('../src/world-layout.ts');
  const {city,physics,bodyBlocked}=world();
  const {harbor}=city,{ride}=harbor;
  const deck=(x:number,z:number)=>ride.deckHeight(x,z)??harbor.deckHeight(x,z);
  const path=exploration({physics,harbor,deck,wave:()=>0,crowd:()=>null,other:bodyBlocked,boat:()=>undefined,say:()=>{}});
  const shoes=shoeFloor(physics,harbor,deck),h=city.homes.find(h=>h.id===954)!;
  physics.restore([h.id]);
  const b=h.plan,len=STEP_RUN*h.steps.length,front=b.d/2;
  const start=buildingPoint(b,h.gate.x,front+len+1.23);
  const dx=-Math.sin(b.rot),dz=-Math.cos(b.rot);
  const surface=(x:number,z:number)=>{
    const p=localPoint(b,x,z),out=p.z-front;
    if(out<=0)return b.y;
    const step=h.steps[Math.floor(out/STEP_RUN)];
    const ground=physics.ground(x,z);
    return step&&Math.abs(p.x-h.gate.x)<STEP_WIDTH/2?Math.max(ground,b.y+step.top):ground;
  };
  assert.equal(h.steps.length,2);
  for(const fps of [15,30,60]){
    const {actor,root,gap}=await hero(),dt=1/fps;
    const body={pos:{...start},heading:Math.atan2(dx,-dz)},p=body.pos;
    path.carry(p,physics.heightAt(p.x,p.z));
    actor.setGround((x,z)=>shoes.onLand(x,z,path.motion.y));
    let t=0;
    function advance(direction:number){
      const a=p.x,b=p.z;
      path.prepare(body,t+=dt,body.heading,dt,true);
      path.manual(body,dt,{x:direction*dx,z:direction*dz,run:false,jump:false});
      assert.ok(path.motion.standing);
      assert.ok(Math.abs(path.motion.y-physics.heightAt(p.x,p.z))<1e-5);
      root.position.set(p.x,path.motion.y,p.z);root.rotation.y=-body.heading;
      shoes.prepare(body);
      actor.update(Math.hypot(a-p.x,b-p.z)/dt,dt);
      root.updateMatrixWorld(true);
      for(const foot of [0,1])assert.ok(gap(foot,surface)>-.006,'Sandal '+foot+' at '+fps+' Hz, t='+t);
    }
    for(let i=0;i<.4*fps;i++)advance(0);
    for(const dir of [1,-1]){
      const arrived=()=>{
        const d=localPoint(b,p.x,p.z).z-front;
        return dir>0?d<-.60:d>len+.69;
      };
      for(let i=0;i<2.4*fps&&!arrived();i++)advance(dir);
      assert.ok(arrived());
      for(let i=0;i<.29*fps;i++)advance(0);
    }
  }
});
