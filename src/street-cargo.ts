import type {Resident} from './residents.ts';
import type {Cargo} from './portage-art.ts';

type Errand=Pick<Resident,'id'|'purpose'|'station'|'route'|'occupation'|'deck'|'partner'>;

/** An errand lasts the whole walk, including short stops. This keeps the
 * same purchase in the resident's hands while waiting or nodding hello.
 * It has no connection to the hero's usable items or trade inventory. */
export function cargoFor(r:Errand):Cargo|null{
  if(r.station||r.partner!==null||r.deck||r.route.length<2)return null;
  if(r.purpose==='shopper')return r.occupation===3?'bread':r.occupation===0?'figs':null;
  if(r.purpose!=='traveller'&&r.purpose!=='neighbour')return null;
  if(r.occupation===1)return 'figs';
  if(r.occupation===5&&r.id%3!==0)return 'bread';
  return null;
}
