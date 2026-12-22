import type {Vec2} from './missions.ts';
import type {Terrain} from './terrain.ts';
import catalogue from './data/galilee-roads-r17.json' with {type:'json'};

export type GalileeRoad={id:string;from:string;to:string;width:number;points:Vec2[]};

/** Decoding only. tools/galilee_roads.mjs already sampled the regional DEM,
 * chose gradients and rounded bends. The world without the optional regional
 * field must not show trails over its unloaded scenery. */
export function galileeRoads(terrain:Terrain):GalileeRoad[]{
  if(terrain.extent!==30720)return [];
  return catalogue.trails.map(r=>({
    id:r.id,from:r.from,to:r.to,width:r.width,points:r.points.map(([x,z])=>({x,z})),
  }));
}

const dist=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
type Line={
  road:GalileeRoad;at:Float64Array;length:number;
  x0:number;z0:number;x1:number;z1:number;
};
type Network={edges:Line[];links:Map<string,Line[]>};
type Marker={edge:Line;pos:Vec2;along:number};
const networks=new WeakMap<readonly GalileeRoad[],Network>();

// Reuse arc lengths and junction adjacency for route updates while travelling.
// The source polylines stay in world metres and are never cut or reversed.
function network(roads:readonly GalileeRoad[]):Network{
  const cached=networks.get(roads);
  if(cached)return cached;
  const links=new Map<string,Line[]>(),edges:Line[]=[];
  for(const road of roads){
    const {points}=road,at=new Float64Array(points.length);
    let x0=Infinity,z0=Infinity,x1=-Infinity,z1=-Infinity;
    for(let i=0;i<points.length;i++){
      const p=points[i];
      x0=Math.min(x0,p.x);x1=Math.max(x1,p.x);
      z0=Math.min(z0,p.z);z1=Math.max(z1,p.z);
      if(i)at[i]=at[i-1]+dist(points[i-1],p);
    }
    const length=at[at.length-1];
    if(!Number.isFinite(length)||length<=0)continue;
    const edge={road,at,length,x0,z0,x1,z1};
    edges.push(edge);
    for(const id of [road.from,road.to]){
      const list=links.get(id);
      if(list)list.push(edge);else links.set(id,[edge]);
    }
  }
  const result={edges,links};
  networks.set(roads,result);
  return result;
}

// Snap to the actual line, including the interior of long straight sections.
// The limits of the village-scale pedestrian solver are also a useful bound
// on the off-road approach. Remote pins stay compass bearings.
const REACH=720;
function nearest(edges:Line[],p:Vec2){
  let best:Marker|null=null,r2=REACH*REACH;
  for(const edge of edges){
    const dx=Math.max(0,edge.x0-p.x,p.x-edge.x1),dz=Math.max(0,edge.z0-p.z,p.z-edge.z1);
    if(dx*dx+dz*dz>r2)continue;
    const {points}=edge.road;
    for(let i=1;i<points.length;i++){
      const a=points[i-1],b=points[i],vx=b.x-a.x,vz=b.z-a.z,l2=vx*vx+vz*vz;
      if(!l2)continue;
      const u=Math.max(0,Math.min(1,((p.x-a.x)*vx+(p.z-a.z)*vz)/l2));
      const x=a.x+vx*u,z=a.z+vz*u,d2=(p.x-x)**2+(p.z-z)**2;
      if(d2>r2)continue;
      const along=edge.at[i-1]+u*(edge.at[i]-edge.at[i-1]);
      best={edge,pos:{x,z},along};r2=d2;
    }
  }
  return best;
}

/** Only the connected section between the two projections. Returning an
 * empty array here is essential. A compass bearing across the lake must
 * never be mistaken for a connected walking route by RegionalGuide. */
export function roadSection(roads:readonly GalileeRoad[],from:Vec2,to:Vec2):Vec2[]{
  const {edges,links}=network(roads);
  const a=nearest(edges,from),b=nearest(edges,to);
  if(!a||!b)return [];
  const cost=new Map<string,number>(),parent=new Map<string,Line>();
  const queue=new Set<string>();
  const reach=(id:string,c:number,by?:Line)=>{
    if(c>=(cost.get(id)??Infinity))return;
    cost.set(id,c);queue.add(id);
    if(by)parent.set(id,by);
  };
  const opposite=(edge:Line,id:string)=>id===edge.road.from?edge.road.to:edge.road.from;
  reach(a.edge.road.from,a.along);
  reach(a.edge.road.to,a.edge.length-a.along);
  let finish:string|null=null;
  let best=a.edge===b.edge?Math.abs(a.along-b.along):Infinity;
  // One search visits at most the number of named road junctions. The
  // thousands of sample points are not vertices of the routing graph.
  while(queue.size){
    let id:string|null=null,price=best;
    for(const node of queue){
      const v=cost.get(node)!;
      if(v<price){price=v;id=node;}
    }
    if(id===null)break;
    queue.delete(id);
    const end=price+(id===b.edge.road.from?b.along:id===b.edge.road.to?b.edge.length-b.along:Infinity);
    if(end<best){best=end;finish=id;}
    for(const edge of links.get(id)??[])reach(opposite(edge,id),price+edge.length,edge);
  }
  if(!Number.isFinite(best))return [];
  const path:Vec2[]=[];
  const append=(p:Vec2)=>{
    if(!path.length||dist(path[path.length-1],p)>1e-6)path.push({x:p.x,z:p.z});
  };
  const trim=(edge:Line,x:number,y:number)=>{
    const {points}=edge.road;
    if(x<y){
      for(let i=0;i<points.length;i++)if(edge.at[i]>x&&edge.at[i]<=y)append(points[i]);
    }else{
      for(let i=points.length-1;i>=0;i--)if(edge.at[i]<x&&edge.at[i]>=y)append(points[i]);
    }
  };
  const atNode=(edge:Line,id:string)=>id===edge.road.from?0:edge.length;
  append(a.pos);
  if(finish===null)trim(a.edge,a.along,b.along);
  else{
    const via:Line[]=[];
    let node=finish;
    while(parent.has(node)){
      const edge=parent.get(node)!;
      via.push(edge);node=opposite(edge,node);
    }
    trim(a.edge,a.along,atNode(a.edge,node));
    for(let i=via.length-1;i>=0;i--){
      const edge=via[i],next=opposite(edge,node);
      trim(edge,atNode(edge,node),atNode(edge,next));node=next;
    }
    trim(b.edge,atNode(b.edge,node),b.along);
  }
  append(b.pos);
  return path;
}

/** A regional walking suggestion for a map. Start and end are always present.
 * The legs from the pins to the road are bearings, not permission to bypass
 * walls. Detailed travel through a town is resolved by cartography-route.ts. */
export function shortestRoadPath(roads:readonly GalileeRoad[],from:Vec2,to:Vec2):Vec2[]{
  const path=roadSection(roads,from,to);
  if(!path.length)return [{...from},{...to}];
  const a=dist(from,path[0]),b=dist(to,path.at(-1)!);
  if(a+b>=dist(from,to))return [{...from},{...to}];
  if(a>1e-6)path.unshift({...from});else path[0]={...from};
  if(b>1e-6)path.push({...to});else path[path.length-1]={...to};
  return path;
}
