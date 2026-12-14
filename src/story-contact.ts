import type {Vec2} from './missions.ts';
import type {StreetBump} from './street-contact.ts';
import {npcCanTraverse,type NpcGround} from './npc-navigation.ts';

export type Guest={pos:Vec2;heading:number;speed:number;reason:string;canStep?:(a:Vec2,b:Vec2)=>boolean};
type Step={nav:Guest;elapsed:number;from:Vec2;to:Vec2};
type Reserved=(nav:Guest,x:number,z:number)=>boolean;
const distance=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
const TIME=.63;

/** The story cast has independent trails and stop radii. Give the actual
 * actor a short, swept sidestep, then hand navigation back to the trail.
 * Neither the roster nor the scripted meeting marker moves. */
export class StoryContact {
  private world:NpcGround;
  private reserved:Reserved;
  private step?:Step;
  private last?:Guest;
  private quiet=0;
  count=0;
  constructor(world:NpcGround,reserved:Reserved){this.world=world;this.reserved=reserved;}
  tick(dt:number,hero:Vec2){
    this.quiet=Math.max(0,this.quiet-dt);
    if(this.last&&distance(hero,this.last.pos)>1.48)this.last=undefined;
  }
  // Each actor must check the same ground that admitted its start point.
  // At the waterline the DEM and its tessellated mesh can differ by mm.
  private valid(nav:Guest,from:Vec2,to:Vec2){
    return nav.canStep?.(from,to)??npcCanTraverse(this.world,from,to);
  }
  brush(nav:Guest,name:string,p:Vec2,feet:number,vx:number,vz:number,radius:number):StreetBump|null{
    if(this.quiet||this.step||this.last===nav)return null;
    const x=nav.pos.x-p.x,z=nav.pos.z-p.z,d=Math.hypot(x,z);
    if(d>radius+.425||d<.01)return null;
    const speed=Math.hypot(vx,vz);
    if(speed<.24||(vx*x+vz*z)<.32*d*speed||Math.abs(this.world.heightAt(nav.pos.x,nav.pos.z)-feet)>.56)return null;
    if(this.world.segmentBlocked?.(p,nav.pos,.015))return null;
    const ux=vx/speed,uz=vz/speed,side:1|-1=x*uz-z*ux>0?1:-1;
    let chosen=side;
    // Favour the open shoulder, then the other side, then a shorter
    // backwards step. A wall or wet sand may rule out all three.
    const from={...nav.pos};
    for(const [lateral,back] of [[.82,.28],[.69,.05],[.41,.38],[.28,.13],[.09,.24]]){
      for(const sign of [side,-side] as const){
        const to={x:from.x+ux*back+uz*lateral*sign,z:from.z+uz*back-ux*lateral*sign};
        if(distance(to,p)<d||!this.valid(nav,from,to))continue;
        if([.25,.5,.75,1].some(t=>this.reserved(nav,from.x+(to.x-from.x)*t,from.z+(to.z-from.z)*t)))continue;
        this.step={nav,elapsed:0,from,to};chosen=sign===1?1:-1;break;
      }
      if(this.step)break;
    }
    this.count++;this.last=nav;this.quiet=3.85;
    const line='Desculpe o esbarrão.',reply=this.step?'Tudo bem. Pode passar.':'Perdão, o caminho é estreito.';
    return {id:-1,speaker:name,line,reply,message:line+'  ·  '+name+' — '+reply,side:chosen,strength:Math.min(1,.26+speed*.15)};
  }
  advance(nav:Guest,dt:number,hero:Vec2){
    const step=this.step;
    if(!step||step.nav!==nav||!(dt>0))return false;
    step.elapsed+=Math.min(.05,dt);
    const t=Math.min(1,step.elapsed/TIME),u=t*t*(3-2*t);
    const a=step.from,b=step.to;
    const q={x:a.x+(b.x-a.x)*u,z:a.z+(b.z-a.z)*u};
    if((distance(hero,q)<.68&&distance(hero,q)<distance(hero,nav.pos))||
      this.reserved(nav,q.x,q.z)||!this.valid(nav,nav.pos,q)){
      this.step=undefined;nav.speed=0;return true;
    }
    const desired=Math.atan2(b.x-a.x,a.z-b.z),da=desired-nav.heading;
    nav.heading+=Math.atan2(Math.sin(da),Math.cos(da))*Math.min(1,dt*9);
    nav.speed=distance(nav.pos,q)/dt;nav.pos.x=q.x;nav.pos.z=q.z;nav.reason='stepping-aside';
    if(t===1)this.step=undefined;
    return true;
  }
}
