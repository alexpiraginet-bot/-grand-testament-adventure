import {doorPin,fixturePin,type MapPin} from './cartography.ts';
import type {Dwelling,FixtureKind} from './dwelling-plan.ts';
import type {Vec2} from './missions.ts';

type HomeStop={home:Dwelling;pin:MapPin;kind?:FixtureKind;nearest:boolean};
const rooms=new Map<string,FixtureKind>([
  ['forno','oven'],['moinho','mill'],['cesto','grain'],['graos','grain'],['cesto graos','grain'],
  ['jarro','water'],['jarro agua','water'],['lamparina','lamp'],['esteira','mat'],
]);

/** A single live suggestion, even on the full regional map. An explicit
 * number never falls back to a different home if the requested item is
 * missing. A bare item name suggests its nearest real location as the
 * crow flies. This is a bookmark, not a promise of an open doorway. */
export function homeStop(query:string,homes:readonly Dwelling[],p:Vec2):HomeStop|undefined{
  const input=query.normalize('NFD').replace(/\p{M}/gu,'').trim().toLowerCase();
  if(!input||input.length>72||!Number.isFinite(p.x+p.z))return;
  const text=input.replace(/\bn(?:umero|[º°o.]*)\s*(?=\d)/g,' ').replace(/[·#]/g,' ');
  if(/[^\p{L}\d\s]/u.test(text))return;
  const number=text.match(/\d+/g);
  if(number&&(number.length>1||+number[0]<1||number[0].length>6))return;
  const terms=text.replace(/\d+/,' ').trim().split(/\s+/).filter(s=>!/^d[aeo]s?$/.test(s));
  const findsHome=terms.some(t=>/^(?:casas?|entradas?|portas?|plantas?)$/.test(t));
  const object=terms.filter(t=>!/^casas?$/.test(t)).join(' ');
  const kind=rooms.get(object);
  if(!kind&&!(/^(?:entradas?|portas?|plantas?)?$/.test(object)&&(findsHome||number)))return;
  const id=number?+number[0]-1:null;
  let best:HomeStop|undefined,d2=Infinity;
  for(const home of homes){
    if(id!==null&&id!==home.id)continue;
    const fixture=kind&&home.fixtures.find(f=>f.kind===kind);
    if(kind&&!fixture)continue;
    const pin=fixture?fixturePin(home,fixture):doorPin(home);
    const dist=(p.x-pin.x)**2+(p.z-pin.z)**2;
    if(!Number.isFinite(dist)||dist>d2||dist===d2&&best&&home.id>=best.home.id)continue;
    d2=dist;best={home,pin,kind,nearest:id===null};
    if(id!==null)break;
  }
  return best;
}
