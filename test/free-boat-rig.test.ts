import {GALILEE,GalileeField} from '../src/galilee-field.ts';
import {pierPlans} from '../src/lake-voyage-ports.ts';
import {regionalBoatId} from '../src/regional-boat.ts';
import {FirstPierChannel} from '../src/first-pier-channel.ts';
import {PIER_SITES} from '../src/harbor-pier.ts';
import {test} from 'node:test';
import assert from 'node:assert/strict';
import {existsSync,readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {lakeSampler,water} from '../src/lake-surface.ts';
import {harborMaterials} from '../src/harbor-mesh.ts';
import {shaftLength} from '../src/harbor-ride-rig.ts';
import {FREE_BOATS,FreeBoatWater,type FreeBoat} from '../src/free-boat-water.ts';
import {FreeBoatPilot} from '../src/free-boat-pilot.ts';
import {VISIT_BOAT,VISIT_STATION} from '../src/visit-boat.ts';
import {createFreeBoatRig,FREE_STATION} from '../src/free-boat-rig.ts';
import type {HouseMaps} from '../src/facade-materials.ts';
import {animatedActor} from '../src/animated-actor.ts';
import {gripLayer} from '../src/handwork-pose.ts';
import {createTraversalPose} from '../src/traversal-pose.ts';

const file=new URL('../public/models/tripo-r1/heroi-2fe504810710.glb',import.meta.url);
const real={skip:!existsSync(file)?'Requires the original animated hero.':false};
const read=(f:string)=>JSON.parse(readFileSync(new URL('../public/world/'+f+'.json',import.meta.url),'utf8'));
const field=new Terrain(read('cafarnaum'),decodeHeights(read('cafarnaum-heights')));
const view=()=>new THREE.Vector3();
const at=(a:number[])=>view().fromArray(a);
const close=(a:number,b:number,e=.001)=>assert.ok(Math.abs(a-b)<e,a+' ≠ '+b);

function setup(mobile=false,visit=false){
  const scene=new THREE.Scene(),group=new THREE.Group(),sample=lakeSampler(field,mobile);
  const mats=harborMaterials({} as HouseMaps,mobile),captain=new FreeBoatWater(field,[],[],visit?{id:VISIT_BOAT,x:0,z:490,yaw:.63}:undefined);
  scene.add(group);
  const rig=createFreeBoatRig(group,mats,mobile,sample);
  const find=(name:string)=>group.getObjectByName(name) as THREE.Mesh;
  const boat=(id:FreeBoat|typeof VISIT_BOAT)=>new FreeBoatPilot(id,captain,{x:0,z:490,yaw:.63});
  return {scene,group,rig,sample,mats,boat,find};
}

async function hero(){
  // Retain the original mesh, skin, clips and grip anchors. Drop the
  // browser-only image references from a private copy of the GLB.
  const raw=readFileSync(file),length=raw.readUInt32LE(12);
  const model=JSON.parse(raw.toString('utf8',20,20+length));
  delete model.images;delete model.textures;model.materials=[{}];
  for(const m of model.meshes)for(const primitive of m.primitives)primitive.material=0;
  const json=JSON.stringify(model);assert.ok(Buffer.byteLength(json)<=length);
  raw.fill(32,20,20+length);raw.write(json,20,'utf8');
  const {scene,animations}=await new GLTFLoader().parseAsync(raw.buffer.slice(raw.byteOffset,raw.byteOffset+raw.byteLength) as ArrayBuffer,'');
  const actor=animatedActor(scene,animations),root=actor.root,overlay=createTraversalPose(root),grip=gripLayer(root);
  const normal=view(),euler=new THREE.Euler(),origin=root.position;
  actor.setGround((x,z)=>origin.y-((x-origin.x)*normal.x+(z-origin.z)*normal.z)/normal.y);
  function palm(side:string){
    const joint=(name:string)=>root.getObjectByName('mixamorig'+side+'Hand'+name)!.getWorldPosition(view());
    const p=joint('').lerp(joint('Middle1'),.81);p.y-=.031;return p;
  }
  function animate(rig:ReturnType<typeof createFreeBoatRig>,p:FreeBoatPilot,q:ReturnType<FreeBoatPilot['pose']>,dt:number){
    overlay.restore();
    euler.set(q.roll,q.yaw,q.pitch,'YXZ');
    normal.set(0,1,0).applyEuler(euler);
    origin.copy(p.id===VISIT_BOAT?VISIT_STATION:FREE_STATION).multiplyScalar(p.plan.scale).applyEuler(euler);
    origin.x+=q.x;origin.y+=q.y;origin.z+=q.z;
    root.rotation.y=-p.heading;
    const command=rig.gesture();
    assert.ok(command?.oars);
    actor.update(0,dt);
    grip.update(null,dt,command);
    const cue=rig.hands(root);
    overlay.apply(dt,{swim:0,air:0,speed:0,land:0,bump:0,vy:0,stroke:0,oars:command.oars});
    assert.ok(grip.diagnostics().error<.001);
    return cue;
  }
  return {root,palm,animate};
}

test('the steering extension and both lengths of sheet meet the real palms on all seven rigged boats',real,async()=>{
  const {rig,sample,find,boat}=setup(),actor=await hero();
  const tiller=find('Cana do leme'),line=find('Escota de bombordo');
  for(const id of FREE_BOATS){
    if(id===12)continue;
    const p=boat(id);
    let left=0,right=0,tension=0;
    for(let i=0;i<96;i++){
      const dt=1/30;
      p.tick({move:{x:i<48?1:-1,y:i<70?1:-1},run:true},dt);
      const q=p.pose(p.time,sample);
      rig.update(p,q,p.time,.8);actor.animate(rig,p,q,dt);
      const {helm,mode,oars}=rig.snapshot();
      assert.ok(helm&&mode==='helm'&&!oars.length);
      close(at(helm.sheet).distanceTo(actor.palm('Left')),0);
      close(at(helm.hand).distanceTo(actor.palm('Right')),0);
      if(i<7)continue;
      const actual=tiller.worldToLocal(at(helm.hand));
      close(Math.hypot(actual.x,actual.y),0);
      assert.ok(actual.z>1.612&&actual.z<1.86,'within the leather grip, never a stretched tiller');
      const positions=line.geometry.getAttribute('position');
      const midpoint=positions.count/2;
      const centre=(n:number)=>{
        const a=view();
        for(let j=n;j<n+3;j++)a.add(view().fromBufferAttribute(positions,j));
        return line.localToWorld(a.multiplyScalar(1/3));
      };
      close(centre(0).distanceTo(at(helm.block)),0);
      close(centre(midpoint-3).distanceTo(at(helm.sheet)),0);
      close(centre(midpoint).distanceTo(at(helm.sheet)),0);
      close(centre(positions.count-3).distanceTo(at(helm.cleat)),0);
      left=Math.min(left,helm.angle);right=Math.max(right,helm.angle);tension=Math.max(tension,p.trim);
    }
    assert.ok(left<-.1&&right>.1&&tension>.1);
  }
  rig.dispose();
});

test('both blades of each open hull turn about the pins, pull under water and feather on recovery',real,async()=>{
  const actor=await hero();
  for(const id of [12,VISIT_BOAT] as const)for(const mobile of [true,false]){
    const {rig,sample,boat,find}=setup(mobile,id===VISIT_BOAT),p=boat(id);
    const dt=mobile?1/15:1/60;
    const blades=[{min:1,max:-1},{min:1,max:-1}];
    let opposing=0,cues=0;
    for(let i=0;i<7/dt;i++){
      p.tick({move:{x:i*dt<3?0:1,y:i*dt<3?1:i*dt<5?0:-1},run:true},dt);
      const q=p.pose(p.time,sample);
      rig.update(p,q,p.time,.78);
      if(actor.animate(rig,p,q,dt))cues++;
      const snapshot=rig.snapshot(),w=rig.gesture()!.oars;
      assert.equal(snapshot.mode,'oars');assert.equal(snapshot.helm,null);
      assert.equal(snapshot.oars.length,2);
      opposing=Math.max(opposing,Math.abs(w.left[2]-w.right[2]));
      for(const [k,g] of snapshot.oars.entries()){
        const hand=at(g.hand),tip=at(g.tip),socket=at(g.socket);
        close(hand.distanceTo(actor.palm(k?'Right':'Left')),0);
        close(hand.distanceTo(tip),shaftLength);
        close(new THREE.Line3(hand,tip).closestPointToPoint(socket,true,view()).distanceTo(socket),0);
        const depth=tip.y-sample(tip.x,tip.z,p.time);
        if(i*dt<.36)continue;
        assert.equal(g.wet,depth<0);
        blades[k].min=Math.min(blades[k].min,depth);
        blades[k].max=Math.max(blades[k].max,depth);
      }
    }
    for(const b of blades)assert.ok(b.min<-.21&&b.min>-.62&&b.max>.14&&b.max<.57);
    assert.ok(opposing>.09&&rig.snapshot().splashes>=6);
    const snapshot=rig.snapshot();
    assert.ok(cues>=3&&cues<snapshot.splashes,'paired strokes share one sound');
    for(let i=0;i<5;i++)assert.equal(rig.hands(actor.root),false);
    assert.equal(rig.snapshot().splashes,snapshot.splashes,'rendering a pause cannot repeat a blade contact');
    // The hero can jump without taking the oars out of the boat.
    p.tick({move:{x:0,y:1},run:false},.2);
    rig.update(p,p.pose(p.time,sample),p.time,.78);
    for(const oar of rig.snapshot().oars)close(at(oar.hand).distanceTo(at(oar.tip)),shaftLength);
    const ribbon=find('Ondas da esteira');
    assert.ok(p.dropAnchor(1)||p.dropAnchor(-1));
    p.drift(.1);
    rig.update(null,null,p.time+.1,.78);
    assert.ok(ribbon.visible&&ribbon.parent?.visible,'foam remains after the release');
    assert.equal(rig.gesture(),undefined);
    rig.update(null,null,p.time+5.1,.78);
    assert.equal(ribbon.parent?.visible,false);
    rig.dispose();
  }
});

test('foam follows the sampled water and never inverts the normal pass during turns, reversals or hull changes',()=>{
  for(const mobile of [false,true]){
    const {scene,rig,sample,find,boat}=setup(mobile);
    const lake=water(field.extent,field,{mobile});scene.add(lake.mesh);
    const ribbon=find('Ondas da esteira') as THREE.Mesh<THREE.BufferGeometry,THREE.MeshBasicMaterial>;
    const p=boat(3),geo=ribbon.geometry,{position,normal}=geo.attributes;
    assert.equal(ribbon.material.side,THREE.FrontSide);
    assert.ok(ribbon.material.transparent&&!ribbon.material.depthWrite&&ribbon.material.alphaTest>0);
    for(let i=0;i<70;i++){
      const t=i*.1;
      p.x=1.8*Math.cos(t);p.z=490+1.8*Math.sin(t);
      p.heading=t;p.speed=i<35?1.8:-1.8;p.distance=1.8*t;
      lake.update(t,p,0);
      rig.update(p,p.pose(t,sample),t,.82);
      if(i<5)continue;
      assert.ok(ribbon.visible&&geo.drawRange.count>0);
      for(let j=0;j<geo.drawRange.count;j+=3){
        const a=geo.index!.getX(j),b=geo.index!.getX(j+1),c=geo.index!.getX(j+2);
        const x=position.getX(a),z=position.getZ(a);
        const ny=(position.getZ(b)-z)*(position.getX(c)-x)-(position.getX(b)-x)*(position.getZ(c)-z);
        assert.ok(ny>=0&&normal.getY(a)===1);
        close(position.getY(a),sample(x,z,t)+.026);
      }
    }
    assert.ok(lake.mesh.userData.lakeSurface.contacts>5);
    assert.equal(lake.mesh.userData.lakeSurface.steps,0);
    const other=boat(12);other.x=230;
    rig.update(other,other.pose(7.1,sample),7.1,.82);
    assert.ok(!ribbon.visible,'no ribbon connecting unrelated boats');
    rig.dispose();lake.mesh.material.dispose();lake.mesh.geometry.dispose();
  }
});

test('a released helm clears its gesture and only disposes resources owned by the working gear',()=>{
  const {group,mats,rig,sample,boat}=setup(true);
  const p=boat(6);
  assert.equal(rig.gesture(),undefined);
  rig.update(p,p.pose(0,sample),0,.87);
  assert.ok(rig.gesture()?.oars);
  rig.hands(new THREE.Group());
  rig.update(null,null,.5,.87);
  assert.equal(rig.gesture(),undefined);assert.equal(rig.snapshot().active,false);
  let wood=0,textures=0,geometries=0;
  mats.wood.addEventListener('dispose',()=>wood++);
  group.traverse(o=>{
    if(o instanceof THREE.Mesh&&o.material!==mats.wood){
      if(o.material.map)o.material.map.addEventListener('dispose',()=>textures++);
      o.geometry.addEventListener('dispose',()=>geometries++);
    }
  });
  rig.dispose();rig.dispose();
  assert.equal(wood,0);assert.ok(textures>=2&&geometries>=3);
  assert.equal(group.children.length,0);
});

test('first-pier tools stay within the quay, hold both real palms and stow in reverse',real,async()=>{
  const {rig,sample,find,group}=setup(),rider=await hero(),captain=new FreeBoatWater(field);
  const dt=1/24,pier=PIER_SITES[0],staff=find('Varejão de manobra');
  const oars=group.getObjectsByProperty('name','Remo com pá de cedro');
  for(const id of [0,1,2] as const){
    const p=new FreeBoatPilot(id,captain);
    let t=0,cues=0,deepest=0,deployed=false;
    const start=FirstPierChannel.launch(id,t);
    const animate=(ch:FirstPierChannel)=>{
      ch.sync(p,t);
      const m=p.pose(t,sample);
      rig.update(p,m,t,.76,ch);
      if(rider.animate(rig,p,m,dt)){
        cues++;assert.equal(rig.hands(rider.root),false,'no repeated water sound on pause');
      }
    };
    for(let i=0;i<9;i++)animate(start);
    const go=(ch:FirstPierChannel)=>{
      for(let n=0;n<420;n++,t+=dt){
        animate(ch);
        const r=rig.snapshot(),tool=r.pier!;
        assert.ok(staff.visible&&tool&&tool.stow===ch.stowed);
        const a=at(tool.tip),b=at(tool.handle);
        const shaft=new THREE.Line3(a,b);
        close(a.distanceTo(b),3.37);
        assert.ok(Math.abs(a.x-pier.x)>pier.half||a.z>pier.z+pier.length);
        if(ch.stowed===0){
          for(const side of ['Left','Right']){
            const palm=rider.palm(side);
            close(shaft.closestPointToPoint(palm,true,view()).distanceTo(palm),0);
          }
          deepest=Math.max(deepest,sample(a.x,a.z,t)-a.y);
        }
        if(id===1){
          const deployment=ch.tackle.oars;
          assert.equal(tool.open,deployment);
          if(deployment>0)assert.equal(tool.stow,1);
          for(const [i,oar] of oars.entries()){
            const handle=oar.getWorldPosition(view()),tip=at(r.oars[i].tip);
            close(handle.distanceTo(tip),shaftLength);
            if(!deployment){
              const local=staff.parent!.worldToLocal(tip);
              close(Math.abs(local.z),.461);
              assert.ok(handle.y>1&&handle.x>pier.x+pier.half+.6);
            }else{
              const palm=rider.palm(i?'Right':'Left');
              close(new THREE.Line3(handle,tip).closestPointToPoint(palm,true,view()).distanceTo(palm),0);
            }
          }
          if(deployment===1)deployed=true;
        }
        if(ch.finished)return;
        ch.tick({move:{x:0,y:ch.inputSign},run:true},dt,t,()=>null);
      }
      assert.fail('manoeuvre did not complete');
    };
    go(start);assert.equal(start.stage,'free');
    assert.ok(deepest>.075&&cues>0);
    if(id===1)assert.ok(deployed);
    const back=FirstPierChannel.dock(id,p,t);
    assert.ok(back);go(back);assert.equal(back.stage,'tied');
  }
  const p=new FreeBoatPilot(12,captain);
  rig.update(p,p.pose(0,sample),0,.83);
  assert.equal(rig.snapshot().pier,null);
  assert.equal(staff.visible,false);
  rig.dispose();
});

test('the freight boats brace at their own pier and move the tiller clear of the stowed pole',real,async()=>{
  const terrain=new Terrain(read('cafarnaum'),decodeHeights(read('cafarnaum-heights')));
  terrain.extend(new GalileeField(readFileSync(new URL('../public/'+GALILEE.url,import.meta.url)),terrain));
  const ports=pierPlans(terrain,(x,z)=>terrain.heightAt(x,z)<-.55,.475*.93);
  assert.equal(ports.length,4);
  const captain=new FreeBoatWater(terrain,[],ports),rider=await hero();
  const dt=1/18;
  for(const [i,port] of ports.entries()){
    const mobile=i%2===1,id=regionalBoatId(port),p=new FreeBoatPilot(id,captain);
    const lake=water(terrain.extent,terrain,{mobile}),sample=lakeSampler(terrain,mobile);
    lake.update(0,p);
    const group=new THREE.Group(),mats=harborMaterials({} as HouseMaps,mobile);
    const rig=createFreeBoatRig(group,mats,mobile,sample);
    const tiller=group.getObjectByName('Cana do leme')!;
    const pole=group.getObjectByName('Varejão de manobra')!;
    let t=0;
    const frame=(channel:FirstPierChannel|null)=>{
      channel?.sync(p,t);
      const pose=p.pose(t,sample);
      rig.update(p,pose,t,.8,channel);rider.animate(rig,p,pose,dt);
      const tool=rig.snapshot().pier!;
      assert.equal(tool.side,1);
      close(at(tool.tip).distanceTo(at(tool.handle)),3.37*.79/.91);
      if(channel&&channel.stowed===0){
        const rod=new THREE.Line3(at(tool.tip),at(tool.handle));
        for(const side of ['Left','Right']){
          const palm=rider.palm(side);
          close(rod.closestPointToPoint(palm,true,view()).distanceTo(palm),0);
        }
        if(channel.push<=.56)close(at(tool.tip).distanceTo(view().copy(channel.brace!)),0);
      }else if(tool.stow===1){
        const point=tiller.worldToLocal(rider.palm('Right'));
        close(Math.hypot(point.x,point.y),0);
        assert.ok(point.z>1.61&&point.z<1.87);
        // Compare the actual bound grip against the vertical shaft in the
        // moving hull frame. The two pieces of wood have finite radii.
        const shaft=new THREE.Line3(at(tool.tip),at(tool.handle));
        for(const grip of [1.63,1.73,1.83,1.90]){
          const g=tiller.localToWorld(view().set(0,0,grip));
          assert.ok(shaft.closestPointToPoint(g,true,view()).distanceTo(g)>.058);
        }
      }
      return tool;
    };
    const out=FirstPierChannel.launch(port,t);
    const step=(q:FirstPierChannel)=>{
      let depth=0;
      for(let i=0;i<320;i++){
        const a=frame(q);
        if(a.stow===0)depth=Math.max(depth,sample(a.tip[0],a.tip[2],t)-a.tip[1]);
        if(q.finished){assert.ok(depth>.09);return;}
        q.tick({move:{x:0,y:q.inputSign},run:true},dt,t,()=>null);t+=dt;
      }
      assert.fail('regional channel did not finish');
    };
    // Let the handwork layer blend in at the berth before measuring its hold.
    for(let j=0;j<6;j++){
      out.sync(p,t);
      const m=p.pose(t,sample);
      rig.update(p,m,t,.8,out);rider.animate(rig,p,m,dt);
    }
    step(out);assert.ok(pole.visible);
    for(const turn of [-1,1]){
      p.turn=turn;p.windHeel=.068;
      t+=dt;frame(null);
    }
    p.turn=p.windHeel=0;
    const back=FirstPierChannel.dock(port,p,t);
    assert.ok(back);step(back);
    rig.dispose();lake.mesh.geometry.dispose();lake.mesh.material.dispose();
  }
});
