import type {Vec2} from './missions.ts';
import type {Resident} from './residents.ts';
import type {StreetNeighbours} from './street-neighbours.ts';
import {PEDESTRIAN_RADIUS,squared} from './street-space.ts';

// The hull preserves the clearance used by StreetCrowd.blocks. The outer
// range is the cloth/shoulder contact band, not another exclusion zone.
export const HERO_RADIUS=.26;
export const SHORT_STEP=.22,STEP_AHEAD=.085;
export const BRUSH_REPLY=1.39,BRUSH_END=3.38;
export const BRUSH_YIELD=BRUSH_REPLY+.45;
const HULL=PEDESTRIAN_RADIUS+HERO_RADIUS+.006;
const SHOULDER=HULL+.066;
const EXCHANGE_SECONDS=BRUSH_END+.52,RELEASE_RADIUS=1.25;
type Side=-1|1;
type HasRoom=(r:Resident,side:Side,dx:number,dz:number)=>boolean;

export type StreetBump={
  id:number;speaker:string;line:string;reply:string;message:string;
  /** Hero's recoil in the frame of the incoming velocity. Right is +1. */
  side:Side;strength:number;
};
export type BrushReaction={
  elapsed:number;strength:number;spoken:boolean;requested?:boolean;
  /** Unit direction the hero approached from and their preferred exit. */
  dx:number;dz:number;side:Side;
  /** Positive rotation correction leans the shoulders to local +X. */
  lean:Side;motion:'pending'|'step'|'wait'|'resume';
};
export type StreetPass=Pick<BrushReaction,'elapsed'|'dx'|'dz'|'side'|'motion'|'requested'>;

const lines=[
  ['Desculpe o esbarrão.', 'Não foi nada. Pode passar.'],
  ['Perdão, tudo bem?', 'Tudo bem, sim. Vá em paz.'],
  ['Ah, me desculpe!', 'Não se preocupe.'],
  ['Perdão, eu me distraí.', 'Acontece. Boa viagem!'],
] as const;

function exchange(r:Resident,speaker:string,side:Side,strength:number,n:number):StreetBump{
  const [line,plain]=lines[n%lines.length];
  // Use the setting sparingly. Leave short replies readable during a run.
  const reply=n%2?plain:r.deck?'Tudo bem. Cuidado com o cais.':
    r.station||r.purpose==='shopper'?'Tudo bem. A feira está cheia.':
    r.loop?'Não foi nada. Boa viagem!':plain;
  return {id:r.id,speaker,line,reply,message:line+'  ·  '+speaker+' — '+reply,side,strength};
}

function preferred(r:Resident,cross:number,dx:number,dz:number,room?:HasRoom):Side{
  if(Math.abs(cross)>SHORT_STEP)return cross>0?-1:1;
  // A centred approach is ambiguous. Keep the side already chosen by the
  // walker, or pass to the right if neither body has begun to turn.
  const passage=r.passing??(r.reaction&&r.reaction.elapsed<BRUSH_YIELD?r.reaction:undefined);
  if(passage&&dx*passage.dx+dz*passage.dz>.97)return passage.side;
  if(r.detour){
    if(Math.abs(cross)>.02)return cross>0?-1:1;
    return (r.detour.z-r.z)*dx-(r.detour.x-r.x)*dz>.04?-1:1;
  }
  const side=cross>.02?-1:1;
  // Avoid wedging the hero between a bystander and a nearby counter, or
  // automatically guiding a runner off the narrow side of a pier.
  const other=side===1?-1:1;
  return room&&!room(r,side,dx,dz)&&room(r,other,dx,dz)?other:side;
}

/** Resolve a single short step before testing walls. Keep the free part,
 * project residual motion onto the first tangent, and turn a little of a
 * frontal approach into a sidestep. A stationary hero is never displaced.
 * This operation is deliberately silent; only brush() can start dialogue.
 */
export function passPeople(p:Vec2,dx:number,dz:number,people:readonly Resident[],room?:HasRoom){
  const result={x:dx,z:dz};
  if(!people.length)return result;
  for(let i=0;i<=3;i++){
    const d=Math.hypot(result.x,result.z);
    if(d<1e-7)break;
    const ux=result.x/d,uz=result.z/d;
    let first=d,body:Resident|undefined,lateral=0;
    for(const r of people){
      const x=r.x-p.x,z=r.z-p.z;
      const along=x*ux+z*uz,cross=z*ux-x*uz;
      if(along<=1e-8||Math.abs(cross)>=HULL)continue;
      const free=Math.max(0,along-Math.sqrt(HULL*HULL-cross*cross));
      if(free<first){first=free;body=r;lateral=cross;}
    }
    if(!body)break;
    // In a closing gap two tangents can keep pointing back into one
    // another. Stop on the free approach rather than cross either body.
    if(i===3)return {x:ux*first,z:uz*first};
    const side=preferred(body,lateral,ux,uz,room);
    const x=p.x+ux*first-body.x,z=p.z+uz*first-body.z;
    const radius=Math.hypot(x,z);
    if(radius<1e-7)break;
    const tangent=Math.min(1,Math.abs(lateral)/radius);
    const slide=(d-first)*side*(.29+.71*tangent);
    result.x=ux*first+(z/radius)*slide;
    result.z=uz*first-(x/radius)*slide;
  }
  return result;
}

type ClearLine=(a:Vec2,b:Vec2)=>boolean;

/** Lives on the simulation clock, independently of how many motion probes
 * happen in one render frame. Encounters only involve selected bodies.
 */
export class StreetContact {
  private bodies:StreetNeighbours;
  private selected:Uint8Array;
  private label:(r:Resident)=>string;
  private room?:HasRoom;
  private close:Resident[]=[];
  private recent=new Map<Resident,number>();
  private now=0;
  private nextLine=0;
  private count=0;
  private called:Resident|null=null;
  private nextRequest=0;
  private spoken=0;
  private last:StreetBump|null=null;
  constructor(bodies:StreetNeighbours,selected:Uint8Array,label:(r:Resident)=>string,room?:HasRoom){
    this.bodies=bodies;this.selected=selected;this.label=label;this.room=room;
  }
  private nearby(p:Vec2,radius:number){
    const list=this.bodies.collect(p,radius,this.close);
    let n=0;
    for(const r of list)if(this.selected[r.id])list[n++]=r;
    list.length=n;
    return list;
  }
  tick(p:Vec2,dt:number){
    if(dt<=0)return;
    this.now+=dt;
    const r=this.called;
    if(r){
      const d=squared(r,p);
      if(r.reaction?.requested){
        r.reaction.elapsed+=dt;
        if(r.reaction.elapsed>BRUSH_END||d>21**2)r.reaction=undefined;
      }
      if(this.now>=this.nextRequest&&d>2.35**2)this.called=null;
    }
    if(!this.recent.size)return;
    for(const [r,until] of this.recent){
      const d2=squared(p,r);
      if(r.reaction){
        r.reaction.elapsed+=dt;
        // A runner can be seven metres away by the first syllable. Finish
        // the short animation even after eye contact has been broken.
        if(r.reaction.elapsed>(r.reaction.spoken?BRUSH_END:1.2)||d2>(r.reaction.spoken?21:5.5)**2)
          r.reaction=undefined;
      }
      // No repeat while pushing against the same occupied space, however
      // long the player holds the stick towards a wall or a counter.
      if(this.now>=until&&d2>RELEASE_RADIUS**2)this.recent.delete(r);
    }
  }
  canAsk(r:Resident){
    return this.now>=this.nextLine&&this.now>=this.nextRequest&&r!==this.called&&
      !this.recent.has(r)&&!r.reaction&&!r.passing&&!r.attention;
  }
  /** A reply uses the same nod and open hand, without recoil. Do not mark
   * a collision or consume its cooldown. An actual bump may interrupt. */
  ask(r:Resident,dx:number,dz:number,side:Side):StreetBump{
    const speaker=this.label(r),line='Com licença, posso passar?';
    const reply=['Claro, pode passar.','Pois não. Vá em paz.','Fique à vontade.'][r.id%3];
    this.called=r;this.nextRequest=this.now+BRUSH_END+.8;
    r.reaction={elapsed:0,strength:0,spoken:true,requested:true,dx,dz,side,lean:side,motion:'step'};
    return {id:r.id,speaker,line,reply,message:line+'  ·  '+speaker+' — '+reply,side,strength:0};
  }
  pass(p:Vec2,dx:number,dz:number){
    if(!Number.isFinite(dx+dz+p.x+p.z))return {x:0,z:0};
    return passPeople(p,dx,dz,this.nearby(p,HULL+Math.hypot(dx,dz)),this.room);
  }
  brush(p:Vec2,vx:number,vz:number,feetY:number,clearLine?:ClearLine):StreetBump|null{
    const speed=Math.hypot(vx,vz);
    if(!Number.isFinite(speed+feetY+p.x+p.z)||speed<.32)return null;
    const dx=vx/speed,dz=vz/speed;
    let person:Resident|undefined,closest=SHOULDER**2,closing=0;
    for(const r of this.nearby(p,SHOULDER)){
      const d2=squared(p,r);
      if(d2>=closest||d2<1e-8||Math.abs(r.y-feetY)>.5)continue;
      if(r.passing||(r.attention>0?r.station||r.deck:this.recent.has(r)))continue;
      const d=Math.sqrt(d2),rx=(r.x-p.x)/d,rz=(r.z-p.z)/d;
      const approach=vx*rx+vz*rz;
      // While backing up the chest points across or against the actual
      // velocity. Use the path tangent to reject a separating contact.
      let away=Math.sin(r.heading)*rx-Math.cos(r.heading)*rz;
      if(r.detour?.backstep){
        const x=r.detour.x-r.x,z=r.detour.z-r.z;
        away=(x*rx+z*rz)/Math.max(1e-5,Math.hypot(x,z));
      }
      const relative=approach-r.speed*away;
      if(approach<.18||relative<.12||clearLine&&!clearLine(p,r))continue;
      closest=d2;person=r;closing=relative;
    }
    if(!person)return null;
    const r=person,side=preferred(r,(r.z-p.z)*dx-(r.x-p.x)*dz,dx,dz,this.room);
    // An existing conversation needs room to pass, never another line.
    if(r.attention>0){r.passing={elapsed:0,dx,dz,side,motion:'pending'};return null;}
    const strength=Math.min(1,.28+.12*closing+.025*speed);
    const spoken=this.now>=this.nextLine;
    const across=(p.x-r.x)*Math.cos(r.heading)+(p.z-r.z)*Math.sin(r.heading);
    const lean=Math.abs(across)>.08?across:-side*(dz*Math.cos(r.heading)-dx*Math.sin(r.heading));
    r.reaction={elapsed:0,strength,spoken,dx,dz,side,lean:lean<0?-1:1,motion:'pending'};
    this.recent.set(r,this.now+6);
    this.count++;
    if(!spoken)return null;
    this.nextLine=this.now+EXCHANGE_SECONDS;
    this.last=exchange(r,this.label(r),side,strength,this.spoken++);
    return this.last;
  }
  diagnostics(){
    return {count:this.count,spoken:this.spoken,last:this.last,active:[...this.recent.keys()].filter(r=>r.reaction).map(r=>r.id)};
  }
}
