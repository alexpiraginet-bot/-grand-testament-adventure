import * as THREE from 'three/webgpu';
import type {SunPeriod} from './household.ts';
import type {HouseMaps} from './facade-materials.ts';
import type {Dwelling} from './dwelling-plan.ts';
import type {Vec2} from './missions.ts';
import type {Terrain} from './terrain.ts';
import type {Station} from './market-layout.ts';
import type {Obstacle} from './world-layout.ts';
import {districtKit} from './quarter-kit.ts';
import {oilLamps} from './quarter-light.ts';
import {fishingNets} from './quarter-net.ts';
import {vines} from './quarter-vines.ts';
import {masonry} from './quarter-masonry.ts';
import {dryingLines} from './quarter-lines.ts';
import {contactPatches,scatterGround} from './quarter-ground.ts';

export function quarter(terrain:Terrain,homes:Dwelling[],stations:Station[],maps:HouseMaps,mobile:boolean,boxes:Obstacle[]){
  const group=new THREE.Group();group.name='Ofícios de Cafarnaum';
  const kit=districtKit(group,mobile);
  const contacts=contactPatches(terrain,homes,stations,boxes,mobile);
  group.add(contacts.mesh);
  scatterGround(kit,terrain,homes,stations,maps,mobile);
  masonry(kit,homes,maps,mobile);
  const lamps=oilLamps(kit,homes,maps);
  const arbors=vines(kit,terrain,homes,maps,mobile);
  const nets=fishingNets(kit,homes,maps,mobile);
  const lines=dryingLines(kit,terrain,homes,stations,maps,mobile,boxes);
  kit.fit();
  const stats=Object.assign(kit.stats,{nets,dryingLines:lines.spans.length,vines:arbors.length,lamps:lamps.total,contactTriangles:0});
  function update(p:Vec2,t:number,period:SunPeriod='morning'){
    lamps.update(t,period);
    if(kit.update(p,t)){
      contacts.update(p);
      stats.contactTriangles=contacts.mesh.geometry.drawRange.count/3;
    }
  }
  return {group,stats,update};
}
