/** Two short cues generated locally the first time the player uses them.
 * Their source ends on pause or cancellation. No separate audio device. */
type Kind='rub'|'whistle';
type Playing={source:AudioBufferSourceNode;gain:GainNode};
const TAU=2*Math.PI;
const clamp=(x:number)=>Math.max(0,Math.min(1,x));
const ease=(x:number)=>{x=clamp(x);return x*x*(3-2*x);};
const pulse=(t:number,d:number,start:number,end:number)=>ease(t/start)*ease((d-t)/end);
export const YARD_RATE=24000;
export function yardSamples(kind:Kind){
  const R=YARD_RATE,out=new Float32Array(Math.round(R*(kind==='rub'?3.11:1.04)));
  let seed=981859;
  function noise(){seed=(Math.imul(seed,1664525)+1013904223)>>>0;return seed/2147483648-1;}
  let air=0,body=0,soft=0,lift=0,grain=0,phase=0;
  if(kind==='rub'){
    // A broad cloth rustle with a slower, lower layer from the hand.
    // Short pauses at the end of each stroke keep the bottom noise floor low.
    for(let n=0;n<out.length;n++){
      const t=n/R,w=noise();
      grain+=.003*(noise()-grain);
      air+=.52*(w-air);body+=.12*(w-body);soft+=.018*(body-soft);
      lift+=.047*(w-lift);
      const p=t-.54,q=t-1.68;
      const swing=pulse(p,.81,.34,.43)+.71*pulse(p-.72,.34,.16,.18)+
        .87*pulse(q,.84,.31,.37)+.59*pulse(q-.72,.48,.18,.28);
      const nap=air-body,mid=body-soft;
      out[n]=swing*(1+.4*Math.tanh(16*grain))*(.063*mid+.026*nap+.081*(lift-soft));
    }
    return out;
  }
  // A rising breath followed by a longer, falling note. Pitch drift and
  // the narrow breath band make the call distinguishable from menu cues.
  let breath=0;
  for(let n=0;n<out.length;n++){
    const s=n/R,second=s>.363,t=s-(second?.398:.04),d=second?.594:.275;
    const w=noise();
    air+=.57*(w-air);body+=.24*(w-body);soft+=.055*(body-soft);
    breath+=.0035*(noise()-breath);
    const u=clamp(t/d),lip=ease(t/.083),release=ease((u-.57)/.435);
    const base=second?1440+275*lip-536*release+60*Math.sin(u*Math.PI):1080+365*lip+58*u-56*release;
    const pitch=base+23*Math.sin(32*t)*u+98*breath;
    phase=(phase+TAU*pitch/R)%TAU;
    const wind=(air-body)*.031+(body-soft)*.032;
    const level=pulse(t,d,second?.068:.047,second?.143:.05);
    const tone=Math.sin(phase)+.102*Math.sin(2*phase+.33)+.025*Math.sin(3*phase);
    out[n]=level*(second?.095:.086)*(1+1.91*breath)*tone+
      pulse(t+.037,d+.073,.052,.085)*wind*(1.27-.79*level);
  }
  return out;
}

export class YardSound{
  private audio:{ctx:AudioContext;bus:GainNode}|null=null;
  private clips:Partial<Record<Kind,AudioBuffer>>={};
  private playing:Playing|null=null;
  private played=0;
  private last:Kind|null=null;
  connect(ctx:AudioContext,bus:GainNode){
    if(this.audio?.ctx===ctx&&this.audio.bus===bus)return;
    this.dispose();this.audio={ctx,bus};
  }
  stop(){
    const p=this.playing;this.playing=null;if(!p)return;
    try{
      const t=p.gain.context.currentTime;
      p.gain.gain.setTargetAtTime(0,t,.013);
      p.source.stop(t+.07);
    }catch{p.source.disconnect();p.gain.disconnect();}
  }
  start(kind:Kind){
    this.stop();
    if(this.audio?.ctx.state!=='running')return;
    const {ctx,bus}=this.audio;
    try{
      let clip=this.clips[kind];
      if(!clip){
        const samples=yardSamples(kind);
        clip=ctx.createBuffer(1,samples.length,YARD_RATE);
        clip.getChannelData(0).set(samples);
        this.clips[kind]=clip;
      }
      const source=ctx.createBufferSource(),gain=ctx.createGain();
      source.buffer=clip;gain.gain.value=kind==='whistle'?.84:.82;
      source.connect(gain);gain.connect(bus);
      source.onended=()=>{
        source.disconnect();gain.disconnect();
        if(this.playing?.source===source)this.playing=null;
      };
      this.playing={source,gain};source.start();this.played++;this.last=kind;
    }catch{this.stop();}
  }
  diagnostics(){return {playing:!!this.playing,played:this.played,last:this.last};}
  dispose(){this.stop();this.audio=null;this.clips={};}
}
