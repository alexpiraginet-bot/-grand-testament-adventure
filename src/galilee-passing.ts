import type {Vec2} from './missions.ts';
import type {CruiseMove} from './galilee-cruise.ts';
import {PEDESTRIAN_RADIUS} from './street-space.ts';

const separation=PEDESTRIAN_RADIUS+.26;
const distance=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
const sq=(a:Vec2,b:Vec2)=>(a.x-b.x)**2+(a.z-b.z)**2;
type Node={point:Vec2;column:number;row:number;score:number;from?:Node};

/** Search only when blocked by people. Try the pedestrian's left and right
 * before a wider turn. Rejoin the same road a few metres ahead, preserving
 * all remote waypoints. All candidates and the actual walk go through move().
 * The search does not mutate the player, move anyone aside or open doors. */
export function passingPath(start:Vec2,path:readonly Vec2[],next:number,near:readonly Vec2[],move:CruiseMove){
  const people=near.filter(p=>sq(p,start)<7**2);
  if(!people.some(p=>sq(p,start)<1.08**2))return;
  let end=start,join=next,along=0;
  // Prefer a little space for the return turn. An occupied destination
  // is never substituted, even if its street is otherwise clear.
  for(let i=next;i<path.length&&along<4.6&&i<next+20;i++){
    const target=path[i],gap=distance(target,end);
    if(gap<=1e-6){join=i+1;continue;}
    const length=Math.min(gap,4.6-along);
    end={x:end.x+(target.x-end.x)*length/gap,z:end.z+(target.z-end.z)*length/gap};
    along+=length;join=length===gap?i+1:i;
  }
  const length=distance(start,end);
  if(length<.22||length<along*.55||people.some(p=>sq(end,p)<(separation+.025)**2))return;
  const dx=(end.x-start.x)/length,dz=(end.z-start.z)/length;
  // Do not plan through a body between samples. If a contact already
  // exists, allow only steps which increase that distance.
  let samples=0;
  function clear(a:Vec2,b:Vec2){
    const vx=b.x-a.x,vz=b.z-a.z,dd=vx*vx+vz*vz;
    if(dd<1e-10)return true;
    for(const person of people){
      const x=person.x-a.x,z=person.z-a.z;
      const k=Math.max(0,Math.min(1,(x*vx+z*vz)/dd));
      if((x-vx*k)**2+(z-vz*k)**2+1e-7<Math.min(x*x+z*z,(separation+.045)**2))return false;
    }
    if(++samples>180)return false;
    const landed=move(a,vx,vz);
    return sq(landed,b)<1e-9;
  }
  // Search a small oriented grid. Opening a node never advances the actual
  // character. A fixed work limit bounds the cost at a packed market.
  const cols=Math.max(2,Math.ceil(length/.32));
  const key=(x:number,y:number)=>x*32+y;
  const first:Node={point:start,column:0,row:0,score:0};
  const frontier=[first],seen=new Map([[key(0,0),0]]);
  for(let attempts=0;frontier.length&&attempts<90&&samples<168;attempts++){
    let best=0,minimum=Infinity;
    for(let i=0;i<frontier.length;i++){
      const value=frontier[i].score+1.22*distance(frontier[i].point,end);
      if(value<minimum){minimum=value;best=i;}
    }
    const n=frontier[best];
    frontier[best]=frontier[frontier.length-1];frontier.pop();
    if(n.score>seen.get(key(n.column,n.row))!)continue;
    if(n.from&&clear(n.point,end)){
      const points=[end];
      // Remove redundant grid corners after testing the entire shortcut.
      let at:Node|undefined=n;
      while(at?.from){
        const via:Node=at.from;
        if(!clear(via.point,points[0]))points.unshift(at.point);
        at=via;
      }
      if(points.length===1)return;
      return {points,join};
    }
    for(const step of [1,0,-1])for(const side of [0,1,-1]){
      const column=n.column+step,row=n.row+side;
      if(!step&&!side||column< -4||column>cols||Math.abs(row)>7)continue;
      const u=column*length/cols,v=row*.32;
      const point={x:start.x+dx*u-dz*v,z:start.z+dz*u+dx*v};
      const score=n.score+distance(n.point,point),id=key(column,row);
      if((seen.get(id)??Infinity)<=score+1e-6||!clear(n.point,point))continue;
      seen.set(id,score);
      frontier.push({point,column,row,score,from:n});
    }
  }
}
