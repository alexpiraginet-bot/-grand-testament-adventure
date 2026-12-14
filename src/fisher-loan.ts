import type {Target} from './interactions.ts';
import {BASKET_OWNER,type BasketStage} from './lake-basket.ts';
import type {Vec2} from './missions.ts';
import type {WATCH} from './harbor-ride-crew.ts';

// Keep the public fleet and the seven invitations separate. A number in
// this set never bypasses a crew member's consent to a particular visit.
export type FisherBoat=typeof WATCH[number][0];
export const FISHER_BOATS=[5,7,8,9,11,14,15] as const satisfies readonly FisherBoat[];
export const isFisherBoat=(id:number):id is FisherBoat=>(FISHER_BOATS as readonly number[]).includes(id);

/** Pass null outside a free swim/wade, while controls are suspended,
 * carrying, leading, climbing, or whenever a basket action is offered.
 * owner is the same live, visible crew.target used by Cumprimentar. */
export type LoanContext={pos:Vec2;owner:Target|null;basket:BasketStage};
type Offer=Target&{boat:FisherBoat;givingBack:boolean};
type Reply={speaker:'Pescador';line:string};
type Transfer=(id:FisherBoat,givingBack:boolean)=>boolean;
const range=4.8;

export function loanHint(offer:Target|null,current:string|null,touch:boolean){
  if(!offer)return null;
  if(current===offer.id)return touch?'Toque em “'+offer.label+'” para confirmar.':'Confirme “'+offer.label+'” com E.';
  return (touch?'Toque em “Trocar ação”':'Use Q')+' para selecionar “'+offer.label+'”.';
}

/** A loan is a permission, never an extra seat, actor or copy of a hull.
 * Stay in the same physical pilot through boarding, letting go and
 * reboarding. The owner keeps fishing at the last anchorage on return. */
export class FisherLoan{
  private allowed:FisherBoat|null=null;
  get id(){return this.allowed;}
  permits(id:number){return this.allowed!==null&&this.allowed===id;}
  reset(){this.allowed=null;}

  target(c:LoanContext|null):Offer|null{
    if(!c?.owner?.available||c.owner.kind!=='talk')return null;
    const {anchor,height,id:owner}=c.owner;
    const boat=FISHER_BOATS.find(id=>owner==='crew:'+id);
    if(boat===undefined||this.allowed!==null&&this.allowed!==boat)return null;
    // The encounter relies on an anchored owner until the last handoff.
    if(boat===BASKET_OWNER&&c.basket!=='completed')return null;
    const d=Math.hypot(c.pos.x-anchor.x,c.pos.z-anchor.z);
    if(!Number.isFinite(d+height)||d>range)return null;
    const givingBack=this.allowed===boat;
    return {id:'loan:'+(givingBack?'return-':'ask-')+boat,boat,givingBack,
      kind:'talk',available:true,explicit:true,anchor:{...anchor},height,
      label:givingBack?'Devolver o leme':'Pedir o leme'};
  }
  /** Only dispatch an action just confirmed by ContextAction.take().
   * Recheck range and owner now. A failed handoff grants no permission. */
  use(choice:string,c:LoanContext|null,transfer:Transfer):Reply|null{
    const offer=this.target(c);
    if(!offer||choice!==offer.id||!transfer(offer.boat,offer.givingBack))return null;
    this.allowed=offer.givingBack?null:offer.boat;
    return {speaker:'Pescador',line:offer.givingBack?
      'Obrigado! Vou pescar por aqui.': 'Pode subir pela lateral. Eu fico na popa.'};
  }
}

/** Derivative of the centreline in boatPose(). At the first handoff
 * feed this into FreeBoatPilot.drift instead of restarting the oscillator
 * or stopping a moving boat in one frame. Never re-seed an existing hull. */
export function coastIntoLoan(id:FisherBoat,time:number,plan:{drift?:number;rot:number},yaw:number){
  const speed=(plan.drift??0)*.047*Math.cos(time*.047+id);
  return {speed:speed*Math.cos(yaw-plan.rot),sway:speed*Math.sin(yaw-plan.rot)};
}
