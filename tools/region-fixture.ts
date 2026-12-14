import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import type {Vec2} from '../src/missions.ts';
import {BoxGeometry,Mesh,Scene,Texture,Vector3} from 'three/webgpu';
import {Terrain,decodeHeights} from '../src/terrain.ts';
import {GALILEE,GalileeField} from '../src/galilee-field.ts';
import {accessTrails} from '../src/galilee-access.ts';
import {galileeRoads} from '../src/galilee-roads.ts';
import {galileeTowns} from '../src/galilee-towns.ts';
import {groveLayout} from '../src/galilee-grove-layout.ts';
import {plantVillage} from '../src/grove-layout.ts';
import {townLife} from '../src/town-life-layout.ts';
import {workSites} from '../src/handwork-layout.ts';
import {Workshop} from '../src/handwork-physics.ts';
import {setupHarbor} from '../src/harbor.ts';
import {missionRoutes,buildingPoint,settlementLayout,type Obstacle} from '../src/world-layout.ts';
import {districts} from '../src/districts.ts';
import {settlementDetails} from '../src/settlement-details.ts';
import {marketLayout} from '../src/market-layout.ts';
import {planDwelling,STEP_RUN,STEP_WIDTH} from '../src/dwelling-plan.ts';
import {VillagePhysics} from '../src/village-physics.ts';
import {faunaObstacles} from '../src/fauna-steering.ts';

const bytes=(name:string)=>readFileSync(new URL('../'+name,import.meta.url));
const json=(name:string)=>JSON.parse(bytes(name).toString());

// Recreate the collision and population inputs of village-houses.ts and
// main.ts. Only the bounds of the imported wall enter settlementDetails.
export function world(){
  const terrain=new Terrain(json('public/world/cafarnaum.json'),decodeHeights(json('public/world/cafarnaum-heights.json')));
  terrain.extend(new GalileeField(bytes('public/'+GALILEE.url),terrain));
  const routes=missionRoutes(terrain),roads=galileeRoads(terrain),network=[...roads,...accessTrails()];
  const cap=terrain.meta.places.find(p=>p.id==='Capernaum')!;
  const lots=districts(terrain,settlementLayout(terrain,routes,cap.x,cap.z),routes);
  const homes=lots.map((b,i)=>planDwelling(terrain,b,i)),plans=homes.map(h=>h.plan);
  const boxes:Obstacle[]=plans.map(b=>({x:b.x,z:b.z,rot:b.rot,hx:b.w/2+.04,hz:b.d/2+.04}));
  const thresholds=homes.map(h=>{
    const b=h.plan,d=STEP_RUN*h.steps.length+.52;
    return {...buildingPoint(b,h.gate.x,b.d/2+d/2),rot:b.rot,hx:STEP_WIDTH/2,hz:d/2};
  });
  const {min,max}=json('src/data/tripo-assets.json').assets['muro-pedra'].bounds;
  const size=new Vector3(...max).sub(new Vector3(...min));
  const wall=new BoxGeometry(size.x,size.y,size.z);
  wall.translate(min[0]+size.x/2,min[1]+size.y/2,min[2]+size.z/2);
  const details=settlementDetails(terrain,plans,routes,[...boxes,...thresholds],new Mesh(wall));
  const towns=galileeTowns(terrain,roads,homes.length);
  const market=marketLayout(terrain,homes,routes,[...boxes,...thresholds,...details.boxes],towns,roads);
  for(const town of towns){
    homes.push(...town.homes);boxes.push(...town.boxes);thresholds.push(...town.thresholds);
  }
  const exterior=[...details.boxes,...market.flatMap(s=>s.colliders)];
  boxes.push(...exterior);
  const physics=new VillagePhysics(terrain,homes,exterior);
  const local=(o:Vec2)=>Math.max(Math.abs(o.x),Math.abs(o.z))<terrain.size/2;
  const point=([x,z]:number[])=>({x,z});
  const story=townLife({terrain,plans,routes,boxes:boxes.filter(local),margin:60,
    start:point(terrain.meta.points.start),beach:point(terrain.meta.points.beach)})?.keepClear??[];
  const keep=[...routes,...story],lanes=[...network,...towns.flatMap(t=>t.streets)];
  const work=workSites({terrain,physics,keep,homes,stations:market,obstacles:[...boxes,...thresholds]});
  const textures=()=>({map:new Texture(),normalMap:new Texture(),roughnessMap:new Texture()});
  const maps={wood:textures(),paving:textures(),stone:textures(),earth:textures(),reed:textures()};
  const harbor=setupHarbor(new Scene(),terrain,maps),ride=harbor.ride;
  const reserve=[...boxes,...work.map(t=>t.box),...thresholds];
  const grove=plantVillage(terrain,keep,[...reserve.filter(local),...harbor.obstacles],false,lanes);
  const region=groveLayout(terrain,lanes,reserve,grove.treeBlocked);
  const trees=(x:number,z:number,r:number)=>grove.treeBlocked(x,z,r)||region.blocked(x,z,r);
  const deck=(x:number,z:number)=>ride.deckHeight(x,z)??harbor.deckHeight(x,z);
  const faunaBlocked=faunaObstacles([...reserve,...harbor.obstacles],trees);
  const obstacles=[...reserve,...grove.trunks,...harbor.obstacles];
  const city={terrain,homes,market,obstacles,routes,work,story,harbor,roads,towns};
  const workshop=new Workshop(physics,work);
  const bodyBlocked=(x:number,z:number)=>!terrain.inside(x,z,60)||trees(x,z,.26);
  const outside=(x:number,z:number)=>bodyBlocked(x,z)||harbor.blocked(x,z)||
    ride.blocked(x,z)||workshop.blocked(x,z)||(deck(x,z)===null&&terrain.heightAt(x,z)<-.55);
  const env={blocked:(x:number,z:number)=>outside(x,z)||physics.blocked(x,z),homes,
    clearLine:(a:Vec2,b:Vec2)=>physics.clearLine(a,b),heightAt:(x:number,z:number)=>deck(x,z)??physics.heightAt(x,z),
    gateOpen:(id:number)=>!!physics.doors.get(id)?.open};
  assert.ok(ride.useLake(terrain,env.blocked,{maps,lanes}));
  return {terrain,physics,city,env,network,outside,bodyBlocked,faunaBlocked,region};
}
