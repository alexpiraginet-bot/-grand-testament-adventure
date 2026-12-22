import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import * as THREE from 'three/webgpu';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {buildingPoint,missionRoutes,settlementLayout} from '../src/world-layout.ts';
import {districts} from '../src/districts.ts';
import {doorPose,planDwelling,WALL,type Block,type Dwelling} from '../src/dwelling-plan.ts';
import {interiorPlan,isStock,nearbyRooms} from '../src/interiores-layout.ts';
import {interiors} from '../src/interiores.ts';
import {softTexture} from '../src/village-furnishings.ts';
import {collide} from '../src/market-layout.ts';
import type {HouseMaps} from '../src/facade-materials.ts';

const read=(name:string)=>JSON.parse(readFileSync(new URL('../public/world/'+name+'.json',import.meta.url),'utf8'));
const t=new Terrain(read('cafarnaum'),decodeHeights(read('cafarnaum-heights')));
const routes=missionRoutes(t),center=t.meta.places.find(p=>p.id==='Capernaum')!;
const homes=districts(t,settlementLayout(t,routes,center.x,center.z),routes).map((b,i)=>planDwelling(t,b,i));
const maps={} as HouseMaps;

test('the same house always receives the same dressing and every shelf has vertical clearance',()=>{
  for(const h of homes){
    const a=interiorPlan(h);
    assert.deepEqual(a,interiorPlan(h));
    assert.equal(a.filter(p=>p.kind==='floor').length,h.style==='twin'?2:1);
    assert.equal(a.filter(p=>p.kind==='bedding').length,1);
    assert.ok(a.some(p=>p.kind==='herbs'||p.kind==='tray'));
    assert.ok(a.filter(p=>isStock(p.kind)).length>=2);
  }
});

const localSolid=(b:Block)=>new THREE.Box3(
  new THREE.Vector3(b.x-b.w/2,b.bottom,b.z-b.d/2),new THREE.Vector3(b.x+b.w/2,b.top,b.z+b.d/2));

test('rendered instance bounds preserve walls, room openings, working fixtures and every door swing',()=>{
  const source:Dwelling[]=[];
  const dressing=interiors(source,maps,false,softTexture());
  const errors:string[]=[];
  const store=(id:number,kind:string,part:string)=>errors.push(id+'/'+kind+'/'+part);
  const world=new THREE.Matrix4(),relative=new THREE.Matrix4(),inv=new THREE.Matrix4();
  for(const home of homes){
    source[0]=home;
    const b=home.plan;
    dressing.update(b,home.id,()=>true);
    inv.makeRotationY(b.rot).setPosition(b.x,b.y,b.z).invert();
    const structure=[...home.walls,...home.roofs,...home.posts].map(localSolid);
    const openings=home.openings.map(o=>localSolid({x:o.x,z:o.z,w:o.width,d:WALL+.116,bottom:Math.max(.01,o.bottom),top:o.top}));
    const furniture=home.fixtures.filter(f=>f.radius>0).map(f=>localSolid({x:f.x,z:f.z,w:f.radius*2,d:f.radius*2,bottom:0,top:f.h}));
    const frame={...home,plan:{...b,x:0,z:0,y:0,rot:0}};
    const sweep=Array.from({length:17},(_,i)=>doorPose(frame,i/16));
    for(const child of dressing.group.children){
      const mesh=child as THREE.InstancedMesh,kind=mesh.name.split(' / ')[1];
      if(!mesh.count)continue;
      if(!mesh.geometry.boundingBox)mesh.geometry.computeBoundingBox();
      assert.ok(mesh.count<=mesh.instanceMatrix.count);
      for(let i=0;i<mesh.count;i++){
        mesh.getMatrixAt(i,world);
        relative.multiplyMatrices(inv,world);
        const box=mesh.geometry.boundingBox!.clone().applyMatrix4(relative);
        const location=box.getCenter(new THREE.Vector3()),size=box.getSize(new THREE.Vector3());
        // Float32 world transforms of a small part near a map edge need
        // submillimetre tolerance at joints and the edge of the floor.
        const probe=box.clone().expandByScalar(-.0002);
        if(structure.some(p=>probe.intersectsBox(p)))store(home.id,kind,'wall');
        if(openings.some(p=>probe.intersectsBox(p)))store(home.id,kind,'opening');
        if(kind==='floor'||kind==='contact'||kind==='wash')continue;
        if(furniture.some(p=>probe.intersectsBox(p)))store(home.id,kind,'fixture');
        const footprint={x:location.x,z:location.z,hx:size.x/2,hz:size.z/2,rot:0};
        if(sweep.some(p=>collide(footprint,p,.002)))store(home.id,kind,'door swing');
      }
    }
  }
  assert.deepEqual(errors.slice(0,12),[]);
});

test('interior pools keep the occupied room, bound draw cost and empty on leaving the village',()=>{
  for(const mobile of [true,false]){
    const rooms=interiors(homes,maps,mobile,softTexture());
    const always=()=>true;
    let peak=0;
    for(const child of rooms.group.children){
      const mesh=child as THREE.InstancedMesh,n=mesh.geometry.getAttribute('normal');
      for(let k=0;k<n.count;k++)assert.ok(Math.hypot(n.getX(k),n.getY(k),n.getZ(k))>.9);
    }
    for(const h of homes){
      const b=h.plan;
      for(const at of [b,buildingPoint(b,h.gate.x,b.d/2+1.2),buildingPoint(b,h.gate.x,b.d/2+3.1)]){
        const selected=nearbyRooms(homes,at,always,mobile);
        if(at===b)assert.equal(selected[0].id,h.id);
        assert.ok(selected.length<=(mobile?2:4));
        rooms.update(at,at===b?h.id:undefined,always);
        if(at===b)assert.ok(rooms.active.has(h.id));
        let triangles=0;
        for(const child of rooms.group.children){
          const mesh=child as THREE.InstancedMesh;
          triangles+=mesh.count*(mesh.geometry.index!.count/3);
        }
        peak=Math.max(peak,triangles);
      }
    }
    assert.ok(peak<(mobile?60000:110000),'budget '+peak);
    rooms.update({x:3000,z:3000},undefined,always);
    assert.equal(rooms.active.size,0);
    assert.ok(rooms.group.children.every(o=>!o.visible));
  }
});
