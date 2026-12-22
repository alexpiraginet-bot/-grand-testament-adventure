// Runs the ORIGINAL TypeScript in Node 24 and records what it answers. The Swift tests compare the port with this file.
//   node ios/tools/gerar-referencias.mjs            writes the fixture
//   node ios/tools/gerar-referencias.mjs --conferir fails if the committed fixture no longer matches src/
import { readFileSync, writeFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { Terrain, decodeHeights } from '../../src/terrain.ts';
import { rng, missionRoutes, settlementLayout } from '../../src/world-layout.ts';
import { districts } from '../../src/districts.ts';
import { planDwelling, doorPose } from '../../src/dwelling-plan.ts';
import { renderedGroundHeight, footprintHeightRange } from '../../src/village-house-placement.ts';
import { VillagePhysics } from '../../src/village-physics.ts';
import { Traversal } from '../../src/traversal.ts';
import { stepBoom, stepSpring, stepSpringMoving } from '../../src/camera.ts';
import { stickOrigin, stickVector } from '../../src/joystick.ts';
import { goals, heading } from '../../src/episode.ts';
import { initialState, start, step, readingTime, distanceToGoal } from '../../src/missions.ts';
import { buildJourneyHint, journeyRoute } from '../../src/journey.ts';
import { cadence } from '../../src/foot-gait.ts';

const root = new URL('../../', import.meta.url);
const target = new URL('../GTACore/Tests/GTACoreTests/Fixtures/reference.json', import.meta.url);
const json = p => JSON.parse(readFileSync(new URL(p, root), 'utf8'));
const meta = json('public/world/cafarnaum.json'), ep = json('src/data/mc-pescadores.json');
const terrain = new Terrain(meta, decodeHeights(json('public/world/cafarnaum-heights.json')));

const random = rng(20261222), range = (a, b) => a + (b - a) * random();
const seeds = [611, 2977, 0].map(seed => { const r = rng(seed); return { seed, values: Array.from({ length: 12 }, r) }; });
const ground = Array.from({ length: 240 }, (_, i) => {
  const reach = i < 200 ? 420 : 1700, x = range(-reach, reach), z = range(-reach, reach);
  return { x, z, height: terrain.heightAt(x, z), slope: terrain.slopeAt(x, z),
    drawn: renderedGroundHeight(terrain, x, z), coarse: renderedGroundHeight(terrain, x, z, 192) };
});

const cap = meta.places.find(p => p.id === 'Capernaum');
const routes = missionRoutes(terrain);
const town = settlementLayout(terrain, routes, cap.x, cap.z), lots = districts(terrain, town, routes);
const homes = lots.map((b, i) => planDwelling(terrain, b, i));
const lot = b => [b.x, b.z, b.y, b.w, b.d, b.h, b.foundation, b.rot, b.variant];
const block = b => [b.x, b.z, b.w, b.d, b.bottom, b.top];
const sum = list => list.reduce((n, b) => n + block(b).reduce((a, v, i) => a + v * (i + 1), 0), 0);
const digest = h => ({ style: h.style, y: h.plan.y, rot: h.plan.rot, foundation: h.plan.foundation, h: h.plan.h, partition: h.partition,
  gate: h.gate.x, counts: [h.walls, h.roofs, h.posts, h.openings, h.fixtures, h.steps].map(v => v.length),
  walls: sum(h.walls), roofs: sum(h.roofs), posts: sum(h.posts), steps: sum(h.steps),
  openings: h.openings.reduce((n, o, i) => n + (i + 1) * (o.x + 2 * o.z + 3 * o.width + 4 * o.bottom + 5 * o.top), 0),
  fixtures: h.fixtures.map(f => [f.kind, f.x, f.z, f.radius, f.h]) });
const footprints = lots.slice(0, 40).map(b => { const r = footprintHeightRange(terrain, { ...b, rot: b.rot + .37 }, 192); return [r.min, r.max]; });

const world = new VillagePhysics(terrain, homes, []);
const moves = [], rays = [], columns = [];
for (let i = 0; i < 400; i++) {
  const b = homes[Math.floor(random() * homes.length)].plan;
  const from = { x: b.x + range(-8, 8), z: b.z + range(-8, 8) }, dx = range(-3, 3), dz = range(-3, 3);
  const floor = world.heightAt(from.x, from.z), lift = i % 4 === 0 ? range(0, 1.1) : 0;
  const to = world.moveBody(from, dx, dz, floor + lift, !lift);
  moves.push([from.x, from.z, dx, dz, floor + lift, lift ? 0 : 1, to.x, to.z]);
  const y = floor + 1.5, end = { x: from.x + range(-6, 6), y: y + range(-1, 3), z: from.z + range(-6, 6) };
  rays.push([from.x, y, from.z, end.x, end.y, end.z, world.ray({ ...from, y }, end, .16), Number(world.cameraSolid(end.x, end.y, end.z))]);
  const ceiling = world.ceilingAt(from.x, from.z, floor);
  columns.push([from.x, from.z, floor, world.supportAt(from.x, from.z, floor + 1, false), Number.isFinite(ceiling) ? ceiling : -1,
    world.riserAt(from.x, from.z, floor), Number(world.blocked(from.x, from.z))]);
}
const door = homes[5], leaf = doorPose(door, .37);

/** One texel in 211 of the ripples of the lake. The turbulence is private to its module, so its text runs here. */
function ripples() {
  const source = readFileSync(new URL('src/lake-surface.ts', root), 'utf8');
  const part = name => { const i = source.indexOf('function ' + name); return source.slice(i, source.indexOf('\n}', i) + 2); };
  const code = stripTypeScriptTypes(part('lakeNormalPixels') + '\n' + part('packTurbulence'));
  const pixels = new Function('rng', code + '\nconst p = lakeNormalPixels(); packTurbulence(p, 256); return p;')(rng);
  return Array.from({ length: Math.ceil(pixels.length / 211) }, (_, i) => pixels[i * 211]);
}

/** A scripted walk of the real controller through the real village. */
function walk(points, options = {}) {
  const physics = new VillagePhysics(terrain, homes, []), motion = new Traversal();
  const body = { pos: { ...points[0] }, heading: heading(points[0], points[1]) };
  const space = {
    support: (x, z, y, standing) => physics.supportAt(x, z, y, standing), riser: (x, z, y) => physics.riserAt(x, z, y),
    ceiling: (x, z, y) => physics.ceilingAt(x, z, y), move: (p, dx, dz, y, standing) => physics.moveBody(p, dx, dz, y, standing),
    wave: (x, z) => .028 * Math.sin(.54 * x + .21 * z),
  };
  motion.reset(body.pos, space.support(body.pos.x, body.pos.z, Infinity, false));
  const trace = []; let next = 1;
  for (let i = 0; i < options.frames; i++) {
    const goal = points[next], dx = goal.x - body.pos.x, dz = goal.z - body.pos.z, l = Math.hypot(dx, dz) || 1;
    if (l < 1.2 && next < points.length - 1) next++;
    const drive = { x: dx / l, z: dz / l, run: i % 400 > 150, jump: i % 97 === 60 };
    motion.update(1 / options.hz, body, drive, space);
    if (i % 20 === 19) trace.push([body.pos.x, body.pos.z, body.heading, motion.y, motion.vy, motion.vx, motion.vz, motion.stroke, motion.swim, motion.mode]);
  }
  const d = motion.diagnostics();
  return { points: points.map(p => [p.x, p.z]), hz: options.hz, frames: options.frames, trace,
    totals: [d.jumps, d.falls, d.landings, d.entries, d.kicks, d.stumbles], swum: d.swum };
}
const at = p => ({ x: p[0], z: p[1] });
const lane = [at([routes[0].ax, routes[0].az]), ...routes.map(s => at([s.bx, s.bz]))];
const walks = [
  walk(lane, { hz: 60, frames: 9000 }),
  walk(lane, { hz: 30, frames: 2400 }),
  // straight through the houses: slides along walls, doors, furniture and stairs
  ...[[-95, 6], [94, 5], [1, -103]].map(([x, z]) => walk([at([x - 45, z - 38]), at([x + 45, z + 41]), at([x - 40, z + 45])], { hz: 60, frames: 2400 })),
  walk([at(meta.points.beach), at(meta.points.barco), at(meta.points.simao)], { hz: 60, frames: 2400 }),
];

const springs = [];
for (const dt of [1 / 144, 1 / 60, 1 / 30, .25]) {
  const s = { x: 3, v: -1 }, m = { x: 2, v: -3 }, b = { x: 1.2, v: 0 };
  for (let i = 0; i < 8; i++) { stepSpring(s, .4, 14, dt); stepSpringMoving(m, i * .1, i * .1 + .1, 14, dt); stepBoom(b, 4.4 - i * .2, 14, dt); }
  springs.push({ dt, held: [s.x, s.v], moving: [m.x, m.v], boom: [b.x, b.v] });
}
const rest = { x: 72, y: 712 };
const sticks = Array.from({ length: 40 }, () => {
  const touch = { x: range(0, 220), y: range(560, 820) }, origin = stickOrigin(rest, touch), s = stickVector(rest, touch);
  return [touch.x, touch.y, origin.x, origin.y, s.x, s.y, Number(s.run), s.knob.x, s.knob.y];
});

// the whole episode, visiting the goals of the real map
const plan = goals(meta), state = initialState(), log = [], hints = [];
start(state);
for (let i = 0; i < 400 && state.phase !== 'done'; i++) {
  const pos = i < 5 ? at(meta.points.start) : plan[state.mission].at, action = i % 3 === 0;
  hints.push(buildJourneyHint(state, distanceToGoal(state, plan, pos), true));
  for (const e of step(state, ep, plan, { pos, groundHeight: terrain.heightAt(pos.x, pos.z), action }, .1))
    log.push([i, e.type, e.mission ?? -1, state.filled]);
}
const guide = [[0, 0], [20, 180], [-60, 330]].map(p => ({ from: p, route: journeyRoute(routes, at(p), plan[1].at).map(q => [q.x, q.z]) }));

const out = {
  fonte: 'ios/tools/gerar-referencias.mjs', capernaum: [cap.x, cap.z], seeds, ground,
  routes: routes.map(s => [s.ax, s.az, s.bx, s.bz, s.r]), townCount: town.length, lots: lots.map(lot), dwellings: homes.map(digest), footprints,
  moves, rays, columns, leaf: [leaf.x, leaf.z, leaf.hx, leaf.hz, leaf.rot, leaf.bottom, leaf.top], walks, springs, sticks,
  episode: { log, hints, reading: ep.missoes.filter(m => m.fala).map(m => readingTime(m.fala.texto)), completedAt: state.completedAt },
  ripples: ripples(), guide, cadence: [0, .05, .6, 1.2, 2, 2.5, 4, 5.2].map(v => [v, cadence(v), cadence(v, .4)]),
};
const text = JSON.stringify(out) + '\n';
if (process.argv.includes('--conferir')) {
  if (readFileSync(target, 'utf8') !== text) { console.error('A referência versionada difere do TypeScript atual. Rode o gerador e porte a mudança.'); process.exit(1); }
  console.log('Referência igual ao TypeScript atual.');
} else writeFileSync(target, text);
console.log(`${homes.length} casas, ${routes.length} trechos, ${moves.length} colisões, ${walks.reduce((n, w) => n + w.trace.length, 0)} amostras de caminhada, ${text.length} bytes`);
console.log(walks.map(w => w.totals.join('/') + ' ' + [...new Set(w.trace.map(t => t[9]))].join(',')).join('\n'));
