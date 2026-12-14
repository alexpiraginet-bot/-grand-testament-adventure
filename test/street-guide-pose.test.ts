import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {test} from 'node:test';
import {MeshStandardMaterial,Texture,Vector3} from 'three/webgpu';
import {ResidentActor,type ResidentPose} from '../src/resident-actor.ts';
import {PortraitActor} from '../src/portrait-actor.ts';
import {RESIDENT_MODELS,decodeResident} from '../src/resident-models.ts';
import {PORTRAITS,Portrait,decodePortrait} from '../src/portrait-geometry.ts';
import type {GuidePose} from '../src/street-guide-pose.ts';

const read=(entry:{url:string})=>readFileSync(new URL('../public/'+entry.url,import.meta.url));
const direction=(p:ResidentPose,a:number,d:number)=>({x:p.x+d*Math.sin(p.heading+a),z:p.z-d*Math.cos(p.heading+a)});
const street=(i:number)=>{
  const spec=RESIDENT_MODELS[i],levels=decodeResident(read(spec.model),spec);
  return new ResidentActor({spec,levels,surface:new MeshStandardMaterial()},1);
};
const portrait=(i:number)=>{
  const spec=PORTRAITS[i],street=decodePortrait(read(spec.street),spec,spec.street);
  const full=decodePortrait(read(spec.full),spec,spec.full);
  return new PortraitActor(new Portrait(spec,[...full,...street],new Texture(),new Texture()),1);
};
type Actor=ResidentActor|PortraitActor;
function pose():ResidentPose&{attention:number}{
  return {x:18,y:3,z:-23,heading:.68,height:1.83,build:1.1,stride:.4,speed:0,
    phase:0,attention:0,time:0,look:0,gesture:'idle',lod:0};
}
function cue(p:ResidentPose,phase:GuidePose['phase'],t:number,a=.85){
  p.time=t;
  p.guidePose={phase,t,target:direction(p,a,2.2),hero:direction(p,phase==='there'?-a:0,1.8)};
}
function fingers(a:Actor,p:ResidentPose,right:boolean){
  const hd=a instanceof PortraitActor,m=hd?a.meshes[0]:a.mesh;
  const j=hd?(right?25:13):(right?12:7);
  const elbow=a.bones[j].getWorldPosition(new Vector3());
  const {position,skinIndex}=m.geometry.attributes;
  const point=new Vector3(),tip=new Vector3();
  let r=0;
  for(let i=0;i<skinIndex.count;i++){
    const bone=skinIndex.getX(i);
    if(hd?(bone<=j||bone>j+3):(bone!==j||position.getY(i)>.96))continue;
    m.getVertexPosition(i,point).applyMatrix4(m.matrixWorld);
    if(point.distanceToSquared(elbow)>tip.distanceToSquared(elbow)||!r)tip.copy(point);
    r=Math.max(r,Math.hypot(point.x-p.x,point.z-p.z));
  }
  const yaw=(v:{x:number;z:number})=>Math.atan2(v.x-elbow.x,v.z-elbow.z);
  const delta=yaw(tip)-yaw(p.guidePose!.target);
  return {r,tip,angle:Math.abs(Math.atan2(Math.sin(delta),Math.cos(delta)))};
}

test('each street and portrait rig shows the well with the near hand on either side',()=>{
  for(const [entries,load] of [[RESIDENT_MODELS,street],[PORTRAITS,portrait]] as const){
    for(let i=0;i<entries.length;i++){
      const a=load(i),p=pose(),b=a.bones;
      if(a instanceof PortraitActor?!a.model.spec.rig.male:a.model.spec.female)p.height=1.736;
      const rest=b.map(j=>j.position.clone());
      for(const side of [1,-1]){
        // A distinct resident can inherit this actor from the pool.
        const r={...p};
        cue(r,'there',1.13,.85*side);
        a.update(r,1/60);a.root.updateMatrixWorld(true);
        const {r:reach,tip,angle}=fingers(a,r,side>0);
        const label=entries[i].id+' / '+side;
        assert.ok(reach>.34&&reach<.55,label+' reach '+reach);
        assert.ok(tip.y>p.y+.73&&tip.y<p.y+1.36,label+' hand height');
        assert.ok(angle<.11,label+' heading error '+angle);
        for(let k=1;k<b.length;k++){
          assert.equal(b[k].position.distanceToSquared(rest[k]),0);
          assert.ok(Math.abs(b[k].quaternion.length()-1)<1e-6);
        }
      }
      a.dispose();if(a instanceof PortraitActor)a.model.dispose();
    }
  }
});

for(const [name,load] of [['street',street],['portrait',portrait]] as const){
  test(name+' guide glances back without changing the walk, including across the pi seam',()=>{
    const a=load(0),base=load(0),b=a.bones,p=pose(),hd=b.length===31;
    const legs=hd?[0,7,8,9,10,17,18,19,20,21,22,29,30]:[0,3,4,5,8,9,10];
    const head=b[hd?5:2],dt=1/60;
    p.speed=1.25;
    a.update(p,.8);base.update(p,.8);
    let turn=0;
    for(let i=0;i<118;i++){
      p.stride=i*.1;
      const before=head.quaternion.clone();
      cue(p,'out',i*dt,.03);
      p.guidePose!.hero=direction(p,Math.PI+.035*Math.sin(i),1.9);
      const neutral={...p,guidePose:undefined};
      base.update(neutral,dt);base.root.updateMatrixWorld(true);
      a.update(p,dt);a.root.updateMatrixWorld(true);
      for(const k of legs)assert.deepEqual(b[k].matrixWorld,base.bones[k].matrixWorld);
      turn=Math.max(turn,Math.abs(head.rotation.y-base.bones[hd?5:2].rotation.y));
      if(i>1)assert.ok(before.angleTo(head.quaternion)<.13);
    }
    assert.ok(turn>.45);
    base.dispose();if(base instanceof PortraitActor)base.model.dispose();
    a.dispose();if(a instanceof PortraitActor)a.model.dispose();
  });

  test(name+' invitation, beckoning, cancellation and independent work poses',()=>{
    const a=load(0),p=pose(),b=a.bones,hd=b.length===31,k=hd?25:12;
    const rotations=()=>b.map(j=>j.quaternion.clone());
    const dt=1/60;
    cue(p,'greet',1.14);
    a.update(p,dt);a.root.updateMatrixWorld(true);
    const hand=fingers(a,p,true);
    assert.ok(hand.r<.55&&hand.tip.y>p.y+1.29);
    let rise=0;
    for(let i=0;i<=105;i++){
      cue(p,'wait',i*dt);
      a.update(p,dt);a.root.updateMatrixWorld(true);
      if(i===45)rise=fingers(a,p,true).tip.y;
      if(i===60)assert.ok(rise-fingers(a,p,true).tip.y>.065);
    }
    delete p.guidePose;
    for(let i=0;i<75;i++){
      const old=b[k].quaternion.clone();
      a.update(p,dt);
      assert.ok(old.angleTo(b[k].quaternion)<.18);
    }
    const end=rotations();
    a.update({...p},0);
    assert.deepEqual(rotations(),end);
    for(const gesture of ['carry','serve','work','pardon'] as const){
      p.gesture=gesture;
      a.update(p,.1);
      const busy=rotations();
      cue(p,'there',p.time);
      a.update(p,0);
      assert.deepEqual(rotations(),busy);
      delete p.guidePose;
    }
    a.dispose();if(a instanceof PortraitActor)a.model.dispose();
  });
}

test('the portrait jaw follows the reply, the first wait and the arrival only',()=>{
  const a=portrait(1),p=pose(),jaw=a.bones[6];
  function play(phase:GuidePose['phase'],t:number){
    cue(p,phase,t);a.update(p,.36);
    return jaw.rotation.x;
  }
  assert.equal(play('greet',.97),0);
  assert.ok(play('greet',1.53)>.01);
  assert.ok(play('out',.4)<.001);
  assert.ok(play('wait',.84)>.01);
  assert.ok(play('wait',3.3)<.001);
  play('out',.4);
  assert.ok(play('wait',.82)<.001);
  assert.ok(play('there',.91)>.01);
  assert.ok(play('there',3.7)<.001);
  a.dispose();a.model.dispose();
});
