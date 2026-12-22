import {test} from 'node:test';
import assert from 'node:assert/strict';
import {MountReservations,type MountBodyQuery,type MountTarget,type MountWorld} from '../src/mount-controller.ts';
import {npcCrossesBox} from '../src/npc-navigation.ts';
import {RIDING,Riding} from '../src/riding.ts';

const flat=(overrides:Partial<MountWorld>={}):MountWorld=>({
  inside:(x,z)=>Math.max(Math.abs(x),Math.abs(z))<100,heightAt:()=>5,bodyClear:()=>true,...overrides,
});
const target=(overrides:Partial<MountTarget>={}):MountTarget=>({
  id:'fauna:donkey:1',kind:'donkey',x:0,y:5,z:0,heading:0,radius:.47,halfLength:1.04,halfHeight:.70,
  mountedHeight:2.62,approved:true,visualReady:true,...overrides,
});
const rider={x:1.2,y:5,z:0};
const ahead={x:0,z:-1},idle={x:0,z:0},behind={x:0,z:1};
const point=(angle:number)=>({x:Math.sin(angle),z:-Math.cos(angle)});
const fresh=()=>new Riding({walkSpeed:2.5});
const close=(a:number,b:number,eps=1e-8)=>assert.ok(Math.abs(a-b)<eps,a+' vs '+b);
function riding(world=flat(),mount=target()){
  const r=fresh();
  assert.ok(r.tryMount(mount,{x:1.2*Math.cos(mount.heading),y:5,z:1.2*Math.sin(mount.heading)},world).ok);
  return r;
}
function drive(r:Riding,world:MountWorld,seconds:number,input=ahead,dt=1/60){
  while(seconds>1e-8){r.update(Math.min(dt,seconds),input,world);seconds-=dt;}
  return r.state!;
}

test('reserve only an eligible animal, keep snapshots isolated and release on cancellation or restart',()=>{
  const reservations=new MountReservations(),world=flat(),a=target();
  const r=new Riding({walkSpeed:2.5,reservations}),other=new Riding({walkSpeed:2.5,reservations});
  for(const t of [target({kind:'goat'}),target({visualReady:false}),target({approved:false}),target({halfLength:.3}),
    target({halfLength:Infinity}),target({x:4}),target({mountedHeight:1.4}),target({heading:NaN})]){
    assert.equal(r.tryMount(t,rider,world).ok,false);
    assert.equal(r.isReserved(a.id),false);
  }
  assert.ok(r.previewMount(a,rider,world));assert.equal(Boolean(r.state),false);
  const result=r.tryMount(a,rider,world);
  assert.ok(result.ok);assert.equal(r.isReserved(a.id),true);
  result.state.x=100;result.approach.animal.x=-20;
  assert.equal(r.state?.x,0);
  assert.equal(other.previewMount(a,rider,world),null);
  other.reset();assert.equal(other.isReserved(a.id),true);
  r.release();r.release();assert.equal(r.state,null);
  assert.ok(other.tryMount(a,rider,world).ok);
  other.update(.1,ahead,world);other.reset();
  assert.equal(other.diagnostics().signedSpeed,0);assert.equal(r.isReserved(a.id),false);
  assert.equal(other.update(.1,ahead,world),null);
  for(const v of [0,-1,Infinity,NaN])assert.throws(()=>new Riding({walkSpeed:v}));
});

test('walk around the nose or tail, face inward on either side, then revalidate the exact approach',()=>{
  for(const heading of [0,.72,2.9,-1.33])for(const sign of [1,-1] as const){
    const c=Math.cos(heading),n=Math.sin(heading),t=target({heading});
    let gate=false;
    const world=flat({bodyClear:q=>!gate||q.phase!=='mount'||Math.hypot(q.from.x,q.from.z)<1.4});
    for(const d of [-1.55,1.55]){
      const orig={x:d*n,y:5,z:-d*c},r=fresh();
      const result=r.tryMount(t,orig,world,sign);
      assert.ok(result.ok);
      const spot=result.approach;
      assert.equal(spot.side,sign);assert.equal(spot.path.length,2);
      const [via,p]=spot.path;
      assert.deepEqual(p,spot.position);
      close(via.x*n-via.z*c,d);close(via.x*c+via.z*n,.95*sign);
      close(p.x*c+p.z*n,.95*sign);close(p.x*n-p.z*c,0);
      close(Math.sin(spot.heading),-c*sign);close(-Math.cos(spot.heading),-n*sign);
      assert.ok(r.validTransfer(spot,world));
      gate=true;assert.ok(!r.validTransfer(spot,world));gate=false;r.release();
    }
    const r=fresh(),origin={x:c*1.15*sign,y:5,z:n*1.15*sign};
    const spot=r.previewMount(t,origin,world)!;
    assert.equal(spot.side,sign);assert.equal(spot.path.length,1);
    assert.equal(r.previewMount(t,origin,world,sign===1?-1:1),null);
  }
});

test('a late obstacle cannot swap feet, swap sides or reserve a blocked walk-off',()=>{
  const r=riding(),world=flat();
  const spot=r.previewDismount(world,1)!;
  assert.equal(spot.side,1);assert.equal(spot.path.length,1);
  close(spot.position.x,.95);close(spot.path[0].x,1.4);
  for(const blocked of [
    flat({bodyClear:q=>q.phase!=='dismount'||q.to.x<1.3}),
    flat({bodyClear:q=>q.phase!=='dismount'||q.to.x<0||q.to.z<-.1}),
    flat({bodyClear:q=>q.phase!=='dismount'||q.to.x<0}),
    flat({heightAt:x=>x>1.6?0:5}),
  ]){
    assert.ok(r.previewDismount(blocked));
    assert.equal(r.validTransfer(spot,blocked),false);
    assert.equal(r.tryDismount(blocked,spot).ok,false);
    assert.ok(r.isReserved(target().id));
  }
  assert.equal(r.previewDismount(flat({bodyClear:q=>q.phase!=='dismount'})),null);
  assert.ok(r.tryDismount(world,spot).ok);
  assert.equal(r.isReserved(target().id),false);
});

test('exact launch and brake distances across frame rates with an analogue throttle and no speed boost',()=>{
  const world=flat();
  for(const dt of [.25,1/14,1/30,1/60,1/120,1/144]){
    const r=riding();
    const first=drive(r,world,.5,ahead,dt);
    close(first.speed,1.6);close(first.z,-.4);
    const fast=drive(r,world,1.5,{x:0,z:-20},dt);
    close(fast.speed,4);close(fast.z,-5.5);
    assert.equal(r.previewDismount(world),null);
    const stop=drive(r,world,1,idle,dt);
    close(stop.speed,0);close(stop.z,-5.5-16/(2*RIDING.brake));
    assert.ok(r.diagnostics().canStop&&r.previewDismount(world));
    const half=drive(r,world,1,{x:0,z:-.54},dt);
    close(half.speed,2);
  }
  const capped=new Riding({walkSpeed:9,maxSpeed:2.1});
  assert.ok(capped.tryMount(target(),rider,world).ok);
  close(drive(capped,world,3).speed,2.1);
});

test('pause, invalid input and a long suspended frame neither warp nor lose braking momentum',()=>{
  const r=riding(),world=flat();
  drive(r,world,.44,{x:.4,z:-1});
  const before=r.state,stats=r.diagnostics();
  for(const dt of [0,-1,NaN,Infinity,10])r.update(dt,behind,world);
  r.update(.12,behind,world,{paused:true});r.update(.01,{x:NaN,z:1},world);
  assert.deepEqual(r.state,before);assert.deepEqual(r.diagnostics(),stats);
  const after=r.update(.01,idle,world)!;
  close(after.speed,before!.speed-.048);assert.ok(after.z<before!.z);
});

test('brake before reversing, hold reverse through stick wobble and allow an explicit U-turn',()=>{
  const world=flat(),r=riding();
  const fast=drive(r,world,2,ahead);
  const slowing=drive(r,world,.5,behind);
  close(slowing.speed,1.6);close(slowing.heading,0);
  assert.ok(!r.diagnostics().reverse&&slowing.z<fast.z);
  const retreat=drive(r,world,1.1,behind);
  assert.ok(r.diagnostics().reverse);close(retreat.speed,.85);
  const backed=drive(r,world,1,behind);
  close(backed.z-retreat.z,.85);
  const angled=r.update(.02,point(Math.PI-.53),world)!;
  assert.ok(r.diagnostics().reverse&&angled.heading<0);
  r.update(.25,idle,world);assert.equal(r.diagnostics().reverse,false);
  const forced=riding();
  const back=forced.update(.25,idle,world,{reverse:true})!;
  assert.ok(back.z>0&&forced.diagnostics().reverse);
  const turn=riding();
  for(let i=0;i<170;i++)turn.update(1/60,behind,world,{reverse:false});
  close(Math.abs(turn.state!.heading),Math.PI);
  assert.ok(turn.state!.z>1&&!turn.diagnostics().reverse);
});

test('bounded yaw, no lateral slide, no heading wrap jump and reduced pace on a sharp curve',()=>{
  const world=flat(),r=riding(world,target({heading:3.08}));
  drive(r,world,1.8,point(3.08));
  let min=4,previous=r.state!;
  for(let i=0;i<240;i++){
    const next=r.update(1/120,point(-1.68),world)!;
    assert.ok(Math.abs(next.heading-previous.heading)<=RIDING.turn/120+1e-8);
    const mid=(previous.heading+next.heading)/2;
    close((next.x-previous.x)*Math.cos(mid)+(next.z-previous.z)*Math.sin(mid),0);
    min=Math.min(min,next.speed);previous=next;
  }
  assert.ok(min<2.6);assert.ok(previous.speed>3.5);
  close(previous.heading,Math.PI*2-1.68);
});


test('uphill effort, controlled descent and a dry footprint including its rotated front tip',()=>{
  const v=(grade:number)=>{
    const w=flat({heightAt:(_,z)=>5-z*grade}),r=riding(w);
    const s=drive(r,w,2);
    close(s.y,5-s.z*grade);
    return s.speed;
  };
  assert.ok(v(.25)<v(-.25)&&v(-.25)<v(0));
  const heading=Math.PI/8,t=target({heading});
  const tip={x:Math.sin(heading)*t.halfLength!,z:-Math.cos(heading)*t.halfLength!};
  const w=flat({heightAt:(x,z)=>Math.hypot(x-tip.x,z-tip.z)<.01?.1:5});
  assert.equal(fresh().tryMount(t,rider,w).ok,false);
  for(const heightAt of [(_:number,z:number)=>z< -2.3?.1:5,(_:number,z:number)=>z< -2.3?7:5,
    (_:number,z:number)=>z< -2.3?NaN:5]){
    const world=flat({heightAt}),r=riding(world);
    const s=drive(r,world,2,ahead,.25);
    assert.ok(s.z>-1.27&&s.z<-1.15);close(s.speed,0);
    assert.equal(r.diagnostics().reason,'terrain');
    assert.ok(drive(r,world,.8,behind).z>s.z+.30);
  }
});

test('oriented sweeps stop before a thin barrier and include a purely rotational collision',()=>{
  const wall={x:0,z:-3.018,hx:2,hz:.001,rot:0};
  const probes:MountBodyQuery[]=[];
  const world=flat({bodyClear:q=>{
    if(q.phase!=='ride')return true;
    probes.push(q);
    assert.equal(q.radius,.47);assert.equal(q.halfLength,1.04);assert.equal(q.height,2.62);
    const front=(p:{x:number;z:number},yaw:number)=>({x:p.x+Math.sin(yaw)*.57,z:p.z-Math.cos(yaw)*.57});
    return !npcCrossesBox(front(q.from,q.fromHeading!),front(q.to,q.toHeading!),wall,q.radius);
  }});
  const r=riding(world),stopped=drive(r,world,2,ahead,.25);
  assert.equal(r.diagnostics().reason,'body');assert.ok(stopped.z> -1.98&&stopped.z< -1.90);
  assert.ok(probes.length>20&&probes.every(q=>Math.hypot(q.to.x-q.from.x,q.to.z-q.from.z)<.068));
  assert.ok(drive(r,world,1,behind).z>stopped.z+.5);
  let turn=false;
  const blocked=flat({bodyClear:q=>{
    if(q.phase!=='ride')return true;
    if(q.fromHeading===q.toHeading)return true;
    turn=true;return false;
  }});
  const snap=riding(blocked);
  snap.update(.25,{x:1,z:0},blocked);
  assert.ok(turn);close(snap.state!.x,0);close(snap.state!.z,0);close(snap.state!.heading,0);
});

test('steer along a wall without sliding, and do not withdraw through an actor',()=>{
  const world=flat({bodyClear:q=>q.phase!=='ride'||q.toHeading===0||q.from.z< -1});
  const r=riding(world);
  const corner=drive(r,world,1,point(.6));
  close(corner.heading,0);close(corner.x,0);
  assert.ok(corner.z<-.30&&corner.speed<=.65+1e-9);
  const free=drive(r,world,2,point(.6));
  assert.ok(free.x>.15&&free.heading>.45);
  let blocked=true;
  const dynamic=flat({bodyClear:q=>q.phase==='ride'?q.to.z<.75:q.phase!=='dismount'||!blocked||q.from.z>.5});
  const s=riding();
  assert.equal(s.previewDismount(dynamic),null);
  close(drive(s,dynamic,.4).z,0);
  const back=drive(s,dynamic,2,behind);
  assert.ok(back.z>.68&&back.z<.75&&back.speed===0);
  assert.equal(s.diagnostics().reason,'body');
  blocked=false;
  assert.ok(s.tryDismount(dynamic).ok);
});

test('low overhead clearance at the flank and hostile callbacks cannot force a relocation',()=>{
  const low=flat({bodyClear:q=>q.phase==='ride'||q.height<=1.8});
  assert.equal(fresh().tryMount(target(),rider,low).ok,false);
  const r=riding(),before=r.state!;
  const blocked=flat({bodyClear:q=>{q.from.x=99;q.to.x=-99;return false;}});
  r.update(.25,ahead,blocked);
  assert.deepEqual(r.state,before);
  const w=flat();
  assert.ok(drive(r,w,.5).z<-.39);
  assert.equal(r.validTransfer(riding().previewDismount(w)!,w),false);
});


test('preserve the initial heading branch and the same foothold around scaled animals',()=>{
  const world=flat();
  for(const scale of [.85,1,1.15]){
    const heading=5.72,radius=.314*scale+.30;
    const t=target({heading,radius,halfLength:radius+.57*scale});
    for(let i=0;i<24;i++){
      const p=point(heading+i*Math.PI/12),origin={x:p.x*1.65,y:5,z:p.z*1.65};
      const r=fresh(),mount=r.tryMount(t,origin,world);
      assert.ok(mount.ok,'approach '+scale+' / '+i);
      const spot=mount.approach;
      assert.equal(mount.state.heading,heading);
      assert.ok(r.validTransfer(spot,world));
      assert.ok(spot.path.length===1||spot.path.length===2);
      let a=origin,distance=0;
      for(const b of spot.path){
        distance+=Math.hypot(b.x-a.x,b.z-a.z);
        for(let n=0;n<=30;n++){
          const x=a.x+(b.x-a.x)*n/30,z=a.z+(b.z-a.z)*n/30;
          const lateral=x*Math.cos(heading)+z*Math.sin(heading);
          const tip=Math.max(0,Math.abs(x*Math.sin(heading)-z*Math.cos(heading))-.57*scale);
          assert.ok(Math.hypot(lateral,tip)>=radius+.30-1e-7);
        }
        a=b;
      }
      assert.ok(distance<=2.9);
      const stale={...spot,animal:{...spot.animal,x:NaN}};
      assert.equal(r.validTransfer(stale,world),false);
      assert.ok(r.tryDismount(world,spot.side).ok);
    }
  }
});
