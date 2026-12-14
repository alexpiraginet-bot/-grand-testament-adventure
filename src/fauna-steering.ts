import type {FaunaTerrain,FaunaAgent,FaunaBlocker,FaunaStepOptions} from './fauna-simulation.ts';
import type {Vec2} from './missions.ts';
import type {Obstacle} from './world-layout.ts';

/** One broadphase lookup per terrestrial body. The largest approved body is
 * 0.91m × 1.15. A larger future asset still gets an exact query. */
export function faunaObstacles(boxes:readonly Obstacle[],trees?:(x:number,z:number,extra:number)=>boolean):FaunaBlocker{
  const cell=8,padding=.15,reach=1.1;
  const key=(i:number,j:number)=>i*65536+j;
  const bounds=boxes.map(b=>{
    const c=Math.cos(b.rot),s=Math.sin(b.rot),hx=b.hx+padding,hz=b.hz+padding;
    const ex=Math.abs(c)*hx+Math.abs(s)*hz,ez=Math.abs(s)*hx+Math.abs(c)*hz;
    return {x:b.x,z:b.z,c,s,hx,hz,ex,ez};
  });
  const grid=new Map<number,typeof bounds>();
  for(const b of bounds){
    for(let i=Math.floor((b.x-b.ex-reach)/cell);i<=Math.floor((b.x+b.ex+reach)/cell);i++){
      for(let j=Math.floor((b.z-b.ez-reach)/cell);j<=Math.floor((b.z+b.ez+reach)/cell);j++){
        const index=key(i,j),bucket=grid.get(index)??[];
        bucket.push(b);grid.set(index,bucket);
      }
    }
  }
  function disc(x:number,z:number,r:number){
    if(trees?.(x,z,padding+r))return true;
    const bucket=r>reach?bounds:grid.get(key(Math.floor(x/cell),Math.floor(z/cell)));
    if(!bucket)return false;
    for(const b of bucket){
      const dx=x-b.x,dz=z-b.z;
      if(Math.abs(dx)>=b.ex+r||Math.abs(dz)>=b.ez+r)continue;
      const u=Math.abs(dx*b.c-dz*b.s)-b.hx,v=Math.abs(dx*b.s+dz*b.c)-b.hz;
      if(u<0&&v<0)return true;
      if(Math.max(0,u)**2+Math.max(0,v)**2<r*r)return true;
    }
    return false;
  }
  return Object.assign((x:number,z:number)=>disc(x,z,0),{disc});
}

const distance=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
const d=Math.SQRT1_2;
const disc=[[0,0],[1,0],[-1,0],[0,1],[0,-1],[d,d],[-d,d],[d,-d],[-d,-d]] as const;

/** Conservative dry support. The town broadphase already includes a small
 * safety margin around walls, posts and trees. Never walk up a cliff or a
 * tilted patch that would lift a hoof far above the surface. */
export function landClear(t:FaunaTerrain,blocked:FaunaBlocker,x:number,z:number,r:number){
  if(blocked.disc?.(x,z,r))return false;
  let low=Infinity,high=-Infinity;
  for(const [dx,dz] of disc){
    const x1=x+dx*r,z1=z+dz*r;
    if(!t.inside(x1,z1,.5)||(!blocked.disc&&blocked(x1,z1)))return false;
    const y=t.heightAt(x1,z1);
    if(!Number.isFinite(y)||y<.25)return false;
    low=Math.min(low,y);high=Math.max(high,y);
  }
  return high-low<=Math.max(.18,r*.9);
}

/** Small local search only for a single guided companion. We aim for the
 * ring of safe positions near the player, never their exact occupied point.
 * No path means wait, even when the player's narrower body could squeeze in. */
function detour(a:FaunaAgent,player:Vec2,t:FaunaTerrain,blocked:FaunaBlocker,spacing:number,herd:readonly FaunaAgent[],occupied?:FaunaStepOptions['occupied']){
  const direct=distance(a,player),stop=Math.min(1,spacing/direct);
  const target={x:player.x+(a.x-player.x)*stop,z:player.z+(a.z-player.z)*stop};
  // Hens attracted by grain can fill the street between a donkey and its
  // guide. Include nearby moving discs when planning, then recheck the
  // spatial index at each simulation step as the animals reposition.
  const others=herd.filter(b=>b!==a&&b.kind!=='fish'&&distance(a,b)<direct+5+a.radius+b.radius);
  function clear(x:number,z:number){
    for(const b of others)if((x-b.x)**2+(z-b.z)**2<(a.radius+b.radius+.03)**2)return false;
    return !occupied?.(x,z,a.radius)&&landClear(t,blocked,x,z,a.radius);
  }
  const stride=a.kind==='donkey'?.57:.4;
  function link(p:Vec2,q:Vec2,sample=.05){
    const n=Math.max(1,Math.ceil(distance(p,q)/sample));
    for(let i=1;i<=n;i++)if(!clear(p.x+(q.x-p.x)*i/n,p.z+(q.z-p.z)*i/n))return false;
    return true;
  }
  if(link(a,target))return [target];
  type Cell=Vec2&{i:number;j:number;cost:number;score:number;previous?:Cell};
  const start={x:a.x,z:a.z,i:0,j:0,cost:0,score:direct};
  const open:Cell[]=[start],costs=new Map([[0,0]]);
  let best:Cell=start;
  for(let budget=128;budget>0&&open.length;budget--){
    let pick=0;
    for(let k=1;k<open.length;k++)if(open[k].score<open[pick].score)pick=k;
    const node=open.splice(pick,1)[0];
    if((costs.get(node.i*256+node.j)??Infinity)<node.cost)continue;
    const length=distance(node,player);
    if(length<distance(best,player))best=node;
    if(length<=spacing+.14){best=node;break;}
    for(let i=node.i-1;i<=node.i+1;i++)for(let j=node.j-1;j<=node.j+1;j++){
      const id=i*256+j,cost=node.cost+Math.hypot(i-node.i,j-node.j)*stride;
      if(cost>direct+4.5||cost>=(costs.get(id)??Infinity))continue;
      const p={x:a.x+i*stride,z:a.z+j*stride};
      if(!link(node,p,.17))continue;
      costs.set(id,cost);
      open.push({...p,i,j,cost,score:cost+distance(p,player)*1.08,previous:node});
    }
  }
  const result:Vec2[]=[];
  for(let n:Cell|undefined=best;n?.previous;n=n.previous)result.push({x:n.x,z:n.z});
  if(result.length===0)return result;
  result.reverse();
  // Smooth only line-of-sight links. Movement below is still swept per tick.
  for(let i=Math.min(8,result.length-1);i>0;i--)if(link(a,result[i])){result.splice(0,i);break;}
  return result;
}

export function leadPoint(a:FaunaAgent,player:Vec2,t:FaunaTerrain,blocked:FaunaBlocker,dt:number,spacing:number,herd:readonly FaunaAgent[],occupied?:FaunaStepOptions['occupied']){
  const c=a.care!;
  c.planIn=Math.max(0,c.planIn-dt);
  while(c.path.length&&distance(a,c.path[0])<.11)c.path.shift();
  if(!c.planIn){
    c.path=detour(a,player,t,blocked,spacing,herd,occupied);
    c.planIn=c.path.length?.28:.75;
  }
  return c.path[0]??null;
}

/** Rig support follows the slope at the animal, in the local forward/right
 * axes. Keep the supplied walk's vertical oscillation and foot rotations. */
export function supportIncline(a:FaunaAgent,t:FaunaTerrain){
  const radius=a.radius*.62;
  const sx=Math.sin(a.heading)*radius,cz=Math.cos(a.heading)*radius;
  const grade=(x:number,z:number)=>{
    const angle=Math.atan2(t.heightAt(a.x+x,a.z+z)-t.heightAt(a.x-x,a.z-z),2*radius);
    return Number.isFinite(angle)?Math.min(.26,Math.max(-.26,angle)):0;
  };
  const tilt=a.incline??={pitch:0,roll:0};
  tilt.pitch=grade(sx,-cz);tilt.roll=grade(cz,sx);
}
