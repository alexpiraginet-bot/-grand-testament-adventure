import assert from 'node:assert/strict';
import {test} from 'node:test';
import type {FaunaAgent} from '../src/fauna-simulation.ts';
import type {Vec2} from '../src/missions.ts';
import {animalSweep} from '../src/animal-space.ts';
import {supportIncline} from '../src/fauna-steering.ts';
import {MOUNT_RULES as RULE,mountTraverse,type MountPosition,type MountWorld} from '../src/mount-controller.ts';
import {Riding} from '../src/riding.ts';
import {RidingTrip} from '../src/riding-trip.ts';
import {ridingBody,ridingWorld} from '../src/riding-world.ts';
import {registerRoofAccess,roofFootprint,roofLadders} from '../src/roof-access.ts';
import {PEDESTRIAN_RADIUS,segmentDistance2} from '../src/street-space.ts';
import {world as galilee} from '../tools/region-fixture.ts';

const idle={x:0,z:0,run:false,brake:false};
const scale=.9930496083339676;
const distance=(p:Vec2,q:Vec2)=>Math.hypot(p.x-q.x,p.z-q.z);
const fresh=()=>new Riding({walkSpeed:2.5});
function donkey(x:number,z:number,y:number,heading:number):FaunaAgent{
  return {id:'fauna:92471:-1:0:donkey:0',kind:'donkey',x,z,y,heading,scale,radius:.91*scale,
    halfHeight:.70*scale,homeX:x,homeZ:z,seed:0,phase:0,time:0,moving:false,speed:0};
}
const bird=(id:string,x:number,z:number,radius:number)=>({id,x,z,radius,kind:'chicken' as const});
const target=(a:FaunaAgent)=>({...a,...ridingBody(a.scale),approved:true,visualReady:true});
const flat:MountWorld={heightAt:()=>2,inside:()=>true,bodyClear:()=>true};
const actor=donkey(0,0,2,0),start={x:0,z:-1.67,y:2};
// A post beside the nose blocks both square turns but leaves the inner
// arc clear. It can be removed without invalidating a booked route.
const posts:MountWorld={...flat,bodyClear:q=>
  [-1,1].every(x=>segmentDistance2({x,z:-1.67},q.from,q.to)>(q.radius+.09)**2)};

test('recheck the booked arc, its floor and the full lift when the street changes',()=>{
  const r=fresh(),t=target(actor),board=r.tryMount(t,start,posts);
  assert.ok(board.ok);
  const plan=board.approach;
  assert.ok(plan.path.length>2);
  assert.equal(fresh().previewMount(t,start,flat)?.path.length,2);
  assert.ok(r.validTransfer(plan,flat));
  const q=plan.path[1],path=plan.path.map(p=>({...p}));
  path[1].x+=.012;
  assert.equal(r.validTransfer({...plan,path},flat),false);
  assert.equal(r.validTransfer(plan,{...flat,heightAt:(x,z)=>distance({x,z},q)<.08?.1:2}),false);
  assert.equal(r.validTransfer(plan,{...flat,bodyClear:s=>s.phase!=='mount'||s.height===RULE.riderHeight}),false);
  const occupied={...flat,bodyClear:(s:Parameters<MountWorld['bodyClear']>[0])=>
    s.phase!=='mount'||segmentDistance2(q,s.from,s.to)>.001};
  assert.equal(r.validTransfer(plan,occupied),false);
  assert.ok(r.isReserved(t.id));
  r.release();
});

test('an extra bend cannot extend reach, fix a bad start or make a blocked exit available',()=>{
  const t=target(actor);
  for(const [p,w] of [
    [{...start,z:-1.801},posts],[{...start,y:2.09},posts],
    [start,{...posts,bodyClear:q=>q.phase!=='mount'&&posts.bodyClear(q)}],
    [start,{...posts,bodyClear:q=>q.phase!=='dismount'&&posts.bodyClear(q)}],
    [start,{...posts,bodyClear:q=>q.phase!=='ride'&&posts.bodyClear(q)}],
  ] as [MountPosition,MountWorld][]){
    const r=fresh();
    assert.equal(r.previewMount(t,p,w),null);
    assert.equal(r.tryMount(t,p,w).ok,false);
    assert.equal(r.isReserved(t.id),false);
  }
  // The narrow walking profile belongs exclusively to the measured R8.
  assert.equal(fresh().previewMount({...t,mountedHeight:t.mountedHeight+.2},start,posts),null);
});

test('a late closure reverses the short walk without changing sides or jumping to the saddle',()=>{
  const player={pos:{x:start.x,z:start.z},heading:Math.PI},a={...actor};
  let closed=false;
  const trip=new RidingTrip({world:{...posts,bodyClear:q=>posts.bodyClear(q)&&(!closed||q.phase!=='mount')},
    nearby:()=>[a],ready:()=>true,hold:()=>{},tell:()=>{},incline:()=>{}});
  assert.ok(trip.use(trip.offers(player.pos,start.y)[0].id,player,start.y));
  const side=trip.spot!.side;
  for(let i=0;i<60&&trip.active;i++){
    const p={...player.pos};
    if(i===12)closed=true;
    trip.advance(1/30,player,idle);
    if(trip.active)assert.equal(trip.spot?.side,side);
    assert.equal(trip.mount,0);
    assert.ok(distance(p,player.pos)<=1.9/30+1e-7);
  }
  assert.equal(trip.active,false);
  assert.equal(trip.diagnostics().interrupted,1);
  assert.ok(distance(player.pos,start)<.001);
});

test('the two recorded whistle encounters clear the real Cafarnaum lane at 4–60 Hz',()=>{
  const {physics,city,region}=galilee(),{harbor,homes,market,work}=city;
  physics.addMarketCovers(market);
  for(const t of work)physics.addBody(t.box);
  const ladders=roofLadders(homes,physics);
  registerRoofAccess(physics,ladders);
  const obstacles=[...city.obstacles,...ladders.map(roofFootprint)];
  // Positions and body sizes at the actual tap, before and after the camera
  // turned. The first lane has a walker to the left, a hen to the right.
  // The second has both hens at the right-hand stirrup.
  const shots=[{
    p:{x:-13.571541467751107,z:38.81937897541618,y:6.985747384489885},heading:-2.93284189349,
    a:donkey(-13.917736359676175,40.45363182379505,6.879117940034137,.20875076010125904),
    people:[{x:-14.88928758,z:38.88454281},{x:-11.24,z:38.68},{x:-9.88273179,z:43.15588469}],
    birds:[bird('0',-13.314953568,42.043773456,.291439766),bird('1',-13.019435174,39.092285815,.250615049),
      bird('2',-10.332811318,40.563683494,.305838354)],
  },{
    p:{x:-13.472574890962902,z:40.11276202708819,y:6.909128383807136},heading:3.755695877,
    a:donkey(-14.462111458061187,41.516272257965994,6.803132830716718,0),
    people:[{x:-12.67,z:38.71},{x:-11.24,z:38.68},{x:-10.07821536,z:43.41213364}],
    birds:[bird('0',-13.179848554,41.604763422,.291439766),bird('1',-13.275957762,41.022229395,.250615049),
      bird('2',-12.507109201,40.45941007,.305838354)],
  }];
  for(const {a,p,heading,people,birds} of shots){
    const lane=(animals=birds)=>ridingWorld({physics,obstacles,
      blocked:(x,z,r)=>region.blocked(x,z,r),
      shore:(x,z)=>harbor.deckHeight(x,z)!==null||harbor.ride.deckHeight(x,z)!==null||
        harbor.blocked(x,z)||harbor.ride.blocked(x,z),
      occupied:(x,z,r)=>people.some(b=>Math.hypot(x-b.x,z-b.z)<PEDESTRIAN_RADIUS+r),
      animals:()=>[a,...animals]});
    const w=lane(),t=target(a);
    supportIncline(a,w);
    assert.ok(Math.abs(w.heightAt(p.x,p.z)-p.y)<1e-6);
    assert.ok(Math.abs(w.heightAt(a.x,a.z)-a.y)<1e-6);
    const free=fresh().previewMount(t,p,lane([]));
    assert.equal(free?.side,1);
    assert.ok(free.path.length<=2);
    assert.equal(fresh().previewMount(t,p,w,1),null);
    const plan=fresh().previewMount(t,p,w);
    assert.ok(plan&&plan.side===-1&&plan.path.length===3);
    let from=p,total=0;
    for(const q of plan.path){
      total+=Math.hypot(q.x-from.x,q.y-from.y,q.z-from.z);
      assert.ok(animalSweep(a,from,q)>.06);
      assert.ok(mountTraverse(w,from,q,RULE.riderRadius,RULE.riderHeight,a.id,'mount'));
      from=q;
    }
    assert.ok(total<=2.9);
    for(const hz of [4,15,30,60]){
      const player={pos:{x:p.x,z:p.z},heading};
      const trip=new RidingTrip({world:w,nearby:()=>[a],ready:()=>true,hold:()=>{},tell:()=>{},incline:()=>{}});
      assert.ok(trip.use(trip.offers(player.pos,p.y)[0].id,player,p.y));
      let frame=0;
      while(!trip.seated&&trip.active&&frame++<hz*5){
        const before={...player.pos,y:trip.y};
        trip.advance(1/hz,player,idle);
        if(trip.mount>0)continue;
        const after={...player.pos,y:trip.y};
        assert.ok(distance(before,after)<=1.9/hz+1e-6);
        assert.ok(Math.abs(w.heightAt(after.x,after.z)-after.y)<1e-6);
        assert.ok(mountTraverse(w,before,after,RULE.riderRadius,RULE.riderHeight,a.id,'mount'));
        assert.ok(animalSweep(a,before,after)>.06);
      }
      assert.ok(trip.seated&&frame/hz<=4.25);
      assert.equal(trip.diagnostics().interrupted,0);
      assert.ok(distance(player.pos,a)<.001);
    }
  }
});
