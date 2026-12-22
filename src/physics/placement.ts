import type {houses} from '../village-houses.ts';
import type {furnishings} from '../village-furnishings.ts';
import type {setupHarbor} from '../harbor.ts';
import type {marketScene} from '../market-scene.ts';
import {buildingPoint} from '../world-layout.ts';
import {lots,tabletop} from '../quarter-goods.ts';
import type {Kind,PropPool} from './props.ts';

type Town=Pick<ReturnType<typeof houses>,'looseJars'|'market'>;
type Market=ReturnType<typeof marketScene>;
type Harbor=ReturnType<typeof setupHarbor>;
type Contents=ReturnType<typeof furnishings>;
const goods:Record<'bakery'|'grains'|'fish'|'fruit'|'potter',Kind>={
  bakery:'bread',grains:'grain',fish:'fish',fruit:'fruit',potter:'pitcher',
};
export function register(props:PropPool,town:Town,market:Market,harbor:Harbor,contents:Contents){
  for(const spec of town.looseJars)props.add(spec);
  for(const spec of harbor.gear)props.add(spec);
  for(const f of contents.fixtures)if(f.kind==='water'){
    props.add({id:'house:'+f.house,kind:'amphora',angle:f.rot,
      center:{x:f.x,y:f.y+.3835,z:f.z},half:{x:.271,y:.3835,z:.271},
      paint:pose=>contents.waterPoses.set(f.house,pose)});
  }
  for(const s of town.market){
    if(s.kind==='well')continue;
    const seat=s.kind==='seat',h=seat?.237:tabletop/2;
    const id='market:'+s.id;
    props.add({id,kind:seat?'bench':'stall',angle:s.rot,box:s.colliders[0],
      center:{x:s.x,y:s.y+h,z:s.z},half:{x:seat?.854:1.105,y:h,z:seat?.232:.459},
      paint:pose=>{
        if(seat){
          const q=pose.rotation;
          s.x=pose.position.x;s.z=pose.position.z;s.y=pose.position.y-h;
          s.rot=s.colliders[0].rot;s.tipped=1-2*(q.x*q.x+q.z*q.z)<.96;
          Object.assign(s.approach,buildingPoint(s,0,.97));
        }
        market.moveFurniture(s,pose);
      }});
    if(s.kind==='seat')continue;
    const kind=goods[s.kind];
    for(const [i,lot] of lots.entries()){
      const x=kind==='pitcher'?[.175,.179,.158][i]:.302;
      const y=kind==='pitcher'?[.245,.3075,.205][i]:kind==='fish'?.068:kind==='bread'?.095:.126;
      const at=buildingPoint(s,lot.x,lot.z);
      props.add({id:id+':'+i,kind,angle:s.rot,center:{...at,y:s.y+tabletop+y},half:{x,y,z:x},
        paint:pose=>market.moveLot(s,i,pose,y)});
    }
  }
}
