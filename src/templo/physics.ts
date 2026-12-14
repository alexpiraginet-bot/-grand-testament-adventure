// Rigid bodies of the court: tables, seats, stools, cages, money boxes and coins, in Rapier (Apache-2.0).
// No rendering here; the scene reads each body's pose after step(). Fixed 1/120 s steps, bodies created in a fixed
// order, so the same inputs give the same fall on the same machine (test/templo-physics.test.ts).
// People are not bodies in this world: the people module keeps them out of the way a piece falls, and the tests
// measure that distance. Only the player's feet are here, and they touch nothing but coins.
import type RAPIER from "@dimforge/rapier3d-compat";
import type { Vec2 } from "../missions.ts";
import { CHAIR, COURT, TABLE, local, rng, type Layout } from "./layout.ts";

export type PieceKind = "mesa" | "cadeira" | "banco" | "gaiola" | "caixa";
export type Piece = { id: string; kind: PieceKind; body: RAPIER.RigidBody; owner: string | null; lastSpeed: number };
export type Thud = { x: number; z: number; strength: number; kind: PieceKind };

export const STEP = 1 / 120;
const SETTLE_STEPS = 300;
/** A number in [0, 1) from a piece's name: each table is thrown a little differently, the same way every time. */
const vary = (id: string) => { let h = 2166136261; for (const c of id) h = Math.imul(h ^ c.charCodeAt(0), 16777619); return ((h >>> 0) % 1000) / 1000; };
export const COIN = { radius: 0.0165, half: 0.0026 } as const;   // a large silver piece, a little over life size so it reads from where the player stands
export const CAGE = { radius: 0.27, height: 0.42 } as const;
export const STOOL = { radius: 0.17, height: 0.42 } as const;
export const BOX = { x: 0.22, y: 0.1, z: 0.16 } as const;

// who touches whom: membership << 16 | filter
const WORLD = 1, FURN = 2, COINS = 4, FEET = 8;
const groups = (member: number, filter: number) => (member << 16) | filter;
const yawQuat = (yaw: number) => ({ x: 0, y: Math.sin(-yaw / 2), z: 0, w: Math.cos(-yaw / 2) });

// Vite uses the native ESM bindings and streams the separate WASM asset.
// Node's type-stripping test runner uses the matching self-contained build.
// A compile-time flag keeps the base64 copy out of every browser chunk.
declare const __BROWSER_RAPIER__: boolean;
async function engine(): Promise<typeof RAPIER> {
  if (typeof __BROWSER_RAPIER__ !== "undefined" && __BROWSER_RAPIER__) {
    // The releases have distinct nominal declarations for the same bindings.
    // test/templo-engine.test.ts checks both binaries byte for byte.
    return (await import("@dimforge/rapier3d")).default as unknown as typeof RAPIER;
  }
  const { default: runtime } = await import("@dimforge/rapier3d-compat");
  await runtime.init();
  return runtime;
}
let ready: ReturnType<typeof engine> | null = null;

export class TemploPhysics {
  readonly world: RAPIER.World;
  readonly pieces: Piece[] = [];
  readonly coins: RAPIER.RigidBody[] = [];
  readonly thuds: Thud[] = [];
  private coinsOf = new Map<string, RAPIER.RigidBody[]>();
  private byId = new Map<string, Piece>();
  private sweeps: { x: number; z: number; r: number; until: number }[] = [];
  private feet: RAPIER.RigidBody;
  private acc = 0;
  private ticks = 0;

  static async create(layout: Layout, coinsPerTable: number): Promise<TemploPhysics> {
    const runtime = await (ready ??= engine());
    const physics = new TemploPhysics(layout, coinsPerTable, runtime);
    // Let the stacks and the furniture come to rest and fall asleep before anyone walks in. (A body created asleep
    // would not do: Rapier makes no contact between two bodies that both start asleep, and the coins drop through.)
    for (let i = 0; i < SETTLE_STEPS; i++) physics.world.step();
    physics.thuds.length = 0;
    return physics;
  }

  private constructor(layout: Layout, coinsPerTable: number, R: typeof RAPIER) {
    const w = this.world = new R.World({ x: 0, y: -9.81, z: 0 });
    w.timestep = STEP;
    w.integrationParameters.maxCcdSubsteps = 2;    // a coin can strike both the money box and the stone in one tick
    const fixed = (desc: RAPIER.ColliderDesc) => w.createCollider(desc.setCollisionGroups(groups(WORLD, FURN | COINS)).setFriction(0.85));
    fixed(R.ColliderDesc.cuboid(60, 0.5, 60).setTranslation(0, -0.5, 0));
    const { hx, hz, gate, exit, wall } = COURT, t = 0.5;
    // walls, with the two gates left open
    fixed(R.ColliderDesc.cuboid(hx + t, wall / 2, t).setTranslation(0, wall / 2, -hz - t));
    for (const s of [-1, 1]) {
      const span = (hx - gate.half) / 2;
      fixed(R.ColliderDesc.cuboid(span, wall / 2, t).setTranslation(s * (gate.half + span), wall / 2, hz + t));
    }
    fixed(R.ColliderDesc.cuboid(t, wall / 2, hz + t).setTranslation(-hx - t, wall / 2, 0));
    const north = (exit.z - exit.half + hz) / 2, south = (hz - exit.z - exit.half) / 2;
    fixed(R.ColliderDesc.cuboid(t, wall / 2, north).setTranslation(hx + t, wall / 2, -hz + north));
    fixed(R.ColliderDesc.cuboid(t, wall / 2, south).setTranslation(hx + t, wall / 2, hz - south));
    for (const c of layout.columns) {
      fixed(R.ColliderDesc.cylinder(3.2, c.radius).setTranslation(c.x, 3.2, c.z));
      fixed(R.ColliderDesc.cylinder(.08, .6).setTranslation(c.x, .08, c.z));
    }
    // Coping and sills retain loose objects as well as marking the end of each walkway.
    for (const side of [-1, 1]) {
      const south = (COURT.southStop - hz - 1) / 2;
      fixed(R.ColliderDesc.cuboid(.24, .34, south).setTranslation(side * (gate.half + .24), .34, hz + 1 + south));
      const east = (COURT.eastStop - hx - 1) / 2;
      fixed(R.ColliderDesc.cuboid(east, .34, .24).setTranslation(hx + 1 + east, .34, exit.z + side * (exit.half + .24)));
    }
    fixed(R.ColliderDesc.cuboid(gate.half, .34, .28).setTranslation(0, .34, COURT.southStop + .28));

    const dynamic = (id: string, kind: PieceKind, owner: string | null, x: number, y: number, z: number, yaw: number) => {
      const body = w.createRigidBody(R.RigidBodyDesc.dynamic().setTranslation(x, y, z).setRotation(yawQuat(yaw))
        .setLinearDamping(0.05).setAngularDamping(0.25).setCcdEnabled(kind !== "gaiola"));
      const piece: Piece = { id, kind, body, owner, lastSpeed: 0 };
      this.pieces.push(piece); this.byId.set(id, piece);
      return body;
    };
    const part = (body: RAPIER.RigidBody, desc: RAPIER.ColliderDesc, density: number, friction = 0.62) =>
      w.createCollider(desc.setDensity(density).setFriction(friction).setRestitution(0.08).setCollisionGroups(groups(FURN, WORLD | FURN | COINS)), body);

    const r = rng(21_12);
    for (const tb of layout.tables) {
      const body = dynamic(tb.id, "mesa", null, tb.x, 0, tb.z, tb.yaw);
      // Match the four aprons and three low stretchers in tableGeometry(). Light planks on
      // denser legs and rails keep the centre of mass inside the feet/rim support on a side fall.
      body.setAngularDamping(2);
      const { length: L, depth: D, height: H, top: T, leg } = TABLE, legH = H - T;
      part(body, R.ColliderDesc.cuboid(L / 2, T / 2, D / 2).setTranslation(0, H - T / 2, 0), 340);
      for (const sx of [-1, 1]) for (const sz of [-1, 1])
        part(body, R.ColliderDesc.cuboid(leg / 2, legH / 2, leg / 2).setTranslation(sx * (L / 2 - 0.1), legH / 2, sz * (D / 2 - 0.08)), 920);
      for (const sz of [-1, 1])
        part(body, R.ColliderDesc.cuboid((L - 0.2 - leg) / 2, 0.05, 0.014).setTranslation(0, legH - 0.05, sz * (D / 2 - 0.08)), 390);
      for (const sx of [-1, 1]) {
        part(body, R.ColliderDesc.cuboid(0.014, 0.05, (D - 0.16 - leg) / 2).setTranslation(sx * (L / 2 - 0.1), legH - 0.05, 0), 390);
        part(body, R.ColliderDesc.cuboid(0.015, 0.025, (D - 0.16 - leg) / 2).setTranslation(sx * (L / 2 - 0.1), 0.2, 0), 950);
      }
      part(body, R.ColliderDesc.cuboid((L - 0.2) / 2, 0.02, 0.015).setTranslation(0, 0.2, 0), 950);
      // which end the changer sits at: the box and the stacks are within his reach
      const stool = layout.stools.find(s => s.owner === tb.id)!;
      const end = Math.sign((stool.x - tb.x) * Math.cos(tb.yaw) + (stool.z - tb.z) * Math.sin(tb.yaw)) || 1;
      const b = local(tb, end * 0.47, 0.12);
      part(dynamic(`caixa-${tb.id}`, "caixa", tb.id, b.x, H + BOX.y / 2, b.z, tb.yaw + 0.2), R.ColliderDesc.cuboid(BOX.x / 2, BOX.y / 2, BOX.z / 2), 480);
      const mine: RAPIER.RigidBody[] = [];
      const coin = (lx: number, lz: number, level: number) => {
        const p = local(tb, lx, lz);
        const body = w.createRigidBody(R.RigidBodyDesc.dynamic().setTranslation(p.x, H + COIN.half + level * (2 * COIN.half + 0.0004), p.z)
          .setRotation(yawQuat(r() * 6.28)).setLinearDamping(0.3).setAngularDamping(1.2).setCcdEnabled(true));
        w.createCollider(R.ColliderDesc.cylinder(COIN.half, COIN.radius).setDensity(9500).setFriction(0.42).setRestitution(0.22)
          .setCollisionGroups(groups(COINS, WORLD | FURN | COINS | FEET)), body);
        this.coins.push(body); mine.push(body);
      };
      // a third in counted stacks by the changer, the rest laid out flat across the top as on a counting table
      const stacks = Math.max(1, Math.round(coinsPerTable / 15)), perStack = 5;
      let left = coinsPerTable;
      for (let s = 0; s < stacks && left >= perStack; s++, left -= perStack)
        for (let n = 0; n < perStack; n++) coin(end * (0.2 + s * 0.045), -0.2 + (s % 2) * 0.05, n);
      const spots: [number, number][] = [];
      for (let tries = 0; spots.length < left && tries < 4000; tries++) {
        const lx = -end * 0.05 + (r() - 0.5) * 1.15, lz = (r() - 0.5) * 0.56;
        if (Math.abs(lx - end * 0.47) < 0.17 && Math.abs(lz - 0.12) < 0.14) continue;                  // under the box
        if (lz < -0.1 && end * lx > 0.14 && end * lx < 0.2 + stacks * 0.045 + 0.05) continue;        // among the stacks
        if (spots.some(([ax, az]) => Math.hypot(ax - lx, az - lz) < 2 * COIN.radius + 0.003)) continue;
        spots.push([lx, lz]);
      }
      for (const [lx, lz] of spots) coin(lx, lz, 0);
      this.coinsOf.set(tb.id, mine);
    }
    for (const s of layout.stools)
      part(dynamic(s.id, "banco", s.owner, s.x, STOOL.height / 2, s.z, 0), R.ColliderDesc.cylinder(STOOL.height / 2, STOOL.radius), 300, 0.8);
    for (const c of layout.chairs) {
      const body = dynamic(c.id, "cadeira", null, c.x, 0, c.z, c.yaw);
      const { width: W, depth: D, seat: S, back: B } = CHAIR;
      part(body, R.ColliderDesc.cuboid(W / 2, 0.02, D / 2).setTranslation(0, S - 0.02, 0), 560);
      part(body, R.ColliderDesc.cuboid(W / 2, (B - S) / 2, 0.02).setTranslation(0, S + (B - S) / 2, D / 2 - 0.02), 560);
      for (const sx of [-1, 1]) for (const sz of [-1, 1])
        part(body, R.ColliderDesc.cuboid(0.022, (S - 0.04) / 2, 0.022).setTranslation(sx * (W / 2 - 0.03), (S - 0.04) / 2, sz * (D / 2 - 0.03)), 620);
    }
    for (const g of layout.cages)
      part(dynamic(g.id, "gaiola", g.owner, g.x, CAGE.height / 2, g.z, g.yaw), R.ColliderDesc.cylinder(CAGE.height / 2, CAGE.radius), 85, 0.9);

    this.feet = w.createRigidBody(R.RigidBodyDesc.kinematicPositionBased().setTranslation(COURT.start.x, 0.16, COURT.start.z));
    w.createCollider(R.ColliderDesc.ball(0.16).setCollisionGroups(groups(FEET, COINS)).setFriction(0.3), this.feet);
  }

  piece(id: string) { return this.byId.get(id)!; }

  /** Where the player's feet are, so coins on the ground are kicked along as he walks through them. */
  setHero(p: Vec2) { this.feet.setNextKinematicTranslation({ x: p.x, y: 0.16, z: p.z }); }

  private leverage(p: Piece, from: Vec2) {
    const at = p.body.translation(), q = p.body.rotation();
    // the piece's own z and x axes in the world, flat on the ground
    let zx = 2 * (q.x * q.z + q.w * q.y), zz = 1 - 2 * (q.x * q.x + q.y * q.y);
    const l = Math.hypot(zx, zz) || 1; zx /= l; zz /= l;
    const side = Math.sign((at.x - from.x) * zx + (at.z - from.z) * zz) || 1, dx = zx * side, dz = zz * side;
    const grip = Math.max(-0.6, Math.min(0.6, (from.x - at.x) * zz - (from.z - at.z) * zx));
    return { at, zx, zz, side, dx, dz, grip };
  }

  /** During the wind-up, give walkers time to step out of the path of the table and its contents.
   * Only the crowd steers around these circles. They never bar the player's way. */
  reserve(id: string, from: Vec2) {
    const p = this.byId.get(id);
    if (p?.kind !== "mesa") return;
    const { at, dx, dz } = this.leverage(p, from);
    const until = this.ticks + Math.ceil(2.4 / STEP);
    for (const d of [0.6, 1.35, 2.1, 2.8])
      this.sweeps.push({ x: at.x + d * dx, z: at.z + d * dz, r: 0.83, until });
  }

  /** Turns a table or a seat over, away from `from`, as hands would: the near edge is lifted and the piece goes
   * over its far feet, which stay on the ground. A grip off the middle twists it as it goes. */
  flip(id: string, from: Vec2, power = 1) {
    const p = this.byId.get(id);
    if (!p || (p.kind !== "mesa" && p.kind !== "cadeira")) throw new Error(`Templo: ${id} não se vira`);
    const { zx, zz, side, dx, dz, grip } = this.leverage(p, from);
    const table = p.kind === "mesa", h = vary(id);
    // A centred lift rolls the table over. Off-centre, some of the effort goes into raising
    // one end and twisting it. Only the initial velocities change, never the outcome of contact.
    const reach = Math.min(1, Math.max(0, (Math.abs(grip) - 0.24) / 0.16));
    const oblique = reach * reach * (3 - 2 * reach);
    const heave = 3.9 + 0.55 * h - (1.54 + 0.24 * h) * oblique;
    const omega = (table ? heave : 3.6 + 1.6 * h) * power;
    const corner = table ? grip * omega * 0.31 : 0;
    const pivot = table ? TABLE.depth / 2 - 0.08 : CHAIR.depth / 2 - 0.03, com = p.body.worldCom().y;
    p.body.wakeUp();
    // turning about the far feet: v = ω × (centre of mass - pivot)
    p.body.setLinvel({ x: dx * omega * com, y: omega * pivot, z: dz * omega * com }, true);
    p.body.setAngvel({ x: dz * omega + corner * zx, y: -grip * side * (table ? 1.6 : 2.2), z: -dx * omega + corner * zz }, true);
    // what lay on the top goes with the heave: the money is poured out ahead of the table, not buried under it
    for (const other of this.pieces) if (other.owner === id && other.kind === "caixa") {
      other.body.wakeUp();
      other.body.setLinvel({ x: dx * 1.5 * power, y: 1.7 * power, z: dz * 1.5 * power }, true);
      other.body.setAngvel({ x: dz * 4, y: 1.5 - 3 * h, z: -dx * 4 }, true);
    }
    (this.coinsOf.get(id) ?? []).forEach((c, i) => {
      const a = vary(`${id}/${i}/a`), u = vary(`${id}/${i}/u`), w = vary(`${id}/${i}/w`) * 2 - 1;
      const out = (2.7 + 1.25 * a) * power, wide = 0.55 * w * power;
      c.wakeUp();
      c.setLinvel({ x: dx * out + dz * wide, y: (0.95 + 0.85 * u) * power, z: dz * out - dx * wide }, true);
      c.setAngvel({ x: 18 * (a - 0.5), y: 9 * w, z: 18 * (u - 0.5) }, true);
    });
  }

  /** Advances by fixed steps; returns how many were taken. */
  step(dt: number): number {
    this.acc = Math.min(this.acc + dt, 0.1);
    let n = 0;
    for (; this.acc >= STEP; this.acc -= STEP, n++) {
      this.world.step();
      for (const p of this.pieces) {
        if (p.body.isSleeping()) { p.lastSpeed = 0; continue; }
        const v = p.body.linvel(), speed = Math.hypot(v.x, v.y, v.z);
        // A box on rough paving loses its bounce quickly, instead of skating into the next aisle.
        if (p.kind === "caixa" && p.body.translation().y < 0.15) {
          p.body.setLinearDamping(9); p.body.setAngularDamping(4);
        }
        // a sharp loss of speed is something landing: heard as a knock (sound only, nobody is there)
        if (p.lastSpeed - speed > 0.9 && p.kind !== "caixa") {
          const at = p.body.translation();
          this.thuds.push({ x: at.x, z: at.z, strength: Math.min(1, (p.lastSpeed - speed) / 3.5), kind: p.kind });
        }
        p.lastSpeed = speed;
      }
      if (this.sweeps.length && this.sweeps[0].until <= this.ticks) this.sweeps = this.sweeps.filter(s => s.until > this.ticks);
      this.settleCoins(++this.ticks % 6 === 0);
    }
    return n;
  }

  /** A coin left rolling slowly on its rim would roll for minutes, which the solver allows and paving does not.
   * Once it is nearly still there it falls flat where it is (a drop of its own radius), and the stone takes the
   * rest of any slow coin's motion. */
  private settleCoins(applyFriction: boolean) {
    for (const c of this.coins) {
      if (c.isSleeping()) continue;
      const at = c.translation();
      // Under a heavy rim even CCD can squeeze a 5 mm cylinder through the floor.
      // Restore its actual vertical support without changing horizontal position or momentum.
      if (at.y < 0.0005) {
        const q = c.rotation(), up = Math.min(1, Math.abs(1 - 2 * (q.x * q.x + q.z * q.z)));
        at.y = COIN.half * up + COIN.radius * Math.sqrt(1 - up * up);
        c.setTranslation(at, false);
        const v = c.linvel();
        if (v.y < 0) c.setLinvel({ x: v.x, y: 0, z: v.z }, false);
      }
      if (!applyFriction) continue;
      const v = c.linvel(), speed2 = v.x * v.x + v.y * v.y + v.z * v.z, slow = speed2 < 0.16;
      c.setLinearDamping(slow ? 2.4 : at.y < 0.025 ? 1.7 : 0.3);
      // Dry friction damps rocking in nearly flat piles. Sleeping is still decided by Rapier,
      // so a moving foot or another coin can disturb the pile again.
      c.setAngularDamping(at.y < 0.009 && speed2 < 0.001 ? 2 / STEP : slow ? 6 : 1.2);
      if (!slow) continue;
      const q = c.rotation();
      if (Math.abs(1 - 2 * (q.x * q.x + q.z * q.z)) > 0.75 || at.y > COIN.radius + 0.004) continue;      // lying, or not on the ground
      const yaw = Math.atan2(2 * (q.w * q.y + q.x * q.z), 1 - 2 * (q.y * q.y + q.z * q.z));
      c.setRotation({ x: 0, y: Math.sin(yaw / 2), z: 0, w: Math.cos(yaw / 2) }, true);
      c.setTranslation({ x: at.x, y: COIN.half + 0.0005, z: at.z }, true);
      c.setLinvel({ x: 0, y: 0, z: 0 }, true); c.setAngvel({ x: 0, y: 0, z: 0 }, true);
    }
  }

  /** Degrees between a piece's own up and the sky: 0 standing, 90 on its side, 180 legs in the air. */
  tilt(id: string): number {
    const q = this.byId.get(id)!.body.rotation();
    return (Math.acos(Math.max(-1, Math.min(1, 1 - 2 * (q.x * q.x + q.z * q.z)))) * 180) / Math.PI;
  }

  /** Circles on the ground where the furniture now is, for walking round it. */
  obstacles(crowd = false): { x: number; z: number; r: number }[] {
    const out: { x: number; z: number; r: number }[] = [];
    for (const p of this.pieces) {
      if (p.kind === "caixa") continue;
      const at = p.body.translation();
      if (p.kind !== "mesa") { out.push({ x: at.x, z: at.z, r: p.kind === "gaiola" ? CAGE.radius + 0.04 : p.kind === "banco" ? STOOL.radius + 0.03 : 0.3 }); continue; }
      const q = p.body.rotation();
      let ax = 1 - 2 * (q.y * q.y + q.z * q.z), az = 2 * (q.x * q.z - q.w * q.y);      // the table's long axis, flattened
      const l = Math.hypot(ax, az);
      if (l < 0.3) { out.push({ x: at.x, z: at.z, r: 0.45 }); continue; }               // standing on an end
      ax /= l; az /= l;
      // The body origin is between the feet. Once tipped, centre the footprint halfway
      // up the local legs and project both height and depth onto the paving.
      const x = at.x + TABLE.height * (q.x * q.y - q.w * q.z);
      const z = at.z + TABLE.height * (q.z * q.y + q.w * q.x);
      const up = Math.min(1, Math.abs(1 - 2 * (q.x * q.x + q.z * q.z)));
      const width = TABLE.depth / 2 * up + TABLE.height / 2 * Math.sqrt(1 - up * up);
      const r = Math.max(0.4, width) + (crowd && up < 0.2 ? 0.08 : 0);
      for (const k of [-0.53, 0, 0.53]) out.push({ x: x + ax * k, z: z + az * k, r });
    }
    if (crowd) out.push(...this.sweeps);
    return out;
  }

  /** How much money is moving, 0..1, for the sound of coins. */
  coinNoise(): number {
    let sum = 0;
    for (const c of this.coins) {
      if (c.isSleeping()) continue;
      const v = c.linvel(); sum += Math.min(1.5, Math.hypot(v.x, v.y, v.z));
    }
    return Math.min(1, sum / 30);
  }

  awake(): number {
    let n = 0;
    for (const p of this.pieces) if (!p.body.isSleeping()) n++;
    for (const c of this.coins) if (!c.isSleeping()) n++;
    return n;
  }

  dispose() { this.world.free(); }
}
