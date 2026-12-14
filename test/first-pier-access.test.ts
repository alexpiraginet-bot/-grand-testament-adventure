import {test} from 'node:test';
import assert from 'node:assert/strict';
import {Group,Vector3} from 'three/webgpu';
import {terrain,maps} from '../tools/quarter/fixture.ts';
import {lakeSampler} from '../src/lake-surface.ts';
import {harborMaterials} from '../src/harbor-mesh.ts';
import {harborLayout,pierMeshes,PIER_SITES,FISHING_SPOT} from '../src/harbor-pier.ts';
import {harborRide} from '../src/harbor-ride.ts';
import {BOATS,boatPose} from '../src/harbor-fleet.ts';
import {PIER_BOATS,type PierBoat} from '../src/first-pier-channel.ts';
import {firstPierAccess,firstPierSpot,firstPierSteps} from '../src/first-pier-access.ts';
import {firstPierBridges} from '../src/first-pier-bridges.ts';

const pier=PIER_SITES[0],layout=harborLayout(terrain),mats=harborMaterials(maps,false);
const wave=lakeSampler(terrain,false),group=new Group();
const {openings}=pierMeshes(group,terrain,layout,mats,false,wave);

test('only three full post intervals on the first pier open, clear of static goods and fishing',()=>{
  assert.equal(openings.length,3);
  for(const {id,a,b} of openings){
    const spot=firstPierSpot(id);
    assert.ok(Math.abs(b[2]-a[2]-2.22)<1e-5);
    assert.ok(a[2]+.56<spot.z&&spot.z<b[2]-.56);
    assert.ok(Math.abs(a[0]-pier.x)>1.4);
    assert.equal(layout.deckHeight(spot.x,spot.z),pier.top);
    assert.ok(!layout.blocked(spot.x,spot.z));
    for(const basket of layout.baskets)assert.ok(Math.hypot(spot.x-basket.x,spot.z-basket.z)>basket.r+.31);
  }
});

for(const hz of [14,30,60])test('walk, cast off, dock and walk back on the three moving boats at '+hz+' Hz',()=>{
  const ride=harborRide(new Group(),mats,false,wave,terrain,layout.solids),m=ride.mooring!;
  const actor={pos:{x:0,z:0},heading:0},camera={yaw:0,pitch:.22,idle:0},dt=1/hz;
  const access=ride.access!;
  const root=new Group(),render=firstPierBridges(root,mats,access,openings);
  let t=hz*.4;
  const step=()=>{
    ride.prepareFleet(t+=dt,dt);
    if(ride.active)ride.tick(actor,camera,{move:{x:0,y:m.channel?.inputSign??0},run:false},false,dt,t);
    render();
  };
  const walk=(id:PierBoat,back:boolean)=>{
    let last=new Vector3(actor.pos.x,back?m.seat(id).y:pier.top,actor.pos.z),bridgeFrames=0;
    const limit=t+6;
    do{
      step();
      const {x,z}=actor.pos;
      const y=access.floor(x,z)??(ride.active?ride.floor(x,z):layout.deckHeight(x,z));
      assert.ok(y!==null&&Number.isFinite(y));
      const pt=new Vector3(x,y,z);
      assert.ok(pt.distanceTo(last)*hz<2.16,'step discontinuity for boat '+id);
      assert.ok(access.speed<1.72);
      if(access.active){
        assert.equal(m.state(id),back?'landing':'tied');
        assert.equal(access.diagnostics()!.back,back);
        const moving=access.bridge()!;
        if(moving.extended>0)assert.equal(moving.open,1);
        if(Math.abs(x-pier.x)>pier.half-.25&&Math.hypot(x-m.seat(id).x,z-m.seat(id).z)>.08){
          assert.equal(moving.extended,1);bridgeFrames++;
          assert.ok(root.children[1].visible);
        }
      }
      last=pt;
    }while(access.active&&t<limit);
    assert.ok(!access.active&&bridgeFrames>hz*.72);
    assert.equal(access.floor(actor.pos.x,actor.pos.z),null);
    assert.equal(root.children[1].visible,false);
    assert.equal(m.state(id),back?'tied':'channel');
    if(back){
      const spot=firstPierSpot(id);
      assert.ok(Math.hypot(spot.x-actor.pos.x,spot.z-actor.pos.z)<1e-6);
      assert.equal(ride.active,false);
    }else assert.ok(last.distanceTo(m.seat(id))<.002);
  };
  for(const id of PIER_BOATS){
    const spot=firstPierSpot(id);
    actor.pos.x=pier.x;actor.pos.z=spot.z-.39;actor.heading=Math.PI;
    const action=ride.targets(actor.pos)[0];
    assert.equal(action.id,'ride:pier-'+id);
    assert.deepEqual(access.targets(FISHING_SPOT),[]);
    assert.match(ride.use(action.id,actor,camera,false,false),/Passarela/);
    assert.deepEqual(access.targets(actor.pos),[]);
    walk(id,false);
    const deadline=t+36;
    while(m.state(id)==='channel'&&t<deadline)step();
    assert.equal(m.state(id),'free');
    assert.deepEqual(access.targets(spot),[]);
    assert.ok(m.capture()?.ready&&m.dock());
    while(m.state(id)==='docking'&&t<deadline)step();
    assert.equal(m.state(id),'landing');
    walk(id,true);
  }
});

test('stale actions, occupied spans, pause, failed release and missing vessels never strand the visitor',()=>{
  const id=0,spot=firstPierSpot(id),player={pos:{x:spot.x,z:spot.z},heading:0};
  const q=boatPose(BOATS[id],0,id,wave);
  const middle=firstPierSteps(id,q)[2];
  let absent=false,blocked=false,away=false,attempts=0;
  const access=firstPierAccess({
    state:()=>absent?'free':'tied',pose:()=>away?{...q,x:q.x-9}:q,canBoard:()=>!absent,
    launch:()=>{attempts++;return false;},complete:()=>false,
  },(x,z)=>blocked&&Math.hypot(x-middle.x,z-middle.z)<.2);
  const key=access.targets(player.pos)[0].id;
  for(const [carrying,leading] of [[true,false],[false,true]]){
    access.use(key,player,carrying,leading);assert.equal(access.active,false);
  }
  away=true;access.use(key,player);assert.equal(access.active,false);
  away=false;absent=true;access.use(key,player);assert.equal(access.active,false);
  absent=false;blocked=true;access.use(key,player);assert.equal(access.active,false);
  blocked=false;access.use(key,player);blocked=true;
  for(let i=0;i<100;i++)access.tick(player,1/30);
  assert.ok(access.diagnostics()?.blocked&&player.pos.x>middle.x);
  const paused=access.diagnostics();
  access.tick(player,0);assert.deepEqual(access.diagnostics(),paused);
  blocked=false;
  for(let i=0;i<320&&access.active;i++)access.tick(player,1/30);
  assert.equal(attempts,1);assert.ok(!access.active);
  assert.ok(Math.abs(player.pos.x-spot.x)<1e-6);
  access.use(key,player);
  for(let i=0;i<47;i++)access.tick(player,1/30);
  assert.ok(Math.abs(player.pos.x-pier.x)>pier.half);
  absent=true;access.tick(player,1/30);
  assert.ok(!access.active);
  assert.equal(layout.deckHeight(player.pos.x,player.pos.z),pier.top);
});
