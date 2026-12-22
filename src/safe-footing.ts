import type {Vec2} from './missions.ts';
import type {Walker} from './traversal.ts';

export type Foothold=Walker&{port:string|null};
type Safe=(p:Vec2)=>boolean;
const gap=(a:Vec2,b:Vec2)=>Math.hypot(a.x-b.x,a.z-b.z);
const sample=(body:Walker,port:string|null):Foothold=>({pos:{...body.pos},heading:body.heading,port});

/** A ring of visited, grounded positions for manual recovery. It is not
 * mission progress and is never written over a different save or episode. */
export class SafeFooting{
  private trail:Foothold[]=[];
  private initial:Foothold|null=null;
  get latest(){return this.trail.at(-1)??this.initial;}
  get size(){return this.trail.length;}
  reset(){
    this.trail.length=0;this.initial=null;
  }
  remember(body:Walker,port:string|null,clear:Safe){
    if(!Number.isFinite(body.pos.x+body.pos.z+body.heading))return false;
    const end=this.latest;
    if(end&&port===end.port&&gap(end.pos,body.pos)<1.48)return false;
    if(!clear(body.pos))return false;
    const point=sample(body,port);
    if(!this.initial)this.initial=point;
    this.trail.push(point);
    if(this.trail.length>36)this.trail.shift();
    return true;
  }
  /** Re-check doors, objects and people on demand. Repeated use backs
   * out of a narrow passage instead of bouncing between two points. */
  retreat(current:Vec2,clear:Safe,connected:(from:Vec2,to:Vec2)=>boolean=()=>true){
    for(let i=this.trail.length-1;i>=0;i--){
      const stop=this.trail[i];
      if(gap(stop.pos,current)<1.32||!clear(stop.pos))continue;
      this.trail.length=i+1;
      return sample(stop,stop.port);
    }
    const first=this.initial;
    if(first&&gap(current,first.pos)>1.32&&clear(first.pos)){
      this.trail=[first];return sample(first,first.port);
    }
    // When the player started in a cul-de-sac there may be no other
    // breadcrumb. Search outside the body, never an untested map point.
    for(const stop of [this.latest,first]){
      if(!stop)continue;
      for(const radius of [1.45,2.7,4.1,6.4,9.2]){
        for(let i=0;i<24;i++){
          const a=stop.heading+Math.PI*(1+i/12);
          const pos={x:stop.pos.x+radius*Math.sin(a),z:stop.pos.z-radius*Math.cos(a)};
          if(gap(current,pos)>.86&&clear(pos)&&connected(stop.pos,pos)){
            const point={pos,port:stop.port,heading:stop.heading};
            this.trail=[point];
            return sample(point,point.port);
          }
        }
      }
    }
    return null;
  }
}
