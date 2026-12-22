// Runs the ORIGINAL pass over a low stone wall on one hand in Node 24, over the walls of the recorded streets of Capernaum: whole runs,
// ordinary jumps where the pass is refused, and passes that somebody interrupts. The Swift tests compare the port with this file.
//   node ios/tools/gerar-referencias-salto.mjs            writes the fixture
//   node ios/tools/gerar-referencias-salto.mjs --conferir fails if the committed fixture no longer matches src/
import {root} from './cenario/gancho.mjs';
import {readFileSync} from 'node:fs';
import {keep} from './cenario/conferir.mjs';
import {recordedStreets} from './gerar-ruas.mjs';
import {Traversal} from '../../src/traversal.ts';
import {stoneAccess} from '../../src/traversal-stone.ts';
import {VillagePhysics} from '../../src/village-physics.ts';
import {rng} from '../../src/world-layout.ts';

const round = v => +(+v).toFixed(5) + 0, random = rng(7331);
const town = recordedStreets(JSON.parse(readFileSync(new URL('ios/Dados/ruas.json', root), 'utf8'))), physics = new VillagePhysics(town.terrain, town.homes, town.exterior);
const near = (a, b) => Math.abs(a - b) < .02;
// The walls are the only boxes of the yards with this size.
const walls = town.exterior.filter(b => near(b.hx, 1.3) && near(b.hz, .2) && near(b.top - b.bottom, .66));
if (walls.length < 40) throw Error(`only ${walls.length} walls`);

function run(wall, side, across, turn, o) {
  const s = Math.sin(wall.rot), c = Math.cos(wall.rot), at = (away, x) => ({x: wall.x + side * s * away + c * x, z: wall.z + side * c * away - s * x});
  // The run ends at the wall, `across` metres from its middle, turned by `turn` from straight on.
  const way = {x: -side * s, z: -side * c}, ux = way.x * Math.cos(turn) - way.z * Math.sin(turn), uz = way.z * Math.cos(turn) + way.x * Math.sin(turn);
  const goal = at(0, across), p = {x: round(goal.x - ux * o.lead), z: round(goal.z - uz * o.lead)}, heading = round(Math.atan2(ux, -uz));
  if (physics.blocked(p.x, p.z)) return null;
  const hero = {pos: {...p}, heading}, motion = new Traversal();
  let busy = null, jumped = -1, frames = 0;
  const access = stoneAccess(physics, walls, (x, z) => busy !== null && Math.hypot(x - busy[0], z - busy[1]) < busy[2]);
  const world = {support: (x, z, y, standing) => physics.supportAt(x, z, y, standing), riser: (x, z, y) => physics.riserAt(x, z, y), ceiling: (x, z, y) => physics.ceilingAt(x, z, y),
    move: (q, dx, dz, y, standing) => physics.moveBody(q, dx, dz, y, standing), ledge: access.ledge, vault: access.vault};
  motion.reset(hero.pos, physics.heightAt(p.x, p.z));
  const rows = [], poses = [], stop = o.stop && [round(goal.x + ux * o.stop[0]), round(goal.z + uz * o.stop[0]), .3, o.stop[1]];
  for (; frames < 1.9 * o.fps; frames++) {
    const gap = (hero.pos.x - wall.x) * side * s + (hero.pos.z - wall.z) * side * c - wall.hz, jump = jumped < 0 && gap <= o.gap;
    if (jump) jumped = frames;
    busy = stop && jumped >= 0 && frames >= jumped + stop[3] ? stop : null;
    motion.update(1 / o.fps, hero, {x: ux * o.power, z: uz * o.power, run: o.run, jump}, world);
    const v = motion.pose.vault;
    if (jumped >= 0 && frames <= jumped + .8 * o.fps) {
      rows.push([hero.pos.x, motion.y, hero.pos.z, motion.vaulting ? 1 : 0, motion.followY].map(round));
      if (v) poses.push([frames, v.phase, v.weight, v.side, v.point.x, v.point.y, v.point.z, v.hip, v.offset].map(round));
    }
  }
  if (jumped < 0) return null;
  const total = motion.snapshot?.totals ?? motion.diagnostics?.total;
  return {start: [p.x, p.z, heading], stick: [round(ux * o.power), round(uz * o.power)], fps: o.fps, run: o.run ? 1 : 0, jump: jumped, stop: stop ? [...stop.slice(0, 3), jumped + stop[3]] : [],
    frames, end: [hero.pos.x, motion.y, hero.pos.z].map(round), rows, poses, passed: poses.length ? poses.at(-1)[1] : 0};
}

const runs = [], kinds = {passed: 0, stopped: 0, refused: 0}, limits = {passed: 14, stopped: 8, refused: 10};
for (let n = 0; n < 6000 && Object.keys(kinds).some(k => kinds[k] < limits[k]); n++) {
  const o = {fps: [30, 60, 120][n % 3], run: n % 17 !== 5, power: n % 7 === 3 ? .8 : 1, gap: .7 + .6 * random(), lead: 2.4 + 2.2 * random(), stop: n % 4 === 1 ? [.6 + .5 * random(), 1 + Math.floor(random() * 6)] : null};
  const r = run(walls[Math.floor(random() * walls.length)], random() < .5 ? -1 : 1, 1.5 * (random() - .5), n % 5 === 2 ? .6 * (random() - .5) : .1 * (random() - .5), o);
  if (!r) continue;
  const kind = r.passed > .93 ? 'passed' : r.poses.length ? 'stopped' : 'refused';
  // A refused pass is only interesting beside the stone at the speed of a run.
  if (kinds[kind] >= limits[kind] || kind === 'refused' && (r.rows[0][1] < .15 || kinds.passed < 3)) continue;
  kinds[kind]++; delete r.passed; runs.push(r);
}
const text = JSON.stringify({fonte: 'ios/tools/gerar-referencias-salto.mjs', walls: walls.map(b => [b.x, b.z, b.hx, b.hz, b.rot, b.bottom, b.top]), runs}).replaceAll('},{', '},\n{') + '\n';
if (!process.argv.includes('--conferir')) console.log(walls.length, 'muretas', kinds, Math.round(text.length / 1024), 'kB');
keep('ios/GTACore/Tests/GTACoreTests/Fixtures/vault.json', text);
