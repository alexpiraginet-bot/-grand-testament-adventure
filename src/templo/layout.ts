// The outer court laid out as numbers, with no rendering: where the walls, columns, tables, seats, cages and people
// are. Pure and deterministic, so the tests can check it (test/templo-layout.test.ts) and the physics, the people and
// the scene all read the same court. x grows east, z grows south, metres; heading 0 looks north (-z), clockwise.
import type { Vec2 } from "../missions.ts";

export type Role = "cambista" | "vendedor" | "comprador" | "peregrino";
export type Furniture = { id: string; kind: "mesa" | "cadeira"; x: number; z: number; yaw: number };
export type Cage = { id: string; x: number; z: number; yaw: number; owner: string };
export type Stool = { id: string; x: number; z: number; owner: string };
export type PersonSpot = {
  id: string; role: Role; x: number; z: number; heading: number; seated: boolean;
  anchor: string | null;        // the table or seat this person is at
  model: number; palette: number; height: number; build: number;
  stroll: Vec2 | null;          // pilgrims walk slowly between their place and this point
};
export type Column = { x: number; z: number; radius: number };
export type Layout = {
  court: typeof COURT; tables: Furniture[]; chairs: Furniture[]; cages: Cage[]; stools: Stool[];
  people: PersonSpot[]; columns: Column[];
};

export const TABLE = { length: 1.56, depth: 0.78, height: 0.78, top: 0.06, leg: 0.07, reach: 1.75 } as const;
export const CHAIR = { width: 0.46, depth: 0.44, seat: 0.46, back: 0.96, reach: 1.45 } as const;
export const COURT = {
  hx: 22, hz: 15, wall: 9,                       // half width, half depth, wall height
  gate: { x: 0, z: 15, half: 2.6 },              // the way in, on the south wall
  exit: { x: 22, z: -2, half: 2.4 },             // where those who were selling and buying leave, on the east wall
  start: { x: 0, z: 21.5 },                      // the player begins outside the gate
  eastStop: 25, southStop: 24.82,                  // inner faces of the timber threshold and stone parapet
  inside: 12.6,                                  // north of this z the player is in the court
  portico: 4.5,                                  // depth of the covered walk along the north, east and west walls
  centre: { x: 0, z: 2 },
} as const;

/** mulberry32: the same court on every machine. */
export function rng(seed: number) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

/** Heading (0 = north, clockwise) from a to b. */
export const headingTo = (a: Vec2, b: Vec2) => Math.atan2(b.x - a.x, -(b.z - a.z));

/** A point given in a piece's own frame (x along its length, z across it), in the court. yaw turns clockwise seen from above. */
export function local(f: { x: number; z: number; yaw: number }, lx: number, lz: number): Vec2 {
  const c = Math.cos(f.yaw), s = Math.sin(f.yaw);
  return { x: f.x + lx * c - lz * s, z: f.z + lx * s + lz * c };
}

const deg = (d: number) => (d * Math.PI) / 180;
// Money changers' tables, in the open middle of the court; the last number is which short end the changer sits at.
const TABLES: [number, number, number, 1 | -1][] = [
  [-2.5, 7.0, 8, 1], [4.6, 4.2, -16, -1], [-6.8, 1.6, 24, 1], [1.4, -1.8, 5, -1], [8.6, -0.6, -30, 1], [-1.6, -6.4, -10, 1],
];
// The seats of those who sold doves, along the west side, facing the middle of the court.
const CHAIRS: [number, number, number][] = [[-12.5, 6.0, 78], [-14.2, 1.2, 96], [-12.0, -3.6, 104], [-9.4, -7.6, 128], [-15.0, 9.4, 70]];
// Where the pilgrims stand, and how far (dx, dz) they stroll.
const PILGRIMS: [number, number, number, number][] = [
  [-19.2, -11.6, 9, 0], [-7.5, -12.4, 0, 0], [6.5, -12.2, -8, 0], [18.8, -8.5, 0, 7], [19.0, 6.5, 0, -6],
  [13.5, 9.5, -5, 1.5], [-18.6, -4.5, 0, 6], [10.5, -9.0, 0, 0], [11.4, -8.6, 0, 0], [5.5, 11.2, 0, 0],
];

export function temploLayout(n: { mesas: number; cadeiras: number }): Layout {
  if (n.mesas < 1 || n.mesas > TABLES.length || n.cadeiras < 1 || n.cadeiras > CHAIRS.length) throw new Error("Templo: quantidade fora do pátio");
  const r = rng(2112);
  const people: PersonSpot[] = [];
  const body = (role: Role, i: number) => {
    // ten adult models, twelve wardrobes: neighbours at the same table never share both
    const model = (i * 3 + (role === "cambista" ? 0 : role === "vendedor" ? 4 : role === "comprador" ? 7 : 2)) % 10;
    return { model, palette: (i * 5 + model + (role === "peregrino" ? 3 : 0)) % 12, height: 1.62 + r() * 0.16, build: 0.96 + r() * 0.1 };
  };
  const tables: Furniture[] = [], chairs: Furniture[] = [], cages: Cage[] = [], stools: Stool[] = [];
  let k = 0;
  for (let i = 0; i < n.mesas; i++) {
    const [x, z, d, end] = TABLES[i];
    const t: Furniture = { id: `mesa${i + 1}`, kind: "mesa", x, z, yaw: deg(d) };
    tables.push(t);
    // the changer sits at one short end, clear of both long sides: whichever side the table goes over, nobody is under it
    const seat = local(t, end * (TABLE.length / 2 + 0.52), 0);
    stools.push({ id: `banco${i + 1}`, x: seat.x, z: seat.z, owner: t.id });
    people.push({ id: `cambista${i + 1}`, role: "cambista", ...seat, heading: headingTo(seat, t), seated: true, anchor: t.id, stroll: null, ...body("cambista", k++) });
    // those buying stand at the other end and at one far corner, never in front of the middle of a long side
    const a = local(t, -end * (TABLE.length / 2 + 0.62), 0.1);
    people.push({ id: `comprador${i + 1}a`, role: "comprador", ...a, heading: headingTo(a, t), seated: false, anchor: t.id, stroll: null, ...body("comprador", k++) });
    if (i % 2 === 0) {
      const b = local(t, -end * (TABLE.length / 2 + 0.3), -(TABLE.depth / 2 + 0.95));
      people.push({ id: `comprador${i + 1}b`, role: "comprador", ...b, heading: headingTo(b, t), seated: false, anchor: t.id, stroll: null, ...body("comprador", k++) });
    }
  }
  for (let i = 0; i < n.cadeiras; i++) {
    const [x, z, d] = CHAIRS[i];
    const c: Furniture = { id: `cadeira${i + 1}`, kind: "cadeira", x, z, yaw: deg(d) };
    chairs.push(c);
    // a chair's own -z is its front: the seller sits looking that way
    const front = local(c, 0, -1);
    people.push({ id: `vendedor${i + 1}`, role: "vendedor", x, z, heading: headingTo(c, front), seated: true, anchor: c.id, stroll: null, ...body("vendedor", k++) });
    // the cages stand to the seller's sides, out of the way a seat falls (forwards or backwards)
    for (const [j, lx, lz] of [[0, 1.5, -0.25], [1, -1.45, -0.1], [2, 2.25, 0.35]] as const) {
      const p = local(c, lx, lz);
      cages.push({ id: `gaiola${i + 1}${"abc"[j]}`, ...p, yaw: r() * Math.PI, owner: c.id });
    }
    if (i % 2 === 0) {
      const b = local(c, 0.85, -1.75);
      people.push({ id: `comprador-p${i + 1}`, role: "comprador", ...b, heading: headingTo(b, c), seated: false, anchor: c.id, stroll: null, ...body("comprador", k++) });
    }
  }
  PILGRIMS.forEach(([x, z, dx, dz], i) => {
    const moves = dx !== 0 || dz !== 0;
    const face = moves ? headingTo({ x, z }, { x: x + dx, z: z + dz }) : headingTo({ x, z }, COURT.centre);
    people.push({ id: `peregrino${i + 1}`, role: "peregrino", x, z, heading: face, seated: false, anchor: null,
      stroll: moves ? { x: x + dx, z: z + dz } : null, ...body("peregrino", k++) });
  });

  // One row of columns carries the covered walk along the north, east and west walls.
  const columns: Column[] = [];
  const inX = COURT.hx - COURT.portico, inZ = COURT.hz - COURT.portico;
  for (let x = -inX; x <= inX + 1e-6; x += 3.5) columns.push({ x, z: -inZ, radius: 0.46 });
  for (let z = -inZ + 3.5; z <= COURT.hz - 3; z += 3.5) for (const side of [-1, 1]) {
    if (side === 1 && Math.abs(z - COURT.exit.z) < COURT.exit.half + 0.4) continue;     // keep the way out open
    columns.push({ x: side * inX, z, radius: 0.46 });
  }
  return { court: COURT, tables, chairs, cages, stools, people, columns };
}

/** Whether a point is where the player may walk: inside the court (or on the way in), outside every column. */
export function walkable(l: Layout, p: Vec2, radius = 0.32): boolean {
  const { hx, hz, gate, exit, southStop, eastStop } = l.court;
  const inCourt = Math.abs(p.x) <= hx - radius && Math.abs(p.z) <= hz - radius;
  const inGate = Math.abs(p.x - gate.x) <= gate.half - radius && p.z >= hz - radius && p.z <= southStop - radius;
  const inExit = Math.abs(p.z - exit.z) <= exit.half - radius && p.x >= hx - radius && p.x <= eastStop - radius;
  if (!inCourt && !inGate && !inExit) return false;
  // The 60 cm lower drum projects beyond the shaft at ankle height.
  return l.columns.every(c => (p.x - c.x) ** 2 + (p.z - c.z) ** 2 >= (.6 + radius) ** 2);
}
