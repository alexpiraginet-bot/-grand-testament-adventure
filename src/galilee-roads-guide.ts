import type {Vec2} from './missions.ts';
import {distance,floorAt} from './cartography.ts';
import {canWalk,footpath,WalkingGuide,REAR_APPROACH,WALK_LIMITS,type Footpath,type WalkMesh} from './cartography-route.ts';
import {roadSection,type GalileeRoad} from './galilee-roads.ts';

const copy=(p:Vec2)=>({x:p.x,z:p.z});
const valid=(p:Vec2)=>Number.isFinite(p.x)&&Number.isFinite(p.z);
const empty=():Footpath=>({points:[],gate:null,visits:0});

/** The regional centre lines have already been walked in both directions.
 * Spend the frame budget only on the unsurveyed approaches to either end.
 * A locked door at the origin ends this journey at its handle. */
function* join(env:WalkMesh,p:Vec2,road:Vec2[],dest:Vec2):Generator<void,Footpath>{
  const entry=road[0],exit=road.at(-1)!;
  const first=yield* footpath(env,p,entry);
  if(first.gate!==null||!first.points.length)return first;
  // A blocked object can have an alternative approach. That is fine for a
  // goal, but never splice across a gap to an inaccessible road entrance.
  if(distance(first.points.at(-1)!,entry)>.03)return empty();
  yield;
  const last=yield* footpath(env,exit,dest);
  if(!last.points.length)return empty();
  const points:Vec2[]=[copy(p)];
  for(const line of [first.points,road,last.points])
    for(const q of line)if(distance(points.at(-1)!,q)>1e-6)points.push(q);
  return {...last,points,visits:first.visits+last.visits};
}

// Restrict progress to the next few metres. Adjacent switchbacks or a later
// return to the same square cannot advance the cursor across an unseen leg.
function closest(p:Vec2,line:Vec2[]){
  let at=0,point=line[0],gap=distance(p,point),ahead=0;
  for(let i=1;i<line.length&&ahead<14;i++){
    const a=line[i-1],b=line[i],dx=b.x-a.x,dz=b.z-a.z;
    const u=Math.max(0,Math.min(1,((p.x-a.x)*dx+(p.z-a.z)*dz)/(dx*dx+dz*dz||1)));
    const q={x:a.x+dx*u,z:a.z+dz*u},d=distance(p,q);
    if(d<gap){at=i-1;point=q;gap=d;}
    ahead+=Math.hypot(dx,dz);
  }
  return {at,point,gap};
}

/** Same polling interface as WalkingGuide. A remote pin without two viable
 * walking approaches stays on the compass, with no autopilot permission. */
export class RegionalGuide {
  private env:WalkMesh;
  private roads:readonly GalileeRoad[];
  private local:WalkingGuide;
  private near=false;
  private job:ReturnType<typeof join>|null=null;
  private result=empty();
  private origin:Vec2|null=null;
  private mark:Vec2|null=null;
  private last:Vec2|null=null;
  private gates:{id:number;open:boolean}[]=[];
  private checkAt=0;

  constructor(env:WalkMesh,roads:readonly GalileeRoad[]){
    this.env=env;this.roads=roads;this.local=new WalkingGuide(env);
  }
  get points(){return this.near?this.local.points:this.result.points;}
  get pending(){return this.near?this.local.pending:!!this.job;}
  get gate(){return this.near?this.local.gate:this.result.gate;}
  get hint(){
    if(this.near)return this.local.hint;
    const end=this.points.at(-1);
    if(!end||!this.last||this.gate===null||distance(end,this.last)>=(this.result.rear ? REAR_APPROACH : 1.25))return null;
    return this.result.close?'Feche a porta':'Abra a porta';
  }
  get usable(){return !this.pending&&this.points.length>=2&&!this.hint;}

  private begin(p:Vec2,dest:Vec2|null,now:number){
    this.local.sync(p,null,now);
    this.job=null;this.result=empty();this.gates=[];
    this.origin=copy(p);this.last=copy(p);this.mark=dest&&copy(dest);this.checkAt=0;
    this.near=false;
    if(!dest)return;
    const span=distance(p,dest);
    // Keep door-to-door trips local. When already beside a mapped lane,
    // prefer its known bends over searching hundreds of metres of alleys.
    const road=span<=96?[]:roadSection(this.roads,p,dest);
    if(span<=WALK_LIMITS.radius){
      const approach=road.length?distance(p,road[0])+distance(road.at(-1)!,dest):Infinity;
      if(approach>20||road.reduce((d,q,i)=>i?d+distance(road[i-1],q):d,approach)>span*1.4){
        this.near=true;this.local.sync(p,dest,now);return;
      }
    }
    if(!road.length)return;
    if(this.env.gateOpen)for(const point of [p,dest]){
      const home=floorAt(point,this.env.homes??[]);
      if(home)this.gates.push({id:home.id,open:this.env.gateOpen(home.id)});
    }
    this.job=join(this.env,this.origin,road,this.mark!);
  }

  sync(p:Vec2,dest:Vec2|null,now:number){
    if(!dest||!valid(p)||!valid(dest)||distance(p,dest)<.18){
      if(this.mark)this.begin(p,null,now);
      return;
    }
    if(!this.mark||!this.origin||distance(dest,this.mark)>.01||
      this.last&&distance(p,this.last)>7||this.gates.some(g=>this.env.gateOpen?.(g.id)!==g.open)){
      this.begin(p,dest,now);return;
    }
    this.last=copy(p);
    if(this.near){
      if(distance(p,dest)>WALK_LIMITS.radius)this.begin(p,dest,now);
      else this.local.sync(p,dest,now);
      return;
    }
    if(now<this.checkAt)return;
    this.checkAt=now+175;
    if(!this.points.length){
      if(distance(p,this.origin)>(this.pending?7:4))this.begin(p,dest,now);
      return;
    }
    if(this.result.rear&&this.points.length===1&&!this.hint){this.begin(p,dest,now);return;}
    const {at,point,gap}=closest(p,this.points);
    if(gap>2.25||gap>.1&&!canWalk(this.env,p,point)){
      this.begin(p,dest,now);return;
    }
    if(distance(point,this.points[0])>.6){
      const cut=at+1+(distance(point,this.points[at+1])<1e-6?1:0);
      this.result.points=[point,...this.points.slice(cut)];
    }
  }

  advance(ms=3,clock=()=>performance.now()){
    if(this.near)return this.local.advance(ms,clock);
    if(!this.job)return false;
    const until=clock()+ms;
    do{
      const step=this.job.next();
      if(step.done){
        this.result=step.value;this.job=null;return true;
      }
    }while(clock()<until);
    return false;
  }
}
