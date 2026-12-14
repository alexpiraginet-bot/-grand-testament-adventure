import type {Prop,PropPool} from './props.ts';

export type Water={
  wave:(x:number,z:number)=>number;
  bed:(x:number,z:number)=>number;
  splash:(x:number,z:number,power:number,heading:number)=>void;
};
type Contact={wet:boolean;bounces:number};

/** Use the same instantaneous wave height as the swimming hero and the
 * same spray/ripple pool. Only glancing, fast contacts can skip. */
export class WaterContact {
  private state=new WeakMap<Prop,Contact>();
  lake?:Water;
  entries=0;
  skips=0;
  step(pool:PropPool,dt:number){
    const lake=this.lake;
    if(!lake)return;
    for(const p of pool.current.values()){
      if(p.kind!=='stone'||p.carried||p.settled)continue;
      const body=p.body!,a=body.translation();
      if(a.y>.4||lake.bed(a.x,a.z)>-.017)continue;
      const level=lake.wave(a.x,a.z),depth=level-a.y+p.half.y;
      let status=this.state.get(p);
      if(!status)this.state.set(p,status={wet:false,bounces:0});
      if(depth<-.015)status.wet=false;
      if(depth<=0)continue;
      const v=body.linvel(),speed=Math.hypot(v.x,v.z);
      if(!status.wet&&v.y<-.18){
        status.wet=true;this.entries++;
        lake.splash(a.x,a.z,Math.min(1,.17+speed*.052-v.y*.098),Math.atan2(v.x,-v.z));
        if(speed>4.6&&-v.y<speed*.62&&depth<.087&&status.bounces<3){
          body.setLinvel({x:v.x*.69,y:Math.min(2.26,.48-v.y*.405),z:v.z*.69},true);
          status.bounces++;this.skips++;continue;
        }
      }
      const drag=Math.exp(-dt*4.8);
      body.setLinvel({x:v.x*drag,y:v.y*drag,z:v.z*drag},false);
    }
  }
  diagnostics(){return {entries:this.entries,skips:this.skips};}
}
