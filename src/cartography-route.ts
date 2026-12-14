// Read-only footpaths on the live collision grid. A compass mark may be
// anywhere on the regional map, but the solver is deliberately village-scale.
import type {Vec2} from './missions.ts';
import {doorPose,localPoint,type Dwelling} from './dwelling-plan.ts';
import {buildingPoint} from './world-layout.ts';
import {distance,doorPin,floorAt} from './cartography.ts';

export type WalkMesh={
  blocked:(x:number,z:number)=>boolean;
  clearLine?:(a:Vec2,b:Vec2)=>boolean;
  heightAt?:(x:number,z:number)=>number;
  homes?:readonly Dwelling[];
  gateOpen?:(id:number)=>boolean;
};
export type Footpath={points:Vec2[];gate:number|null;visits:number;close?:boolean;rear?:boolean};
// A normal porch can be approached from the street. In the pocket an
// earlier cue also disables guided walking before the pull is reachable.
export const REAR_APPROACH=.62;
export const WALK_LIMITS={radius:720,nodes:7600,sample:.092,step:.255} as const;
const copy=(p:Vec2)=>({x:p.x,z:p.z});
const valid=(p:Vec2)=>Number.isFinite(p.x)&&Number.isFinite(p.z);

/** The swept player already includes the body radius in blocked(). Check
 * intermediate heights as in VillagePhysics.move, including at the quay. */
export function canWalk(env:WalkMesh,a:Vec2,b:Vec2){
  if(!valid(a)||!valid(b))return false;
  const n=Math.max(1,Math.ceil(distance(a,b)/WALK_LIMITS.sample));
  if(n>Math.ceil(WALK_LIMITS.radius/WALK_LIMITS.sample))return false;
  let last:number|undefined;
  for(let i=0;i<=n;i++){
    const x=a.x+(b.x-a.x)*i/n,z=a.z+(b.z-a.z)*i/n;
    if(env.blocked(x,z))return false;
    if(env.heightAt){
      const h=env.heightAt(x,z);
      if(!Number.isFinite(h)||last!==undefined&&Math.abs(h-last)>WALK_LIMITS.step)return false;
      last=h;
    }
  }
  return true;
}

/** Choose a standable approach to an object, staying in the right room.
 * An item at the centre of a millstone cannot be stood on. */
function approach(env:WalkMesh,point:Vec2,home:Dwelling|undefined){
  if(!env.blocked(point.x,point.z))return point;
  for(const r of [.42,.71,.85,1.05,1.25])for(let i=0;i<16;i++){
    const a=i*Math.PI/8,p={x:point.x+Math.cos(a)*r,z:point.z+Math.sin(a)*r};
    if(!env.blocked(p.x,p.z)&&floorAt(p,env.homes??[])===home)return p;
  }
  return null;
}

const insideHandle=(h:Dwelling)=>buildingPoint(h.plan,h.gate.x+.84,h.gate.z-1.28);
function goal(env:WalkMesh,start:Vec2,end:Vec2){
  const a=floorAt(start,env.homes??[]),b=floorAt(end,env.homes??[]);
  if(env.gateOpen&&a!==b){
    // The leaf swings inwards. Stop within reach of the handle, but clear
    // of its swept volume, so the player can actually open it from inside.
    if(a&&!env.gateOpen(a.id))return {gate:a.id,end:insideHandle(a)};
    if(b&&!env.gateOpen(b.id))return {gate:b.id,end:doorPin(b)};
  }
  // A work surface is a destination, not a legal foot position. Check
  // reachable cells on *every* side before committing to an approach. An
  // otherwise free spot can be in the pocket behind an open door leaf.
  if(b&&b.fixtures.some(f=>distance(buildingPoint(b.plan,f.x,f.z),end)<.03)){
    return {gate:null,end,fixture:b};
  }
  return {gate:null,end:approach(env,end,b)};
}

type Cell=Vec2&{i:number;j:number;g:number;f:number;parent:Cell|null};
function push(heap:Cell[],next:Cell){
  let i=heap.length;
  while(i>0){
    const p=(i-1)>>1;
    if(heap[p].f<=next.f)break;
    heap[i]=heap[p];i=p;
  }
  heap[i]=next;
}
function pop(heap:Cell[]){
  const top=heap[0],last=heap.pop()!;
  if(!heap.length)return top;
  let i=0;
  while(i*2+1<heap.length){
    let child=i*2+1;
    if(child+1<heap.length&&heap[child+1].f<heap[child].f)child++;
    if(heap[child].f>=last.f)break;
    heap[i]=heap[child];i=child;
  }
  heap[i]=last;return top;
}

// A key is local to the search. The visited cap prevents either coordinate
// ever reaching +/- 8192. No grid proportional to the whole world is allocated.
const key=(i:number,j:number)=>i+j*16384;
const directions=[[1,0],[0,1],[-1,0],[0,-1],[1,1],[1,-1],[-1,1],[-1,-1]];

/** Merge a staircase only where the full shortcut has player clearance.
 * Bound each shortcut so a long route can be refined over multiple frames. */
function* smooth(env:WalkMesh,last:Cell,end:Vec2){
  const raw=[copy(end)];
  for(let c:Cell|null=last;c;c=c.parent)raw.push(copy(c));
  raw.reverse();
  const result=[raw[0]];
  let i=0;
  while(i<raw.length-1){
    let j=i+1,limit=Math.min(i+20,raw.length-1);
    // Try one long shortcut first. On a bend, bisect and keep the last
    // verified point instead of testing an ever-growing prefix of the path.
    let test=limit;
    while(j<limit){
      if(canWalk(env,raw[i],raw[test]))j=test;
      else limit=test-1;
      test=Math.ceil((j+limit)/2);
      yield;
    }
    if(distance(result.at(-1)!,raw[j])>.001)result.push(raw[j]);
    i=j;yield;
  }
  return result;
}

/** Weighted A* for one stretch. Interior searches are aligned with the
 * dwelling and bounded by its walls. No need to search the surrounding
 * countryside because a swinging door leaf cut off a small alcove. */
function* leg(env:WalkMesh,start:Vec2,end:Vec2,budget:number,scope?:Dwelling,fixture?:Dwelling):Generator<void,Footpath>{
  let visits=0;
  const gate=null;
  const failure=():Footpath=>({points:[],gate,visits});
  const length=distance(start,end);
  if(length<.03)return {points:[copy(end)],gate,visits};
  if(length<20&&canWalk(env,start,end))return {points:[copy(start),copy(end)],gate,visits};
  const step=scope ? .205 : length<=12 ? .412 : length<=80 ? .636 : 1.02;
  const angle=scope?.plan.rot??0,c=Math.cos(angle)*step,s=Math.sin(angle)*step;
  const local=scope?localPoint(scope.plan,start.x,start.z):null;
  const heap:Cell[]=[{...copy(start),i:0,j:0,g:0,f:0,parent:null}];
  const best=new Map<number,number>([[0,0]]),closed=new Set<number>();
  const limit=Math.max(0,Math.min(WALK_LIMITS.nodes,Math.floor(budget)));
  while(heap.length&&visits<limit){
    const current=pop(heap),address=key(current.i,current.j);
    if(closed.has(address)||current.g>best.get(address)!)continue;
    visits++;closed.add(address);
    if(fixture&&distance(current,end)<1.29&&floorAt(current,[fixture])&&
        (!env.clearLine||env.clearLine(current,end))){
      const points=yield* smooth(env,current,current);
      return {points,gate,visits};
    }
    if(distance(current,end)<step*1.75&&canWalk(env,current,end)){
      const points=yield* smooth(env,current,end);
      return {points,gate,visits};
    }
    for(const [dx,dz] of directions){
      const i=current.i+dx,j=current.j+dz,k=key(i,j);
      if(closed.has(k))continue;
      const g=current.g+(dx&&dz?Math.SQRT2:1)*step;
      if(g>length*1.8+38||g>=(best.get(k)??Infinity)-1e-7)continue;
      if(local&&scope){
        const x=local.x+i*step,z=local.z+j*step;
        if(Math.abs(x)>scope.plan.w/2||z < -scope.plan.d/2||z>scope.plan.d/2+.7)continue;
      }
      const p={x:start.x+i*c+j*s,z:start.z-i*s+j*c};
      if(env.blocked(p.x,p.z)){closed.add(k);continue;}
      if(!canWalk(env,current,p))continue;
      best.set(k,g);
      const dx2=end.x-p.x,dz2=end.z-p.z;
      const x=Math.abs(dx2*c-dz2*s)/step,z=Math.abs(dx2*s+dz2*c)/step;
      const h=Math.max(x,z)+(Math.SQRT2-1)*Math.min(x,z);
      push(heap,{...p,i,j,g,f:g+h*1.34,parent:current});
    }
    // The caller also controls the wall-time budget, including on phones.
    if(visits%4===0)yield;
  }
  return failure();
}

/** Connect interiors via their actual entrance. Long outdoor legs stay on
 * a coarser metre grid, even when aiming for a small jar in a distant home.
 * All legs share the same visit budget and the same cancellable generator. */
export function* footpath(env:WalkMesh,start:Vec2,target:Vec2,budget:number=WALK_LIMITS.nodes):Generator<void,Footpath>{
  let visits=0;
  const failure=():Footpath=>({points:[],gate:null,visits});
  if(!valid(start)||!valid(target)||distance(start,target)>WALK_LIMITS.radius||env.blocked(start.x,start.z))return failure();
  const {end,gate,fixture}=goal(env,start,target);
  if(!end)return failure();
  const a=floorAt(start,env.homes??[]),b=floorAt(end,env.homes??[]);
  const via:Vec2[]=[];
  if(a!==b){
    if(a)via.push(doorPin(a));
    if(b)via.push(doorPin(b));
  }
  via.push(end);
  const points:Vec2[]=[];
  const limit=Math.max(0,Math.min(WALK_LIMITS.nodes,Math.floor(budget)));
  let from=start;
  for(const to of via){
    const last=to===end,inside=last?b:from===start?a:undefined;
    const segment=yield* leg(env,from,to,limit-visits,inside,last?fixture:undefined);
    visits+=segment.visits;
    if(!segment.points.length){
      if(visits>=limit)return failure();
      // An inward-opening leaf can separate the walker from the street.
      // Approach the pull on its back, on the safe side of the sweep.
      // This is the reverse of the small-courtyard furniture case below.
      // The player operates the leaf and the original pin survives both
      // changes of door state. Never splice a path through a closed door.
      if(a&&from===start&&inside===a&&env.gateOpen?.(a.id)){
        const leaf=doorPose(a,1);
        if(localPoint(leaf,start.x,start.z).z<0){
          const stand=buildingPoint(leaf,0,-.47);
          const pull=buildingPoint(leaf,leaf.hx*.66,-.15);
          if(!env.blocked(stand.x,stand.z)&&(!env.clearLine||env.clearLine(stand,pull))){
            // If already beside the pull, keep the body's exact position.
            if(distance(start,stand)<.03&&(!env.clearLine||env.clearLine(start,pull)))
              return {points:[copy(start)],gate:a.id,close:true,rear:true,visits};
            const back=yield* leg(env,start,stand,limit-visits,a);
            visits+=back.visits;
            if(back.points.length)return {points:back.points,gate:a.id,close:true,rear:true,visits};
          }
        }
      }
      if(!last||!fixture||!env.gateOpen?.(fixture.id)||visits>=limit)return failure();
      // A few small courtyards have a recess behind the opened leaf.
      // First stand in reach of the handle, on the safe side of its swing.
      const edge=yield* leg(env,from,insideHandle(fixture),limit-visits,fixture);
      visits+=edge.visits;
      if(!edge.points.length)return failure();
      points.push(...edge.points.slice(points.length?1:0));
      return {points,gate:fixture.id,close:true,visits};
    }
    points.push(...segment.points.slice(points.length?1:0));
    from=to;
  }
  return {points,gate,visits};
}

function nearestLeg(p:Vec2,line:readonly Vec2[]){
  let best=Infinity,first=0,nearest:Vec2|null=null;
  for(let i=0;i<line.length-1;i++){
    const a=line[i],b=line[i+1],dx=b.x-a.x,dz=b.z-a.z;
    const u=Math.max(0,Math.min(1,((p.x-a.x)*dx+(p.z-a.z)*dz)/(dx*dx+dz*dz||1)));
    const q={x:a.x+dx*u,z:a.z+dz*u},d=distance(q,p);
    if(d<best){best=d;first=i;nearest=q;}
  }
  return {best,first,nearest};
}

/** A single replaceable job. Poll with the latest mark, never with a saved
 * player object. Arrival, deselection and teleport all release the heap. */
export class WalkingGuide {
  private env:WalkMesh;
  private job:ReturnType<typeof footpath>|null=null;
  private path:Vec2[]=[];
  private anchor:Vec2|null=null;
  private mark:Vec2|null=null;
  private gates:{id:number;open:boolean}[]=[];
  private waitAt:number|null=null;
  private close=false;
  private rear=false;
  private last:Vec2|null=null;
  private nextCheck=0;
  constructor(env:WalkMesh){this.env=env;}
  get pending(){return !!this.job;}
  get points(){return this.path;}
  get gate(){return this.waitAt;}
  get hint(){
    const end=this.path.at(-1);
    if(this.waitAt===null||!this.last||!end||distance(end,this.last)>=(this.rear ? REAR_APPROACH : 1.25))return null;
    return this.close?'Feche a porta':'Abra a porta';
  }
  private begin(p:Vec2,dest:Vec2|null){
    this.path=[];this.waitAt=null;this.rear=false;this.mark=dest&&copy(dest);
    this.gates=[];this.anchor=copy(p);this.nextCheck=0;this.last=copy(p);
    this.job=null;
    if(!dest||distance(p,dest)>WALK_LIMITS.radius)return;
    for(const q of [p,dest]){
      const h=floorAt(q,this.env.homes??[]);
      if(h&&this.env.gateOpen)this.gates.push({id:h.id,open:this.env.gateOpen(h.id)});
    }
    this.job=footpath(this.env,this.anchor,this.mark!);
  }
  sync(p:Vec2,dest:Vec2|null,now:number){
    if(!dest||!valid(p)||!valid(dest)||distance(p,dest)<.18){
      if(this.mark)this.begin(p,null);
      return;
    }
    if(!this.mark||distance(this.mark,dest)>.01||!this.anchor||
        this.gates.some(g=>this.env.gateOpen?.(g.id)!==g.open)){
      this.begin(p,dest);return;
    }
    if(this.last&&distance(this.last,p)>7){this.begin(p,dest);return;}
    this.last=copy(p);
    if(now<this.nextCheck)return;
    this.nextCheck=now+175;
    if(!this.path.length){
      if(distance(p,this.anchor)>(this.pending?7:4))this.begin(p,dest);
      return;
    }
    // One point was enough while the walker stood at the pull. If
    // they back into the recess, restore the walking leg and its arrow.
    if(this.rear&&this.path.length===1&&!this.hint){this.begin(p,dest);return;}
    const {best,nearest,first}=nearestLeg(p,this.path);
    // Two parallel alleys may be closer than the off-route tolerance.
    // Never jump the route to the other side of a wall in between them.
    if(nearest&&(best>2.25||best>.1&&!canWalk(this.env,p,nearest))){this.begin(p,dest);return;}
    if(nearest&&distance(nearest,this.path[0])>.6)this.path=[nearest,...this.path.slice(first+1)];
    const next=this.path[1];
    if(next&&!canWalk(this.env,this.path[0],next))this.begin(p,dest);
  }
  /** Advance a bounded chunk and report whether a result became available. */
  advance(ms=3,clock=()=>performance.now()){
    if(!this.job)return false;
    const until=clock()+ms;
    do{
      const result=this.job.next();
      if(result.done){
        this.path=result.value.points;this.waitAt=result.value.gate;this.close=!!result.value.close;
        this.rear=!!result.value.rear;this.job=null;return true;
      }
    }while(clock()<until);
    return false;
  }
}
