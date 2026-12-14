import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {GalileeField} from '../src/galilee-field.ts';
import {galileeRoads} from '../src/galilee-roads.ts';
import {renderedGroundHeight} from '../src/village-house-placement.ts';
import {harborMaterials} from '../src/harbor-mesh.ts';
import {harborRide} from '../src/harbor-ride.ts';
import {GATE,BERTH} from '../src/harbor-ride-pilot.ts';
import {ROWER} from '../src/harbor-ride-buoyancy.ts';
import {lakeSampler} from '../src/lake-surface.ts';
import {mooring,pierPoint,pierBlocked} from '../src/lake-voyage-ports.ts';
import {regionalBoatId,regionalBoatPlan,regionalGate,type RegionalBoat} from '../src/regional-boat.ts';
import {boatPose} from '../src/harbor-fleet.ts';
import {FirstPierChannel} from '../src/first-pier-channel.ts';
import {ShoreAccess} from '../src/traversal-shore.ts';
import {LakeChart,type Margin} from '../src/lake-voyage-water.ts';
import {quayLayout,quaySight,intersects,pointAt,where,type Quay} from '../src/lake-quay-layout.ts';
import {quayYards,windlass} from '../src/lake-quay-yard.ts';
import {jobFor,unpackJob,architecture} from '../src/lake-quay-batches.ts';
import {PORTRAITS,Portrait,decodePortrait} from '../src/portrait-geometry.ts';
import {candidates} from '../src/interactions.ts';
import type {HouseMaps} from '../src/facade-materials.ts';
import type {Vec2} from '../src/missions.ts';

const read=(name:string)=>readFileSync(new URL('../public/'+name,import.meta.url));
const json=(name:string)=>JSON.parse(read('world/'+name+'.json').toString('utf8'));
const field=new Terrain(json('cafarnaum'),decodeHeights(json('cafarnaum-heights')));
field.extend(new GalileeField(read('world/galilee-r17.bin'),field));
const blocked=(x:number,z:number)=>field.heightAt(x,z)<-.55;
const chart=new LakeChart(field,GATE,ROWER.station*BERTH.scale,blocked);
const lanes=galileeRoads(field);
const docks=chart.ports.map(port=>quayLayout(field,port,lanes,blocked));
const close=(a:number,b:number,epsilon=1e-6)=>assert.ok(Math.abs(a-b)<epsilon,`${a} vs ${b}`);
const range=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
const pass=(q:Quay,p:Vec2)=>!intersects(q,p.x,p.z,.30)&&!pierBlocked(chart.ports,p.x,p.z);
const materials=(mobile:boolean)=>harborMaterials({} as HouseMaps,mobile);

test('each shore yard clears the whole access road, jetty, dry path to winch and shed entrances',()=>{
  assert.equal(docks.length,4);
  for(const q of docks){
    assert.equal(q.pieces[0].kind,'hoist');
    assert.equal(q.pieces.filter(a=>a.kind==='shade').length,2);
    assert.ok(q.pieces.filter(a=>a.kind==='shed').length>=3);
    assert.ok(q.pieces.some(a=>a.kind==='rack'));
    assert.equal(q.crew.length,4);
    const port=q.port;
    let legs=0;
    for(const road of lanes)for(let i=1;i<road.points.length;i++){
      const a=road.points[i-1],b=road.points[i],len=range(a,b);
      if(!len||Math.min(range(a,q),range(b,q))>44+len)continue;
      legs++;
      const n=Math.ceil(len/.3);
      for(let j=0;j<=n;j++)for(const v of [-.5,0,.5]){
        const dx=b.x-a.x,dz=b.z-a.z,u=v*road.width/len;
        const x=a.x+dx*j/n+dz*u,z=a.z+dz*j/n-dx*u;
        assert.equal(intersects(q,x,z,.30),false,road.id);
      }
    }
    assert.ok(legs>0);
    for(let i=0;i<port.length;i+=.27)assert.ok(pass(q,pierPoint(port,i)));
    for(let i=0;i<=40;i++){
      const p=pointAt(q,4.81*i/40,-1.59*i/40);
      assert.ok(pass(q,p));
      assert.ok(field.heightAt(p.x,p.z)>.12);
    }
    for(const p of q.pieces.filter(p=>p.kind==='shed')){
      for(let v=-.5;v<p.d/2+.56;v+=.09)assert.ok(pass(q,where(q,p,0,v)));
      const middle=where(q,p,0,0),rear=where(q,p,0,-p.d/2+.21);
      assert.equal(intersects(q,rear.x,rear.z,.3),true);
      const eye={...middle,y:middle.y+1.61};
      const hit=quaySight(q,eye,{...rear,y:eye.y},.16);
      assert.ok(hit>.4&&hit<1);
      assert.ok(quaySight(q,eye,{...middle,y:p.y+p.h+.75},.16)<1);
      assert.equal(intersects(q,middle.x,middle.z,.16,p.y+p.h),true);
      assert.equal(intersects(q,middle.x,middle.z,.16,eye.y),false);
    }
    for(const c of q.crew)assert.ok(pass(q,pointAt(q,c.x,c.z)));
  }
});

test('footprints are omitted on a redirected road or a new obstacle',()=>{
  const q=docks[3],p=q.pieces[0];
  const a=pointAt(q,p.x,p.z),b=pointAt(q,p.x,p.z-1);
  const lane=quayLayout(field,q.port,[{points:[a,b],width:4.8}],blocked);
  assert.equal(lane.pieces.some(p=>p.kind==='hoist'),false);
  const obstacle=quayLayout(field,q.port,lanes,(x,z)=>range({x,z},a)<1);
  assert.equal(obstacle.pieces.some(p=>p.kind==='hoist'),false);
  const yards=quayYards(new THREE.Group(),materials(false),false,lakeSampler(field,false),field,
    [q.port],blocked,{lanes:[{points:[a,b],width:4.8}]});
  assert.deepEqual(yards.targets(q.anchor),[]);
});

test('every additional mooring is afloat, reserves the entire small hull and clears the boarding approach',()=>{
  for(const q of docks){
    const port=q.port,{u,v}=mooring(port);
    for(let a=-3.31;a<3.32;a+=.2)for(let b=-1;b<1.1;b+=.25){
      const p=pierPoint(port,u+a,v+b);
      assert.ok(field.heightAt(p.x,p.z)<-.71);
      assert.ok(renderedGroundHeight(field,p.x,p.z)<-.71);
      const m=chart.margin(p.x,p.z);
      assert.ok(m.margin<0);
    }
    assert.ok(chart.margin(port.approach.x,port.approach.z).margin>0);
    // The berth capsule must register independently of the jetty. At
    // Tiberias the adjacent shoal registers a second, closer contact.
    const point=pierPoint(port,u,v-4.81),contacts:Margin[]=[];
    chart.margin(point.x,point.z,contacts);
    assert.ok(contacts.some(c=>c.traffic&&c.margin>2));
    assert.ok(contacts.some(c=>c.traffic&&c.margin<-.56));
  }
});

test('windlass accelerates, brakes and settles at matching heights across frame rates',()=>{
  for(const fps of [15,24,60,120,144]){
    const w=windlass();
    assert.ok(w.reverse());
    assert.equal(w.reverse(),false);
    let peak=0,previous=0;
    for(let i=0;i<fps*4;i++){
      w.advance(1/fps);
      assert.ok(w.lift>=previous&&w.lift<=1.51);
      assert.ok((w.lift-previous)*fps<.711);
      previous=w.lift;
      peak=Math.max(Math.abs(w.tilt),peak);
    }
    assert.ok(peak>.01&&peak<.18);
    assert.equal(w.moving(),false);close(w.lift,1.51);close(w.rotation,w.lift/.105);
    assert.ok(w.reverse());w.advance(0);w.advance(NaN);close(w.lift,1.51);
    for(let i=0;i<fps*9;i++)w.advance(1/fps);
    close(w.lift,0);assert.ok(Math.abs(w.tilt)<.002);
  }
});

test('arrival keeps boarding and cargo controls distinct and synchronises the rope, load and crank',()=>{
  const cam={yaw:0,pitch:0,idle:0};
  for(const q of docks){
    const mobile=q.index%2===0,group=new THREE.Group(),controller=new AbortController();
    const ride=harborRide(group,materials(mobile),mobile,lakeSampler(field,mobile));
    assert.ok(ride.useLake(field,blocked,{lanes,signal:controller.signal}));
    assert.ok(ride.restorePort(q.port.site.id));
    const player={pos:q.anchor,heading:-q.rot};
    const choices=()=>candidates(ride.targets(player.pos),{...player,height:field.heightAt(player.pos.x,player.pos.z)},
      {clearLine:()=>true,deepWater:()=>false});
    assert.equal(ride.targets(q.port.site)[0].id,'ride:reboard');
    const id='ride:hoist-'+q.port.site.id;
    assert.equal(choices()[0].id,id);
    assert.ok(choices()[0].label.startsWith('Içar '));
    const use=(carry=false,lead=false)=>ride.use(id,player,cam,carry,lead);
    assert.match(use(true)!,/mãos/);assert.match(use(false,true)!,/mãos/);
    const shed=q.pieces.find(a=>a.kind==='shed')!;
    const wall=where(q,shed,0,-shed.d/2+.182),centre=where(q,shed,0,0);
    const y=centre.y+1.59;
    assert.ok(ride.blocked(wall.x,wall.z));
    assert.ok(ride.quaySolid(wall.x,y,wall.z));
    assert.ok(ride.quayRay(new THREE.Vector3(centre.x,y,centre.z),new THREE.Vector3(wall.x,y,wall.z))<1);
    ride.update(1,player.pos,1);
    const cable=group.getObjectByName('Cabo do guincho')!,wheel=group.getObjectByName('Manivela com tambor')!;
    const creel=group.getObjectByName('Cesto suspenso')!;
    close(cable.scale.y,2.28);
    assert.match(use()!,/sobe/);
    const grip=ride.gesture?.oars;
    assert.ok(grip);
    close(grip.right[0],.276);close(grip.right[2],-.309);
    ride.update(1.12,player.pos,1);
    assert.ok(ride.gesture!.oars.right[1]>grip.right[1]);
    assert.deepEqual(choices(),[]);
    assert.match(use()!,/Aguarde/);
    for(let i=2;i<=36;i++)ride.update(1+i/9,player.pos,1);
    assert.equal(ride.gesture,undefined);
    close(cable.scale.y,.77);close(wheel.rotation.z,1.51/.105);
    close(creel.parent!.position.y,-.77);
    assert.ok(choices()[0].label.startsWith('Baixar '));
    assert.match(use()!,/Baixando/);
    player.pos=q.port.site;
    ride.update(5.12,player.pos,1);assert.equal(ride.gesture,undefined);
    assert.match(use()!,/Aproxime/);
    assert.equal(ride.voyage.portId,q.port.site.id);
    assert.equal(ride.active,false);
    controller.abort();
    assert.equal(ride.quaySolid(wall.x,y,wall.z),false);
  }
});

test('the transferable construction job reproduces the real terrain and finite, batched scenery',()=>{
  for(const q of docks){
    const job=structuredClone(jobFor(q,false));
    const local=unpackJob(job);
    for(let x=-27;x<=27;x+=1.6)for(let z=-27;z<=27;z+=1.6){
      const p=pointAt(q,x,z),actual=renderedGroundHeight(field,p.x,p.z);
      close(q.at(x,z),actual);
      close(local.at(x,z),actual);
    }
  }
  for(const mobile of [false,true]){
    const q=docks[3],job=jobFor(q,mobile);
    const work=architecture(unpackJob(job),{mobile,near:true});
    let next=work.next(),steps=0;
    while(!next.done){next=work.next();steps++;}
    assert.ok(steps>=q.pieces.length);
    const panels=next.value;
    assert.equal(panels.length,8);
    let triangles=0;
    for(const panel of panels){
      const n=panel.position.length/3;
      assert.ok(n>0&&panel.radius>0&&Number.isFinite(panel.radius));
      for(const buf of [panel.position,panel.uv,panel.normal,panel.color,...panel.sway??[]])
        assert.ok(buf.every(Number.isFinite));
      assert.ok(panel.index.every(i=>i<n));
      triangles+=panel.index.length/3;
    }
    assert.equal(panels.find(p=>p.key==='leaves')!.sway?.length??0,mobile?0:2);
    assert.ok(triangles<(mobile?89000:110000));
  }
});

test('LOD handover, portrait lifetimes and moving mooring lines respect the shared mesh owners',()=>{
  const q=docks[3],group=new THREE.Group(),models=new Map<string,Portrait>();
  let originalsDisposed=0,localDisposed=0;
  for(const k of q.crew){
    const spec=PORTRAITS.find(s=>s.id===k.role)!;
    const [street,medium,low]=decodePortrait(read(spec.street.url),spec,spec.street);
    const model=new Portrait(spec,[street,street,medium,low],new THREE.Texture(),new THREE.Texture());
    for(const m of model.surfaces)m.addEventListener('dispose',()=>originalsDisposed++);
    for(const l of model.levels)for(const g of l)g.addEventListener('dispose',()=>originalsDisposed++);
    models.set(k.role,model);
  }
  const mats=materials(false),abort=new AbortController();
  for(const m of Object.values(mats))m.addEventListener('dispose',()=>originalsDisposed++);
  const residents={portraits:{models}};
  const yards=quayYards(group,mats,false,lakeSampler(field,false),field,chart.ports,blocked,
    {lanes,residents,signal:abort.signal});
  const status=()=>yards.snapshot()[q.index];
  assert.equal(group.children.length,0);assert.equal(status().lod,0);
  let time=0;
  const place=(d:number,n=1)=>{
    const p=pierPoint(q.port,d);
    for(let i=0;i<n;i++)yards.update(time+=.09,p);
    group.updateMatrixWorld(true);
  };
  place(560,40);assert.equal(status().lod,0);
  place(223,38);assert.equal(status().lod,1);assert.equal(status().crew,0);
  place(28,12);assert.equal(status().lod,2);assert.equal(status().crew,4);
  const lines=group.getObjectByName('Amarras da barca auxiliar') as THREE.Mesh;
  const rest=Array.from(lines.geometry.attributes.position.array);
  place(28,5);
  assert.notDeepEqual(Array.from(lines.geometry.attributes.position.array),rest);
  for(const k of q.crew){
    const expected=pointAt(q,k.x,k.z);
    const actor=group.getObjectByName(k.role)!;
    const actual=actor.getWorldPosition(new THREE.Vector3());
    close(actual.x,expected.x);close(actual.y,k.y);close(actual.z,expected.z);
    assert.ok(yards.blocked(actual.x,actual.z));
    const mesh=actor.children.find(o=>o instanceof THREE.SkinnedMesh) as THREE.SkinnedMesh;
    assert.ok(mesh.skeleton&&mesh.geometry.getAttribute('skinWeight'));
    assert.equal(mesh.material,models.get(k.role)!.surfaces[0]);
    mesh.geometry.addEventListener('dispose',()=>originalsDisposed++);
  }
  const panels=group.getObjectByName('Oficinas da margem')!;
  for(const mesh of panels.children as THREE.Mesh[])mesh.geometry.addEventListener('dispose',()=>localDisposed++);
  assert.equal(panels.children.length,8);
  place(234);assert.equal(status().lod,1);assert.equal(status().crew,0);
  place(728);assert.equal(status().lod,0);assert.equal(group.children.length,0);
  assert.equal(originalsDisposed,0);assert.equal(localDisposed,8);
  place(42,15);assert.equal(status().crew,4);
  abort.abort();
  assert.equal(group.children.length,0);assert.equal(originalsDisposed,0);
  assert.deepEqual(yards.snapshot(),[]);
  for(const m of models.values())m.dispose();
  assert.ok(originalsDisposed>0);
});

test('a regional hull, both lines, the boarding edge and avatar camera share a single live transform after leaving its port',()=>{
  for(const mobile of [true,false])for(const port of chart.ports){
    const id=regionalBoatId(port),home=regionalBoatPlan(port),group=new THREE.Group();
    const sample=lakeSampler(field,mobile),abort=new AbortController();
    // Use just this port. A filtered chart must leave vessel IDs unchanged.
    const yards=quayYards(group,materials(mobile),mobile,sample,field,[port],blocked,{signal:abort.signal});
    let pos=boatPose(home,0,id,sample),phase='tied',time=0;
    const live={channel:FirstPierChannel.launch(port,0) as FirstPierChannel|null,
      state:()=>phase,pose:(which:RegionalBoat)=>{assert.equal(which,id);return pos;}};
    const eye=new ShoreAccess([port],{
      moved:i=>i===id&&phase!=='tied'?pos:undefined,mooring:{swimmable:i=>i===id&&phase==='anchored'},
      berth:i=>i===id?{x:pos.x,y:pos.y+.2,z:pos.z}:null,seat:{x:0,y:0,z:0},anchored:false,
    },()=>null,()=>false);
    function update(p:Vec2,expected:boolean,lines:boolean){
      time+=.1;yards.update(time,p,live);eye.update(p,time);
      const status=yards.snapshot()[0];
      assert.equal(status.vessel,id);assert.equal(status.boatVisible,expected);
      const hulls=group.getObjectsByProperty('name','Barca de carga · '+port.site.label);
      assert.equal(hulls.length,expected?1:0);
      if(!expected)return;
      const hull=hulls[0].children[0];
      close(hull.position.x,pos.x);close(hull.position.z,pos.z);close(hull.rotation.y,pos.yaw);
      assert.equal(hulls[0].getObjectByName('Amarras da barca auxiliar')?.visible,lines);
      assert.equal(eye.closest(pos,true)?.id,id);
      assert.equal(eye.canFloat(pos.x,pos.z),false);
    }
    update(home,true,true);
    const at=regionalGate(port);
    pos={...pos,x:at.x,z:at.z,yaw:Math.PI/2-at.heading};
    phase='free';live.channel=null;
    update(pos,true,false);
    assert.equal(eye.canFloat(home.x,home.z),true);
    pos.x+=940;pos.z+=850;
    update(pos,true,false);assert.equal(yards.snapshot()[0].lod,0);
    phase='anchored';update(home,false,false);
    assert.equal(eye.closest(home,true),null);
    assert.equal(eye.canFloat(home.x,home.z),true);
    update(pos,true,false);
    const s=Math.sin(pos.yaw),c=Math.cos(pos.yaw);
    const side={x:pos.x+s*1.59,z:pos.z+c*1.59};
    assert.equal(eye.ledge(side,0,Math.atan2(-s,c))?.vessel,id);
    const from={...side,y:.28},to={x:pos.x-s*2,z:pos.z-c*2,y:.28};
    assert.ok(eye.ray(from,to)<1);assert.equal(eye.ray(from,to,id),1);
    phase='landing';pos=boatPose(home,time,id,sample);
    update(home,true,true);
    phase='tied';update(home,true,true);
    abort.abort();assert.equal(group.children.length,0);
  }
});
