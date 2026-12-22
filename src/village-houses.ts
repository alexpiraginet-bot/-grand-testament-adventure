import * as THREE from 'three/webgpu';
import type {Terrain} from './terrain.ts';
import {sceneryMesh,type AssetLibrary} from './tripo-assets.ts';
import {settlementLayout,buildingPoint,type Segment,type Obstacle} from './world-layout.ts';
import {marketLayout} from './market-layout.ts';
import {districts} from './districts.ts';
import {galileeTowns,type TownRoad} from './galilee-towns.ts';
import {settlementDetails} from './settlement-details.ts';
import {planDwelling,STEP_RUN,STEP_WIDTH} from './dwelling-plan.ts';
import {VillagePhysics} from './village-physics.ts';
import {dwellingShell} from './dwelling-shell.ts';
import type {HouseMaps} from './facade-materials.ts';

export function houses(t:Terrain,cx:number,cz:number,keepClear:Segment[],assets:AssetLibrary,maps:HouseMaps,mobile:boolean,roads:readonly TownRoad[]=[]){
  const group=new THREE.Group();group.name='Cafarnaum';
  const groundSegments=t.n-1;
  const original=settlementLayout(t,keepClear,cx,cz);
  const lots=districts(t,original,keepClear);
  const homes=lots.map((b,id)=>planDwelling(t,b,id,groundSegments));
  const plans=homes.map(h=>h.plan);
  // A conservative footprint keeps vegetation, ambient animals and NPCs on
  // the street. Only the hero and camera need detailed interior collision.
  const boxes:Obstacle[]=plans.map(b=>({x:b.x,z:b.z,rot:b.rot,hx:b.w/2+.04,hz:b.d/2+.04,
    bottom:b.y-b.foundation,top:b.y+b.h+.45}));
  const thresholds=homes.map(h=>{
    const b=h.plan,d=STEP_RUN*h.steps.length+.52;
    return {...buildingPoint(b,h.gate.x,b.d/2+d/2),rot:b.rot,hx:STEP_WIDTH/2,hz:d/2};
  });
  const details=settlementDetails(t,plans,keepClear,[...boxes,...thresholds],sceneryMesh(assets['muro-pedra']),maps);
  const coreCount=homes.length;
  const towns=t.region?galileeTowns(t,roads,coreCount):[];
  const market=marketLayout(t,homes,keepClear,[...boxes,...thresholds,...details.boxes],towns,roads);
  for(const town of towns){
    homes.push(...town.homes);plans.push(...town.homes.map(h=>h.plan));
    boxes.push(...town.boxes);thresholds.push(...town.thresholds);
  }
  const exterior=[...details.boxes,...market.flatMap(s=>s.colliders)];
  boxes.push(...exterior);
  const physics=new VillagePhysics(t,homes,exterior,groundSegments);
  const shell=dwellingShell(homes,physics,maps,mobile);
  group.add(shell.group,details.group);
  const diagnostics={
    revision:'courtyard-r16',houses:homes.length,originalLots:original.length,sectors:shell.stats,groundSegments,
    get buildingTriangles(){return shell.triangles;},
    get houseBatches(){return shell.group.children.length;},
    doors:homes.length,rooms:homes.reduce((n,h)=>n+(h.style==='twin'?2:1),0),
    windows:homes.reduce((n,h)=>n+h.openings.filter(o=>o.kind==='window').length,0),
    fixtures:homes.reduce((n,h)=>n+h.fixtures.length,0),colliders:physics.diagnostics.bodies,
  };
  group.userData.counts={...details.counts,houses:homes.length,courtyards:homes.length,doors:homes.length,
    rooms:diagnostics.rooms,windows:diagnostics.windows,stations:market.length};
  group.userData.quality=diagnostics;
  const sync=(p:{x:number;z:number})=>{shell.sync(p);details.sync(p,mobile);};
  sync({x:t.meta.points.start[0],z:t.meta.points.start[1]});
  return {group,boxes,plans,homes,thresholds,looseJars:details.looseJars,stoneWalls:details.stoneWalls,diagnostics,physics,sync,market,towns,coreCount};
}
