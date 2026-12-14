// The Temple episode put together, still with no rendering: the court, the missions, the people and the physics
// moving as one. The page (main.ts) only draws what this holds and feeds it the controls; the tests play the whole
// episode through it (test/templo-game.test.ts).
import type { Vec2 } from "../missions.ts";
import { CHAIR, COURT, TABLE, temploLayout, walkable, type Layout } from "./layout.ts";
import { initialState, start, step, type Event, type State, type Target, type TemploData } from "./missions.ts";
import { TemplePeople, type Obstacle } from "./people.ts";
import { TemploPhysics } from "./physics.ts";

export const HERO_RADIUS = 0.32;
/** A seller of doves gets up when the one turning seats over comes this near. */
const SELLER_NOTICE_M = 3.6;

export class TemploGame {
  readonly ep: TemploData;
  readonly layout: Layout;
  readonly state: State = initialState();
  readonly people: TemplePeople;
  readonly physics: TemploPhysics;
  readonly hero: { x: number; z: number; heading: number; speed: number } = { x: COURT.start.x, z: COURT.start.z, heading: 0, speed: 0 };
  /** The piece the hands are on: where it is, where the body steps to take hold of its edge, and which way it faces. */
  holding: { id: string; kind: Target["kind"]; edge: "mesa" | "assento" | "encosto"; at: Vec2; stand: Vec2; heading: number } | null = null;

  static async create(ep: TemploData): Promise<TemploGame> {
    const layout = temploLayout(ep.nivel);
    return new TemploGame(ep, layout, await TemploPhysics.create(layout, ep.nivel.moedas_por_mesa));
  }

  private constructor(ep: TemploData, layout: Layout, physics: TemploPhysics) {
    this.ep = ep; this.layout = layout; this.physics = physics; this.people = new TemplePeople(layout);
  }

  get mission() { return this.ep.missoes[this.state.mission]; }
  get inside() { return this.hero.z < COURT.inside && Math.abs(this.hero.x) < COURT.hx; }
  get atExit() {
    return this.hero.x >= COURT.eastStop - 1.92 && Math.abs(this.hero.z - COURT.exit.z) < COURT.exit.half;
  }
  get atLookout() { return this.hero.z >= COURT.southStop - 1.7; }
  private offered = false;

  /** At an open door walking into the threshold offers the journey too.
   * Never change regions or repeatedly interrupt someone who chose to stay. */
  offerJourney(eastward: number, opening: number) {
    if (!this.atExit) this.offered = false;
    if (this.offered || this.state.phase !== "play" || !this.atExit ||
        this.hero.x < COURT.eastStop - HERO_RADIUS - .13 || eastward <= .35 || opening < .88) return false;
    this.offered = true;
    return true;
  }
  declineJourney() { this.offered = this.atExit; }
  begin(): Event[] { return start(this.state); }

  /** Tables and seats where they now stand. One already turned over is no longer a target. */
  targets(): Target[] {
    const out: Target[] = [];
    for (const f of [...this.layout.tables, ...this.layout.chairs]) {
      const at = this.physics.piece(f.id).body.translation();
      out.push({ id: f.id, kind: f.kind, pos: { x: at.x, z: at.z }, reach: f.kind === "mesa" ? TABLE.reach : CHAIR.reach, ready: this.people.ready(f.id) });
    }
    return out;
  }

  private blockers(): Obstacle[] { return [...this.physics.obstacles(), ...this.people.bodies()]; }

  /** Walks the player by a velocity (m/s), sliding along walls, columns, furniture and people. */
  walk(vx: number, vz: number, dt: number) {
    const h = this.hero, busy = this.state.phase === "windup" || this.state.phase === "intro";
    if (busy) { vx = 0; vz = 0; }
    const speed = Math.hypot(vx, vz);
    if (dt <= 0) return;
    const blend = 1 - Math.exp(-dt * 12);
    if (speed <= 0) { h.speed *= 1 - blend; return; }
    const x0 = h.x, z0 = h.z;
    const blockers = this.blockers();
    // Keep a long frame from tunnelling diagonally through a jamb.
    const n = Math.max(1, Math.ceil(speed * Math.min(.25, dt) / .12));
    const span = Math.min(.25, dt) / n;
    for (let i = 0; i < n; i++) this.advance(vx * span, vz * span, blockers);
    // Drive the walk cycle with the actual slide along the stone. Holding
    // the stick against a closed gate should not leave feet running in place.
    const dx = h.x - x0, dz = h.z - z0;
    const moved = Math.min(speed, Math.hypot(dx, dz) / (n * span));
    h.speed += (moved - h.speed) * blend;
    if (moved > .05) h.heading = Math.atan2(dx, -dz);
  }

  private advance(mx: number, mz: number, blockers: Obstacle[]) {
    const h = this.hero;
    let x = h.x + mx, z = h.z + mz;
    for (let pass = 0; pass < 3; pass++) {
      for (const o of blockers) {
        const dx = x - o.x, dz = z - o.z, d = Math.hypot(dx, dz), keep = o.r + HERO_RADIUS;
        if (d < keep && d > 1e-5) { x = o.x + (dx / d) * keep; z = o.z + (dz / d) * keep; }
      }
    }
    // walls and columns: take the move whole, else along one axis, else stay
    if (walkable(this.layout, { x, z }, HERO_RADIUS)) { h.x = x; h.z = z; }
    else if (walkable(this.layout, { x, z: h.z }, HERO_RADIUS)) h.x = x;
    else if (walkable(this.layout, { x: h.x, z }, HERO_RADIUS)) h.z = z;
  }

  /** One frame of the episode. `action` is the action button pressed this frame. */
  update(dt: number, action: boolean): Event[] {
    const s = this.state;
    if (this.holding) {
      // one step up to the edge, squared to it, while the hands take hold
      const k = Math.min(1, dt * 11), h = this.hero, to = this.holding;
      h.x += (to.stand.x - h.x) * k; h.z += (to.stand.z - h.z) * k;
      h.heading += (((to.heading - h.heading + Math.PI) % (2 * Math.PI) + 2 * Math.PI) % (2 * Math.PI) - Math.PI) * k;
    }
    const pos = { x: this.hero.x, z: this.hero.z };
    const targets = this.targets();
    if (s.phase === "play" && this.mission.id === "cadeiras")
      for (const t of targets) if (t.kind === "cadeira" && !s.turned.includes(t.id) && Math.hypot(t.pos.x - pos.x, t.pos.z - pos.z) < SELLER_NOTICE_M) this.people.alarm(t.id);
    const events = step(s, this.ep, { pos, action, inside: this.inside, targets }, dt);
    for (const e of events) {
      if (e.type === "windup") {
        const t = targets.find(x => x.id === e.id)!, q = this.physics.piece(e.id).body.rotation();
        // the piece's own z axis (across it) and x axis (along it), on the ground
        let zx = 2 * (q.x * q.z + q.w * q.y), zz = 1 - 2 * (q.x * q.x + q.y * q.y);
        const l = Math.hypot(zx, zz) || 1; zx /= l; zz /= l;
        const dx = pos.x - t.pos.x, dz = pos.z - t.pos.z, side = Math.sign(dx * zx + dz * zz) || 1;
        const table = e.kind === "mesa", grip = table ? Math.max(-0.45, Math.min(0.45, dx * zz - dz * zx)) : 0;
        const off = (table ? TABLE.depth : CHAIR.depth) / 2 + 0.44;
        this.holding = { id: e.id, kind: e.kind, edge: table ? "mesa" : side > 0 ? "encosto" : "assento", at: t.pos, heading: Math.atan2(-side * zx, side * zz),
          stand: { x: t.pos.x + zz * grip + zx * side * off, z: t.pos.z - zx * grip + zz * side * off } };
        this.physics.reserve(e.id, this.holding.stand);
        this.people.alarm(e.id);
      } else if (e.type === "flip") {
        this.physics.flip(e.id, e.from);
        this.people.flipped(e.id);
        this.holding = null;
      } else if (e.type === "mission-start" && this.ep.missoes[e.mission].id === "palavra") {
        // "expulsou todos os que estavam vendendo e comprando no Templo": they go, untouched, by the east gate
        this.people.finale(pos);
      }
    }
    this.physics.setHero(pos);
    this.physics.step(dt);
    this.people.update(dt, pos, this.physics.obstacles(true));
    return events;
  }

  dispose() { this.physics.dispose(); }
}
