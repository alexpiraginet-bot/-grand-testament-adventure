import type {Textile} from '../fabric-source.ts';

/** Linearised, tensioned membrane about the authored sag. Each point has
 * mass and one transverse degree of freedom. Springs couple neighbouring
 * threads in both directions; a rope is just the one-row case. */
export class Weave {
  readonly cols:number;
  readonly rows:number;
  readonly displacement:Float32Array;
  readonly contact:Float32Array;
  private readonly free:Uint8Array;
  private readonly velocity:Float32Array;
  private readonly phase:Float32Array;
  private readonly force:Float32Array;
  private readonly mass:number;
  private readonly elastic:number;
  private readonly tether:number;
  private readonly drag:number;
  private readonly pressure:number;
  private readonly travel:number;
  peak=0;
  constructor(kind:Textile,small=false){
    const sail=kind==='sail'||kind==='rig',reef=kind==='furled',cord=kind==='line';
    const canopy=kind==='awning'||kind==='porch'||kind==='shade';
    const net=kind==='net'||kind==='edge'||kind==='mesh';
    const w=this.cols=cord?8:small?7:sail?11:9;
    const h=this.rows=cord?1:reef?3:small?5:7;
    const n=w*h;
    this.free=new Uint8Array(n);
    this.displacement=new Float32Array(n);
    this.velocity=new Float32Array(n);
    this.contact=new Float32Array(n);
    this.phase=new Float32Array(n);
    this.force=new Float32Array(n);
    this.mass=cord?.057:sail?.119:net?.038:.062;
    this.elastic=cord?29:sail?21:net?6:12;
    this.tether=reef?36:cord?8:sail?6:net?2.65:4.1;
    this.drag=Math.exp(-(cord?6:net?5:4.8)/120);
    this.pressure=cord?.113:reef?.39:net?.134:sail?1.22:canopy?.49:.48;
    this.travel=cord?.085:reef?.038:net?.36:canopy?.19:.32;
    for(let j=0;j<h;j++)for(let i=0;i<w;i++){
      const k=j*w+i,end=i===0||i===w-1;
      const pinned=cord?end:canopy?end&&(j===0||j===h-1):j===0||sail&&end&&j===h-1;
      this.free[k]=pinned?0:1;
      this.phase[k]=4.6*i/(w-1)-2.23*j/h;
    }
  }
  tick(time:number,wind:number){
    const w=this.cols,q=this.displacement,v=this.velocity,n=q.length,forces=this.force;
    const pressure=this.pressure*wind,step=1/(120*this.mass);
    for(let i=0;i<n;i++){
      if(!this.free[i])continue;
      let sum=0;
      if(i%w>0)sum+=q[i-1]-q[i];
      if(i%w<w-1)sum+=q[i+1]-q[i];
      if(i>=w)sum+=q[i-w]-q[i];
      if(i+w<n)sum+=q[i+w]-q[i];
      const phase=this.phase[i];
      const gust=.67+.34*Math.sin(3.1*time+phase)+.18*Math.sin(5.4*time-phase*1.56);
      const push=this.contact[i];
      const contact=push>0?Math.max(0,push-q[i]):Math.min(0,push-q[i]);
      const touch=push?this.mass*(contact*590-v[i]*22):0;
      forces[i]=sum*this.elastic-q[i]*this.tether+pressure*gust+touch;
    }
    let peak=0;
    for(let i=0;i<n;i++){
      if(!this.free[i])continue;
      v[i]=(v[i]+forces[i]*step)*this.drag;
      q[i]+=v[i]/120;
      if(Math.abs(q[i])>this.travel){q[i]=Math.sign(q[i])*this.travel;v[i]*=-.08;}
      peak=Math.max(peak,Math.abs(q[i]));
    }
    this.peak=peak;
  }
  reset(){this.displacement.fill(0);this.velocity.fill(0);this.contact.fill(0);this.peak=0;}
}
