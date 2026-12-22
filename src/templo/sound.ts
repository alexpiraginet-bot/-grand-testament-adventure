// The court's sound, made in the browser with no recordings: wood landing on stone, coins running over the floor,
// a low air of a large open place. It starts only after the player's first gesture, as browsers require.
import type { PieceKind } from "./physics.ts";

export class CourtSound {
  private ctx: AudioContext | null = null;
  private out: GainNode | null = null;
  private noise: AudioBuffer | null = null;
  private debt = 0;
  muted = false;

  start() {
    if (this.ctx) { void this.ctx.resume(); return; }
    const Ctx = window.AudioContext ?? (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext;
    if (!Ctx) return;
    const ctx = this.ctx = new Ctx();
    this.out = ctx.createGain(); this.out.gain.value = 0.9; this.out.connect(ctx.destination);
    const n = this.noise = ctx.createBuffer(1, ctx.sampleRate * 2, ctx.sampleRate), d = n.getChannelData(0);
    let last = 0;
    for (let i = 0; i < d.length; i++) { last = (last + 0.02 * (Math.random() * 2 - 1)) / 1.02; d[i] = last * 3.5; }
    // the air of the court: brown noise, low and far
    const air = ctx.createBufferSource(), low = ctx.createBiquadFilter(), g = ctx.createGain();
    air.buffer = n; air.loop = true; low.type = "lowpass"; low.frequency.value = 520; g.gain.value = 0.05;
    air.connect(low).connect(g).connect(this.out); air.start();
  }

  setMuted(muted: boolean) { this.muted = muted; if (this.out && this.ctx) this.out.gain.setTargetAtTime(muted ? 0 : 0.9, this.ctx.currentTime, 0.05); }

  /** Something of wood came down. */
  thud(strength: number, kind: PieceKind) {
    const ctx = this.ctx; if (!ctx || !this.out || !this.noise || strength < 0.06) return;
    const t = ctx.currentTime, heavy = kind === "mesa";
    const src = ctx.createBufferSource(), f = ctx.createBiquadFilter(), g = ctx.createGain();
    src.buffer = this.noise; src.playbackRate.value = heavy ? 0.9 : 1.7;
    f.type = "bandpass"; f.frequency.value = heavy ? 190 : 620; f.Q.value = 0.8;
    g.gain.setValueAtTime(0, t); g.gain.linearRampToValueAtTime((heavy ? 1.5 : 0.7) * strength, t + 0.006);
    g.gain.exponentialRampToValueAtTime(0.0008, t + (heavy ? 0.42 : 0.2));
    src.connect(f).connect(g).connect(this.out); src.start(t, Math.random()); src.stop(t + 0.5);
    if (heavy) {
      const o = ctx.createOscillator(), og = ctx.createGain();
      o.frequency.setValueAtTime(82, t); o.frequency.exponentialRampToValueAtTime(44, t + 0.2);
      og.gain.setValueAtTime(0.5 * strength, t); og.gain.exponentialRampToValueAtTime(0.0008, t + 0.3);
      o.connect(og).connect(this.out); o.start(t); o.stop(t + 0.32);
    }
  }

  /** Money on the move, `level` 0..1: more of it, more chimes. */
  coins(level: number, dt: number) {
    const ctx = this.ctx; if (!ctx || !this.out || level <= 0.004) { this.debt = 0; return; }
    this.debt += level * 55 * dt;
    for (; this.debt >= 1; this.debt -= 1) {
      const t = ctx.currentTime + Math.random() * 0.03, o = ctx.createOscillator(), g = ctx.createGain();
      const pitch = 3100 + Math.random() * 4200;
      o.type = "sine"; o.frequency.setValueAtTime(pitch, t); o.frequency.exponentialRampToValueAtTime(pitch * 0.985, t + 0.09);
      g.gain.setValueAtTime(0, t); g.gain.linearRampToValueAtTime(0.028 + 0.03 * Math.random(), t + 0.002);
      g.gain.exponentialRampToValueAtTime(0.0003, t + 0.07 + Math.random() * 0.09);
      o.connect(g).connect(this.out); o.start(t); o.stop(t + 0.2);
    }
  }

  /** A soft mark when a line of Scripture comes on, and a fuller one at the end. */
  chime(final = false) {
    const ctx = this.ctx; if (!ctx || !this.out) return;
    for (const [freq, delay, len] of final ? [[392, 0, 1.4], [587.3, 0.12, 1.6], [784, 0.26, 1.9]] : [[587.3, 0, 0.5]]) {
      const t = ctx.currentTime + delay, o = ctx.createOscillator(), g = ctx.createGain();
      o.type = "triangle"; o.frequency.value = freq;
      g.gain.setValueAtTime(0, t); g.gain.linearRampToValueAtTime(0.07, t + 0.03); g.gain.exponentialRampToValueAtTime(0.0004, t + len);
      o.connect(g).connect(this.out); o.start(t); o.stop(t + len + 0.05);
    }
  }
}
