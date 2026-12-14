import type {Vec2} from '../missions.ts';
import type {Target} from '../interactions.ts';
import {GOODS,CARRY_KG} from './materials.ts';
import {distance2,yaw,type PropPool,type Point,type Prop,type Pose,type Rotation} from './props.ts';
import type {ItemKind} from '../handwork-physics.ts';

type Walker={pos:Vec2;heading:number};
type Lift={item:Prop;start:Pose;elapsed:number;lower?:Point};
export type Grip={kind:ItemKind;radius:number;toss?:number};
export type HandSpace={
  support:(x:number,z:number,ceiling:number)=>number;
  clip:(start:Point,goal:Point,p:Prop)=>Point;
  clear?:(from:Point,to:Point,r:number)=>boolean;
};
export const THROW_HOLD=.38;
const LIFT=.335,LOWER=.28;
const sat=(x:number)=>Math.max(0,Math.min(1,x));
const ease=(t:number)=>t*t*(3-2*t);
const forward=(at:Vec2,dir:number,d:number,y:number):Point=>
  ({x:at.x+Math.sin(dir)*d,y,z:at.z-Math.cos(dir)*d});
function turn(a:Rotation,b:Rotation,t:number):Rotation{
  const sign=a.x*b.x+a.y*b.y+a.z*b.z+a.w*b.w<0?-1:1;
  const u=sign*t,v=1-t;
  const x=v*a.x+u*b.x,y=v*a.y+u*b.y,z=v*a.z+u*b.z,w=v*a.w+u*b.w;
  const length=Math.hypot(x,y,z,w);
  return {x:x/length,y:y/length,z:z/length,w:w/length};
}

/** Uses the existing action receiver, including Q/secondary focus. A tap
 * sets the object down and a deliberate hold releases an underhand toss.
 * The contact handoff uses the last rendered point, never the old spawn. */
export class Handling {
  private props:PropPool;
  private load?:Lift;
  private heldFor:number|null=null;
  private followThrough=0;
  private lastGrip?:Grip;
  space?:HandSpace;
  onRelease?:(toss:boolean)=>void;
  constructor(props:PropPool){this.props=props;}
  get item(){return this.load?.item;}
  get carrying(){return !!this.load;}
  get ready(){return !!this.load&&this.load.elapsed>=LIFT&&!this.load.lower;}
  get grip():Grip|undefined{
    const p=this.item;
    if(!p)return this.followThrough>0&&this.lastGrip?{...this.lastGrip,toss:1-this.followThrough/.21}:undefined;
    return {kind:p.kind==='stone'?'yarn':p.kind==='jar'||p.kind==='pitcher'?'jar':'basket',radius:p.half.x};
  }
  diagnostics(){return {held:this.item?.id??null,ready:this.ready,lowering:!!this.load?.lower,
    mass:this.item?GOODS[this.item.kind].mass:null,charge:this.heldFor,follow:this.followThrough};}
  targets(actor:Walker,y:number):Target[]{
    const list:Target[]=[];
    if(this.load){
      if(!this.ready)return list;
      const tap=this.heldFor===null?'Pousar':this.heldFor<THROW_HOLD?'Segure para lançar':'Solte para lançar';
      const act=(id:string,label:string):Target=>({id:'prop:'+id,label,kind:'act',anchor:{...actor.pos},available:true,height:y});
      list.push(act('place',tap));
      if(this.heldFor===null)list.push(act('throw','Arremessar'));
      return list;
    }
    if(this.followThrough>0)return list;
    for(const p of this.props.current.values()){
      const m=GOODS[p.kind],at=p.position;
      if(m.mass>CARRY_KG||distance2(at,actor.pos)>1.5**2||at.y-y>1.52||at.y-y<-.47)continue;
      if(!p.settled){
        const v=p.body!.linvel();
        if(Math.hypot(v.x,v.y,v.z)>1.5)continue;
      }
      // A tray on top of a reachable table uses the standing floor for
      // the HUD reach test. The actual hand target still includes its Y.
      const dx=actor.pos.x-at.x,dz=actor.pos.z-at.z;
      const scale=Math.min(1,(p.half.x+.04)/Math.max(.001,Math.hypot(dx,dz)));
      list.push({id:'prop:take:'+p.id,label:'Pegar '+m.name,kind:'act',anchor:{x:at.x,z:at.z},
        sight:{x:at.x+dx*scale,z:at.z+dz*scale},height:y,available:true});
    }
    return list;
  }

  use(id:string,actor:Walker,y:number,down:boolean){
    if(id.startsWith('prop:take:')&&!this.load&&this.targets(actor,y).some(t=>t.id===id)){
      const p=this.props.current.get(id.slice(10))!;
      const from={...actor.pos,y:y+1.19};
      if(this.space?.clear&&!this.space.clear(from,p.position,.012))return false;
      this.load={item:p,start:{position:p.position,rotation:p.rotation},elapsed:0};
      p.carried=true;
      p.body!.sleep();p.body!.setEnabled(false);
      this.props.onMove?.(p);
      return true;
    }
    if(!this.ready||this.heldFor!==null)return false;
    if(id==='prop:throw')return this.release(actor,true);
    if(id!=='prop:place')return false;
    if(down){this.heldFor=0;return true;}
    return this.lower(actor,y);
  }

  cancelPress(){this.heldFor=null;}
  button(actor:Walker,y:number,dt:number,down:boolean){
    if(this.heldFor===null||!this.ready)return;
    if(down){this.heldFor+=dt;return;}
    const toss=this.heldFor>=THROW_HOLD;
    this.heldFor=null;
    if(toss)this.release(actor,true);else this.lower(actor,y);
  }

  private lower(actor:Walker,y:number){
    const load=this.load!,p=load.item;
    const goal=forward(actor.pos,actor.heading,.57+p.half.x,y);
    const floor=this.space?.support(goal.x,goal.z,y+1.08)??y;
    // On a high lip lower to hand reach, then let gravity take over.
    goal.y=Math.max(y-.14,Math.min(y+1.08,floor))+p.half.y+.048;
    load.lower=this.space?.clip(p.position,goal,p)??goal;
    load.start={position:p.position,rotation:p.rotation};load.elapsed=0;
    return true;
  }

  private release(actor:Walker,toss:boolean){
    const p=this.item;if(!p)return false;
    const body=p.body!,stone=p.kind==='stone',mass=GOODS[p.kind].mass;
    const speed=toss?(stone?11.8:6.4-.43*mass):0;
    const lift=toss?(stone?.98:2.85-.16*mass):0;
    if(toss){this.lastGrip=this.grip;this.followThrough=.21;}
    p.carried=false;
    body.setTranslation(p.position,false);body.setRotation(p.rotation,false);body.setEnabled(true);
    this.props.activate(p);
    const s=Math.sin(actor.heading),c=Math.cos(actor.heading);
    body.setLinvel({x:s*speed,y:lift,z:-c*speed},true);
    const roll=toss?(stone?.4:2.72):0;
    body.setAngvel({x:-c*roll,y:toss?(stone?21:1.04):0,z:-s*roll},true);
    this.load=undefined;this.heldFor=null;
    this.props.onMove?.(p);
    this.onRelease?.(toss);
    return true;
  }

  /** Follow the native rig after animation, including during a slow frame. */
  follow(dt:number,actor:Walker,y:number,hand:Point|null,wet=false){
    this.followThrough=Math.max(0,this.followThrough-dt);
    const load=this.load;
    if(!load||!(dt>0))return;
    if(wet){this.release(actor,false);return;}
    load.elapsed+=dt;
    const p=load.item,source=load.start;
    const t=ease(sat(load.elapsed/(load.lower?LOWER:LIFT)));
    const target=load.lower??hand??forward(actor.pos,actor.heading,.43,y+1.045);
    const a=source.position;
    const goal={x:a.x+(target.x-a.x)*t,y:a.y+(target.y-a.y)*t+.082*Math.sin(t*Math.PI),z:a.z+(target.z-a.z)*t};
    if(this.space&&!load.lower&&t>=1){
      const chest={...actor.pos,y:y+1.12};
      p.position=this.space.clip(chest,goal,p);
    }else p.position=goal;
    p.rotation=turn(source.rotation,yaw(-actor.heading),t);
    p.paint?.(p);
    if(load.lower&&t>=1)this.release(actor,false);
  }
}
