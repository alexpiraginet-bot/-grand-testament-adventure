import {test} from 'node:test';
import assert from 'node:assert/strict';
import * as THREE from 'three/webgpu';
import {SkiffPilot,BERTH,GATE,waterMargin} from '../src/harbor-ride-pilot.ts';
import {skiffBuoyancy,SKIFF_FLOATATION,ROWER} from '../src/harbor-ride-buoyancy.ts';
import {harborRide,BOAT_SPOT} from '../src/harbor-ride.ts';
import {rowingRig} from '../src/harbor-ride-rig.ts';
import {harborMaterials} from '../src/harbor-mesh.ts';
import type {HouseMaps} from '../src/facade-materials.ts';

const idle={move:{x:0,y:0},run:false};
const full={move:{x:0,y:1},run:true};
const astern={move:{x:0,y:-1},run:false};
function sailing(){
  const p=new SkiffPilot();
  p.board();
  for(let i=0;i<245&&p.phase!=='free';i++)p.tick(idle,.05);
  assert.equal(p.phase,'free');
  assert.ok(Math.hypot(p.x-GATE.x,p.z-GATE.z)<1e-5);
  return p;
}

test('the loaded hull displaces the rower mass and trims around the waterplane centroid',()=>{
  const b=SKIFF_FLOATATION,p=sailing(),motion=skiffBuoyancy();
  assert.ok(b.area>7.3&&b.area<7.4);
  assert.ok(b.volume>1.65&&b.volume<1.72);
  assert.ok(b.centre<0&&b.pitchMoment>b.rollMoment&&b.rollMoment>0);
  p.speed=0;p.effort=0;
  const atDock=motion(p,.05,0,0,0,0);
  assert.deepEqual(atDock,{y:0,pitch:0,roll:0});
  const floating=motion(p,.05,0,0,0,1);
  const extra=-(floating.y+b.centre*floating.pitch)*b.area;
  assert.ok(Math.abs(extra*1000-ROWER.mass)<1e-6);
  // +X is the bow. The standing position is forward of the centre.
  assert.ok(floating.pitch<0);
  const moment=ROWER.mass*(ROWER.station*BERTH.scale-b.centre);
  assert.ok(Math.abs(moment+1000*b.pitchMoment*floating.pitch)<1e-6);
});

test('the deck has inertia through a wave crest and heels to port in a starboard turn',()=>{
  for(const fps of [20,24,90,144]){
    const p=sailing(),balance=skiffBuoyancy(),dt=1/fps;
    p.speed=2;p.turn=0;p.effort=0;
    const rest=balance(p,dt,0,0,0,1);
    p.turn=.64;
    let deck=balance(p,dt,.03,0,0,1);
    assert.ok(deck.y>rest.y&&deck.y-rest.y<.003);
    assert.ok(deck.roll<0&&deck.roll>-.001);
    for(let i=1;i<fps*3;i++){
      deck=balance(p,dt,.03,0,0,1);
      assert.ok(deck.y-rest.y<.032);
    }
    assert.ok(Math.abs(deck.y-rest.y-.03)<1e-5);
    assert.ok(deck.roll<-.012&&deck.roll>-.02);
    p.turn=-.64;
    const previous=deck.roll;
    deck=balance(p,dt,.03,0,0,1);
    assert.ok(deck.roll<0&&deck.roll>previous);
    for(let i=1;i<fps*3;i++)deck=balance(p,dt,.03,0,0,1);
    assert.ok(Math.abs(previous+deck.roll)<.0001);
  }
});

test('glancing contact preserves progress, and at a double boundary reversing still works',()=>{
  for(const direction of [Math.PI,Math.PI/2,-Math.PI/2]){
    const positions=[];
    for(const fps of [20,89,90,119,120,144]){
      const p=sailing();
      p.heading=direction;
      let last:string|null=null,changes=0;
      for(let i=0;i<60*fps;i++){
        p.tick(full,1/fps);
        if(p.alert!==last){last=p.alert;changes++;}
        assert.ok(waterMargin(p.x,p.z).margin>=.389);
      }
      const {x,z}=p;
      assert.ok(Math.abs(p.speed)<.1);
      if(direction===Math.PI/2){
        assert.equal(last,'fleet');
        assert.equal(changes,1);
        assert.ok(p.x>60);
      }else if(direction<0){
        // The westbound route grazes the tip of a traffic capsule.
        assert.ok(p.x< -100);
      }
      for(const q of positions)assert.ok(Math.hypot(x-q.x,z-q.z)<.025);
      positions.push({x,z});
      for(let i=0;i<3*fps;i++)p.tick(astern,1/fps);
      assert.ok(Math.hypot(x-p.x,z-p.z)>3.6);
      assert.equal(p.alert,null);
      assert.ok(p.returnNow());
      for(let i=0;i<650&&p.phase!=='moored';i++)p.tick(idle,.2);
      assert.equal(p.phase,'moored');
    }
  }
});

test('the return pilot brakes the lateral slide before turning back towards the quay',()=>{
  const p=sailing();
  p.speed=.02;p.sway=1;
  assert.ok(p.returnNow());
  p.tick(idle,.05);
  assert.equal(p.phase,'brake');
  assert.ok(p.sway>.5&&p.sway<1);
  for(let i=0;i<18&&p.phase==='brake';i++)p.tick(idle,.05);
  assert.equal(p.phase,'return');
  assert.equal(p.sway,0);
});

test('the quay-side wrist and the actual gangway hinge move continuously on a prompt landing',()=>{
  const root=new THREE.Group(),mats=harborMaterials({} as HouseMaps,true);
  const ride=harborRide(root,mats,true,()=>0);
  const hero={pos:{x:BOAT_SPOT.x,z:BOAT_SPOT.z},heading:Math.PI};
  const camera={yaw:Math.PI,pitch:.1,idle:5};
  ride.use('ride:board',hero,camera,false,false);
  const dt=1/24;
  let landing=false,maxJump=0;
  let wrist:readonly number[]|undefined;
  let angle=-.118;
  for(let i=1;i<900;i++){
    ride.tick(hero,camera,idle,true,dt,i*dt);
    const phase=ride.snapshot().phase;
    if(phase==='free')ride.use('ride:home',hero,camera,false,false);
    if(phase==='moored'){
      assert.ok(ride.snapshot().rampFold>.97);
      ride.use('ride:land',hero,camera,false,false);
      landing=true;
    }
    ride.update(i*dt,hero.pos,1);
    const hinge=root.getObjectByName('Prancha de embarque')!.parent!;
    assert.ok(Math.abs(hinge.rotation.z-angle)<.16);
    angle=hinge.rotation.z;
    if(landing&&hero.pos.x>22.25)assert.equal(ride.snapshot().rampFold,0);
    const next=ride.gesture?.oars.left;
    if(next&&wrist)maxJump=Math.max(maxJump,Math.hypot(next[0]-wrist[0],next[1]-wrist[1],next[2]-wrist[2]));
    wrist=next;
    if(!ride.active)break;
  }
  assert.ok(maxJump>.01&&maxJump<.09);
  assert.ok(landing&&!ride.active);
  assert.deepEqual(hero.pos,{x:BOAT_SPOT.x,z:BOAT_SPOT.z});
});

test('the wake tapers out on both sides of a reversal without crossing the hull',()=>{
  for(const mobile of [false,true])for(const fps of [20,90]){
    const p=sailing(),group=new THREE.Group();
    const rig=rowingRig(group,harborMaterials({} as HouseMaps,mobile),mobile,()=>0);
    const wake=group.getObjectByName('Ondas da esteira') as THREE.Mesh;
    let discontinuity=false,forward=false,backing=false;
    for(let i=1;i<=11*fps;i++){
      const t=i/fps;
      p.tick(t<=7?full:astern,1/fps);
      const pose={x:p.x,z:p.z,yaw:Math.PI/2-p.heading,roll:0,pitch:0,y:0};
      rig.update(p,1,p,pose,t);
      if(!wake.visible)continue;
      const g=wake.geometry,{position:v,color}=g.attributes;
      const count=g.drawRange.count/12+1;
      if(t===5)forward=true;
      if(t===11)backing=p.speed<0;
      for(let j=4;j<count*4;j++){
        const gap=Math.hypot(v.getX(j)-v.getX(j-4),v.getZ(j)-v.getZ(j-4));
        const alpha=Math.max(color.getW(j),color.getW(j-4));
        if(gap>1.5){discontinuity=true;assert.equal(alpha,0);}
        if(alpha>0)assert.ok(gap<(mobile?.95:.55));
      }
    }
    assert.ok(discontinuity&&forward&&backing);
  }
});
