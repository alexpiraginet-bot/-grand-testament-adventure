// Rows the ORIGINAL skiff in Node 24: boarding, the lake among the fleet and the shallows, the deck, over the side, back
// on board, the way home and the pier. The Swift tests compare the port with this file.
//   node ios/tools/gerar-referencias-barco.mjs            writes the fixture
//   node ios/tools/gerar-referencias-barco.mjs --conferir fails if the committed fixture no longer matches src/
import {root, THREE} from './cenario/gancho.mjs';
import {readFileSync} from 'node:fs';
import {keep} from './cenario/conferir.mjs';
import {Terrain, decodeHeights} from '../../src/terrain.ts';
import {rng} from '../../src/world-layout.ts';
import {lakeElevation} from '../../src/lake-surface.ts';
import {BOATS, boatPose, hull} from '../../src/harbor-fleet.ts';
import {hullResponse} from '../../src/hull-response.ts';
import {SKIFF_FLOATATION} from '../../src/harbor-ride-buoyancy.ts';
import {LakeChart} from '../../src/lake-voyage-water.ts';
import {GATE} from '../../src/harbor-ride-pilot.ts';
import {harborRide} from '../../src/harbor-ride.ts';

const json = path => JSON.parse(readFileSync(new URL(path, root), 'utf8')), round = v => +(+v).toFixed(5) + 0;
const terrain = new Terrain(json('public/world/cafarnaum.json'), decodeHeights(json('public/world/cafarnaum-heights.json')));

// 1. The hulls.
const boats = BOATS.map(b => [b.x, b.z, b.rot, b.scale, ['full', 'reefed', 'bare'].indexOf(b.sail), b.drift ?? 0]);
const responses = [[.93, 'bare', 1, 0], [1, 'full', 1, 0], [1.05, 'full', 3, 120], [.89, 'reefed', 2, 0], [.96, 'bare', 5, 900]].map(([scale, sail, crew, cargoKg]) => {
  const r = hullResponse({scale, sail, crew, cargoKg});
  return {scale, sail, crew, cargo: cargoKg, values: [r.crew, r.massKg, r.sink, r.inertia, r.drag, r.row, r.turn, r.damping, r.wave].map(v => +v.toFixed(8))};
});
const floatation = ['volume', 'area', 'centre', 'pitchMoment', 'rollMoment', 'sink', 'trim', 'heaveRate', 'pitchRate', 'rollRate'].map(k => +SKIFF_FLOATATION[k].toFixed(8));
const shape = [[-.9, 0, -1], [-.4, .3, 1], [0, .46, 1], [.3, 1, -1], [.85, .7, 1]].map(([t, u, s]) => [t, u, s, ...hull(t, u, s).map(round)]);
const moored = [0, 4, 7, 9, 15].flatMap(i => [0, 13.7, 88.2].map(t => {
  const p = boatPose(BOATS[i], t, i);
  return [i, t, ...[p.x, p.y, p.z, p.yaw, p.pitch, p.roll].map(round)];
}));

// 2. Free water, straight ways and the way home.
const chart = new LakeChart(terrain, GATE, 0, () => true), random = rng(3187), margins = [], ways = [], courses = [];
const spot = () => ({x: round(-160 + 330 * random()), z: round(352 + 260 * random())});
for (let i = 0; i < 260; i++) {
  const p = i % 2 ? spot() : {x: round(-20 + 90 * random()), z: round(340 + 70 * random())}, contacts = [], m = chart.margin(p.x, p.z, contacts);
  margins.push([p.x, p.z, ...[m.margin, m.nx, m.nz].map(round), m.traffic ? 1 : 0, contacts.length]);
}
for (let i = 0; i < 160; i++) {
  const a = spot(), b = spot();
  ways.push([a.x, a.z, b.x, b.z, chart.clear(a, b) ? 1 : 0]);
}
for (let i = 0; i < 60; i++) {
  const a = spot(), trail = [GATE, ...Array.from({length: i % 4}, spot)];
  courses.push({from: [a.x, a.z], trail: trail.map(p => [p.x, p.z]), legs: chart.course(a, null, trail).map(l => [round(l.x), round(l.z), l.through ? 1 : 0, ...l.arc ? [l.arc.start, l.arc.end, l.arc.length].map(round) : []])});
}

// 3. One long outing. Each step holds the stick for some seconds and may press a button first.
const steps = [
  {s: 1, use: 'ride:board'}, {s: 14}, {s: 6, y: 1}, {s: 3, y: 1, x: .6}, {s: 10, y: 1, run: 1}, {s: 5, y: -1}, {s: 4, x: -1}, {s: 14, y: 1, run: 1}, {s: 3},
  {s: 2, use: 'ride:deck'}, {s: 2, x: 1}, {s: 1.5, x: -.5, y: 1}, {s: 2.5, x: -1, run: 1}, {s: 3, use: 'ride:deck'},
  {s: 9, y: 1, x: -.7}, {s: 18, y: 1, run: 1}, {s: 5, y: .5, x: 1}, {s: 22, y: 1, run: 1}, {s: 4, y: -1, x: .3}, {s: 3},
  {s: 3, side: 1}, {s: 5, helm: 1}, {s: 8, y: 1, x: .2}, {s: 3, side: -1}, {s: 2, helm: 1},
  {s: 6, use: 'ride:home'}, {s: 4, use: 'ride:manual', y: 1}, {s: 25, y: 1, x: .15, run: 1}, {s: 90, use: 'ride:home'}, {s: 20}, {s: 4, use: 'ride:land'},
  {s: 2}, {s: 16, use: 'ride:board'}, {s: 30, y: 1}, {s: 60, use: 'ride:home'}, {s: 4, use: 'ride:land'}, {s: 2},
];
let time = 0;
const group = new THREE.Group(), wood = new THREE.MeshStandardMaterial();
const ride = harborRide(group, {wood, fabric: wood, stone: wood, rope: wood}, false, lakeElevation, terrain, []);
const player = {pos: {x: 24.9, z: 356.6}, heading: 2.1}, cam = {yaw: 2.1, pitch: .2, idle: 9}, hero = new THREE.Group(), wrists = ['Left', 'Right'].map(side => {
  const o = new THREE.Object3D();
  o.name = 'mixamorig' + side + 'Hand';
  hero.add(o);
  return o;
});
const phases = [], rows = [], events = [], dt = 1 / 60;
let frame = 0, splashes = 0;
ride.onSplash(() => splashes++);
for (const step of steps) {
  const event = {frame, says: null};
  if (step.use) {
    const list = ride.targets(player.pos).filter(t => /^ride:(board|home|manual|land|deck)$/.test(t.id));
    event.offers = list.map(t => [t.id, t.label]);
    event.says = ride.use(step.use, player, cam, false, false);
  }
  if (step.side) event.jumped = ride.dropAnchor(step.side) ? 1 : 0;
  if (step.helm) event.taken = ride.takeHelm(4) ? 1 : 0;
  events.push(event);
  for (let i = 0; i < Math.round(step.s * 60); i++, frame++) {
    time += dt;
    ride.prepareFleet(time, dt, undefined);
    const input = {move: {x: step.x ?? 0, y: step.y ?? 0}, run: !!step.run};
    if (ride.active) ride.tick(player, cam, input, true, dt, time);
    // `update` also moves the boat that he left at anchor.
    ride.update(time, player.pos, .6);
    const oars = ride.gesture?.oars;
    hero.position.set(player.pos.x, ride.seat.y, player.pos.z);
    hero.rotation.y = -player.heading;
    if (oars) wrists.forEach((o, k) => o.position.set(...oars[k ? 'right' : 'left']));
    hero.updateMatrixWorld(true);
    ride.hands(hero);
    if (frame % 40) continue;
    const s = ride.snapshot(), view = ride.active ? ride.view(true) : null, wake = group.getObjectByName('Ondas da esteira');
    let phase = phases.indexOf(s.phase);
    if (phase < 0) phase = phases.push(s.phase) - 1;
    let foam = 0;
    if (wake?.visible) for (let k = 0; k < wake.geometry.drawRange.count / 12 + 1; k++) foam += [0, 1, 2, 3].reduce((n, e) => n + wake.geometry.attributes.color.getW(k * 4 + e), 0);
    rows.push({n: [frame, phase, s.alert ? s.alert === 'fleet' ? 1 : 2 : 0, s.trips, s.path.length, splashes],
      boat: [s.pose.x, s.pose.y, s.pose.z, s.pose.yaw, s.pose.pitch, s.pose.roll, s.speed, s.turn, s.effort, s.travelled, s.rampFold].map(round),
      hero: [player.pos.x, player.pos.z, player.heading, cam.yaw, ...s.support].map(round), deck: [s.deck.x, s.deck.z, s.deck.roll, s.deck.pitch].map(round),
      oars: s.oars.flatMap(o => [o.visible ? 1 : 0, o.wet ? 1 : 0, ...(o.visible ? o.tip : [0, 0, 0]).map(round)]), foam: +foam.toFixed(3),
      ...view && {title: view.objective, message: view.narrative, dist: view.dist === null ? null : round(view.dist)}});
  }
}
const lines = list => '[\n' + list.map(v => JSON.stringify(v)).join(',\n') + '\n]';
keep(new URL('../GTACore/Tests/GTACoreTests/Fixtures/boat.json', import.meta.url), `{"boats":${JSON.stringify(boats)},
"responses":${lines(responses)},
"floatation":${JSON.stringify(floatation)},
"shape":${JSON.stringify(shape)},
"moored":${lines(moored)},
"margins":${lines(margins)},
"ways":${JSON.stringify(ways)},
"courses":${lines(courses)},
"steps":${lines(steps)},
"events":${lines(events)},
"phases":${JSON.stringify(phases)},
"rows":${lines(rows)}}
`);
if (!process.argv.includes('--conferir')) {
  console.log(phases.join(' '), rows.length, 'linhas', splashes, 'respingos', ways.filter(w => w[4]).length, 'caminhos livres');
  for (const e of events) console.log(e.frame, JSON.stringify(e).slice(0, 170));
  for (const r of rows.filter((_, i) => i % 14 === 0)) console.log(r.n.join(' '), phases[r.n[1]], r.boat.slice(0, 7).join(' '), '|', r.foam, r.title ?? '', r.dist ?? '');
}
