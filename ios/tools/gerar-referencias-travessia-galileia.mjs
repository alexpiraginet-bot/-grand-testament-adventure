// Crosses the lake with the ORIGINAL skiff: free water and passages to the four piers, the sail in the hands of the player,
// a passage to another town, the walk along its pier, back on board, and home. GalileeVoyageTests repeats it.
//   node ios/tools/gerar-referencias-travessia-galileia.mjs            writes galilee-voyage.json
//   node ios/tools/gerar-referencias-travessia-galileia.mjs --conferir fails if the committed file no longer matches src/
import {THREE, root} from './cenario/gancho.mjs';
import {readFileSync} from 'node:fs';
import {keep} from './cenario/conferir.mjs';
import {coreStations, homes, market, roads, terrain, towns} from './gerar-galileia.mjs';
import {recordedStreets} from './gerar-ruas.mjs';
import {accessTrails} from '../../src/galilee-access.ts';
import {VillagePhysics} from '../../src/village-physics.ts';
import {rng} from '../../src/world-layout.ts';
import {lakeElevation} from '../../src/lake-surface.ts';
import {pierPoint} from '../../src/lake-voyage-ports.ts';
import {LakeChart} from '../../src/lake-voyage-water.ts';
import {GATE} from '../../src/harbor-ride-pilot.ts';
import {harborRide} from '../../src/harbor-ride.ts';

const round = (v, d = 5) => +(+v).toFixed(d) + 0, json = path => JSON.parse(readFileSync(new URL(path, root), 'utf8'));
const lanes = [...roads, ...accessTrails(), ...towns.flatMap(t => t.streets)];
const village = recordedStreets(json('ios/Dados/ruas.json')), exterior = [...village.exterior, ...market.slice(coreStations).flatMap(s => s.colliders)];
const physics = new VillagePhysics(terrain, [...homes, ...towns.flatMap(t => t.homes)], exterior), blocked = (x, z) => physics.blocked(x, z);

// 1. The chart: around each pier, on the open lake and between them.
const chart = new LakeChart(terrain, GATE, .475 * .93, blocked), random = rng(6113), span = v => (random() - .5) * v;
const near = p => ({x: round(p.x + span(150), 3), z: round(p.z + span(150), 3)}), open = () => ({x: round(-3800 + 7600 * random(), 3), z: round(500 + 12000 * random(), 3)});
const margins = [], ways = [], courses = [];
for (let i = 0; i < 240; i++) {
  const p = i % 5 === 4 ? open() : near(chart.ports[i % 5 % chart.ports.length].berth), contacts = [], m = chart.margin(p.x, p.z, contacts);
  margins.push([p.x, p.z, ...[m.margin, m.nx, m.nz].map(v => round(v)), m.traffic ? 1 : 0, contacts.length]);
}
for (let i = 0; i < 80; i++) {
  const a = i % 2 ? near(chart.ports[i % 4].approach) : open(), b = i % 3 ? near(chart.ports[i % 4].approach) : open();
  ways.push([a.x, a.z, b.x, b.z, chart.clear(a, b) ? 1 : 0]);
}
for (let i = 0; i < 72; i++) {
  const port = i % 5 === 4 ? null : chart.ports[i % 4], other = chart.ports[(i + 1 + i % 3) % 4];
  const from = [() => ({...GATE}), () => ({...other.approach}), open, () => near((port ?? other).approach), () => near(other.berth)][i % 7 % 5]();
  const trail = [{...GATE}, ...Array.from({length: i % 4}, (_, k) => k % 2 ? open() : near((port ?? other).approach))];
  courses.push({port: port?.site.id ?? '', from: [from.x, from.z], trail: trail.map(p => [p.x, p.z]),
    legs: chart.course(from, port, trail).map(l => [round(l.x, 4), round(l.z, 4), l.through ? 1 : 0, ...l.arc ? [l.arc.start, l.arc.end, l.arc.length].map(v => round(v)) : []])});
}

// 2. The journey. A step holds the stick for some seconds, or until a phase begins, and may first press a button, mark a
// place on the map, stand him somewhere on land or start again at a port.
const group = new THREE.Group(), plain = new THREE.MeshStandardMaterial(), mats = {wood: plain, wicker: plain, fabric: plain, rock: plain};
const ride = harborRide(group, mats, true, lakeElevation, terrain, []);
const refused = ride.targets({x: 24.9, z: 356.6}).length, opened = ride.useLake(terrain, blocked, {lanes});
const [gennesaret, magdala, tiberias, bethsaida] = ride.piers, on = (p, u, v = 0, turn = 0) => { const q = pierPoint(p, u, v); return [round(q.x), round(q.z), round(p.heading + turn)]; };
const steps = [
  {s: 1, use: 'ride:board'}, {s: 60, until: 'free'}, {s: 45, y: 1, run: 1, every: 90}, {s: 4, y: 1, x: .2}, {s: 3},
  // Under sail: slower and faster time, a turn, the brake, and in again near the pier.
  {s: 6, use: 'ride:canvas', y: 1, every: 20}, {s: 18, y: 1, run: 1, every: 60}, {s: 8, x: .8, y: .4}, {s: 5, use: 'ride:canvas', every: 20},
  {s: 5, use: 'ride:canvas'}, {s: 6, y: -1, every: 30}, {s: 2, mark: [24.36, 356.3]}, {s: 6, use: 'ride:sail'}, {s: 3, mark: null},
  // To the nearest town.
  {s: 1500, use: 'ride:travel-port-gennesaret', until: 'anchor', dt: 1 / 30, every: 480}, {s: 90, until: 'quay'}, {s: 60, until: 'ashore', every: 30}, {s: 2},
  {s: 1, put: on(gennesaret, 20, .3)}, {s: 1, put: on(gennesaret, -6)}, {s: 1, put: on(gennesaret, -.4, 1.1, .8)},
  {s: 60, use: 'ride:reboard', until: 'depart', every: 30}, {s: 90, until: 'free', every: 60}, {s: 2, y: 1},
  // The next one is marked on the map; on the way he takes the helm, swims and changes his mind.
  {s: 3, mark: [magdala.site.x + 9, magdala.site.z - 8]}, {s: 40, use: 'ride:bound-port-magdala', every: 100}, {s: 5, mark: [tiberias.site.x, tiberias.site.z]}, {s: 6, use: 'ride:manual'},
  {s: 3, side: 1}, {s: 2, helm: 1}, {s: 60, use: 'ride:bound-port-tiberias', dt: 1 / 30, every: 150}, {s: 20, use: 'ride:travel-port-magdala', every: 150},
  {s: 1500, until: 'ashore', dt: 1 / 30, every: 480}, {s: 1, put: on(magdala, 30, -.2)}, {s: 60, use: 'ride:reboard', until: 'free', every: 60},
  {s: 30, use: 'ride:travel-port-tiberias', every: 120}, {s: 1500, use: 'ride:turnback', until: 'dock', dt: 1 / 30, every: 480}, {s: 60, until: 'moored'}, {s: 5, use: 'ride:land'}, {s: 1},
  // Another visit begins where the last one ended, and he climbs aboard from the water.
  {s: 2, secure: 'port-bethsaida'}, {s: 1, put: on(bethsaida, 12)}, {s: 40, helm: 1, until: 'free', every: 60}, {s: 2, mark: [24.36, 356.3]}, {s: 1500, use: 'ride:home', until: 'moored', dt: 1 / 30, every: 480}, {s: 4, use: 'ride:land'},
];
const player = {pos: {x: 24.9, z: 356.6}, heading: 2.1}, cam = {yaw: 2.1, pitch: .2, idle: 9}, hero = new THREE.Group(), wrists = ['Left', 'Right'].map(side => {
  const o = new THREE.Object3D();
  o.name = 'mixamorig' + side + 'Hand';
  hero.add(o);
  return o;
});
const phases = [], texts = [], goals = [], rows = [], events = [], at = new THREE.Vector3(), index = (list, v) => { const i = list.indexOf(v); return i < 0 ? list.push(v) - 1 : i; };
let time = 0, frame = 0;
function look() {
  const s = ride.snapshot(), view = ride.active ? ride.view(true) : null, hands = ride.gesture?.oars, yard = group.getObjectByName('Verga')?.parent, route = view?.routes ?? [];
  const port = ride.piers.find(p => p.site.id === s.voyage.portId), dock = port && group.getObjectByName(port.site.label), away = Math.hypot(s.pose.x - player.pos.x, s.pose.z - player.pos.z);
  const row = {n: [frame, index(phases, s.phase), s.alert ? s.alert === 'fleet' ? 1 : 2 : 0, s.trips, s.voyage.landings, s.path.length],
    boat: [s.pose.x, s.pose.y, s.pose.z, s.pose.yaw, s.pose.pitch, s.pose.roll, s.speed, s.turn, s.effort, s.travelled, s.rampFold, s.voyage.sail, s.voyage.pace].map(v => round(v)),
    hero: [player.pos.x, player.pos.z, player.heading, cam.yaw, ...s.support, ride.floor(player.pos.x, player.pos.z) ?? -99].map(v => round(v)),
    goal: [index(goals, [s.goal.x, s.goal.z].map(v => round(v)).join()), index(goals, [s.spot.x, s.spot.z].map(v => round(v)).join()), index(texts, s.goal.label)]};
  if (view) Object.assign(row, {title: index(texts, view.objective), message: index(texts, view.narrative), route: [route.length, round(route.reduce((n, l) => n + Math.hypot(l.bx - l.ax, l.bz - l.az), 0), 3)]}, view.dist === null ? {} : {dist: round(view.dist, 4)});
  if (hands && !s.deck.active) row.hands = [...hands.left, ...hands.right].map(v => round(v));
  // Where two places of a shape, one metre apart on two axes, are on the lake.
  const spots = o => { group.updateMatrixWorld(true); return [[1, 0, 0], [0, 1, 1]].flatMap(p => o.localToWorld(at.set(...p)).toArray().map(v => round(v, 3))); };
  if (dock?.visible) {
    row.plank = [round(dock.getObjectByName('Prancha do ' + port.site.label).rotation.x), dock.getObjectByName('Amarras').visible ? 1 : 0];
    if (rows.length % 3 === 0) row.board = spots(dock.getObjectByName('Travessa articulada'));
  }
  if (yard?.parent.visible && away < 185) {
    group.updateMatrixWorld(true);
    const cloth = group.getObjectByName('Linho e ourelas de ocre'), p = cloth.geometry.attributes.position, sheets = group.getObjectByName('Escotas do veleiro'), q = sheets.geometry.attributes.position;
    row.yard = round(yard.rotation.y);
    // Some places of the cloth on the lake, and the ends of the ropes.
    if (rows.length % 3 === 0) {
      row.spars = [...spots(group.getObjectByName('Mastro e estais')), ...spots(group.getObjectByName('Verga'))];
      row.cloth = [0, 19, 58, 71, 104, 116].flatMap(i => cloth.localToWorld(at.fromBufferAttribute(p, i)).toArray().map(v => round(v, 3)));
      row.sheets = Array.from({length: sheets.geometry.drawRange.count / 9}, (_, k) => {
      at.set(0, 0, 0);
      for (let j = 0; j < 3; j++) at.x += q.getX(k * 3 + j) / 3, at.y += q.getY(k * 3 + j) / 3, at.z += q.getZ(k * 3 + j) / 3;
      return sheets.localToWorld(at).toArray().map(v => round(v, 3));
      }).flat();
    }
  }
  rows.push(row);
}
for (const step of steps) {
  const event = {frame, dt: step.dt === undefined ? 60 : Math.round(1 / step.dt), every: step.every ?? 60, x: step.x ?? 0, y: step.y ?? 0, run: step.run ?? 0}, dt = 1 / event.dt;
  if (step.secure) { ride.secure(step.secure); event.secure = step.secure; }
  if (step.put) { Object.assign(player.pos, {x: step.put[0], z: step.put[1]}); player.heading = step.put[2]; event.put = step.put; }
  if (step.mark !== undefined) { event.mark = step.mark ?? []; event.marked = ride.setDestination(step.mark && {x: step.mark[0], z: step.mark[1]}) ? 1 : 0; }
  event.offers = ride.targets(player.pos).filter(t => !t.id.startsWith('ride:hoist-') && !/^ride:pier-/.test(t.id)).map(t => [t.id, t.label]);
  if (step.use) { event.use = step.use; event.says = ride.use(step.use, player, cam, false, false); }
  if (step.side) { event.side = step.side; event.done = ride.dropAnchor(step.side) ? 1 : 0; }
  if (step.helm) { event.helm = 1; event.done = ride.takeHelm(4) ? 1 : 0; }
  let i = 0;
  for (; i < Math.round(step.s * event.dt) && !(step.until && ride.snapshot().phase === step.until); i++, frame++) {
    time += dt;
    ride.prepareFleet(time, dt, undefined);
    if (ride.active) ride.tick(player, cam, {move: {x: event.x, y: event.y}, run: !!event.run}, true, dt, time);
    ride.update(time, player.pos, .6);
    hero.position.set(player.pos.x, ride.seat.y, player.pos.z);
    hero.rotation.y = -player.heading;
    const oars = ride.gesture?.oars;
    if (oars) wrists.forEach((o, k) => o.position.set(...oars[k ? 'right' : 'left']));
    hero.updateMatrixWorld(true);
    ride.hands(hero);
    if (i % event.every === 0) look();
  }
  if (step.until && ride.snapshot().phase !== step.until) throw Error(`${JSON.stringify(step)} parou em ${ride.snapshot().phase}`);
  event.frames = i;
  events.push(event);
}

const lines = list => '[\n' + list.map(v => JSON.stringify(v)).join(',\n') + '\n]';
keep(new URL('../GTACore/Tests/GTACoreTests/Fixtures/galilee-voyage.json', import.meta.url), `{"ports":${JSON.stringify(chart.ports.map(p => p.site.id))},
"margins":${lines(margins)},
"ways":${lines(ways)},
"courses":${lines(courses)},
"events":${lines(events)},
"phases":${JSON.stringify(phases)},
"goals":${JSON.stringify(goals.map(g => g.split(',').map(Number)))},
"texts":${lines(texts)},
"rows":${lines(rows)}}
`);
if (!process.argv.includes('--conferir')) {
  console.log(refused, opened, phases.join(' '), rows.length, 'linhas', frame, 'quadros', ways.filter(w => w[4]).length, 'caminhos livres');
  for (const e of events) console.log(e.frame, e.frames, JSON.stringify({...e, frame: undefined, frames: undefined}).slice(0, 330));
}
