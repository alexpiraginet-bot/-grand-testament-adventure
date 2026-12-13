import type {Vec2} from './missions.ts';
import {contact,impact,BODY_RADIUS,type VillagePhysics} from './village-physics.ts';
import {buildingPoint,type Obstacle} from './world-layout.ts';
import {EARTH_HEIGHT} from './interiores-layout.ts';
import {doorPose,localPoint,STEP_RUN,STEP_WIDTH,WALL} from './dwelling-plan.ts';
import {shelf,type Worktop} from './handwork-layout.ts';
import {DebrisField,canSweep,WORKSHOP_HZ} from './handwork-fracture.ts';
import {reach,type Target} from './interactions.ts';

export type Walker={pos:Vec2;heading:number;speed?:number};
export type Point3=Vec2&{y:number};
export const TYPES={
  jar:   {name:'jarro',  radius:.198,foot:.096,height:.394,grip:.166,mass:2.7,bounce:.115,drag:.57},
  basket:{name:'cesto', radius:.226,foot:.159,height:.234,grip:.126,mass:.69,bounce:.17,drag:.64},
  bowl:  {name:'tigela',radius:.171,foot:.081,height:.134,grip:.071,mass:1.0,bounce:.14,drag:.46},
  yarn:  {name:'novelo',radius:.112,foot:.112,height:.224,grip:.112,mass:.39,bounce:.31,drag:.105},
} as const;
export type ItemKind=keyof typeof TYPES;
/** Position is the base of the vessel. Yaw and roll are in radians. */
export type Piece=Point3&{
  id:number; kind:ItemKind; mode:'rest'|'held'|'moving'|'broken'; table:number; slot:number;
  yaw:number; vx:number;vy:number;vz:number; roll:number; rollAxis:number;
  leanX:number;leanZ:number; spinX:number;spinZ:number; normalX:number;normalZ:number;
};
const G=9.81,STEP=1/WORKSHOP_HZ; // At 4 m/s, contact sampling is at most 4 cm apart.
const REFILL=24/STEP;
const clay=(kind:ItemKind)=>kind==='jar'||kind==='bowl';
export type ItemImpact=Point3&{id:number;kind:ItemKind;speed:number;energy:number;broken:boolean};
const sq=(a:Vec2,b:Vec2)=>(a.x-b.x)**2+(a.z-b.z)**2;
const clamp=(x:number,a:number,b:number)=>Math.max(a,Math.min(b,x));
const point=({x,z}:Vec2)=>({x,z});
const heading=(x:number)=>Math.atan2(Math.sin(x),Math.cos(x));
function initial(tables:readonly Worktop[]){
  const items:Piece[]=[];
  const pairs:ItemKind[][]=[['jar','basket'],['bowl','yarn'],['jar','bowl'],['yarn','basket']];
  for(const t of tables)for(const [i,kind] of pairs[t.id%pairs.length].entries()){
    const id=items.length,slot=i*2;
    const {x,y,z}=shelf(t,slot);
    items.push({id,kind,x,y,z,table:t.id,slot,mode:'rest',yaw:t.rot+.23*Math.sin(id*4),
      vx:0,vy:0,vz:0,roll:0,rollAxis:0,leanX:0,leanZ:0,spinX:0,spinZ:0,normalX:0,normalZ:0});
  }
  return items;
}
function still(v:Piece){
  v.mode='rest';
  v.vx=v.vy=v.vz=v.leanX=v.leanZ=v.spinX=v.spinZ=0;
}
export type MoveResult={ok:boolean;note:string;piece?:Piece};
type Floor={x:number;z:number;y:number};

/** A deterministic table-and-floor simulation, independent of draw rate.
 * The delivery jar belongs to the trade ledger, not to this set of movable
 * objects. No workshop action can add items to the bag or award coins.
 */
export class Workshop {
  physics:VillagePhysics;
  tables:Worktop[];
  boxes:Obstacle[];
  items:Piece[];
  held:Piece|null=null;
  private live=new Set<Piece>();
  private flights=new Set<Piece>();
  private returns=new Map<number,number>();
  readonly debris:DebrisField;
  lastImpact:ItemImpact|null=null;
  onImpact?:(event:ItemImpact)=>void;
  private time=0;
  private last:Vec2|null=null;
  private touched=new Set<number>();
  private bystander?: (x:number,z:number,r:number)=>boolean;
  private extraBlocked:(x:number,z:number,r:number)=>boolean=()=>false;
  dirty=false;
  constructor(physics:VillagePhysics,tables:Worktop[]){
    this.physics=physics;this.tables=tables;this.boxes=tables.map(t=>t.box);
    this.items=initial(tables);
    this.debris=new DebrisField(this.floor.bind(this),this.pass.bind(this));
  }
  setBystander(test:(x:number,z:number,r:number)=>boolean){this.bystander=test;}
  setBlocker(blocked:(x:number,z:number,r:number)=>boolean){this.extraBlocked=blocked;}
  get active(){return this.live.size;}
  get pending(){return this.returns.size>0;}
  get broken(){return [...this.returns].map(([id,ticks])=>({id,seconds:ticks*STEP}));}
  blocked(x:number,z:number,r=BODY_RADIUS){
    return this.boxes.some(box=>Math.abs(x-box.x)<1.36&&Math.abs(z-box.z)<1.36&&contact(x,z,box,r));
  }
  ray(a:Point3,b:Point3,r=.12){
    let u=1;
    const x0=Math.min(a.x,b.x)-1.35,x1=Math.max(a.x,b.x)+1.35,z0=Math.min(a.z,b.z)-1.35,z1=Math.max(a.z,b.z)+1.35;
    for(const box of this.boxes){
      if(box.x<x0||box.x>x1||box.z<z0||box.z>z1)continue;
      u=Math.min(u,impact(a,b,box,r));
    }
    return u;
  }
  private floor(x:number,z:number){
    const h=this.physics.at(x,z);
    const earth=h&&localPoint(h.plan,x,z).z<h.partition-WALL/2;
    return this.physics.heightAt(x,z)+(earth?EARTH_HEIGHT:0);
  }
  private dry(x:number,z:number,r:number){
    const f=this.physics;
    return f.terrain.inside(x,z,61)&&f.terrain.heightAt(x,z)>.025&&
      !f.blocked(x,z,r)&&!this.blocked(x,z,r)&&!this.extraBlocked(x,z,r);
  }
  private clear(x:number,z:number,r:number,y:number){
    if(!this.pass(x,z,r,y))return false;
    for(const it of this.items)if(it.mode!=='held'&&it.mode!=='broken'&&it.table<0&&
      (x-it.x)**2+(z-it.z)**2<(r+TYPES[it.kind].radius+.008)**2)return false;
    return true;
  }
  /** The hand-to-floor path is tested as well as the landing. */
  landing(p:Walker):Floor|null{
    if(!this.held)return null;
    const r=TYPES[this.held.kind].radius;
    const {x,z}=p.pos,y=this.floor(x,z);
    for(const turn of [0,.32,-.32,.60,-.60]){
      const a=p.heading+turn;
      const b={x:x+.70*Math.sin(a),z:z-.70*Math.cos(a)};
      const by=this.floor(b.x,b.z);
      if(Math.abs(by-y)>.25||this.bystander?.(b.x,b.z,r+.08)||!this.clear(b.x,b.z,r,by))continue;
      const from={x,z,y:y+.48},to={...b,y:by+.48};
      if(this.physics.ray(from,to,r)<1||this.ray(from,to,r)<1)continue;
      return {...b,y:by};
    }
    return null;
  }
  private launchSpeed(v:Piece,p:Walker){
    return clamp(2.55-.23*TYPES[v.kind].mass+(p.speed??0)*.32,1.8,3.8);
  }
  /** The gesture needs open space. A margin grows towards the landing
   * because passers-by can keep walking during the arc. */
  private clearArc(at:Floor,p:Walker){
    if(!this.bystander||!this.held)return true;
    const length=this.launchSpeed(this.held,p)*1.08,steps=Math.ceil(length/.34);
    const radius=TYPES[this.held.kind].radius;
    for(let i=0;i<=steps;i++){
      const t=i/steps,s=t*length;
      if(this.bystander(at.x+Math.sin(p.heading)*s,at.z-Math.cos(p.heading)*s,radius+.23+t*.36))return false;
    }
    return true;
  }
  private slot(t:Worktop,p:Walker){
    let index=-1,distance=Infinity;
    for(let i=0;i<3;i++){
      if(this.items.some(v=>v.table===t.id&&v.slot===i))continue;
      const d=sq(p.pos,shelf(t,i));
      if(d<distance&&d<=1.58**2){distance=d;index=i;}
    }
    return index;
  }
  targets(p:Walker):Target[]{
    const targets:Target[]=[];
    const add=(id:string,label:string,anchor:Vec2,height:number)=>{
      targets.push({id:'work:'+id,label,anchor:point(anchor),kind:'act',available:true,height});
    };
    if(this.held){
      for(const t of this.tables){
        if(sq(t,p.pos)>2.55**2||this.slot(t,p)<0)continue;
        const q=localPoint(t,p.pos.x,p.pos.z);
        const {hx,hz}=t.box;
        add('table-'+t.id,'Pôr na mesa',buildingPoint(t,clamp(q.x,-hx,hx),clamp(q.z,-hz,hz)),t.y);
      }
      // Preserve a reachable surface in front of the player. E chooses it,
      // while Q can still reach other targets including a door or conversation.
      const at=this.landing(p);
      if(at){
        add('down','Pôr no chão',at,at.y);
        add('loose','Soltar '+TYPES[this.held.kind].name,at,at.y);
        // "down" sorts before "loose" and "toss" at the same anchor, so
        // ordinary use never picks the risky action on the player's behalf.
        if(this.clearArc(at,p))add('toss',clay(this.held.kind)?'Lançar · frágil':'Lançar '+TYPES[this.held.kind].name,at,at.y);
        else add('wait','Espere a passagem',at,at.y);
      }else if(!targets.length)add('space','Procure espaço',p.pos,this.floor(p.pos.x,p.pos.z));
    }else for(const v of this.items){
      if(v.mode!=='rest'||sq(v,p.pos)>1.51**2)continue;
      const y=v.table<0?v.y:this.tables[v.table].y;
      if(v.table<0&&this.ray({...p.pos,y:y+.48},{x:v.x,y:y+.48,z:v.z},.015)<1)continue;
      add('take-'+v.id,'Pegar '+TYPES[v.kind].name,v,y);
    }
    if(!this.held)for(const b of this.debris.breaks){
      if(!canSweep(b)||sq(b,p.pos)>1.51**2)continue;
      if(this.ray({...p.pos,y:b.y+.48},{x:b.x,y:b.y+.48,z:b.z},.015)<1)continue;
      add('sweep-'+b.id,'Recolher cacos',b,b.y);
    }
    return targets;
  }
  use(id:string,p:Walker):MoveResult{
    const fail=(note:string)=>({ok:false,note});
    const target=this.targets(p).find(t=>t.id===id);
    if(!target||!reach(target,{...p,height:this.floor(p.pos.x,p.pos.z)},{
      deepWater:b=>this.physics.terrain.heightAt(b.x,b.z)<0,
      clearLine:(a,b)=>this.physics.clearLine(a,b),
    }).ok)return fail('Aproxime-se e vire-se para o objeto.');
    if(id==='work:wait')return fail('Espere a passagem ou escolha um espaço livre.');
    if(id==='work:space')return fail('Deixe um espaço livre à sua frente para apoiar o objeto.');
    if(id.startsWith('work:sweep-')){
      const n=Number(id.slice(11));
      this.debris.sweep(n);
      this.returns.set(n,Math.min(this.returns.get(n)!,2/STEP));
      this.changed(this.items[n]);
      return {ok:true,note:'Cacos recolhidos. A olaria vai repor a peça.'};
    }
    if(id.startsWith('work:take-')){
      const v=this.items[Number(id.slice(10))];
      v.mode='held';v.table=v.slot=-1;v.normalX=v.normalZ=0;
      this.held=v;this.changed(v);
      const note=clay(v.kind)?'Apoie com cuidado. Se lançar, a peça pode quebrar.':'Leve até uma mesa ou coloque no chão.';
      return {ok:true,note,piece:v};
    }
    const v=this.held;
    if(!v)return fail('Pegue um objeto primeiro.');
    if(id.startsWith('work:table-')){
      const t=this.tables[Number(id.slice(11))],i=this.slot(t,p);
      if(i<0)return fail('Chegue mais perto de um lugar livre na mesa.');
      const a=shelf(t,i);
      v.table=t.id;v.slot=i;v.x=a.x;v.y=a.y;v.z=a.z;v.yaw=t.rot;v.roll=0;
      still(v);
    }else{
      const at=this.landing(p);
      if(!at)return fail('Procure um espaço livre à sua frente.');
      v.x=at.x;v.z=at.z;v.yaw=-p.heading;v.y=at.y;
      if(id==='work:loose'||id==='work:toss'){
        const toss=id==='work:toss',mass=TYPES[v.kind].mass;
        const speed=toss?this.launchSpeed(v,p):clamp(.48+(p.speed??0)*.26,.48,1.7);
        if(toss)this.flights.add(v);
        v.y=Math.max(v.y+.09,this.floor(p.pos.x,p.pos.z)+1.06-TYPES[v.kind].grip);
        v.vx=Math.sin(p.heading)*speed;v.vz=-Math.cos(p.heading)*speed;
        v.vy=toss?3.52-.14*mass:-.12;
        this.wake(v);
      }else{still(v);this.align(v);}
    }
    this.held=null;this.changed(v);
    return {ok:true,note:v.mode==='moving'?'':v.table<0?'Objeto apoiado no chão.':'Objeto sobre a mesa.',piece:v};
  }
  private align(v:Piece){
    const r=TYPES[v.kind].foot;
    const tiltZ=Math.atan2(this.floor(v.x+r,v.z)-this.floor(v.x-r,v.z),2*r);
    const tiltX=-Math.atan2(this.floor(v.x,v.z+r)-this.floor(v.x,v.z-r),2*r);
    // A ball responds to the slope without inheriting the upright pose of
    // a pot. Its orientation is integrated separately from the path length.
    v.normalZ=v.kind==='yarn'?0:tiltZ;
    v.normalX=v.kind==='yarn'?0:tiltX;
    return {x:-Math.sin(tiltZ),z:Math.sin(tiltX)};
  }
  private changed(v:Piece){this.touched.add(v.id);this.dirty=true;}
  private wake(v:Piece){v.mode='moving';this.live.add(v);this.changed(v);}
  private touch(p:Vec2,dt:number){
    const last=this.last;this.last=point(p);
    if(!last||dt<1e-5)return;
    const dx=p.x-last.x,dz=p.z-last.z,len=Math.hypot(dx,dz);
    if(len<.001||len>2.2)return;
    // Walking into a loose object gives it a short push. Loose items never
    // turn a gate or a mission route into a non-traversable obstacle.
    for(const v of this.items){
      if(v.table>=0||v.mode==='held'||v.mode==='broken'||this.flights.has(v)||sq(p,v)>2.82**2)continue;
      if(v.y>this.floor(v.x,v.z)+.4)continue;
      const props=TYPES[v.kind],extent=props.radius+BODY_RADIUS;
      const d=clamp(((v.x-last.x)*dx+(v.z-last.z)*dz)/(len*len),0,1);
      const before=Math.hypot(v.x-last.x,v.z-last.z);
      if(Math.hypot(v.x-last.x-dx*d,v.z-last.z-dz*d)>=extent||d===0||before<.01)continue;
      const x=(v.x-last.x)/before,z=(v.z-last.z)/before;
      const force=clamp((dx*x+dz*z)/dt/(1+.37*props.mass),0,2.4);
      if(v.vx*x+v.vz*z>=force||force<.06)continue;
      v.vx=x*force;v.vz=z*force;this.wake(v);
    }
  }
  step(dt:number,p:Vec2){
    if(!(dt>0)||!Number.isFinite(dt))return;
    const elapsed=Math.min(dt,.32);
    this.touch(p,elapsed);
    if(!this.live.size&&!this.returns.size)return;
    this.time+=elapsed;
    while(this.time+1e-10>=STEP){
      this.time-=STEP;
      if(this.returns.size){
        this.debris.step(STEP);
        for(const [id,ticks] of this.returns){
          if(ticks>1)this.returns.set(id,ticks-1);
          else this.restock(this.items[id]);
        }
      }
      for(const v of this.live)this.advance(v);
    }
  }

  /** The potter reuses a free place on the original worktop. While it was
   * empty a player could have filled all its slots. In that case use the
   * nearest available bench. Two items for three slots guarantee capacity. */
  private reserved(){return new Set(this.items.filter(n=>n.table>=0).map(n=>n.table*3+n.slot));}
  private spare(v:Piece,occupied:Set<number>){
    const home=this.tables[Math.floor(v.id/2)];
    const tables=this.tables.slice().sort((a,b)=>sq(home,a)-sq(home,b)||a.id-b.id);
    const slot=(v.id%2)*2;
    for(const t of tables)for(const i of [slot,1,2-slot]){
      if(occupied.has(t.id*3+i))continue;
      occupied.add(t.id*3+i);
      return {t,i};
    }
    throw new Error('Não há posição livre nas mesas de artesanato.');
  }
  private restock(v:Piece){
    const {t,i}=this.spare(v,this.reserved()),at=shelf(t,i);
    v.table=t.id;v.slot=i;v.x=at.x;v.y=at.y;v.z=at.z;v.yaw=t.rot;
    v.roll=v.rollAxis=v.normalX=v.normalZ=0;
    still(v);this.returns.delete(v.id);this.debris.sweep(v.id);this.changed(v);
  }
  /** Energy thresholds are gameplay tuning for earthenware. A hand-height
   * release on level earth normally survives, a high toss usually does not. */
  private strike(v:Piece,speed:number){
    const kind=v.kind,energy=.5*TYPES[kind].mass*speed**2;
    const broken=kind==='jar'?energy>32.2:kind==='bowl'?energy>12.6:false;
    this.lastImpact={id:v.id,x:v.x,y:v.y,z:v.z,kind,speed,energy,broken};
    if(broken&&clay(kind)){
      this.debris.split(kind,v,speed);
      still(v);v.mode='broken';this.live.delete(v);this.flights.delete(v);this.returns.set(v.id,REFILL);
      this.changed(v);
    }
    this.onImpact?.(this.lastImpact);
    return broken;
  }
  private pass(x:number,z:number,r:number,y:number){
    if(!this.dry(x,z,r)||this.floor(x,z)>y+.095)return false;
    // Dynamic items and doors are advanced by different systems. Reserve
    // the whole swing so a closing leaf can never swallow a resting pot.
    for(const h of this.physics.homesNear({x,z})){
      const q=localPoint(h.plan,x,z);
      const bed=h.fixtures.find(f=>f.kind==='mat');
      if(bed&&Math.abs(q.x-bed.x)<.655+r&&Math.abs(q.z-bed.z)<.89+r)return false;
      const out=q.z-h.plan.d/2;
      if(Math.abs(q.x-h.gate.x)<STEP_WIDTH/2+r&&out>=-r&&out<=h.steps.length*STEP_RUN+r)return false;
      if(Math.abs(q.x-h.gate.x)>2.5||Math.abs(q.z-h.gate.z)>2.5)continue;
      for(let k=0;k<=10;k++)if(contact(x,z,doorPose(h,k/10),r+.12))return false;
    }
    return true;
  }
  /** Estimate the normal from free space only on contact. This also works
   * for a corner, a trunk or a rotated fixture without duplicating any of
   * their colliders. Keep tangential motion on an oblique strike. */
  private move(v:Piece){
    const {radius,bounce}=TYPES[v.kind];
    if(this.flights.has(v)&&this.bystander?.(v.x+.1*v.vx,v.z+.1*v.vz,radius+.17)){
      // New arrivals do not receive momentum. Let the piece fall short.
      v.vx=v.vz=0;return;
    }
    const dx=STEP*v.vx,dz=STEP*v.vz;
    if(!dx&&!dz)return;
    const x=v.x+dx,z=v.z+dz;
    if(this.pass(x,z,radius,v.y)){v.x=x;v.z=z;return;}
    let nx=0,nz=0;
    const probe=Math.hypot(dx,dz)+.018;
    for(let i=0;i<16;i++){
      const c=Math.cos(i*Math.PI/8),s=Math.sin(i*Math.PI/8);
      if(this.pass(x+c*probe,z+s*probe,radius,v.y)){nx+=c;nz+=s;}
    }
    const approach=v.vx*nx+v.vz*nz,d2=nx*nx+nz*nz;
    if(d2>.01&&approach<0){
      const reaction=(1+bounce)*approach/d2;
      v.vx-=reaction*nx;v.vz-=reaction*nz;
    }
    const u=v.x+STEP*v.vx,w=v.z+STEP*v.vz;
    if(this.pass(u,w,radius,v.y)){v.x=u;v.z=w;return;}
    if(this.pass(u,v.z,radius,v.y))v.x=u;else v.vx=0;
    if(this.pass(v.x,w,radius,v.y))v.z=w;else v.vz=0;
  }
  private exchange(v:Piece,other:Piece,lift=0){
    const p=TYPES[v.kind],q=TYPES[other.kind];
    const d=Math.hypot(v.x-other.x,v.z-other.z);
    const nx=d>.00001?(v.x-other.x)/d:1,nz=d>.00001?(v.z-other.z)/d:0;
    const approach=(v.vx-other.vx)*nx+(v.vz-other.vz)*nz;
    const J=(lift-approach-Math.min(0,approach)*Math.min(p.bounce,q.bounce))/(1/p.mass+1/q.mass);
    if(J<=0)return;
    v.vx+=J*nx/p.mass;v.vz+=J*nz/p.mass;
    other.vx-=J*nx/q.mass;other.vz-=J*nz/q.mass;
    this.wake(other);
  }
  private advance(v:Piece){
    const p=TYPES[v.kind],r=p.radius;
    const ground=this.floor(v.x,v.z),on=v.y<=ground+.0005&&v.vy<=0;
    if(on){
      const {x,z}=this.align(v);
      const impulse=G*STEP;
      v.vx+=x*impulse;v.vz+=z*impulse;
      const speed=Math.hypot(v.vx,v.vz);
      const f=speed>0?Math.max(0,1-p.drag*impulse/speed):0;
      v.vx*=f;v.vz*=f;
    }
    const oldX=v.x,oldZ=v.z;
    this.move(v);
    let below:Piece|null=null,top=-Infinity;
    for(const other of this.items){
      if(other===v||other.table>=0||other.mode==='held'||other.mode==='broken'||sq(v,other)>.55**2)continue;
      const props=TYPES[other.kind],distance=Math.sqrt(sq(v,other));
      if(distance>=r+props.radius+.008)continue;
      // A high arc can cross a loose object. If the arc ends on the
      // object, the upper body bounces and the lower one receives a push.
      const lip=other.y+props.height;
      if(this.flights.has(v)&&v.y>=lip-.015){
        if(lip>top){top=lip;below=other;}
        continue;
      }
      if(this.flights.has(other)&&other.y>=v.y+p.height-.015)continue;
      v.x=oldX;v.z=oldZ;
      if(other.y<=v.y+p.height&&v.y<=lip)this.exchange(v,other);
    }
    const floor=Math.max(this.floor(v.x,v.z),top);
    if(on&&Math.abs(floor-ground)<.025)v.y=floor;
    v.vy-=G*STEP;v.y+=v.vy*STEP;
    if(v.y<=floor){
      const impact=Math.max(0,-v.vy);
      v.y=floor;
      if(!below)this.flights.delete(v);
      // Suppress the quiet restitution taps below a 20 cm equivalent fall.
      if(impact>2&&this.strike(v,impact))return;
      if(below)this.exchange(v,below,Math.max(.6,impact*.31));
      v.vy=impact>.45?impact*p.bounce:0;
      if(impact>.45){
        const slip=v.kind==='yarn'?.89:.61;
        v.vx*=slip;v.vz*=slip;
        v.spinX=clamp(v.vz*impact*.62,-1.65,1.65);
        v.spinZ=clamp(-v.vx*impact*.62,-1.65,1.65);
      }
      if(v.kind==='yarn'){
        const dist=Math.hypot(v.x-oldX,v.z-oldZ);
        if(dist>1e-5){v.rollAxis=Math.atan2(v.x-oldX,v.z-oldZ);v.roll=heading(v.roll+dist/r);}
      }
    }
    // Broad-footed vessels rock under a damped restoring torque. A wool
    // ball has no preferred axis and keeps its accumulated rolling angle.
    if(this.flights.has(v)){
      if(v.kind==='yarn'){
        v.rollAxis=Math.atan2(v.vx,v.vz);
        v.roll=heading(v.roll+STEP*Math.hypot(v.vx,v.vz)/r);
      }else{
        const sweep=Math.min(.25,Math.hypot(v.vx,v.vz)*.09);
        const dir=Math.atan2(v.vx,v.vz);
        v.leanX=sweep*Math.cos(dir)*v.vy*.28;
        v.leanZ=-sweep*Math.sin(dir)*v.vy*.28;
      }
    }else if(v.kind!=='yarn'){
      v.spinX-=STEP*(102*v.leanX+10*v.spinX);v.spinZ-=STEP*(102*v.leanZ+10*v.spinZ);
      v.leanX+=STEP*v.spinX;v.leanZ+=STEP*v.spinZ;
    }
    if(!below&&v.y===floor&&v.vy===0&&Math.hypot(v.vx,v.vz)<.011&&Math.hypot(v.leanX,v.leanZ)<.004){
      this.align(v);still(v);this.live.delete(v);this.changed(v);
    }
  }
  encode(){
    const changes:unknown[]=[];
    let occupied:Set<number>|undefined;
    for(const id of this.touched){
      const v=this.items[id];
      if(v.mode==='broken')changes.push([id,'r',this.returns.get(id)]);
      else if(v.mode==='held')changes.push([id,'h']);
      else if(v.table>=0)changes.push([id,'t',v.table,v.slot]);
      else if(this.flights.has(v)&&this.items.some(o=>o!==v&&o.table<0&&o.mode!=='held'&&o.mode!=='broken'&&
        sq(o,v)<(TYPES[o.kind].radius+TYPES[v.kind].radius)**2)){
        // A save cannot flatten two stacked projections onto the same
        // patch of ground. Reserve a spare slot only in this snapshot.
        const {t,i}=this.spare(v,occupied??=this.reserved());
        changes.push([id,'t',t.id,i]);
      }else changes.push([id,'g',v.x,v.z,heading(v.yaw),v.roll,v.rollAxis]);
    }
    return JSON.stringify({version:1,count:this.items.length,changes});
  }
  /** Validate a complete delta in isolation before touching live state.
   * Height, motion, dimensions, money and delivery status are never loaded.
   * A fall in progress resumes asleep on the same supporting surface. */
  restore(raw:string,delivery:boolean){
    if(raw.length>32000)return false;
    const items=initial(this.tables),seen=new Set<number>();
    const returns=new Map<number,number>();
    let held:Piece|null=null;
    try{
      const v=JSON.parse(raw);
      if(v?.version!==1||v.count!==items.length||!Array.isArray(v.changes)||v.changes.length>items.length)return false;
      for(const row of v.changes){
        if(!Array.isArray(row))return false;
        const [id,mode,a,b,yaw,roll,axis]=row;
        if(!Number.isInteger(id)||!items[id]||seen.has(id))return false;
        seen.add(id);
        const item=items[id];
        if(mode==='r'){
          if(row.length!==3||!clay(item.kind)||!Number.isInteger(a)||a<1||a>REFILL)return false;
          item.mode='broken';item.table=item.slot=-1;
          returns.set(id,a);
        }else if(mode==='h'){
          if(row.length!==2||held||delivery)return false;
          item.mode='held';item.table=item.slot=-1;held=item;
        }else if(mode==='t'){
          if(row.length!==4||!Number.isInteger(a)||!this.tables[a]||!Number.isInteger(b)||b<0||b>2)return false;
          const t=this.tables[a],p=shelf(t,b);
          item.table=a;item.slot=b;item.x=p.x;item.y=p.y;item.z=p.z;item.yaw=t.rot;
        }else if(mode==='g'){
          if(row.length!==7||![a,b,yaw,roll,axis].every(Number.isFinite)||!this.physics.terrain.inside(a,b,61)||Math.max(Math.abs(yaw),Math.abs(roll),Math.abs(axis))>Math.PI)return false;
          const y=this.floor(a,b);
          if(!this.pass(a,b,TYPES[item.kind].radius,y))return false;
          item.table=item.slot=-1;item.x=a;item.y=y;item.z=b;item.yaw=yaw;item.roll=roll;item.rollAxis=axis;
          this.align(item);
        }else return false;
      }
    }catch{return false;}
    const occupied=new Set<number>(),loose:Piece[]=[];
    for(const item of items){
      if(item===held||item.mode==='broken')continue;
      if(item.table>=0){
        const id=item.table*3+item.slot;
        if(occupied.has(id))return false;
        occupied.add(id);
      }else{
        if(loose.some(v=>sq(item,v)<(TYPES[v.kind].radius+TYPES[item.kind].radius-.002)**2))return false;
        loose.push(item);
      }
    }
    this.returns=returns;this.debris.breaks.length=0;this.debris.contacts=0;this.flights.clear();this.lastImpact=null;
    this.items=items;this.held=held;this.live.clear();this.dirty=false;this.touched=seen;this.time=0;this.last=null;
    return true;
  }
}
