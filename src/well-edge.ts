import type {Vec2} from './missions.ts';
import type {Drive,Walker} from './traversal.ts';
import type {Station} from './market-layout.ts';
import {buildingPoint,type Obstacle} from './world-layout.ts';
import {localPoint} from './dwelling-plan.ts';
import {REACH} from './interactions.ts';
import {BODY_RADIUS,contact} from './village-physics.ts';
import {npcCrossesBox} from './npc-navigation.ts';
import {segmentDistance2,squared} from './street-space.ts';
import {approachStep,startApproach,type Approach} from './pat-approach.ts';

type Clear=(p:Vec2,q:Vec2)=>boolean;
type Side=1|-1;
export type WellPlan=Approach&{station:Station;goal:Vec2;side:Side};

const EDGE=1.185;
const distance=(a:Vec2,b:Vec2)=>Math.sqrt(squared(a,b));
const heading=(s:Station,side:Side)=>-s.rot-(side<0?Math.PI:0);

// MarketPlay measures the player's reach from the nearest point on the
// stone, not from the centre of the bucket. Keep the same limit on bends.
function near(s:Station,p:Vec2){
  const b=s.colliders[0];
  if(s.kind!=='well'||!b||!Number.isFinite(s.y+s.rot+s.x+s.z+p.x+p.z))return false;
  const q=localPoint(b,p.x,p.z);
  return Math.hypot(Math.max(0,Math.abs(q.x)-b.hx),Math.max(0,Math.abs(q.z)-b.hz))<=REACH.act+1e-8;
}

// Exact swept disc against a post or the masonry. At a rounded corner a
// stationary player can be inside a square-expanded box and still be legal.
// For disjoint segments the minimum is at an endpoint of at least one edge.
function passes(p:Vec2,q:Vec2,b:Obstacle,margin:number){
  if(!npcCrossesBox(p,q,b,BODY_RADIUS+margin))return true;
  if(contact(p.x,p.z,b,BODY_RADIUS)||contact(q.x,q.z,b,BODY_RADIUS))return false;
  if(p===q)return true;
  if(npcCrossesBox(p,q,b,0))return false;
  for(const x of [-b.hx,b.hx])for(const z of [-b.hz,b.hz]){
    const c=buildingPoint(b,x,z);
    const min=Math.min((BODY_RADIUS+margin)**2,squared(p,c),squared(q,c));
    if(segmentDistance2(c,p,q)<min-1e-10)return false;
  }
  return true;
}

function open(s:Station,p:Vec2,q:Vec2,clear:Clear,tracking=false){
  for(const b of s.colliders)if(!passes(p,q,b,tracking ? .008 : .012))return false;
  return clear(p,q);
}

// A small visibility graph around the actual posts and the four corners,
// only for indirect approaches. Cost is in walked metres. Prefer fewer
// changes of direction when the difference is less than a footstep.
function around(s:Station,start:Vec2,goals:Vec2[],clear:Clear,wide=false){
  const points=[start,...goals];
  const add=(x:number,z:number)=>{
    const p=buildingPoint(s,x,z);
    if(open(s,p,p,clear))points.push(p);
  };
  for(const i of [1,-1]){
    add(1.3*i,0);
    if(wide){add(1.9*i,0);add(0,1.96*i);}
    for(const j of [1,-1]){
      add(1.22*i,1.19*j);add(1.045*i,1.19*j);add(1.185*i,.998*j);
      if(wide){
        // A wall can squeeze the last few centimetres past a post. Try
        // hugging the masonry as well as bending out around a bystander.
        add(1.145*i,.935*j);add(1.30*i,.40*j);add(1.6*i,.232*j);
        add(1.62*i,1.7*j);add(.69*i,1.85*j);add(1.85*i,.61*j);
      }
    }
  }
  const cost=points.map(()=>Infinity),parent=points.map(()=>-1),closed=points.map(()=>false);
  const estimate=points.map(p=>Math.min(...goals.map(q=>distance(p,q))));
  cost[0]=0;
  while(true){
    let i=-1,best=6.3;
    for(let j=0;j<points.length;j++){
      const lower=cost[j]+estimate[j];
      if(!closed[j]&&lower<best){i=j;best=lower;}
    }
    if(i<0)return null;
    if(i>0&&i<=goals.length){
      const path:Vec2[]=[];
      for(;i>=0;i=parent[i])path.push(points[i]);
      return path.reverse();
    }
    closed[i]=true;
    for(let j=1;j<points.length;j++){
      if(closed[j])continue;
      const total=cost[i]+distance(points[i],points[j])+.03;
      if(total>=cost[j]||total+estimate[j]>=6.3||!open(s,points[i],points[j],clear))continue;
      cost[j]=total;parent[j]=i;
    }
  }
}

/** Plan once when using a reachable well. clear must sweep dry ground, the
 * village and all other actors, including a guide waiting by the well. */
export function wellEdge(hero:Vec2,s:Station,clear:Clear):WellPlan|null{
  if(!near(s,hero)||!open(s,hero,hero,clear))return null;
  const start={x:hero.x,z:hero.z};
  const front=buildingPoint(s,0,EDGE),back=buildingPoint(s,0,-EDGE);
  const goals=[front,back].filter(p=>open(s,p,p,clear))
    .sort((a,b)=>squared(a,start)-squared(b,start));
  if(!goals.length)return null;
  const direct=goals.find(p=>open(s,start,p,clear));
  const path=direct?[start,direct]:
    around(s,start,goals,clear)??around(s,start,goals,clear,true);
  if(!path)return null;
  const goal=path.at(-1)!,side=goal===front?1:-1;
  return {...startApproach(path,heading(s,side)),station:s,goal,side};
}

/** Supply this drive to the same Traversal controller used on foot.
 * Null ends assistance. Only 'arrived' permits grabbing the rope. */
export function wellStep(plan:WellPlan,hero:Walker,dt:number,clear:Clear):Drive|null{
  const s=plan.station;
  return approachStep(plan,hero,dt,(p,q,tracking)=>open(s,p,q,clear,tracking),
    ()=>wellEdge(hero.pos,s,clear),()=>near(s,hero.pos)&&heading(s,plan.side)===plan.heading&&
      squared(buildingPoint(s,0,plan.side*EDGE),plan.goal)<1e-10);
}
