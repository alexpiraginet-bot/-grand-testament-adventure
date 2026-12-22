import type {Vec2} from './missions.ts';
import type {Station} from './market-layout.ts';
import {buildingPoint} from './world-layout.ts';
import {REACH} from './interactions.ts';
import {segmentDistance2,squared,type StreetSpace} from './street-space.ts';

export type WellWalk={well:Station;path:Vec2[];length:number};
type Edge=(a:Vec2,b:Vec2)=>boolean;
type Cell={p:Vec2;i:number;j:number;g:number;score:number;parent:Cell|null};
const RANGE=65,MIN=4,LIMIT=105,LEG=5.5;
const distance=(a:Vec2,b:Vec2)=>Math.sqrt(squared(a,b));
const copy=(p:Vec2)=>({x:p.x,z:p.z});
const valid=(p:Vec2)=>Number.isFinite(p.x)&&Number.isFinite(p.z);
const directions=[[1,0],[0,1],[-1,0],[0,-1],[1,1],[-1,1],[-1,-1],[1,-1]] as const;
const key=(i:number,j:number)=>i+1024*j;

// Keep the look-ahead of a moving guide local even on an open street.
function straight(a:Vec2,b:Vec2,free:Edge){
  const count=Math.max(1,Math.ceil(distance(a,b)/LEG)),path=[a];
  for(let i=1;i<=count;i++){
    const p=i===count?b:{x:a.x+(b.x-a.x)*i/count,z:a.z+(b.z-a.z)*i/count};
    if(!free(path[i-1],p))return null;
    path.push(p);
  }
  return path;
}

// Keep actual turns around walls and people but remove grid oscillation.
function simplify(last:Cell,goal:Vec2,free:Edge){
  const chain=[goal];
  for(let c:Cell|null=last;c;c=c.parent)chain.push(c.p);
  chain.reverse();
  const path=[chain[0]];
  for(let i=0;i<chain.length-1;){
    let j=Math.min(i+8,chain.length-1);
    while(j>i+1&&(squared(chain[i],chain[j])>LEG*LEG||!free(chain[i],chain[j])))j--;
    path.push(chain[j]);i=j;
  }
  return path;
}

// Small, bounded weighted A* for an explicit request, never an NPC update.
function route(start:Vec2,goal:Vec2,free:Edge,budget:{left:number},last:boolean){
  const direct=straight(start,goal,free);
  if(direct)return direct;
  const first:Cell={p:start,i:0,j:0,g:0,score:0,parent:null};
  const open=[first],known=new Map<number,Cell>([[0,first]]);
  // Reserve searches for alternate wells, then spend the remaining allowance
  // on the final candidate instead of stopping in the middle of a long detour.
  const grid=1.05,until=last?0:Math.max(0,budget.left-320);
  while(open.length&&budget.left>until){
    const cur=open.pop()!;
    if(known.get(key(cur.i,cur.j))!==cur)continue;
    budget.left--;
    if(squared(cur.p,goal)<=LEG*LEG&&free(cur.p,goal))return simplify(cur,goal,free);
    for(const [di,dj] of directions){
      const i=cur.i+di,j=cur.j+dj,k=key(i,j);
      const g=cur.g+(di&&dj?Math.SQRT2:1)*grid;
      if(g+1e-6>=(known.get(k)?.g??Infinity))continue;
      const p={x:start.x+i*grid,z:start.z+j*grid},h=distance(p,goal);
      if(g+h>LIMIT||!free(cur.p,p))continue;
      const next={p,i,j,g,score:g+1.22*h,parent:cur};
      known.set(k,next);
      let lo=0,hi=open.length;
      while(lo<hi){
        const m=(lo+hi)>>>1;
        if(open[m].score>next.score)lo=m+1;else hi=m;
      }
      open.splice(lo,0,next);
    }
  }
  return null;
}

const cosine=(a:Vec2,b:Vec2,c:Vec2)=>
  ((b.x-a.x)*(c.x-b.x)+(b.z-a.z)*(c.z-b.z))/(distance(a,b)*distance(b,c));

// If the only free side would lead back into the follower, approach the
// bucket from further out in the square. Reject a hairpin at either turn.
function finish(path:Vec2[],ends:Vec2[],rot:number,free:Edge){
  const goal=path[path.length-1],before=path[path.length-2];
  ends.sort((a,b)=>cosine(before,goal,b)-cosine(before,goal,a));
  if(cosine(before,goal,ends[0])>=-.5)return [...path,ends[0]];
  const frame={...goal,rot};
  for(let i=path.length-2;i>=Math.max(0,path.length-4);i--){
    const prev=path[i];
    for(const z of [1.35,1.85,.85,2.35])for(const x of [0,.38,-.38]){
      const bend=buildingPoint(frame,x,z),d=squared(prev,bend);
      if(d<.64||d>LEG*LEG||cosine(prev,bend,goal)<-.5||
        i&&cosine(path[i-1],prev,bend)<-.5)continue;
      const end=ends.find(p=>cosine(bend,goal,p)>=-.5);
      if(end&&free(prev,bend)&&free(bend,goal))return [...path.slice(0,i+1),bend,goal,end];
    }
  }
  return null;
}

/** The neighbour walks past the water interaction point, then steps to the
 * side. A player following about 1.6 m behind can reach the bucket directly.
 * avoid returns true for a swept segment occupied by a third party. */
export function wellWalk(start:Vec2,market:readonly Station[],space:StreetSpace,avoid?:Edge):WellWalk|null{
  if(!valid(start)||!space.clear(start,start,true)||avoid?.(start,start))return null;
  const wells=market.filter(s=>s.kind==='well'&&squared(start,s)>=MIN*MIN&&squared(start,s)<=RANGE*RANGE)
    .sort((a,b)=>squared(start,a)-squared(start,b)||a.id-b.id);
  if(!wells.length)return null;
  const merchants=market.flatMap(s=>s.merchant&&squared(start,s.merchant)<(LIMIT+1)**2?[s.merchant]:[]);
  // Cross reservations for the story and other walking routes, never a wall.
  // The neighbour has to go back over exactly the same ground after helping.
  const free:Edge=(a,b)=>space.clear(a,b,true)&&space.clear(b,a,true)&&
    !merchants.some(m=>segmentDistance2(m,a,b)<.74**2)&&!avoid?.(a,b);
  const budget={left:720};
  for(const well of wells){
    const point=well.approach;
    if(!valid(point)||!Number.isFinite(well.y+well.rot)||squared(point,well)>3**2||
      !free(point,point)||Math.abs(space.height(point)-well.y)>REACH.rise)continue;
    // A stall opposite the well may reserve one side, while a customer
    // occupies the other. Step slightly farther into the square if needed,
    // keeping the original interaction point and both approaches clear.
    const frame={...point,rot:well.rot};
    for(const offset of [0,.32,.53]){
      const goal=offset?buildingPoint(frame,0,offset):copy(point);
      if(offset&&(!free(point,goal)||Math.abs(space.height(goal)-well.y)>REACH.rise))continue;
      const side:Vec2[]=[];
      for(const sign of [1,-1]){
        for(const [x,z] of [[1.65,-.18],[1.43,-.08],[1.8,-.24],[1.55,.12],
          [1.38,-.30],[1.4,.2],[1.77,-.48],[1.65,.24],[1.5,.2],[1.7,.2]]){
          const p=buildingPoint(frame,sign*x,z+offset);
          if(squared(start,p)>RANGE*RANGE||!space.clear(p,p)||avoid?.(p,p)||
            !free(goal,p)||offset&&!free(point,p))continue;
          side.push(p);break;
        }
      }
      if(!side.length)continue;
      const approach=route(copy(start),goal,free,budget,well===wells.at(-1));
      if(!approach)break;
      const path=finish(approach,side,well.rot,free);
      if(!path)continue;
      let length=0;
      for(let i=1;i<path.length;i++)length+=distance(path[i-1],path[i]);
      if(length>=MIN&&length<=LIMIT)return {well,path,length};
    }
  }
  return null;
}
