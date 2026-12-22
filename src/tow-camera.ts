import type {Vec2} from './missions.ts';

const clamp=(x:number,a:number,b:number)=>Math.min(b,Math.max(a,x));
const smooth=(x:number)=>x*x*(3-2*x);

/** The handle trails *behind* the pivot. Its perspective projection moves
 * out of frame sooner than a mark in the same plane as the swimmer.
 * Translate only the sight line, never the player's yaw or steering. */
export function towView(p:Vec2,q:Vec2|undefined,yaw:number,range:number,hTan:number){
  const width=clamp(hTan,.205,1.55);
  if(!q||!Number.isFinite(yaw+range+width+p.x+p.z+q.x+q.z)||range<=0)return {back:0,side:0};
  const dx=q.x-p.x,dz=q.z-p.z;
  // A single stale point during recovery, a warp or a handoff cannot yank
  // the view toward a different boat.
  if(dx*dx+dz*dz>1.55**2)return {back:0,side:0};
  const s=Math.sin(yaw),c=Math.cos(yaw);
  const across=dx*c+dz*s,behind=dz*c-dx*s;
  const k=smooth(clamp((.7-width)/.24,0,1));
  // Width at the near side of the rope plus play for the floats and wake.
  // Keep the length constant through a full turn instead of breathing
  // with each stroke when the basket alternates between front and back.
  const target=Math.max(range,Math.min(6.18,1.28/width+.26));
  return {side:k*across*(.505+.13*clamp(behind,-1,1)),back:k*(target-range)};
}

export class TowCamera {
  private depth=0;
  private horizontal=0;
  get side(){return this.horizontal;}
  get back(){return this.depth;}
  update(p:Vec2,q:Vec2|undefined,yaw:number,range:number,fov:number,aspect:number,dt:number,allow:boolean){
    if(!allow||!Number.isFinite(dt)||dt<0){
      this.depth=this.horizontal=0;
      return;
    }
    if(dt===0||(!q&&!this.depth&&!this.horizontal))return;
    const target=towView(p,q,yaw,range,Math.tan(fov*Math.PI/360)*aspect);
    const ease=1-Math.exp(-dt*(q?8.8:5.2));
    this.horizontal+=(target.side-this.horizontal)*ease;
    this.depth+=(target.back-this.depth)*ease;
    if(Math.abs(this.horizontal)<.001)this.horizontal=0;
    if(this.depth<.001)this.depth=0;
  }
}
