import {test} from 'node:test';
import assert from 'node:assert/strict';
import {Group,Mesh,Vector3} from 'three/webgpu';
import {world} from '../tools/region-fixture.ts';
import {candidates} from '../src/interactions.ts';
import {exploration} from '../src/traversal-scene.ts';
import {lakeSampler} from '../src/lake-surface.ts';
import {pierCoords,pierPoint} from '../src/lake-voyage-ports.ts';
import {regionalBoatId,regionalBoatPlan} from '../src/regional-boat.ts';
import {regionalPierOpening,regionalPierSpot,regionalPierSteps,regionalGap} from '../src/regional-pier-access.ts';
import {harborMaterials} from '../src/harbor-mesh.ts';
import {firstPierBridges} from '../src/first-pier-bridges.ts';
import type {Vec2} from '../src/missions.ts';
import type {HouseMaps} from '../src/facade-materials.ts';

const {city,terrain,physics,bodyBlocked}=world();
const {harbor}=city,{ride}=harbor,m=ride.mooring!,access=ride.access!;
const wave=lakeSampler(terrain,false);
const root=new Group(),render=firstPierBridges(root,harborMaterials({} as HouseMaps,false),access,[]);
const cable=(root.children[0] as Mesh).geometry.getAttribute('position');
const height=(i:number)=>cable.getY(i);
const floor=(x:number,z:number)=>ride.deckHeight(x,z)??harbor.deckHeight(x,z);
const path=exploration({physics,harbor,deck:floor,wave,crowd:()=>null,other:bodyBlocked,boat:()=>undefined,say:()=>{}});
const gap=(p:Vec2,q:Vec2)=>Math.hypot(q.x-p.x,q.z-p.z);
let time=0;

test('all four gates have one full interval to port, with the fishing boat kept to starboard',()=>{
  assert.equal(ride.piers.length,4);
  assert.deepEqual(ride.pierTasks().map(p=>p.id),[0,1,2,41,42,43,44]);
  for(const port of ride.piers){
    const id=regionalBoatId(port),at=regionalPierSpot(port),{a,b}=regionalPierOpening(port);
    const {u,v}=pierCoords(port,at.x,at.z),lo=pierCoords(port,a[0],a[2]),hi=pierCoords(port,b[0],b[2]);
    assert.ok(Math.abs(lo.v+.96)<1e-6&&Math.abs(hi.v+.96)<1e-6);
    assert.ok(hi.u-lo.u>3.2&&hi.u-lo.u<3.5&&u-lo.u>1.2&&hi.u-u>1.2);
    assert.ok(regionalGap(port,-1,lo.u,hi.u)&&!regionalGap(port,1,lo.u,hi.u));
    assert.ok(v<0&&port.length-u>10&&gap(at,port.gate)>10);
    assert.equal(ride.blocked(at.x,at.z),false);
    assert.equal(ride.deckHeight(at.x,at.z),at.y);
    const pin=ride.pierTasks().find(p=>p.id===id)!;
    assert.ok(gap(pin,at)<1e-6);
    assert.equal(pin.port,port.site.label.slice('Porto de '.length));
    assert.equal(pin.label,'Embarque · '+pin.port);
    assert.equal(pin.vessel,'Barca de carga');
    assert.ok(gap(regionalBoatPlan(port),m.pose(id))<.05);
  }
});

for(const hz of [14,30,60])test('walk the four regional piers, use both crossings, then take boat 4 at '+hz+' Hz',()=>{
  const dt=1/hz,cam={yaw:0,pitch:.15,idle:0};
  for(const port of ride.piers){
    ride.secure(port.site.id);
    const id=regionalBoatId(port),spot=regionalPierSpot(port);
    const actor={pos:pierPoint(port,-4),heading:port.heading},p=actor.pos;
    path.carry(p,physics.heightAt(p.x,p.z));
    const action=(key:string)=>ride.use('ride:'+key,actor,cam,false,false);
    const choices=()=>candidates(ride.targets(p),{...actor,height:path.motion.y},{
      clearLine:(a,b)=>physics.clearLine(a,b),deepWater:q=>(floor(q.x,q.z)??terrain.heightAt(q.x,q.z))<-.52,
    }).map(q=>q.id);
    function step(x=0,z=0){
      time+=dt;path.prepare(actor,time,actor.heading,dt,true);
      if(ride.active){
        ride.tick(actor,cam,{move:{x:0,y:0},run:false},false,dt,time);
        const y=ride.floor(p.x,p.z);
        assert.ok(y!==null&&Number.isFinite(y));
        path.carry(p,y);
      }else path.manual(actor,dt,{x,z,jump:false,run:false});
      render(p);
    }
    function walk(target:Vec2){
      const end=time+gap(p,target)/2.4+3;
      while(time<end&&gap(p,target)>.14){
        const d=gap(p,target);step((target.x-p.x)/d,(target.z-p.z)/d);
        assert.equal(path.motion.mode,'ground');
      }
      for(let i=0;i<.35*hz;i++)step();
      assert.ok(gap(p,target)<.31,JSON.stringify({port:id,p,target}));
    }
    function cross(back:boolean){
      let prev=new Vector3(p.x,path.motion.y,p.z),frames=0;
      const end=time+6;
      do{
        step();
        const current=new Vector3(p.x,path.motion.y,p.z);
        assert.ok(prev.distanceTo(current)*hz<2.16);
        prev=current;
        if(access.active){
          assert.equal(m.state(id),back?'landing':'tied');
          const bridge=access.bridge()!;
          assert.equal(bridge.id,id);
          if(bridge.extended>0)assert.equal(bridge.open,1);
          if(bridge.extended===1){
            assert.ok(root.children[1].visible&&height(8*6)<.61);
            frames++;
          }
          const seat=m.seat(id);
          assert.ok(regionalPierSteps(port,m.pose(id)).at(-1)!.distanceTo(seat)<.001);
        }
      }while(access.active&&time<end);
      assert.ok(!access.active&&frames>hz*1.2);
      assert.equal(m.state(id),back?'tied':'channel');
      assert.ok(!root.children[1].visible&&height(8*6)>1);
      if(back)assert.ok(gap(p,spot)<1e-5);
      else assert.ok(gap(p,m.seat(id))<.001);
    }
    function assist(){
      action('assist');
      const end=time+22;
      while(m.channel&&!access.active&&time<end)step();
      assert.ok(time<end,JSON.stringify(ride.snapshot().fleet));
    }
    walk(spot);
    assert.equal(choices()[0],'ride:pier-'+id);
    const skiff={...ride.pose!};
    ride.setPierOccupancy((x,z)=>Math.hypot(x-spot.x,z-spot.z)<.25);
    action('pier-'+id);assert.ok(!ride.active);
    ride.setPierOccupancy(()=>false);
    action('pier-'+id);
    cross(false);assist();
    assert.equal(m.state(id),'free');
    assert.equal(access.targets(spot).length,0);
    assert.equal(ride.pierTasks()[0]?.id,id);
    assert.ok(m.capture()?.ready);
    action('moor');assist();cross(true);
    assert.equal(ride.voyage.portId,port.site.id);
    assert.ok(!ride.active&&ride.voyage.ashore&&gap(skiff,ride.pose!)<.01);
    walk(port.gate);assert.equal(choices()[0],'ride:reboard');
    action('reboard');assert.ok(ride.crossing);
    for(let i=0;i<hz*5&&ride.crossing;i++)step();
    assert.equal(ride.snapshot().phase,'depart');
  }
});
