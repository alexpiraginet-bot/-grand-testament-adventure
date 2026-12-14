import {WELL_DRAW,wellFlow,type WellFrame} from './well-winch.ts';

export const ROPE_RATE=24000;
const rate=ROPE_RATE,tau=2*Math.PI;
const ease=(s:number)=>{const x=Math.min(1,Math.max(0,s));return x*x*(3-2*x);};
const soundCache=new Map<'draw'|'splash',Float32Array>();
/** Local mono foley. The drum rasps at each pull and separate droplets
 * ring against the clay. The pitch rises as the empty cavity shortens. */
export function wellSamples(kind:'draw'|'splash'){
  const cached=soundCache.get(kind);
  if(cached)return cached;
  const draw=kind==='draw',n=Math.ceil(rate*(draw?WELL_DRAW.duration:.56)),pcm=new Float32Array(n);
  let seed=3469319,grain=0,barrel=0,hiss=0,fizz=0;
  const unit=()=>{seed=(Math.imul(seed,1664525)+1013904223)>>>0;return seed/4294967296;};
  const ring=(at:number,freq:number,tail:number,gain:number,chirp=0)=>{
    const start=Math.round(at*rate),end=Math.min(n,start+Math.round(tail*5*rate));
    const decay=Math.exp(-1/(rate*tail));
    let level=gain;
    for(let i=start;i<end;i++){
      const t=(i-start)/rate;
      pcm[i]+=level*ease(t/.002)*Math.sin(tau*freq*t*(1+chirp*t));
      level*=decay;
    }
  };
  const hit=(at:number,gain:number)=>{
    for(const [freq,level,tail]of [[127,.075,.060],[311,.034,.041],[472,.024,.022],[820,.016,.024],[2016,.012,.009]])
      ring(at,freq,tail,level*gain);
  };
  const bubble=(t:number,volume:number)=>{
    for(let k=0;k<35;k++){
      const seed=unit(),d=unit();
      ring(t+.24*d*d,315+seed**2*1820,.013+.012*unit(),volume*(1-d)*(.011+.014*unit()),3+unit()*7);
    }
  };
  const splash=draw?5.895:.008;
  bubble(splash,1.05);hit(splash+.011,.45);
  if(draw){
    hit(.665,.41);hit(1.70,.36);hit(1.94,.27);hit(2.89,.4);hit(5.244,.6);hit(5.543,.6);
    bubble(.825,.42);bubble(1.39,.28);
    for(let at=3.67;at<4.65;at+=.004+unit()*.014){
      const water=wellFlow(at-.18),u=at-3.67;
      ring(at,640+u*350+unit()*232,.021,.027*water,1.5+unit());
      ring(at,1650+1230*unit(),.009,.013*water,5.7);
    }
    for(let k=0;k<8;k++)ring(1.49+k*.13+unit()*.05,875+unit()*547,.024,.017*(1-k/8),4.91);
  }
  let phase=0;
  for(let i=0;i<n;i++){
    const t=i/rate,w=2*unit()-1;
    grain+=.002*(w-grain);barrel+=.098*(w-barrel);hiss+=.63*(w-hiss);fizz+=.30*(w-fizz);
    const wave=(a:number,b:number)=>ease((t-a)/.12)*ease((b-t)/.15);
    const force=draw?wave(.54,.9)+wave(1,1.71)+wave(1.96,2.61)+.91*wave(5.25,5.90):0;
    const rough=force*(.84+6*grain);
    phase+=tau*(89+61*force+13*Math.sin(t*19)+242*grain)/rate;
    const creak=.009*Math.sin(phase)+.006*Math.sin(phase*2.1)+.005*Math.sin(phase*3.02);
    const roll=rough*(.055*(barrel-grain)+.013*(hiss-fizz)+creak);
    const splashWave=(at:number)=>ease((t-at)/.019)*Math.exp(-Math.max(0,t-at)*13.5);
    const spatter=splashWave(splash)+(draw?.52*splashWave(.83)+.33*splashWave(1.40):0);
    const pour=draw?wellFlow(t-.18):0;
    const stream=(.047*(fizz-barrel)+.025*(hiss-fizz)+.022*barrel)*(pour+spatter*1.65);
    pcm[i]=(pcm[i]+roll+stream)*ease((n-i-1)/(.04*rate));
  }
  soundCache.set(kind,pcm);return pcm;
}
type Channel={source:AudioBufferSourceNode;gain:GainNode;speed:number;once:boolean};
// The game clock can run far slower than the DAC. Gate each gesture
// independently so the bucket can't be heard falling before it is tipped,
// and slow frames don't continually retrigger the same creak.
const spans=[[.52,1.86],[1.90,3.13],[3.62,4.91],[5.20,WELL_DRAW.duration]] as const;
export class WellSound{
  private stage=-1;
  private graph:{ctx:AudioContext;bus:GainNode}|null=null;
  private playing:Channel|null=null;
  private clips:Partial<Record<'draw'|'splash',AudioBuffer>>={};
  private returning=false;
  private dropped=false;
  private cues=0;
  connect(ctx:AudioContext,bus:GainNode){
    if(this.graph?.ctx===ctx&&this.graph.bus===bus)return;
    this.dispose();this.graph={ctx,bus};
  }
  private start(kind:'draw'|'splash',offset:number,speed:number,end?:number){
    if(this.graph?.ctx.state!=='running')return;
    const {ctx,bus}=this.graph;
    try{
      let buffer=this.clips[kind];
      if(!buffer){
        const data=wellSamples(kind);buffer=ctx.createBuffer(1,data.length,rate);
        buffer.getChannelData(0).set(data);this.clips[kind]=buffer;
      }
      const source=ctx.createBufferSource(),gain=ctx.createGain(),at=ctx.currentTime;
      gain.gain.setValueAtTime(0,at);gain.gain.linearRampToValueAtTime(.88,at+.012);
      source.buffer=buffer;source.playbackRate.value=speed;source.connect(gain);gain.connect(bus);
      source.onended=()=>{
        source.disconnect();gain.disconnect();
        if(this.playing?.source===source)this.playing=null;
      };
      this.playing={source,gain,speed,once:kind==='splash'};
      source.start(at,offset,end===undefined?undefined:Math.max(.02,end-offset));this.cues++;
    }catch{this.stop();}
  }
  stop(){
    this.stage=-1;
    const p=this.playing;this.playing=null;
    if(!p)return;
    try{
      const t=p.gain.context.currentTime;
      p.gain.gain.cancelScheduledValues(t);p.gain.gain.setTargetAtTime(0,t,.011);p.source.stop(t+.065);
    }catch{p.source.disconnect();p.gain.disconnect();}
  }
  /** Sync to simulation seconds, including pause, dropped frames and the
   * optional faster haul. The release has its own impact time. */
  update(f:WellFrame|null,enabled:boolean,boost:boolean){
    if(!f){if(!this.playing?.once||!enabled)this.stop();this.dropped=this.returning=false;return;}
    if(!enabled||this.graph?.ctx.state!=='running'){this.stop();return;}
    if(f.releaseAt!==undefined){
      if(!this.returning){this.returning=true;this.stop();}
      if(!this.dropped&&f.splashAt!==undefined&&f.splashAt>f.releaseAt&&f.t>=f.splashAt){
        this.dropped=true;this.start('splash',Math.min(.2,f.t-f.splashAt),1);
      }
      return;
    }
    this.dropped=this.returning=false;
    const stage=spans.findIndex(([a,b])=>f.t>=a&&f.t<b);
    if(stage===-1){this.stop();return;}
    const speed=boost&&f.t>=1&&f.t<2.59?1.15:1;
    if(this.stage!==stage){
      this.stop();this.stage=stage;
      this.start('draw',f.t,speed,spans[stage][1]);
    }else if(this.playing&&this.playing.speed!==speed){
      this.playing.speed=speed;
      this.playing.source.playbackRate.setValueAtTime(speed,this.graph.ctx.currentTime);
    }
  }
  diagnostics(){return {cues:this.cues,playing:!!this.playing,impact:this.dropped};}
  dispose(){this.stop();this.graph=null;this.clips={};}
}
