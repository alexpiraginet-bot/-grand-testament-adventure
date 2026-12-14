import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {GalileeField} from '../src/galilee-field.ts';
import {BOATS,boatPose,SKIFF} from '../src/harbor-fleet.ts';
import {SkiffPilot,BERTH,GATE} from '../src/harbor-ride-pilot.ts';
import {LakeChart} from '../src/lake-voyage-water.ts';
import {WATCH} from '../src/harbor-ride-crew.ts';
import {PIER_SITES,harborLayout} from '../src/harbor-pier.ts';
import {pierPlans,pierPoint} from '../src/lake-voyage-ports.ts';
import {lakeElevation} from '../src/lake-surface.ts';
import {renderedGroundHeight} from '../src/village-house-placement.ts';
import {Traversal} from '../src/traversal.ts';
import {FreeBoatWater,FREE_BOATS,isFreeBoat,type FreeBoat} from '../src/free-boat-water.ts';
import {FreeBoatPilot} from '../src/free-boat-pilot.ts';

const read=(file:string)=>readFileSync(new URL('../public/world/'+file,import.meta.url));
const json=(name:string)=>JSON.parse(read(name+'.json').toString());
const core=()=>new Terrain(json('cafarnaum'),decodeHeights(json('cafarnaum-heights')));
const small=core(),world=core();
world.extend(new GalileeField(read('galilee-r17.bin'),world));
const ports=pierPlans(world,(x,z)=>world.heightAt(x,z)<-.55,.475*.93);
const make=(field=world)=>new FreeBoatWater(field,harborLayout(field).solids,field.region?ports:[],
  {x:-386.5,z:551.8,yaw:-.787693});
const drive=(x=0,y=1,run=true)=>({move:{x,y},run});
const idle=drive(0,0);
const point=(x:number,z:number,heading=0)=>({x,z,heading});
const relaunch=(id:FreeBoat,water:FreeBoatWater,t=0)=>new FreeBoatPilot(id,water,boatPose(BOATS[id],t,id),t);

test('only the eight untied boats without crew can be borrowed, on both maps',()=>{
  const before=JSON.stringify(BOATS);
  assert.deepEqual(BOATS.map((_,i)=>i).filter(isFreeBoat),[3,6,10,12,13,16,17,18]);
  for(const id of [0,1,2,SKIFF,...WATCH.map(w=>w[0]),-1,41,99])assert.ok(!isFreeBoat(id));
  for(const field of [small,world]){
    const water=make(field);
    for(const id of FREE_BOATS){
      water.beginFrame(0);
      const p=relaunch(id,water);
      assert.equal(water.inspect(id,p),null);
      assert.ok(p.landing());
      for(let i=0;i<40;i++){
        water.beginFrame(p.time+.1);p.tick(drive(),.1);
        assert.equal(p.hit,null);assert.equal(water.inspect(id,p),null);
      }
      assert.ok(p.distance>10);
      for(let i=0;i<30;i++)p.tick(drive(0,-1),.1);
      assert.ok(p.speed<-.8);
      for(let i=0;i<30;i++)p.tick(idle,.1);
      assert.ok(Math.abs(p.speed)<.14&&p.landing());
    }
  }
  assert.equal(JSON.stringify(BOATS),before);
});

test('a rotating tapered hull can enter a vacant slip, never a piled jetty, market berth or story hull',()=>{
  const water=make();
  for(const p of PIER_SITES){
    const z=p.z+p.length;
    const stop=water.sweep(3,point(p.x,z+14),point(p.x,z-8));
    assert.equal(stop.hit?.kind,'pier');assert.ok(stop.z>z+4.15);
    assert.equal(water.inspect(3,stop),null);
  }
  const voyage=(x:number,z:number)=>water.sweep(3,point(x,z+22),point(x,z-6)).hit?.id;
  assert.equal(voyage(-386.5,551.8),-1);
  assert.equal(voyage(21.4,355.7),SKIFF);
  const anchored={x:200,z:620,yaw:0};
  water.beginFrame(20,id=>id===SKIFF?anchored:null);
  assert.equal(voyage(21.4,355.7),undefined);
  assert.equal(voyage(200,620),SKIFF);
  // Facing parallel to the pier fits, but swinging the bow into it does not.
  const a=point(21.4,355.7);
  assert.equal(water.inspect(3,a),null);
  const turn=water.sweep(3,a,{...a,heading:Math.PI});
  assert.equal(turn.hit?.kind,'pier');
  assert.ok(turn.heading>.05&&turn.heading<Math.PI/2);
  assert.equal(water.inspect(3,turn),null);
  assert.equal(water.release(3,a,a,1),null);
  assert.equal(water.release(3,a,a,-1)?.side,-1);
  assert.equal(ports.length,4);
  for(const [i,p] of ports.entries()){
    const sail=(v:number)=>{
      const here=(u:number)=>({...pierPoint(p,u,v),heading:p.heading});
      return water.sweep(3,here(p.length+22),here(p.length-15));
    };
    assert.equal(sail(0).hit?.kind,'pier');
    assert.equal(sail(-2.58).hit?.id,41+i);
  }
});

test('the dry bank stops the moving keel, leaves room to wade, and permits backing out',()=>{
  const water=make(),p=new FreeBoatPilot(3,water,{x:13,z:376,yaw:Math.PI/2});
  for(let i=0;i<16;i++)p.tick(drive(),.5);
  assert.equal(p.hit?.kind,'bed');assert.equal(water.inspect(3,p),null);
  assert.ok(p.z>346&&p.z<349);
  const landing=p.landing();
  assert.equal(landing?.mode,'wade');
  assert.ok(landing.depth>.2&&landing.depth<.87);
  const before=p.z;
  for(let i=0;i<7;i++)p.tick(drive(0,-1),.5);
  assert.ok(p.z>before+3&&p.speed<-1.1);
  // The local extent is distinct from the optional regional world.
  const local=make(small),a=point(0,1452,Math.PI),b=point(0,1495,Math.PI);
  assert.equal(local.sweep(3,a,b).hit?.kind,'edge');
  assert.equal(water.sweep(3,a,b).hit,null);
});

test('the rig, wind direction and mass change speed without making the boat FPS-dependent',()=>{
  const water=make();
  const cruise=(id:FreeBoat,yaw:number,fps:number)=>{
    water.beginFrame(0);
    const p=new FreeBoatPilot(id,water,{x:350,z:970,yaw});
    for(let i=0;i<10*fps;i++)p.tick(drive(),1/fps);
    const before=p.distance;
    for(const dt of [NaN,0,-1,Infinity])p.tick(drive(),dt);
    assert.equal(p.distance,before);
    return p;
  };
  const full=cruise(3,0,15),upwind=cruise(3,Math.PI,15),high=cruise(3,0,120);
  const bare=cruise(12,0,15),astern=cruise(12,Math.PI,15),reefed=cruise(10,0,15);
  assert.ok(full.distance>upwind.distance+10&&full.distance>reefed.distance+14);
  assert.equal(bare.distance,astern.distance);
  assert.ok(reefed.distance>bare.distance+1);
  assert.ok(Math.abs(full.distance-high.distance)<1e-6);
  for(const p of [full,upwind,bare,reefed]){
    water.beginFrame(p.time);
    const pose=p.pose(p.time,lakeElevation);
    assert.ok(Object.values(pose).every(Number.isFinite));
    assert.ok(Math.abs(pose.y)<.06&&Math.abs(pose.roll)<.125);
    for(let j=0;j<24;j++)p.tick(drive(1,1),.08);
    assert.ok(p.turn>.25&&p.turn<1.2);
  }
});

test('acceleration trims the bow and changing rudder reverses heel gradually on flat water',()=>{
  const p=new FreeBoatPilot(12,make(),{x:300,z:890,yaw:0});
  const pose=()=>p.pose(p.time,()=>0);
  p.tick(drive(),.2);
  assert.ok(pose().pitch>.002);
  for(let j=0;j<9;j++)p.tick(drive(),.2);
  for(let j=0;j<10;j++)p.tick(drive(1,1),.2);
  assert.ok(pose().roll<-.015);
  p.tick(drive(-1,1),.2);
  assert.ok(pose().roll<0);
  for(let j=0;j<9;j++)p.tick(drive(-1,1),.2);
  assert.ok(pose().roll>.015);
  p.tick(idle,.2);
  assert.ok(pose().pitch<-.002);
});

test('leaping from a moving boat retains velocity and its dropped anchor brakes before reboarding',()=>{
  const water=make();
  for(const id of FREE_BOATS)for(const side of [-1,1]){
    water.beginFrame(0);
    const p=new FreeBoatPilot(id,water,{x:270,z:740,yaw:0});
    for(let i=0;i<12;i++)p.tick(drive(),.4);
    const motion=new Traversal(),seat={x:p.x-.4*p.plan.scale,z:p.z,y:.176*p.plan.scale};
    const actor={pos:{x:seat.x,z:seat.z},heading:p.heading};
    const velocity=p.velocity,from=p.x;
    assert.equal(p.dropAnchor(0,seat),false);
    assert.equal(p.dropAnchor(side,seat),true);
    assert.equal(p.dropAnchor(side,seat),false);
    motion.jumpOverboard(actor,seat.y,p.heading+Math.PI/2*side,velocity);
    const path={
      support:(x:number,z:number)=>renderedGroundHeight(world,x,z),
      ceiling:()=>Infinity,
      move:(v:{x:number;z:number},x:number,z:number)=>({x:v.x+x,z:v.z+z}),
    };
    for(let i=0;i<120;i++){
      motion.update(1/30,actor,{x:0,z:0,jump:false,run:false},path);
      p.drift(1/30);
    }
    assert.ok(p.anchored&&p.speed===0&&motion.swimming);
    assert.ok(p.x>from+.7&&p.x<from+2.56);
    assert.ok(actor.pos.x>p.x&&side*(actor.pos.z-p.z)>2.9);
    assert.ok(p.takeHelm(11));assert.equal(p.takeHelm(),false);
    p.tick(drive(),.35);assert.ok(p.speed>0);
  }
});

test('an unattended hull yields to an actual drifting vessel without reserving its entire path',()=>{
  const water=make(),b=BOATS[7];
  const t0=(Math.PI*3.5-7)/.047;
  const p=new FreeBoatPilot(3,water,{x:b.x,z:b.z,yaw:b.rot});
  water.beginFrame(t0);
  assert.equal(water.inspect(3,p),null);
  assert.ok(p.dropAnchor());
  let nudged=0;
  for(let i=0;i<1200;i++){
    water.beginFrame(t0+i/15);
    if(water.inspect(3,p))nudged++;
    p.drift(1/15);
    assert.equal(water.inspect(3,p),null);
  }
  assert.ok(nudged>20&&p.distance>.34);
});

function traffic(){
  const water=make(),p=new SkiffPilot(),boats=new Map<number,FreeBoatPilot>();
  p.chart=new LakeChart(world,GATE,BERTH.scale*.475,(x,z)=>world.heightAt(x,z)<-.55);
  p.bindFleet(water,boats);
  const update=()=>water.beginFrame(p.time,id=>id===SKIFF?{x:p.x,z:p.z,yaw:Math.PI/2-p.heading}:boats.get(id));
  const park=(id:FreeBoat,x:number,z:number,yaw:number)=>{
    const boat=new FreeBoatPilot(id,water,{x,z,yaw});
    boat.anchored=true;boats.set(id,boat);update();
    assert.equal(water.inspect(id,boat),null);
    return boat;
  };
  const tick=(dt=.25,input=idle)=>{
    update();
    for(const b of boats.values())b.drift(dt);
    p.tick(input,dt);update();
    for(const b of boats.values())assert.equal(water.inspect(b.id,b),null);
  };
  return {p,park,tick};
}

test('a swim from the home berth skips only the gangway, then a parked broadside clears the working channel',()=>{
  const {p,park,tick}=traffic(),initial=JSON.stringify(BOATS);
  const b=park(3,GATE.x,365,0);
  assert.ok(p.climbAboard());assert.equal(p.climbAboard(),false);
  assert.equal(p.phase,'launch');assert.equal(p.distance,0);
  for(let i=0;i<80&&p.phase==='launch';i++)tick();
  assert.equal(p.phase,'free');assert.equal(p.z,GATE.z);
  assert.ok(Math.abs(b.x-GATE.x)>5.2);
  assert.ok(p.dropAnchor());assert.ok(p.climbAboard());assert.equal(p.phase,'free');
  assert.ok(p.returnNow());
  for(let i=0;i<120&&String(p.phase)!=='moored';i++)tick();
  assert.equal(p.phase,'moored');assert.equal(p.z,BERTH.z);
  assert.equal(JSON.stringify(BOATS),initial);
});

test('manual skiff glides along a relocated boat, preserves its anchor and can back away',()=>{
  const {p,park,tick}=traffic();
  p.phase='free';p.x=GATE.x;p.z=GATE.z;p.heading=Math.PI;
  const b=park(6,p.x,395,-.69);
  let brushes=0;
  for(let i=0;i<60;i++){
    tick(.25,drive());
    if(p.alert==='fleet')brushes++;
  }
  assert.ok(brushes>0&&Math.abs(p.x-GATE.x)>.3);
  assert.equal(b.x,GATE.x);assert.equal(b.z,395);
  const z=p.z;
  for(let i=0;i<24;i++)tick(.25,drive(0,-1));
  assert.ok(p.z<z-4);
});

test('an occupied regional slip is cleared before arrival and side reboarding retains the port departure',()=>{
  for(const port of ports){
    const {p,park,tick}=traffic();
    p.phase='free';p.x=port.approach.x+port.forward.x*46;p.z=port.approach.z+port.forward.z*46;
    p.heading=port.heading+Math.PI;
    const b=park(12,port.berth.x,port.berth.z,Math.PI/2-port.heading);
    assert.ok(p.headTo(p.chart!.ports.find(q=>q.site.id===port.site.id)!));
    for(let i=0;i<190&&String(p.phase)!=='ashore';i++)tick(.5);
    assert.equal(p.phase,'ashore');assert.ok(b.distance>2);
    assert.ok(p.climbAboard());assert.equal(p.climbAboard(),false);
    assert.equal(String(p.phase),'depart');
    for(let i=0;i<60&&String(p.phase)!=='free';i++)tick();
    assert.equal(String(p.phase),'free');assert.equal(p.port,null);
    assert.ok(Math.hypot(p.x-port.approach.x,p.z-port.approach.z)<1e-5);
  }
});

test('pause recovery clears a borrowed hull before restoring the visitor skiff at every berth',()=>{
  for(const port of [null,...ports]){
    const {p,park,tick}=traffic();
    p.phase='floating';p.x=150;p.z=860;
    const berth=port?.berth??BERTH,yaw=port?Math.PI/2-port.heading:BERTH.rot;
    const b=park(13,berth.x,berth.z,yaw);
    p.secure(port?.site.id);
    assert.equal(p.phase,port?'ashore':'tied');
    assert.ok(b.anchored&&b.distance>2&&b.distance<3);
    assert.equal(b.water.inspect(b.id,b),null);
    assert.ok(p.climbAboard());
    for(let i=0;i<80&&String(p.phase)!=='free';i++)tick();
    assert.equal(String(p.phase),'free');
  }
});

test('releasing a berth invalidates its old traffic rule even inside the same cached tile',()=>{
  const water=make(),pilot=new SkiffPilot(),loans=new Map<number,FreeBoatPilot>();
  const chart=pilot.chart=new LakeChart(world,GATE,BERTH.scale*.475,(x,z)=>world.heightAt(x,z)<-.55);
  pilot.bindFleet(water,loans);
  for(const id of FREE_BOATS){
    const plan=BOATS[id];
    const a={x:plan.x,z:plan.z+2},b={x:plan.x,z:plan.z-2};
    assert.ok(chart.margin(plan.x,plan.z).margin<0);
    assert.equal(chart.clear(a,b),false);
    const boat=new FreeBoatPilot(id,water,{x:400+id*12,z:910,yaw:0});
    boat.anchored=true;loans.set(id,boat);
    assert.ok(chart.margin(plan.x,plan.z).margin>0,'old berth '+id);
    assert.ok(chart.clear(a,b));
  }
  for(const id of [0,1,2,...WATCH.map(w=>w[0])]){
    const p=BOATS[id];
    assert.ok(chart.margin(p.x,p.z).margin<0,'protected traffic '+id);
  }
  assert.ok(chart.margin(-386.5,551.8).margin<0);
  for(const p of PIER_SITES)assert.ok(chart.margin(p.x,p.z+p.length).margin<0);
});

test('the local map rows to the actual DEM edge, then returns through a newly occupied route',()=>{
  const p=new SkiffPilot(),water=make(small),boats=new Map<number,FreeBoatPilot>();
  p.bindFleet(water,boats);
  assert.ok(p.climbAboard());
  for(let i=0;i<750;i++)p.tick(drive(),.5);
  assert.equal(p.phase,'free');assert.ok(p.z>1468&&p.z<small.size*.5-65);
  assert.equal(p.alert,'edge');assert.equal(p.shallow,false);
  assert.ok(!p.chart&&!p.canHoist&&p.canSwim);
  assert.ok(p.waypoints.length<6);
  const b=new FreeBoatPilot(3,water,{x:GATE.x,z:660,yaw:0});
  b.anchored=true;boats.set(b.id,b);
  assert.ok(p.returnNow());
  for(let i=0;i<800&&String(p.phase)!=='moored';i++){
    const z=p.z;
    p.tick(idle,.5);
    assert.ok(Math.abs(p.z-z)<1.98);
    assert.equal(water.inspect(b.id,b),null);
  }
  assert.ok(b.distance>5);
  assert.equal(p.phase,'moored');
  assert.ok(Math.abs(p.x-BERTH.x)+Math.abs(p.z-BERTH.z)<1e-5);
});

test('an automatic turn at Magdala transfers pressure through a raft of empty hulls',()=>{
  const {p,park,tick}=traffic();
  const port=p.chart!.ports.find(q=>q.site.id==='port-magdala')!;
  p.phase='free';p.x=port.approach.x+46;p.z=port.approach.z;p.heading=-Math.PI/2;
  // One side-by-side pair and two further hulls straddle the turn.
  const a=park(3,-5209.90,5959.13,0);
  const b=park(6,-5202.60,5956.51,0);
  park(10,-5192.69,5953.63,0);park(12,-5183.86,5957.10,0);
  assert.ok(p.headTo(port));
  for(let i=0;i<360&&String(p.phase)!=='ashore';i++)tick(.25);
  assert.equal(p.phase,'ashore');assert.ok(a.distance>0&&b.distance>0);
});
