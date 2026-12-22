import type {Vec2} from './missions.ts';

/** Count possible viewers instead of reserving a slot per item in the
 * whole region. With cells one draw radius wide, any viewer in range must
 * be in the same cell as the item or one of the eight adjacent cells.
 * Take the maximum over all such cells, including empty ones. */
export function nearbyCapacity(items:readonly Vec2[],radius:number){
  const counts=new Map<number,number>(),width=radius+1e-5;
  let maximum=0;
  for(const p of items){
    const u=Math.floor(p.x/width),v=Math.floor(p.z/width);
    for(let i=-1;i<=1;i++)for(let j=-1;j<=1;j++){
      const key=u+i+(v+j)*65536,n=(counts.get(key)??0)+1;
      counts.set(key,n);if(n>maximum)maximum=n;
    }
  }
  return maximum;
}
