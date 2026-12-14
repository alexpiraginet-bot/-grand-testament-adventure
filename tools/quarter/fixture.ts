import * as THREE from 'three/webgpu';
import {readFileSync} from 'node:fs';
import {Terrain,decodeHeights} from '../../src/terrain.ts';
import {missionRoutes,settlementLayout,buildingPoint} from '../../src/world-layout.ts';
import {districts} from '../../src/districts.ts';
import {planDwelling,STEP_RUN,STEP_WIDTH} from '../../src/dwelling-plan.ts';
import {VillagePhysics} from '../../src/village-physics.ts';
import {settlementDetails} from '../../src/settlement-details.ts';
import {marketLayout} from '../../src/market-layout.ts';
import {dwellingShell} from '../../src/dwelling-shell.ts';
import {quarter} from '../../src/quarter.ts';
import {marketScene} from '../../src/market-scene.ts';
import type {Vec2} from '../../src/missions.ts';

// Mirror the town builder without loading the Tripo/glTF browser pipeline.
// The auxiliary yard wall is represented by its conservative box.
const read=(name:string)=>JSON.parse(readFileSync(new URL('../../public/world/cafarnaum'+name+'.json',import.meta.url),'utf8'));
export const terrain=new Terrain(read(''),decodeHeights(read('-heights')));
const cap=terrain.meta.places.find(p=>p.id==='Capernaum')!;
const routes=missionRoutes(terrain);
const textures=()=>({map:new THREE.Texture(),normalMap:new THREE.Texture(),roughnessMap:new THREE.Texture()});
export const maps={wood:textures(),paving:textures(),stone:textures(),earth:textures(),reed:textures()};
const lots=districts(terrain,settlementLayout(terrain,routes,cap.x,cap.z),routes);
export const homes=lots.map((b,i)=>planDwelling(terrain,b,i));
const plans=homes.map(h=>h.plan);
const buildings=plans.map(b=>({...b,hx:b.w/2+.04,hz:b.d/2+.04}));
const thresholds=homes.map(h=>{
  const b=h.plan,d=STEP_RUN*h.steps.length+.52;
  return {...buildingPoint(b,h.gate.x,b.d/2+d/2),rot:b.rot,hx:STEP_WIDTH/2,hz:d/2};
});
const walls=new THREE.Mesh(new THREE.BoxGeometry(4,1.2,.5).translate(0,.6,0));
export const details=settlementDetails(terrain,plans,routes,[...buildings,...thresholds],walls,maps);
export const stations=marketLayout(terrain,homes,routes,[...buildings,...thresholds,...details.boxes]);
const extras=[...details.boxes,...stations.flatMap(s=>s.colliders)];
export const boxes=[...buildings,...extras];

export function fixture(mobile:boolean){
  const physics=new VillagePhysics(terrain,homes,extras);
  const shell=dwellingShell(homes,physics,maps,mobile);
  const group=new THREE.Group();group.add(shell.group,details.group);
  const town={physics,homes,market:stations,group,diagnostics:{sectors:shell.stats},
    sync(p:Vec2){shell.sync(p);details.sync(p,mobile);}};
  const street=quarter(terrain,homes,stations,maps,mobile,boxes);
  const market=marketScene(stations,maps,mobile);
  return {town,street,market};
}
