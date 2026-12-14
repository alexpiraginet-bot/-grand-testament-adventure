import type {Vec2} from './missions.ts';
import type {FaunaAgent} from './fauna-simulation.ts';
import type {MapPin} from './cartography.ts';
import type {RidingTrip} from './riding-trip.ts';
import type {Target} from './interactions.ts';

export type RidingPin=MapPin&{note:string};
const sq=(a:Vec2,b:Vec2)=>(a.x-b.x)**2+(a.z-b.z)**2;
// Surveyed street positions near the six animal yards on the regional map.
// A roaming or previously guided animal can be elsewhere. These are search
// locations, never promises that an actor exists before streaming finishes.
const squares=[
  {x:-13.39,z:43.23,name:'Cafarnaum'},
  {x:5235.873,z:-3209.170,name:'Betsaida'},
  {x:-2705.869,z:12009.741,name:'Tibérias'},
  {x:-1036.802,z:-3355.690,name:'Corazim'},
  {x:-5829.548,z:6025.713,name:'Magdala'},
  {x:-6313.932,z:2278.919,name:'Genesaré'},
];
export function ridingPins(trip:RidingTrip,visible:readonly FaunaAgent[],p:Vec2,regional:boolean):RidingPin[]{
  if(trip.active)return [];
  const last=trip.parked;
  const pins:RidingPin[]=[];
  const near=visible.filter(a=>a.kind==='donkey').sort((a,b)=>sq(a,p)-sq(b,p));
  const add=(a:FaunaAgent,recent:boolean)=>{
    const stop=trip.approachPin(a,p);
    if(stop)pins.push({...stop,label:recent?'Voltar ao jumento':'Montar jumento',
      note:recent?'Último animal montado nesta visita':'Chegue pela lateral e escolha Montar jumento.'});
  };
  if(last){
    if(near.includes(last.animal))add(last.animal,true);
    if(!pins.length)pins.push({...last.foot,label:'Voltar ao jumento',note:'Ponto em que você desceu nesta visita'});
  }
  for(const a of near){
    if(a===last?.animal)continue;
    const count=pins.length;add(a,false);
    if(pins.length!==count)break;
  }
  if(!near.length){
    const spot=regional?squares.reduce((a,b)=>sq(a,p)<=sq(b,p)?a:b):squares[0];
    pins.push({x:spot.x,z:spot.z,label:'Pátio de '+spot.name,note:'Procure o jumento nas ruas próximas.'});
  }
  return pins;
}
export function mountDestination(pin:Vec2|null){
  return !!pin&&'label' in pin&&['Montar jumento','Voltar ao jumento'].includes(String(pin.label));
}
/** The same animal can offer several actions. If the user hasn't manually
 * selected another one, prefer a reversible interaction to spending water. */
export function offerRideFirst(choices:Target[]){
  for(let i=1;i<choices.length;i++){
    if(!choices[i].id.startsWith('mount:ride:'))continue;
    const suffix=':'+choices[i].id.slice(11);
    const j=choices.findIndex(a=>a.id.startsWith('animal:')&&a.id.endsWith(suffix));
    if(j>=0&&j<i)choices.splice(j,0,...choices.splice(i,1));
  }
}
