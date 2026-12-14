import type RAPIER from '@dimforge/rapier3d-compat';
import {GOODS,wallMask,freeMask} from './materials.ts';
import type {Vec2} from '../missions.ts';
import type {Obstacle} from '../world-layout.ts';

export type Point=Vec2&{y:number};
export type Rotation=Point&{w:number};
export type Kit={engine:typeof RAPIER;world:RAPIER.World};
export type Kind='basket'|'coil'|'jar'|'pitcher'|'bread'|'fruit'|'grain'|'fish'|'bench'|'stall'|'amphora'|'stone';
export type Pose={position:Point;rotation:Rotation};
export type PropSpec={
  id:string;kind:Kind;center:Point;half:Point;angle?:number;
  /** Authored obstacle to replace when this piece leaves its original footprint. */
  box?:Obstacle;
  paint?:(pose:Pose)=>void;
};
export type Prop=PropSpec&Pose&{body?:RAPIER.RigidBody;carried?:boolean;changed:boolean;settled:boolean};
export const ENTER=12,LEAVE=20;
const key=(i:number,j:number)=>i+65536*j;
const cell=(p:Vec2)=>key(Math.floor(p.x/ENTER),Math.floor(p.z/ENTER));
export const distance2=(p:Vec2,q:Vec2)=>(q.x-p.x)**2+(q.z-p.z)**2;
export const yaw=(angle:number):Rotation=>({x:0,y:Math.sin(angle/2),z:0,w:Math.cos(angle/2)});
export const anchored=(p:PropSpec)=>p.kind==='stall'||p.kind==='amphora';

function shape(R:typeof RAPIER,p:Prop){
  const {x,y,z}=p.half;
  if(p.kind==='bench'||p.kind==='stall')return R.ColliderDesc.cuboid(x,y,z);
  // Real reedwork has facets and a narrower foot. A perfect analytical
  // cylinder kept rolling at 15 cm/s on a dead level quay.
  const rings=p.kind==='basket'?[[.69,-1],[1,1]]:
    p.kind==='jar'||p.kind==='pitcher'||p.kind==='amphora'?[[.47,-1],[.96,-.23],[1,.22],[.47,1]]:
    [[.83,-1],[1,1]];
  const vertices:number[]=[];
  for(const [r,h] of rings)for(let i=0;i<12;i++){
    const a=i*Math.PI/6;
    vertices.push(x*r*Math.cos(a),y*h,z*r*Math.sin(a));
  }
  return R.ColliderDesc.convexHull(new Float32Array(vertices))??R.ColliderDesc.cuboid(x,y,z);
}

/** Only dormant placements have grid entries. Moving objects are a small
 * independent list, so carrying something between cells cannot duplicate it. */
export class PropPool {
  readonly limit:number;
  onMove?:(p:Prop)=>void;
  readonly current=new Map<string,Prop>();
  readonly all=new Map<string,Prop>();
  readonly authored=new Set<Obstacle>();
  private cells=new Map<number,Set<Prop>>();
  private kit:Kit;
  private previous:Vec2={x:Infinity,z:Infinity};
  private dirty=false;
  private inserting=false;
  private awake:Prop[]=[];
  private primed=new Set<Prop>();
  private suspended=new WeakMap<Prop,{v:Point;w:Point}>();
  constructor(kit:Kit,mobile=false){this.kit=kit;this.limit=mobile?32:96;}

  add(spec:PropSpec){
    if(this.all.has(spec.id))throw new Error('Duplicate placement '+spec.id);
    const item:Prop={...spec,position:{...spec.center},rotation:yaw(spec.angle??0),changed:false,settled:true};
    if(item.box)this.authored.add(item.box);
    this.all.set(item.id,item);
    this.store(item);
    return item;
  }
  private store(p:Prop){
    const k=cell(p.position);
    let row=this.cells.get(k);
    if(!row)this.cells.set(k,row=new Set());
    row.add(p);this.dirty=true;
  }

  private enter(p:Prop){
    const {world,engine:R}=this.kit;
    const {x,y,z}=p.position;
    const desc=anchored(p)?R.RigidBodyDesc.fixed():R.RigidBodyDesc.dynamic().setCanSleep(true)
      .setGravityScale(0).setSleeping(true).setCcdEnabled(true).setLinearDamping(.14).setAngularDamping(.82);
    p.body=world.createRigidBody(desc.setTranslation(x,y,z).setRotation(p.rotation));
    const m=GOODS[p.kind];
    world.createCollider(shape(R,p).setFriction(m.friction).setRestitution(m.bounce)
      .setMass(m.mass).setCollisionGroups(wallMask),p.body);
    if(!anchored(p)){
      this.primed.add(p);p.body.sleep();
      const pending=this.suspended.get(p);
      if(pending){
        this.suspended.delete(p);
        this.activate(p);
        p.body.setLinvel(pending.v,true);p.body.setAngvel(pending.w,true);
      }
    }
    this.current.set(p.id,p);this.inserting=true;
  }

  private leave(p:Prop){
    this.sync(p);
    if(!p.settled)this.suspended.set(p,{v:p.body!.linvel(),w:p.body!.angvel()});
    this.primed.delete(p);
    this.kit.world.removeRigidBody(p.body!);
    p.body=undefined;p.settled=true;
    this.current.delete(p.id);
    this.store(p);
  }

  focus(at:Vec2,afloat?:(p:Prop)=>boolean){
    const moved=this.previous.x!==at.x||this.previous.z!==at.z;
    for(const p of this.current.values()){
      if(p.carried||(!moved&&!this.dirty&&p.settled))continue;
      const r2=distance2(at,p.position);
      if(r2<=LEAVE*LEAVE)continue;
      // Do not freeze a visible throw in mid-air at the edge of the pool.
      // Let it land first. A distant travel cut may suspend and later
      // resume the motion at the last exact transform and velocity.
      if(!p.settled&&r2<(LEAVE*2)**2&&!afloat?.(p))continue;
      this.leave(p);
    }
    if(!moved&&!this.dirty)return;
    this.previous.x=at.x;this.previous.z=at.z;
    this.dirty=false;
    for(let j=Math.floor((at.z-ENTER)/ENTER);j<=Math.floor((at.z+ENTER)/ENTER);j++)
      for(let i=Math.floor((at.x-ENTER)/ENTER);i<=Math.floor((at.x+ENTER)/ENTER);i++){
        const row=this.cells.get(key(i,j));
        if(!row)continue;
        for(const p of row)if(distance2(at,p.position)<=ENTER*ENTER){row.delete(p);this.enter(p);}
      }
  }

  /** Insertion of a collider wakes its body on the first solver tick,
   * even if created asleep. Hold its weight until the first real contact.
   * A resting placement must never creep downhill just by entering range. */
  get dormant(){
    if(this.inserting)return false;
    for(const p of this.current.values()){
      if(anchored(p))continue;
      if(!this.primed.has(p)||p.carried||!p.body!.isSleeping())return false;
    }
    return true;
  }
  settleNew(){
    this.inserting=false;
    for(const p of this.primed){
      const body=p.body!;
      if(p.carried||body.isSleeping())continue;
      const v=body.linvel(),w=body.angvel();
      if(v.x*v.x+v.y*v.y+v.z*v.z+w.x*w.x+w.y*w.y+w.z*w.z>1e-7){
        this.activate(p);
      }else body.sleep();
    }
  }
  activate(p:Prop){
    if(!p.body||anchored(p))return;
    if(this.primed.delete(p)){
      p.body.collider(0).setCollisionGroups(freeMask);
      p.body.setGravityScale(1,true);
    }
    p.body.wakeUp();p.settled=false;
  }

  /** Rapier may wake adjacent sleeping bodies as a whole contact island.
   * Admit nearest contacts first and enforce the ceiling after each tick. */
  budget(){
    if(this.current.size<=this.limit)return;
    const list=this.awake;
    list.length=0;
    for(const p of this.current.values())if(p.body!.isDynamic()&&!p.body!.isSleeping())list.push(p);
    if(list.length<=this.limit)return;
    list.sort((a,b)=>distance2(this.previous,a.position)-distance2(this.previous,b.position)||
      (a.id<b.id?-1:1));
    for(let i=this.limit;i<list.length;i++)list[i].body!.sleep();
  }
  private sync(p:Prop){
    const body=p.body!;
    if(p.carried||anchored(p))return;
    const asleep=body.isSleeping();
    if(p.settled&&asleep)return;
    p.position=body.translation();p.rotation=body.rotation();
    if(asleep&&!p.settled)this.dirty=true;
    p.settled=asleep;p.changed=true;
    this.onMove?.(p);
    p.paint?.(p);
  }
  syncFrame(){for(const p of this.current.values())this.sync(p);}
  nearby(){
    return Array.from(this.current.values(),p=>({id:p.id,kind:p.kind,position:{...p.position},
      rotation:{...p.rotation},half:p.half,mass:GOODS[p.kind].mass,carried:!!p.carried,changed:p.changed,sleeping:p.body!.isSleeping(),dynamic:p.body!.isDynamic()}));
  }
}
