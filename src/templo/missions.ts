// Mission logic of the Temple episode (Matthew 21:12-13), with no rendering and no physics: what the player has to
// do, when the prompt shows, when a table or a seat goes over, which line is on screen. Pure and deterministic, so
// the tests can play the episode through (test/templo-missions.test.ts). Same shape as src/missions.ts.
import type { Vec2 } from "../missions.ts";
import { readingTime } from "../missions.ts";

export type Fala = { texto: string; ref: string; versiculo: string };
export type TemploData = {
  id: string; titulo: string; ref: string; ref_pt: string; lugar: string; lugar_ref: string;
  missoes: { id: "entrar" | "mesas" | "cadeiras" | "palavra"; objetivo: string; acao: string | null; fala: Fala }[];
  nivel: { mesas: number; cadeiras: number; moedas_por_mesa: number; nota: string };
  paralelos: string[]; versiculos: Record<string, string>; fonte_texto: string;
  origem: { texto: string; texto_sha256: string; gerador: string };
};

export type Phase = "intro" | "play" | "windup" | "line" | "done";
/** A table or a seat the player can turn over. `ready` is false while someone is still sitting on it. */
export type Target = { id: string; kind: "mesa" | "cadeira"; pos: Vec2; reach: number; ready: boolean };

export type State = {
  phase: Phase;
  mission: number;
  turned: string[];           // ids already turned over, in order
  target: string | null;      // what the prompt points at, or what is being turned over
  windLeft: number;           // seconds until the piece leaves the hands
  line: Fala | null;
  lineLeft: number;
  promptVisible: boolean;
  completedAt: number[];
  time: number;
};

export type Event =
  | { type: "mission-start"; mission: number }
  | { type: "windup"; id: string; kind: Target["kind"] }                 // hands on the piece: people nearby step away
  | { type: "flip"; id: string; kind: Target["kind"]; from: Vec2 }       // the piece goes over, away from `from`
  | { type: "line"; fala: Fala }
  | { type: "mission-done"; mission: number }
  | { type: "episode-done" };

export type Input = { pos: Vec2; action: boolean; inside: boolean; targets: readonly Target[] };

/** Seconds between the hands taking hold and the piece going over: time for the body to bend and heave. */
export const WINDUP_S = 0.62;

export function initialState(): State {
  return { phase: "intro", mission: 0, turned: [], target: null, windLeft: 0, line: null, lineLeft: 0, promptVisible: false, completedAt: [], time: 0 };
}

export function start(s: State): Event[] {
  if (s.phase !== "intro") return [];
  s.phase = "play";
  return [{ type: "mission-start", mission: 0 }];
}

const dist = (a: Vec2, b: Vec2) => Math.hypot(a.x - b.x, a.z - b.z);
const kindOf = (id: TemploData["missoes"][number]["id"]): Target["kind"] | null => (id === "mesas" ? "mesa" : id === "cadeiras" ? "cadeira" : null);

/** How many pieces the current mission counts, and how many are done: the HUD's counter. Null when it has none. */
export function counter(s: State, ep: TemploData, targets: readonly Target[]): { done: number; total: number } | null {
  if (s.phase === "intro" || s.phase === "done") return null;
  const kind = kindOf(ep.missoes[s.mission].id);
  if (!kind) return null;
  const all = targets.filter(t => t.kind === kind);
  return { done: all.filter(t => s.turned.includes(t.id)).length, total: all.length };
}

/** The nearest piece of the mission's kind that is still standing and within reach. */
export function nearest(s: State, ep: TemploData, input: Input): Target | null {
  const kind = kindOf(ep.missoes[s.mission].id);
  let best: Target | null = null, bd = Infinity;
  for (const t of input.targets) {
    if (t.kind !== kind || s.turned.includes(t.id)) continue;
    const d = dist(input.pos, t.pos);
    if (d <= t.reach && d < bd) { best = t; bd = d; }
  }
  return best;
}

export function step(s: State, ep: TemploData, input: Input, dt: number): Event[] {
  const ev: Event[] = [];
  s.time += dt;
  if (s.phase === "intro" || s.phase === "done") return ev;
  const m = ep.missoes[s.mission];
  const say = () => {
    s.promptVisible = false; s.target = null;
    s.line = m.fala; s.lineLeft = readingTime(m.fala.texto); s.phase = "line";
    ev.push({ type: "line", fala: m.fala });
  };
  const finish = () => {
    s.completedAt[s.mission] = s.time;
    ev.push({ type: "mission-done", mission: s.mission });
    if (s.mission === ep.missoes.length - 1) { s.phase = "done"; ev.push({ type: "episode-done" }); }
    else { s.mission += 1; s.phase = "play"; ev.push({ type: "mission-start", mission: s.mission }); }
  };

  if (s.phase === "line") {
    s.lineLeft -= dt;
    if (s.lineLeft <= 0) { s.line = null; finish(); }
    return ev;
  }

  if (s.phase === "windup") {
    s.windLeft -= dt;
    if (s.windLeft <= 0) {
      const t = input.targets.find(x => x.id === s.target)!;
      s.turned.push(t.id);
      ev.push({ type: "flip", id: t.id, kind: t.kind, from: { ...input.pos } });
      s.target = null; s.phase = "play";
      const left = input.targets.some(x => x.kind === t.kind && !s.turned.includes(x.id));
      if (!left) say();
    }
    return ev;
  }

  if (m.id === "entrar") {
    s.promptVisible = false;
    if (input.inside) say();
    return ev;
  }

  if (m.id === "palavra") {
    // said in the court, before everyone: anywhere inside
    s.promptVisible = input.inside;
    if (s.promptVisible && input.action) say();
    return ev;
  }

  const t = nearest(s, ep, input);
  s.target = t?.id ?? null;
  s.promptVisible = !!t && t.ready;
  if (t && t.ready && input.action) {
    s.promptVisible = false;
    s.phase = "windup"; s.windLeft = WINDUP_S;
    ev.push({ type: "windup", id: t.id, kind: t.kind });
  }
  return ev;
}
