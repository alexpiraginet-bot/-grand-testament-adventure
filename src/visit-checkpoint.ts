import type {Vec2} from './missions.ts';
import type {Pin} from './navigation.ts';
import {PORT_SITES} from './lake-voyage-ports.ts';

type Slot=Pick<Storage,'getItem'|'setItem'>;
export type VisitPoint={pos:Vec2;heading:number;yaw:number;pitch:number;mark:Pin|null;port:string|null};
type Valid=(pos:Vec2)=>boolean;
const tau=2*Math.PI;
const point=({x,z}:Vec2):Vec2=>({x,z});

/** Exploration is local. Different maps can be installed on the same
 * machine; neither one should displace an in-progress episode or the other. */
export class VisitCheckpoint {
  private extent:number;
  private limit:number;
  private slot:Slot|null=null;
  private key='';
  private held:VisitPoint|null=null;
  private written='';
  constructor(extent:number,margin:number){
    this.extent=extent;this.limit=extent/2-margin;
  }
  get current(){return this.held;}
  private clean(p:VisitPoint):VisitPoint|null{
    const within=(q:Vec2|null):q is Vec2=>!!q&&Number.isFinite(q.x)&&Number.isFinite(q.z)&&Math.max(Math.abs(q.x),Math.abs(q.z))<=this.limit;
    if(!p||!within(p.pos)||![p.heading,p.yaw,p.pitch].every(Number.isFinite))return null;
    const mark=p.mark;
    const usable=within(mark)&&typeof mark.label==='string'&&mark.label.length<=120&&mark.label.trim()&&
      !/[<>\u0000-\u001f\u007f]/.test(mark.label);
    const port=PORT_SITES.find(s=>s.id===p.port&&within(s))?.id??null;
    return {pos:point(p.pos),heading:p.heading%tau,yaw:p.yaw%tau,pitch:Math.max(-.4,Math.min(1.12,p.pitch)),
      port,mark:usable?{...point(mark),label:mark.label}:null};
  }
  bind(id:string,slot:Slot|null){
    this.slot=slot;this.key='gta.visit.'+this.extent+'.'+id;
    this.held=null;this.written='';
    try{
      const raw=slot?.getItem(this.key);
      if(!raw||raw.length>2048)return;
      const data=JSON.parse(raw);
      if(data?.v!==1){if(data?.v>1)this.slot=null;return;}
      this.held=this.clean(data);
      if(this.held)this.written=raw;
    }catch{/* Free play also works without browser storage. */}
  }
  /** Store the last place on foot. While sailing never persist an interpolated
   * position or the destination dock as if the crossing had finished. */
  save(p:VisitPoint,aboard:boolean){
    if(aboard)return false;
    const safe=this.clean(p);
    if(!safe)return false;
    this.held=safe;
    if(!this.slot)return false;
    const raw=JSON.stringify({v:1,...safe});
    if(raw===this.written)return true;
    try{this.slot.setItem(this.key,raw);this.written=raw;return true;}
    catch{return false;}
  }
  /** A moved piece of furniture or a newly closed door can occupy the
   * checkpoint. Search only nearby, on the same side of walls. Keep other
   * fields intact on fallback, including the location of the player's boat. */
  resolve(valid:Valid,clear:(a:Vec2,b:Vec2)=>boolean):VisitPoint|null{
    const c=this.held;
    if(!c)return null;
    if(valid(c.pos))return c;
    for(let step=1;step<=10;step++)for(let i=0;i<16;i++){
      const angle=tau*i/16;
      const pos={x:c.pos.x+Math.cos(angle)*step*.24,z:c.pos.z+Math.sin(angle)*step*.24};
      if(this.clean({...c,pos})&&valid(pos)&&clear(c.pos,pos))return {...c,pos};
    }
    return null;
  }
}
