// Interface sounds synthesized in the browser, the same set as the reels (hud.py ui_sounds): a thump for a new mission,
// a tick for the key prompt and the subtitle, a two-note chime when a mission is ticked, a D major chord at the end.
// Wildlife/shore recordings share this graph, but are optional and managed separately.

import {TownAudio,type TownMix} from './town-audio.ts';

export class Sfx {
  private town: TownAudio|null = null;
  private ctx: AudioContext | null = null;
  private master: GainNode | null = null;
  private hud: GainNode | null = null;
  private waterFilter: BiquadFilterNode | null = null;
  private submerged = 0;
  private muted = false;
  private paused = false;
  private resumeError: string | null = null;

  get available() {
    return typeof window !== 'undefined' && typeof (window.AudioContext ??
      (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext) === 'function';
  }

  start() {
    // Called only by beginPlay's click. A failed optional audio device cannot block the game.
    if (!this.ctx) {
      const AC = window.AudioContext ?? (window as unknown as { webkitAudioContext: typeof AudioContext }).webkitAudioContext;
      if (!AC) return null;
      try {
        this.ctx = new AC();
        this.master = this.ctx.createGain();
        // Town and wildlife share one low-pass. The subtitle tick and
        // mission chimes have a separate route with the same mute gate.
        this.hud = this.ctx.createGain();
        this.master.gain.value = this.hud.gain.value = this.muted || this.paused ? 0 : 0.7;
        this.hud.connect(this.ctx.destination);
        if (this.ctx.createBiquadFilter) {
          try {
            const low = this.ctx.createBiquadFilter();
            low.type = 'lowpass';
            low.frequency.value = this.ctx.sampleRate / 2; // transparent at Nyquist
            low.Q.value = -3;
            low.connect(this.ctx.destination);
            this.waterFilter = low;
          } catch { /* Attenuation alone still works on limited devices. */ }
        }
        this.master.connect(this.waterFilter ?? this.ctx.destination);
      } catch (error) { this.resumeError = String(error); return null; }
    }
    this.resumeFromGesture();
    return this.master ? { context: this.ctx, output: this.master } : null;
  }

  /** Reuse the unlocked context after iOS interrupts it; never create another on ordinary input. */
  resumeFromGesture() {
    const ctx = this.ctx;
    if (!ctx || ctx.state === 'closed' || ctx.state === 'running') return;
    try { void ctx.resume().then(() => { this.resumeError = null; }, error => { this.resumeError = String(error); }); }
    catch (error) { this.resumeError = String(error); }
  }

  private hidden(){return typeof document!=='undefined'&&document.hidden;}
  private townMix(panel=false){
    if(!this.ctx||!this.master||this.ctx.state!=='running'||this.muted||(!panel&&this.paused)||this.hidden())return null;
    return this.town??=new TownAudio(this.ctx,this.master);
  }
  private worldGain(){return .7*(1-.54*this.submerged);}
  world(dt:number,scene:TownMix){
    const town=this.townMix();
    if(!town||!this.ctx||!this.master)return;
    town.world(dt,scene);
    // Smooth the transition in audio time. Constant depths schedule no work.
    const depth=Math.round(town.immersion*32)/32;
    if(this.submerged===depth)return;
    this.submerged=depth;
    const t=this.ctx.currentTime,dry=this.ctx.sampleRate/2;
    this.master.gain.setTargetAtTime(this.worldGain(),t,.06);
    this.waterFilter?.frequency.setTargetAtTime(dry*(630/dry)**depth,t,.045);
  }
  skip(strength:number,pan=0){this.townMix()?.skip(strength,pan);}
  action(id:string,service?:string,coins=0){this.townMix()?.action(id,service,coins);}
  panel(id:string,open:boolean){this.townMix(true)?.panel(id,open);}
  setMuted(muted: boolean) {
    if(this.muted===muted)return;
    this.muted = muted;
    if(muted)this.town?.stop();
    this.applyGain();
  }
  setPaused(paused: boolean) {
    if(this.hidden())this.town?.stop();
    if(this.paused===paused)return;
    this.paused = paused;
    if(paused)this.town?.stop(true);
    this.applyGain();
  }
  get stats() { return { available: this.available, contextState: this.ctx?.state ?? 'not-created', muted: this.muted, paused: this.paused, resumeError: this.resumeError, syntheticWaves: false, town:this.town?.stats??null }; }
  private applyGain() {
    if (!this.ctx || !this.master || !this.hud) return;
    const time=this.ctx.currentTime,silent=this.muted||this.paused;
    for(const node of [this.master,this.hud]){
      node.gain.cancelScheduledValues(time);
      const level=node===this.hud ? .7 : this.worldGain();
      node.gain.setTargetAtTime(silent?0:level,time,.025);
    }
  }

  private tone(f: number, dur: number, amp: number, decay: number, at = 0, attack = 0.004) {
    const ctx = this.ctx; if (!ctx || !this.hud || this.muted || this.paused || this.hidden()) return;
    const t0 = ctx.currentTime + at;
    for (const [mul, a] of [[1, 1], [2, 0.25]] as const) {
      const o = ctx.createOscillator(); o.frequency.value = f * mul;
      const g = ctx.createGain();
      g.gain.setValueAtTime(0, t0);
      g.gain.linearRampToValueAtTime(amp * a, t0 + attack);
      g.gain.setTargetAtTime(0, t0 + attack, decay);
      o.connect(g); g.connect(this.hud); o.start(t0); o.stop(t0 + dur + decay * 4);
    }
  }

  thump(amp = 0.5) {
    const ctx = this.ctx; if (!ctx || !this.hud || this.muted || this.paused || this.hidden()) return;
    const t0 = ctx.currentTime, o = ctx.createOscillator(), g = ctx.createGain();
    o.frequency.setValueAtTime(90, t0); o.frequency.exponentialRampToValueAtTime(46, t0 + 0.2);
    g.gain.setValueAtTime(amp, t0); g.gain.setTargetAtTime(0, t0, 0.16);
    o.connect(g); g.connect(this.hud); o.start(t0); o.stop(t0 + 0.8);
  }

  tick() { this.tone(1480, 0.07, 0.10, 0.02); }
  line() { this.tone(660, 0.09, 0.06, 0.03); }
  done() { this.tone(880, 0.5, 0.17, 0.16); this.tone(1318.5, 0.7, 0.17, 0.22, 0.1); }
  finale() {
    this.thump(0.5);
    [293.66, 440.0, 587.33, 739.99].forEach((f, i) => this.tone(f, 2.6, 0.12, 0.9, 0.05 * i, 0.05));
  }
}
