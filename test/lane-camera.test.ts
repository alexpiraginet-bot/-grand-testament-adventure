import {test} from 'node:test';
import assert from 'node:assert/strict';
import {MathUtils,PerspectiveCamera,Vector3} from 'three/webgpu';
import {world} from '../tools/region-fixture.ts';
import {laneCamera} from '../src/lane-camera.ts';
import {exploration} from '../src/traversal-scene.ts';
import {Workshop} from '../src/handwork-physics.ts';
import {buildingPoint} from '../src/world-layout.ts';
import type {Vec2} from '../src/missions.ts';

const {city,physics,bodyBlocked}=world();
const {harbor}=city,{ride}=harbor;
const deck=(x:number,z:number)=>ride.deckHeight(x,z)??harbor.deckHeight(x,z);
const work=new Workshop(physics,city.work);
const path=exploration({physics,harbor,deck,wave:()=>0,crowd:()=>null,boat:()=>undefined,other:bodyBlocked,say:()=>{}});
const ray=(a:Vector3,b:Vector3,r:number)=>Math.min(path.shore.ray(a,b,null),physics.ray(a,b,r),
  harbor.ray(a,b,r),ride.quayRay(a,b,r),work.ray(a,b,r));
const floor=(x:number,z:number)=>Math.max(deck(x,z)??physics.heightAt(x,z),0)+.4;
const inside=(x:number,z:number)=>!!physics.at(x,z);
const home=city.homes.find(h=>h.id===45)!,plan=home.plan;
const corner={x:8.445,z:38.522},along=2.950301;

// Reproduce the fixed follow camera, including the normal boom's 9.5 cm
// fallback and the portrait projection used to record this corner.
function track(){
  let queries=0;
  const camera=new PerspectiveCamera(52,720/1280,.1,60000);
  const lane=laneCamera((a,b,r)=>{queries++;return ray(a,b,r);},floor,inside);
  let last:Vector3|undefined,look:Vector3|undefined;
  return (p:Vec2,y:number,yaw:number,dt:number)=>{
    const indoors=inside(p.x,p.z),d=indoors?2.48:3.76,pitch=.21;
    const head=new Vector3(p.x,y+1.55,p.z);
    const wish=new Vector3(p.x-Math.sin(yaw)*Math.cos(pitch)*d,head.y+Math.sin(pitch)*d,
      p.z+Math.cos(yaw)*Math.cos(pitch)*d);
    wish.y=Math.max(wish.y,floor(wish.x,wish.z));
    const length=head.distanceTo(wish),hit=ray(head,wish,.16);
    const safe=hit<1?Math.max(.095,hit*length-.055):length;
    const eye=head.clone().lerp(wish,safe/length),aim=head.clone();
    aim.y+=Math.min(.15,safe*.056);
    const original=eye.clone(),target=aim.clone();
    queries=0;
    const mode=lane.update(head,wish,eye,aim,yaw,dt,!indoors);
    if(indoors){
      assert.equal(mode,'off');
      assert.ok(eye.equals(original)&&aim.equals(target));
      assert.equal(queries,0);
    }
    assert.ok(eye.distanceTo(head)>.78,'hero visibility threshold');
    assert.equal(ray(head,eye,.01),1,'unobstructed sight line');
    assert.equal(ray(eye,eye,.16),1,'clear camera near plane');
    if(last)assert.equal(ray(last,eye,.01),1,'no crossing through a wall');
    camera.position.copy(eye);camera.lookAt(aim);camera.updateMatrixWorld();
    const visible=(dy:number)=>{
      const q=new Vector3(p.x,head.y+dy,p.z).project(camera);
      return Math.max(Math.abs(q.x),Math.abs(q.y),Math.abs(q.z))<1;
    };
    assert.ok(visible(0)&&visible(-.41),'head and torso in frame');
    const direction=aim.sub(eye).normalize();
    const turn=look?look.angleTo(direction):0;
    last=eye;look=direction;
    const side=(eye.x-head.x)*Math.cos(yaw)+(eye.z-head.z)*Math.sin(yaw);
    const far=head.clone().add(new Vector3(-Math.cos(yaw)*.21,-.23,-Math.sin(yaw)*.21));
    return {mode,safe,turn,queries,side,indoors,farVisible:ray(far,eye,.015)===1,full:visible(.23)&&visible(-1.55),changed:!eye.equals(original)};
  };
}

function walk(start:Vec2,yaw:number,hz:number,seconds:number){
  const actor={pos:{...start},heading:yaw},p=actor.pos,dt=1/hz;
  assert.ok(!physics.blocked(p.x,p.z)&&!bodyBlocked(p.x,p.z));
  path.carry(p,physics.heightAt(p.x,p.z));
  const frame=track(),frames=[];
  for(let j=0;j<(2*seconds+.25)*hz;j++){
    const sign=j<seconds*hz?1:j<(seconds+.25)*hz?0:-1;
    path.prepare(actor,(j+1)*dt,yaw,dt,true);
    path.manual(actor,dt,{x:Math.sin(yaw)*sign,z:-Math.cos(yaw)*sign,run:false,jump:false});
    frames.push({...frame(p,path.motion.y,yaw,dt),x:p.x,z:p.z});
  }
  return frames;
}

test('a restored head overlapping the camera padding still has a clear shoulder shot',()=>{
  const p={x:8.382,z:38.197},y=physics.heightAt(p.x,p.z);
  assert.ok(physics.cameraSolid(p.x,y+1.55,p.z,.16)&&!physics.cameraSolid(p.x,y+1.55,p.z,0));
  const f=track()(p,y,along,1/30);
  assert.equal(f.safe,.095);
  assert.ok(f.mode==='shoulder'&&f.full&&f.side>0);
});

test('walk into the alley and back with steady framing, including small look corrections',()=>{
  for(const hz of [14,30,60]){
    const frames=walk(corner,along,hz,1.25);
    assert.ok(Math.max(...frames.map(f=>f.z))>39.3&&frames.at(-1)!.z<38.7);
    assert.ok(frames.some(f=>f.safe<.78));
    assert.ok(frames.every(f=>f.full&&f.mode==='shoulder'&&f.side>0&&f.farVisible&&f.turn<.001&&f.queries<=8));
    const frame=track();
    for(let i=0;i<2*hz;i++){
      const yaw=along+.035*Math.sin(6*i/hz)+.009*Math.sin(9*i/hz);
      const f=frame(corner,physics.heightAt(corner.x,corner.z),yaw,1/hz);
      assert.ok(f.side>0&&f.full,'small aim changes must not flip shoulders');
    }
  }
});

test('enter and back out of an open house without moving the interior camera',()=>{
  const gate=buildingPoint(plan,home.gate.x,plan.d/2+2.75);
  if(!physics.doors.get(home.id)!.open){
    assert.equal(physics.toggle(home.id,gate),'swing');
    for(let i=0;i<60;i++)physics.step(1/60,gate);
  }
  try{
    for(const hz of [14,30,60]){
      const frames=walk(gate,-plan.rot,hz,1.8);
      assert.ok(!frames[0].indoors&&!frames.at(-1)!.indoors);
      assert.ok(frames.filter(f=>f.indoors).length>hz*.8);
      assert.ok(frames.every(f=>!f.changed&&f.queries===0));
    }
  }finally{physics.restore();}
});

test('a solid wall raises the eye without turning the player, and full orbits stay clear',()=>{
  const wall=buildingPoint(plan,plan.w/2+.325,0),yaw=Math.PI/2-plan.rot;
  for(const hz of [14,30,60]){
    const walkout=walk(wall,yaw,hz,1.6);
    assert.ok(walkout.some(f=>f.safe<.78&&f.mode==='rise'));
    assert.ok(walkout.every(f=>Math.abs(f.side)<.001&&f.turn<.14));
    for(const point of [corner,wall]){
      const frame=track(),y=physics.heightAt(point.x,point.z);
      for(let i=0;i<hz*6;i++){
        const f=frame(point,y,along+i*Math.PI/(hz*3),1/hz);
        assert.ok(f.turn<.27,'no abrupt rotation when leaving a shoulder');
      }
    }
  }
});

test('steady mouse orbits past the corner do not kick the view or recenter after release',()=>{
  const {smoothstep}=MathUtils;
  for(const seat of [0,1])for(const speed of [-120,-60,60,120]){
    const dt=1/60,lane=laneCamera(ray,floor,inside),camera=new PerspectiveCamera(52,16/9,.1,60000);
    const head=new Vector3(corner.x,physics.heightAt(corner.x,corner.z)+1.55+.4*seat,corner.z);
    const count=21600/Math.abs(speed);
    let after=0;
    for(let i=-45;i<=count+120;i++){
      const yaw=along+MathUtils.degToRad(speed)*Math.max(0,Math.min(count,i))*dt;
      const s=Math.sin(yaw),c=Math.cos(yaw);
      const wish=new Vector3(-s*Math.cos(.2),Math.sin(.2),c*Math.cos(.2)).multiplyScalar(4.4+.66*seat).add(head);
      wish.y=Math.max(wish.y,floor(wish.x,wish.z));
      const length=wish.distanceTo(head),hit=ray(head,wish,.16);
      const d=hit<1?Math.max(.095,hit*length-.055):length;
      const eye=head.clone().lerp(wish,d/length);
      const side=seat*.21*smoothstep(d,.6,2.6),drop=seat*.96*smoothstep(d,.65,2.82);
      const aim=head.clone().add(new Vector3(c*side,Math.min(.15,d*.056)-side*.38-drop,s*side));
      lane.update(head,wish,eye,aim,yaw,dt);
      const previous=camera.quaternion.clone();
      if(i>0)assert.equal(ray(camera.position,eye,.015),1,'clear path between frames');
      camera.position.copy(eye);camera.lookAt(aim);
      if(i<=0)continue;
      const turn=camera.quaternion.angleTo(previous);
      assert.ok(turn<.12,'no sudden swing at the shoulder switch');
      assert.equal(ray(head,eye,.012),1);
      assert.ok(head.distanceTo(eye)>.78);
      if(i>count)after+=turn;
    }
    // Returning from the open side should hold the requested yaw. In the
    // reverse direction the eye still has to descend from above the wall.
    if(speed>0)assert.ok(after<.08,'no forced reframe on release');
  }
});
