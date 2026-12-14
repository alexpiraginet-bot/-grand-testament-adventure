import {test} from 'node:test';
import assert from 'node:assert/strict';
import {Terrain,type WorldMeta} from '../src/terrain.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {Riding,RIDING} from '../src/riding.ts';
import {ridingBody,ridingWorld,type RidingWorldOptions} from '../src/riding-world.ts';
import type {MountedState,MountWorld} from '../src/mount-controller.ts';
import {world as galilee} from '../tools/region-fixture.ts';
import {Workshop} from '../src/handwork-physics.ts';
import {registerRoofAccess,roofFootprint,roofLadders} from '../src/roof-access.ts';

const flat=new Terrain({n:81,size:80,step:1} as WorldMeta,new Int16Array(81*81));
flat.h.fill(5);
const wall={x:0,z:-.01,hx:20,hz:.01,rot:0};
const scene=(extra:Partial<RidingWorldOptions>={})=>ridingWorld({physics:new VillagePhysics(flat,[],[]),
  margin:2,obstacles:[wall],blocked:()=>false,shore:()=>false,occupied:()=>false,animals:()=>[],...extra});
const distance=(a:MountedState,b:MountedState)=>Math.hypot(b.x-a.x,b.z-a.z);
const direction=(heading:number,power=1)=>({x:Math.sin(heading)*power,z:-Math.cos(heading)*power});

function mount(world:MountWorld,x:number,z:number,heading=0,scale=1){
  const ride=new Riding({walkSpeed:2.5});
  const ground=(x:number,z:number)=>({x,z,y:world.heightAt(x,z)});
  const body=ridingBody(scale);
  const target={...ground(x,z),...body,id:'r8',kind:'donkey',heading,approved:true,visualReady:true};
  for(const side of [1,-1]){
    const d=(body.radius+.48)*side;
    const p=ground(x+d*Math.cos(heading),z+d*Math.sin(heading));
    if(ride.tryMount(target,p,world).ok)return ride;
  }
  assert.fail('Both approaches blocked at '+JSON.stringify(target));
}

function drive(ride:Riding,world:MountWorld,seconds:number,heading:number,power=1,hz=60,
    pull=false,check?:(a:MountedState,b:MountedState)=>void){
  const input=direction(heading,power);
  let a=ride.state!;
  while(seconds>1e-7){
    const h=Math.min(1/hz,seconds),b=ride.update(h,input,world,{reverse:pull?undefined:false})!;
    assert.ok(distance(a,b)<=RIDING.top*h+1e-8);
    assert.ok(Math.abs(a.heading-b.heading)<=RIDING.turn*h+1e-8);
    assert.equal(b.y,world.heightAt(b.x,b.z));
    check?.(a,b);
    a=b;seconds-=h;
  }
  return a;
}

test('W glances along either side of a thin wall by steering, without skating or crossing',()=>{
  const world=scene();
  for(const power of [.45,1])for(const sign of [-1,1])for(const hz of [15,60,120]){
    const heading=sign*.78,ride=mount(world,0,3,heading);
    const follow=(a:MountedState,b:MountedState)=>{
      assert.ok(b.z-b.radius-Math.abs(Math.cos(b.heading))*(b.halfLength!-b.radius)>0);
      assert.ok(!ride.diagnostics().reverse);
      if(hz>=60){
        const mid=(a.heading+b.heading)/2;
        assert.ok(Math.abs((b.x-a.x)*Math.cos(mid)+(b.z-a.z)*Math.sin(mid))<1e-8);
      }
    };
    const a=drive(ride,world,3,heading,power,hz,false,follow);
    const b=drive(ride,world,1,heading,power,hz,false,follow);
    assert.ok(sign*(b.x-a.x)>1);
    assert.ok(Math.abs(b.heading-sign*Math.PI/2)<.19);
  }
});

test('a square impact stops forward travel and camera-relative S backs out without a U-turn',()=>{
  const world=scene();
  for(const hz of [15,60,144])for(const power of [.45,1])for(const offset of [-.85,.85]){
    const ride=mount(world,0,3);
    const a=drive(ride,world,3,0,power,hz);
    assert.ok(a.z>a.halfLength!&&a.z<a.halfLength!+.08&&a.speed===0);
    assert.equal(a.x,0);assert.equal(a.heading,0);
    const b=drive(ride,world,1.3,Math.PI+offset,power,hz,true,(p,q)=>{
      assert.ok(distance(p,q)<=RIDING.reverse/hz+1e-8);
    });
    assert.ok(b.z-a.z>.39);
    assert.ok(ride.diagnostics().reverse);
  }
});

test('a rear pedestrian or animal can still stop an assisted retreat halfway',()=>{
  for(const animal of [true,false]){
    let z=Infinity;
    const world=scene({
      animals:()=>animal?[{id:'hen',kind:'chicken',x:0,z,radius:.21}]:[],
      occupied:(x,p,r)=>!animal&&Math.hypot(x,p-z)<r+.21,
    });
    const ride=mount(world,0,3);
    const stop=drive(ride,world,3,0);
    const step=drive(ride,world,.25,Math.PI+.8,1,60,true);
    assert.ok(step.z>stop.z+.04);
    z=step.z+step.halfLength!+.42;
    const blocked=drive(ride,world,2,Math.PI+.8,1,60,true,(a,b)=>{
      assert.ok(b.z+b.halfLength!+.21<z);
    });
    assert.equal(blocked.speed,0);
    assert.equal(ride.diagnostics().reason,'body');
    assert.ok(blocked.z>step.z+.14);
    z=Infinity;
    assert.ok(drive(ride,world,1,Math.PI+.8,1,60,true).z>blocked.z+.30);
  }
});

test('the step by house 44 and table 0 in Cafarnaum permits backing out and room for a turn',()=>{
  const {physics,city,region}=galilee(),{harbor,work,homes,market}=city;
  physics.addMarketCovers(market);
  for(const t of work)physics.addBody(t.box);
  const ladders=roofLadders(homes,physics);registerRoofAccess(physics,ladders);
  const workshop=new Workshop(physics,work),obstacles=[...city.obstacles,...ladders.map(roofFootprint)];
  const world=ridingWorld({physics,obstacles,
    blocked:(x,z,r)=>region.blocked(x,z,r)||workshop.blocked(x,z,r),
    shore:(x,z)=>harbor.deckHeight(x,z)!==null||harbor.ride.deckHeight(x,z)!==null||
      harbor.blocked(x,z)||harbor.ride.blocked(x,z),occupied:()=>false,animals:()=>[]});
  assert.ok(Math.hypot(work[0].x+10.187,work[0].z-31.043)<.01&&homes[44].steps.length===4);
  for(const [x,heading,scale,power,hz] of [
    [-9.50,0,1,1,15],[-8.75,0,1,.45,60],[-8.6,0,.85,1,30],[-8.4,0,1.15,.45,15],
    [-9.48,-.43,.85,1,60],[-7.93,.52,1,1,30],
  ]){
    const ride=mount(world,x,35.7,heading,scale);
    const a=drive(ride,world,4.8,heading,power,hz,false,()=>{
      assert.ok(!ride.diagnostics().reverse);
    });
    assert.ok(a.speed<.1);
    const b=drive(ride,world,1.4,a.heading+Math.PI+.81,power,hz,true,(p,q)=>{
      assert.ok(distance(p,q)<=RIDING.reverse/hz+1e-8);
    });
    assert.ok(distance(a,b)>.28,x+' / '+heading);
  }
  for(const sign of [-1,1]){
    const ride=mount(world,-8.75,35.7);
    const a=drive(ride,world,4.8,0,.45,30);
    const b=drive(ride,world,1.5,sign*Math.PI/2,.45,30);
    assert.ok(b.z>a.z+.45);
    const parked=drive(ride,world,1,0,0,30);
    assert.ok(distance(parked,b)<.09);
    assert.ok(ride.previewDismount(world));
    assert.deepEqual(drive(ride,world,.5,0,0,30),parked);
  }
});
