// The people of the court, with no rendering: where each one is, whether seated, where they walk. Nobody is ever
// touched. When hands go on a table or a seat, those at it rise and step clear before it moves; once it is over they
// leave by the east gate ("expulsou todos os que estavam vendendo e comprando", Matthew 21:12); the pilgrims stop and
// look. Pure and deterministic (test/templo-people.test.ts).
import type { Vec2 } from "../missions.ts";
import { COURT, headingTo, local, type Layout, type PersonSpot } from "./layout.ts";

export type Obstacle = { x: number; z: number; r: number };
export type Mode = "home" | "away" | "watch" | "leave" | "gone";
export type Person = {
  spot: PersonSpot; x: number; z: number; heading: number; speed: number; stride: number;
  mode: Mode; seated: number; look: number; gesture: "idle" | "work" | "serve";
  path: Vec2[]; wait: number; focus: Vec2 | null; out: boolean;
};

const RADIUS = 0.3, RISE_S = 0.45, WALK = 1.25, HURRY = 2.05, STROLL = 0.62;
const turn = (from: number, to: number, max: number) => {
  let d = ((to - from + Math.PI) % (2 * Math.PI) + 2 * Math.PI) % (2 * Math.PI) - Math.PI;
  return from + Math.max(-max, Math.min(max, d));
};

export class TemplePeople {
  readonly people: Person[];
  private layout: Layout;
  private fixed: Obstacle[];
  private queue = 0;                       // staggers the way out so the leavers do not walk in one clump

  constructor(layout: Layout) {
    this.layout = layout;
    this.people = layout.people.map(spot => ({
      spot, x: spot.x, z: spot.z, heading: spot.heading, speed: 0, stride: spot.model * 1.7, mode: "home" as Mode,
      seated: spot.seated ? 1 : 0, look: 0, gesture: spot.role === "cambista" ? "work" as const : spot.role === "vendedor" ? "serve" as const : "idle" as const,
      path: [], wait: spot.stroll ? 2 + (spot.model % 5) : 0, focus: null, out: false,
    }));
    this.fixed = layout.columns.map(c => ({ x: c.x, z: c.z, r: c.radius }));
  }

  private at(anchor: string) { return this.people.filter(p => p.spot.anchor === anchor && p.mode !== "gone"); }
  private piece(anchor: string) { return [...this.layout.tables, ...this.layout.chairs].find(f => f.id === anchor)!; }

  /** Hands are on this piece: whoever is at it rises and steps clear, away from where it stands. */
  alarm(anchor: string) {
    const f = this.piece(anchor);
    for (const p of this.at(anchor)) {
      if (p.mode !== "home") continue;
      let to: Vec2;
      if (p.spot.role === "vendedor") to = local(f, 1.25, -2.0);          // off the seat, forward and to one side
      else {
        const dx = p.x - f.x, dz = p.z - f.z, d = Math.hypot(dx, dz) || 1;
        to = { x: p.x + (dx / d) * 1.9, z: p.z + (dz / d) * 1.9 };
      }
      p.mode = "away"; p.path = [to]; p.wait = p.seated > 0 ? RISE_S : 0.18; p.focus = { x: f.x, z: f.z }; p.gesture = "idle";
    }
  }

  /** The piece went over: those who were at it leave after a breath; everyone near turns to look. */
  flipped(anchor: string) {
    const f = this.piece(anchor);
    for (const p of this.at(anchor)) this.leave(p, 1.1 + 0.5 * this.queue++);
    for (const p of this.people) {
      if (p.mode !== "home" || Math.hypot(p.x - f.x, p.z - f.z) > 13) continue;
      p.focus = { x: f.x, z: f.z };
      if (p.spot.role === "peregrino") { p.mode = "watch"; p.wait = 7; p.path = []; }
    }
  }

  /** Everyone who was selling or buying goes; the pilgrims stay and look at the one speaking. */
  finale(speaker: Vec2) {
    for (const p of this.people) {
      if (p.spot.role === "peregrino") { if (p.mode !== "gone") { p.mode = "watch"; p.wait = 1e9; p.path = []; p.focus = speaker; } }
      else if (p.mode !== "leave" && p.mode !== "gone") this.leave(p, 0.4 + 0.45 * this.queue++);
    }
  }

  private leave(p: Person, wait: number) {
    const e = COURT.exit, lane = e.z + ((p.spot.model % 3) - 1) * 0.9;
    p.mode = "leave"; p.wait = wait; p.gesture = "idle"; p.focus = null;
    p.path = [{ x: COURT.hx - COURT.portico - 1.2, z: lane }, { x: COURT.eastStop + 1.2, z: lane }, { x: COURT.hx + 8, z: lane + 1.5 }];
  }

  /** True once nobody sits on the piece or stands where it would fall. */
  ready(anchor: string): boolean {
    const f = this.piece(anchor);
    if (f.kind === "mesa") return true;                 // a changer sits at the short end, clear of both long sides
    return this.at(anchor).every(p => p.spot.role !== "vendedor" || (p.seated < 0.05 && Math.hypot(p.x - f.x, p.z - f.z) > 1.35));
  }

  /** Those still to be seen: obstacles for the player, in the court. */
  bodies(): Obstacle[] { return this.people.filter(p => p.mode !== "gone").map(p => ({ x: p.x, z: p.z, r: RADIUS })); }
  remaining(roles: readonly PersonSpot["role"][]) { return this.people.filter(p => roles.includes(p.spot.role) && p.mode !== "gone").length; }

  update(dt: number, hero: Vec2, movable: readonly Obstacle[]) {
    for (const p of this.people) {
      if (p.mode === "gone") continue;
      let goal: Vec2 | null = null, pace = WALK;
      p.wait = Math.max(0, p.wait - dt);
      if (p.mode === "away" || p.mode === "leave") {
        if (p.seated > 0) p.seated = Math.max(0, p.seated - dt / RISE_S);
        if (p.wait <= 0 && p.seated <= 0) { goal = p.path[0] ?? null; pace = p.mode === "away" ? HURRY : WALK + 0.25; }
        if (!goal && p.mode === "leave" && p.wait <= 0) { p.mode = "gone"; p.speed = 0; continue; }
      } else if (p.mode === "watch") {
        if (p.wait <= 0) { p.mode = "home"; p.focus = null; p.wait = 3; }
      } else if (p.spot.stroll && p.wait <= 0) {
        if (!p.path.length) p.path = [p.out ? { x: p.spot.x, z: p.spot.z } : p.spot.stroll];
        goal = p.path[0]; pace = STROLL;
      }

      let vx = 0, vz = 0;
      if (goal) {
        const dx = goal.x - p.x, dz = goal.z - p.z, d = Math.hypot(dx, dz);
        if (d < 0.22) {
          p.path.shift();
          if (p.mode === "home") { p.out = !p.out; p.wait = 5 + (p.spot.model % 4) * 1.5; }
        } else {
          vx = dx / d; vz = dz / d;
          // steer round what stands in the way: pushed off it, and slid along it
          for (const o of [...this.fixed, ...movable, { x: hero.x, z: hero.z, r: 0.34 }]) {
            const ox = p.x - o.x, oz = p.z - o.z, od = Math.hypot(ox, oz), keep = o.r + RADIUS + 0.55;
            if (od >= keep || od < 1e-4) continue;
            const w = (keep - od) / keep, side = ox * vz - oz * vx >= 0 ? 1 : -1;
            vx += (ox / od) * w * 2.2 + (-oz / od) * side * w * 1.1;
            vz += (oz / od) * w * 2.2 + (ox / od) * side * w * 1.1;
          }
          const l = Math.hypot(vx, vz) || 1, v = Math.min(pace, d / Math.max(dt, 1e-3));
          vx = (vx / l) * v; vz = (vz / l) * v;
        }
      }
      const moved = Math.hypot(vx, vz) * dt;
      p.x += vx * dt; p.z += vz * dt;
      p.speed += (Math.hypot(vx, vz) - p.speed) * Math.min(1, dt * 9);
      p.stride += moved * (Math.PI * 2) / (1.03 * p.spot.height / 1.73);
      const face = moved > 1e-4 ? Math.atan2(vx, -vz) : p.focus && p.mode !== "home" ? headingTo(p, p.focus) : p.mode === "home" && !p.spot.stroll ? p.spot.heading : p.heading;
      p.heading = turn(p.heading, face, dt * (moved > 1e-4 ? 7 : 3.2));
      // the head goes first to what is happening; the body follows only when the person has stopped to watch
      const want = p.focus ? Math.max(-1, Math.min(1, (((headingTo(p, p.focus) - p.heading + Math.PI) % (2 * Math.PI) + 2 * Math.PI) % (2 * Math.PI) - Math.PI) / 0.9)) : 0;
      p.look += (want - p.look) * Math.min(1, dt * 5);
    }
  }
}
