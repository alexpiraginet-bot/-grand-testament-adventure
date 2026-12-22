import {GOODS} from './materials.ts';
import type {Prop,PropPool} from './props.ts';

export type Water={
  wave:(x:number,z:number)=>number;
  bed:(x:number,z:number)=>number;
  splash:(x:number,z:number,power:number,heading:number)=>void;
};
type Contact={wet:boolean;bounces:number;afloat:boolean};

/** Use the same instantaneous wave height as the swimming hero and the
 * same spray/ripple pool. Only glancing, fast contacts can skip. */
export class WaterContact {
  private state=new WeakMap<Prop,Contact>();
  lake?:Water;
  entries=0;
  afloat=0;
  submerged=0;
  skips=0;
  afloatAtRest=(p:Prop)=>{
    const state=this.state.get(p);
    if(!state?.afloat||!state.wet)return false;
    const v=p.body!.linvel();
    return v.x*v.x+v.y*v.y+v.z*v.z<.014;
  };
  step(pool:PropPool,dt:number){
    const lake=this.lake;
    if(!lake)return;
    this.afloat=this.submerged=0;
    for(const p of pool.current.values()){
      if(p.carried||p.body!.isFixed())continue;
      if(p.settled){
        const state=this.state.get(p);
        if(state?.wet){if(state.afloat)this.afloat++;else this.submerged++;}
        continue;
      }
      const body=p.body!,a=body.translation();
      if(a.y>1.15||lake.bed(a.x,a.z)>-.017){
        this.state.delete(p);continue;
      }
      const stone=p.kind==='stone',q=body.rotation(),h=p.half;
      const ext=stone?h.y:Math.abs(2*(q.x*q.y+q.z*q.w))*h.x+Math.abs(1-2*(q.x*q.x+q.z*q.z))*h.y+
        Math.abs(2*(q.y*q.z-q.x*q.w))*h.z;
      const level=lake.wave(a.x,a.z),depth=level-a.y+ext;
      let status=this.state.get(p);
      if(!status)this.state.set(p,status={wet:false,bounces:0,afloat:false});
      if(depth<-.015)status.wet=false;
      if(depth<=0)continue;
      const v=body.linvel(),speed=Math.hypot(v.x,v.z);
      if(!status.wet&&v.y<=0){
        status.wet=true;this.entries++;
        lake.splash(a.x,a.z,Math.min(1,.17+speed*.052-v.y*.098),Math.atan2(v.x,-v.z));
        if(stone&&v.y<-.18&&speed>4.6&&-v.y<speed*.62&&depth<.087&&status.bounces<3){
          body.setLinvel({x:v.x*.69,y:Math.min(2.26,.48-v.y*.405),z:v.z*.69},true);
          status.bounces++;this.skips++;continue;
        }
      }
      const density=GOODS[p.kind].density;
      status.wet=true;status.afloat=density<1000;
      if(status.afloat)this.afloat++;else this.submerged++;
      // Approximate the immersed volume using the vertical projection of
      // the oriented body. At rest displaced water must weigh as much as
      // the article. Damping scales with immersion, not frame count.
      const fraction=Math.min(1,depth/(2*ext));
      const support=9.81*fraction*(1000/density);
      const drag=Math.exp(-dt*(stone?4.8:3.4)*fraction);
      const heave=Math.exp(-dt*(status.afloat?9.3:4.2)*Math.sqrt(fraction));
      const spin=body.angvel(),roll=Math.exp(-dt*3.2*fraction);
      body.setAngvel({x:spin.x*roll,y:spin.y*roll,z:spin.z*roll},false);
      body.setLinvel({x:v.x*drag,y:v.y*heave+support*dt,z:v.z*drag},false);
    }
  }
  diagnostics(){return {entries:this.entries,skips:this.skips,afloat:this.afloat,submerged:this.submerged};}
}
