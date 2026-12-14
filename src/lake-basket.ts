// Optional local encounter in free exploration. Read the stable fact from
// savedStage(worldRecord, BASKET_ID). No action owns the global interact
// button, player inventory, travel destination or the fisher's wave.
export const BASKET_ID='cafarnaum-cesto-de-junco';
export const BASKET_OWNER=5;

// Boat 5 lies at anchor. The stern moves a few centimetres around this
// point. It is a navigation hint only. A handoff requires the live actor.
const stern={x:-23.84,z:357.17};
export function fishingLead(){
  return {...stern,stage:'offered' as const,label:'Pescador do cais',objective:'Encontre o pescador',
    guidance:'Aproxime-se a nado ou de barco. Use Trocar ação para oferecer ajuda.'};
}
type Point={x:number;z:number};
type Owner={id:string;available:boolean;anchor:Point;height:number};
export type BasketContext={
  /** Hero's position while swimming or wading, pilot's seat while sailing. */
  pos:Point;
  aboard:boolean;
  /** Live midpoint and orientation of the boat. A crew member can pull
   * the loop along either gunwale between the outer rowing benches. */
  deck?:Point&{yaw:number;scale:number};
  /** A currently visible fishingCrew.target. Never a stored boat marker. */
  owner:Owner|null;
  /** The actual surface position, or null if the object is not present. */
  basket:Point|null;
};

// These are the three monotonic WorldState facts. "returned" means the
// object has been recovered from the lake and is safe for the return leg.
// Only the owner's acknowledgement completes the favour.
export type BasketStage='accepted'|'returned'|'completed'|null;
/** Rebuild the single object's location when loading a profile or a save.
 * Store no extra held flag, physics position, timer or inventory item. */
export function basketLocation(stage:BasketStage){
  return stage==='accepted'?'lake':stage==='returned'?'held':stage==='completed'?'owner':'hidden';
}
type Offer={
  id:'basket:help'|'basket:pick'|'basket:give';
  label:string;kind:'act'|'talk';anchor:Point;height:number;available:true;
};
type Reply={stage:NonNullable<BasketStage>;speaker:'Pescador'|'Você';line:string;seconds:number};
const valid=(p:Point|null):p is Point=>!!p&&Number.isFinite(p.x)&&Number.isFinite(p.z);
const range=(p:Point,q:Point)=>Math.hypot(p.x-q.x,p.z-q.z);
const copy=({x,z}:Point)=>({x,z});

function withinReach(ctx:BasketContext,basket:Point){
  if(range(ctx.pos,basket)<=(ctx.aboard?2.65:1.55))return true;
  const deck=ctx.deck;
  if(!ctx.aboard||!deck||!valid(deck)||!Number.isFinite(deck.yaw)||!(deck.scale>.6&&deck.scale<1.5))return false;
  // Reject a stale camera/boat after a transfer or recovery. Both steering
  // positions are less than a metre from their own boat centre.
  if(range(deck,ctx.pos)>1.15*deck.scale)return false;
  const dx=basket.x-deck.x,dz=basket.z-deck.z,s=Math.sin(deck.yaw),c=Math.cos(deck.yaw);
  const along=Math.abs(dx*c-dz*s),across=Math.abs(dx*s+dz*c);
  const fore=Math.max(0,along-2.5*deck.scale);
  // Rounded reach envelope. It is widest amidships and narrows towards
  // bow and stern. A passing boat gives time to press the rendered action.
  return Math.hypot(fore,across)<=1.15*deck.scale+1.35;
}

/** Pass null outside manual free exploration, during another conversation
 * or automatic return, and whenever controls are paused or unavailable.
 * Add this offer directly to nearActions, after the land reach filter.
 * Its existing water veto must remain intact for terrestrial actions. */
export function basketTarget(stage:BasketStage,ctx:BasketContext|null):Offer|null{
  if(!ctx||!valid(ctx.pos)||stage==='completed')return null;
  const {pos,owner,basket,aboard}=ctx;
  if(stage==='accepted'){
    if(!valid(basket)||!withinReach(ctx,basket))return null;
    return {id:'basket:pick',kind:'act',label:'Recolher cesto',anchor:copy(basket),height:0,available:true};
  }
  if(stage!==null&&stage!=='returned')return null;
  if(!owner?.available||owner.id!=='crew:'+BASKET_OWNER||!valid(owner.anchor)||!Number.isFinite(owner.height))return null;
  // The harbour chart keeps the two hulls apart. On foot or in the water,
  // approach the gunwale to pass the handle back to its owner.
  if(range(pos,owner.anchor)>(stage===null||aboard?7.5:3))return null;
  const person={kind:'talk',anchor:copy(owner.anchor),height:owner.height,available:true} as const;
  return stage===null?{...person,id:'basket:help',label:'Ajudar o pescador'}:
    {...person,id:'basket:give',label:'Devolver cesto'};
}

/** Revalidate the selected id against the live object after movement. A
 * stale press cannot act on a second target or advance a later stage. */
export function useBasket(stage:BasketStage,id:string,ctx:BasketContext|null):Reply|null{
  const target=basketTarget(stage,ctx);
  if(!target||target.id!==id)return null;
  switch(target.id){
    case 'basket:help':
      return {stage:'accepted',speaker:'Pescador',seconds:4.6,
        line:'Meu cesto de junco caiu na água. Está boiando ali ao sul, a uns trinta metros.'};
    case 'basket:pick':
      return {stage:'returned',speaker:'Você',seconds:3.5,
        line:'Peguei o cesto pela alça! Vou devolver ao pescador.'};
    case 'basket:give':
      return {stage:'completed',speaker:'Pescador',seconds:3.7,
        line:'É esse mesmo! Obrigado por trazer meu cesto de volta.'};
  }
}

/** The button already exposes the label to touch and assistive input. Do
 * not instruct the player to confirm until that exact action is painted. */
export function basketHint(offer:Offer|null,currentId:string|null,touch:boolean):string|null{
  if(!offer)return null;
  if(offer.id!==currentId)return (touch?'Toque em “Trocar ação”':'Use Q')+' até aparecer “'+offer.label+'”.';
  const what=offer.id==='basket:help'?'buscar o cesto perdido':offer.id==='basket:pick'?
    'segurar o cesto pela alça':'entregar o cesto ao pescador';
  return (touch?'Toque em “'+offer.label+'”':'Pressione E')+' para '+what+'.';
}

/** Read-only local HUD hint. Leave any existing map pin and journey alone. */
export function basketGoal(stage:BasketStage,basket:Point|null){
  if(stage==='accepted'&&valid(basket))return {stage,...copy(basket),label:'Cesto de junco',
    objective:'Recolha o cesto',guidance:'Aproxime-se a nado ou encoste a lateral do barco no cesto.'};
  if(stage==='returned')return {stage,...stern,label:'Pescador',
    objective:'Devolva o cesto ao pescador',guidance:'Você está com o cesto. Volte à popa do barco de vela recolhida, perto da margem.'};
  return null;
}
