// Steers the ORIGINAL boats of the lake in Node 24: the ones without a crew, the ones that a fisherman lends and the three
// of the first pier, with contacts, jumps, the plank and the marked water. The Swift tests compare the port with this file.
//   node ios/tools/gerar-referencias-barcos-livres.mjs            writes the fixture
//   node ios/tools/gerar-referencias-barcos-livres.mjs --conferir fails if the committed fixture no longer matches src/
import {root, THREE} from './cenario/gancho.mjs';
import {readFileSync} from 'node:fs';
import {keep} from './cenario/conferir.mjs';
import {Terrain, decodeHeights} from '../../src/terrain.ts';
import {rng} from '../../src/world-layout.ts';
import {lakeElevation} from '../../src/lake-surface.ts';
import {BOATS} from '../../src/harbor-fleet.ts';
import {FreeBoatWater} from '../../src/free-boat-water.ts';
import {boatName} from '../../src/free-boat-play.ts';
import {firstPierGate} from '../../src/first-pier-channel.ts';
import {firstPierSpot} from '../../src/first-pier-access.ts';
import {lakeWind} from '../../src/lake-wind.ts';
import {harborLayout} from '../../src/harbor-pier.ts';
import {harborRide} from '../../src/harbor-ride.ts';

const json = path => JSON.parse(readFileSync(new URL(path, root), 'utf8')), round = v => +(+v).toFixed(5) + 0;
const terrain = new Terrain(json('public/world/cafarnaum.json'), decodeHeights(json('public/world/cafarnaum-heights.json')));
// Both sides get the same rounded boxes.
const solids = harborLayout(terrain).solids.map(b => ({x: round(b.x), z: round(b.z), hx: round(b.hx), hz: round(b.hz), rot: round(b.rot), bottom: round(b.bottom ?? -1e6), top: round(b.top ?? 1e6)})), kinds = ['fleet', 'pier', 'rock', 'bed', 'edge'];
const contact = h => h ? [kinds.indexOf(h.kind), round(h.nx), round(h.nz), round(h.depth), h.kind === 'fleet' ? h.id : -9] : [];

// 1. What a hull touches, how far a step goes and where a jump ends.
const water = new FreeBoatWater(terrain, solids, undefined, {x: -40, z: 372, yaw: .4}), random = rng(7741);
water.beginFrame(31, () => undefined);
const touches = [], sweeps = [], falls = [], ids = [0, 3, 5, 6, 9, 10, 13, 17];
const place = () => ({x: round(-70 + 175 * random()), z: round(334 + 95 * random()), heading: round(-3.1 + 6.2 * random())});
const near = () => {
  const b = BOATS[Math.floor(random() * 19)];
  return {x: round(b.x - 7 + 14 * random()), z: round(b.z - 7 + 14 * random()), heading: round(-3.1 + 6.2 * random())};
};
for (let i = 0; i < 260; i++) {
  const id = ids[i % ids.length], p = i % 3 ? near() : place();
  touches.push([id, p.x, p.z, p.heading, ...contact(water.inspect(id, p))]);
}
for (let i = 0; i < 90; i++) {
  const id = ids[i % ids.length], a = i % 3 ? near() : place(), b = {x: round(a.x - 2 + 4 * random()), z: round(a.z - 2 + 4 * random()), heading: round(a.heading - .4 + .8 * random())};
  const r = water.sweep(id, a, b);
  sweeps.push([id, a.x, a.z, a.heading, b.x, b.z, b.heading, r.x, r.z, r.heading].map(round).concat(contact(r.hit)));
}
for (let i = 0; i < 80; i++) {
  const id = ids[i % ids.length], p = i % 3 ? near() : place(), seat = {x: p.x, y: round(.05 + .3 * random()), z: p.z}, v = {x: round(-2 + 4 * random()), z: round(-2 + 4 * random())};
  const r = water.release(id, p, seat, i % 2 ? undefined : i % 4 ? 1 : -1, v);
  falls.push({n: [id, p.x, p.z, p.heading, seat.y, v.x, v.z, i % 2 ? 0 : i % 4 ? 1 : -1], to: r ? [r.x, r.z, r.heading, r.side, r.depth, ['swim', 'wade', 'ground'].indexOf(r.mode)].map(round) : []});
}
const wind = [0, 7.7, 91, 420.5].map(t => { const w = lakeWind(t); return [t, w.direction, w.gust].map(v => +v.toFixed(8)); });

// 2. A long visit. A step holds the stick and may press a button, jump, climb or ask first.
const group = new THREE.Group(), wood = new THREE.MeshStandardMaterial();
const ride = harborRide(group, {wood, fabric: wood, stone: wood, rope: wood}, false, lakeElevation, terrain, solids);
const player = {pos: {x: 24.9, z: 356.6}, heading: 2.1}, cam = {yaw: 2.1, pitch: .2, idle: 9}, dt = 1 / 60;
const steps = [], events = [], rows = [], titles = [], crowd = {at: null};
// A man who is only two wrists: they follow the gesture exactly, so that oars, tiller and pole can be compared.
const man = new THREE.Group(), wrists = ['Left', 'Right'].map(side => Object.assign(new THREE.Object3D(), {name: `mixamorig${side}Hand`}));
man.add(...wrists);
function grip() {
  const oars = ride.gesture?.oars;
  if (!ride.active || !oars) return;
  man.position.set(player.pos.x, ride.seat.y, player.pos.z);
  man.rotation.y = -player.heading;
  wrists[0].position.fromArray(oars.left);
  wrists[1].position.fromArray(oars.right);
  man.updateMatrixWorld(true);
  ride.hands(man);
}
function gear(g) {
  if (!g?.active) return [];
  const p = g.pier;
  return [g.splashes, ...g.oars.flatMap(o => [...o.hand, ...o.socket, ...o.tip, o.wet ? 1 : 0]), ...g.helm ? [...g.helm.hand, ...g.helm.pivot, g.helm.angle, ...g.helm.sheet, ...g.helm.block, ...g.helm.cleat] : [],
    ...p ? [p.stow, p.open, p.side, p.wet ? 1 : 0, ...p.tip, ...p.handle] : []].map(round);
}
let time = 0, frame = 0, knocks = 0;
ride.setPierOccupancy((x, z) => !!crowd.at && Math.hypot(x - crowd.at[0], z - crowd.at[1]) < .3);
ride.onImpact(() => knocks++);
const wording = v => {
  const text = v ? [v.activity ?? null, v.objective, v.guidance ?? v.narrative, v.dist === null ? null : round(v.dist)] : null, key = JSON.stringify(text?.slice(1, 3));
  if (!text) return [-1];
  let i = titles.findIndex(t => JSON.stringify(t) === key);
  if (i < 0) i = titles.push(text.slice(1, 3)) - 1;
  return [i, text[0], text[3]];
};
function hold(step) {
  steps.push(step);
  const event = {frame};
  if (step.at) { [player.pos.x, player.pos.z, player.heading] = step.at; }
  if (step.busy !== undefined) crowd.at = step.busy || null;
  if (step.use) {
    event.offers = ride.targets(player.pos).map(t => [t.id.replace(/^\w+:/, ''), t.label]);
    event.says = ride.use('ride:' + step.use, player, cam, !!step.loaded, false);
  }
  if (step.side) event.ok = ride.dropAnchor(step.side) ? 1 : 0;
  if (step.helm !== undefined) event.ok = ride.takeHelm(step.helm) ? 1 : 0;
  if (step.ask !== undefined) {
    const p = ride.moved(step.ask) ?? BOATS[step.ask], owner = {id: 'crew:' + step.ask, kind: 'talk', available: true, label: '', anchor: {x: p.x + 1, z: p.z}, height: .2};
    event.says = ride.handoff('loan:' + (step.back ? 'return-' : 'ask-') + step.ask, {pos: {x: p.x + 2, z: p.z + 2}, owner, basket: step.basket ?? null}, () => !step.deaf)?.line ?? null;
  }
  events.push(event);
  for (let i = 0; i < Math.round(step.s * 60); i++, frame++) {
    time += dt;
    ride.prepareFleet(time, dt, undefined);
    if (ride.active) ride.tick(player, cam, {move: {x: step.x ?? 0, y: step.y ?? 0}, run: !!step.run}, true, dt, time);
    ride.update(time, player.pos, .6);
    if (ride.helm !== 4) grip();
    if (frame % 90) continue;
    const s = ride.snapshot(), q = ride.helmPose, f = s.fleet, floor = ride.floor(player.pos.x, player.pos.z), way = ride.mooring.channel;
    rows.push({n: [frame, ride.helm ?? -1, ride.active ? 1 : 0, ride.crossing ? 1 : 0, ride.canHop ? 1 : 0, ride.canSwim ? 1 : 0, knocks, f.released],
      stage: s.phase, pose: [q.x, q.y, q.z, q.yaw, q.pitch, q.roll, s.speed, s.sway, s.turn, ride.sailTrim].map(round),
      hero: [player.pos.x, player.pos.z, player.heading, cam.yaw, ...s.support, floor ?? -99].map(round), deck: [s.deck.x, s.deck.z, s.deck.roll, s.deck.pitch].map(round),
      skiff: [ride.moved(4)?.x ?? ride.pose?.x ?? -99, ride.pose?.z ?? -99].map(round), fleet: f.locations.map(b => [b.id, ...[b.x, b.z, b.heading, b.speed, b.distance].map(round), b.anchored ? 1 : 0]),
      way: way ? [way.fraction, way.stowed, way.tackle.hold, way.tackle.oars, way.stroke].map(round) : [], view: wording(ride.active ? ride.view(true) : null),
      gear: gear(s.auxiliary), marks: ride.markers().length, tasks: ride.pierTasks().map(t => t.label)});
  }
}
const wrap = a => Math.atan2(Math.sin(a), Math.cos(a)), two = v => +v.toFixed(2);
/** Steers to a place, a quarter of a second at a time, and lets the boat stop there. */
function sail(x, z, {run = 1, close = 2.5, limit = 80} = {}) {
  for (let t = 0; t < limit; t += .25) {
    const p = ride.helmPose, h = Math.PI / 2 - p.yaw, d = Math.hypot(x - p.x, z - p.z), e = wrap(Math.atan2(x - p.x, p.z - z) - h);
    if (d < close) break;
    const y = Math.abs(e) > .9 ? .2 : d > 16 ? 1 : .55;
    hold({s: .25, x: two(Math.max(-1, Math.min(1, e * 1.7))), y, run: d > 16 ? run : 0});
  }
  for (let i = 0; i < 14 && Math.abs(ride.snapshot().speed) > .4; i++) hold({s: .5, y: ride.snapshot().speed > 0 ? -.6 : .6});
  hold({s: 2});
}

// The lake with a sail and with oars, the steps on the boards, a jump and the climb back.
hold({s: 1, helm: 3});
hold({s: 4, y: 1}); hold({s: 12, y: 1, run: 1, x: .1}); hold({s: 5, x: -1, y: 1, run: 1}); hold({s: 4, y: -1});
hold({s: 2, use: 'deck'}); hold({s: 2, x: 1}); hold({s: 2, x: -1, y: .5, run: 1}); hold({s: 3, use: 'deck'});
hold({s: 5, y: 1, x: .3}); hold({s: 3, side: 1}); hold({s: 1, side: 1}); hold({s: 1, helm: 3}); hold({s: 2, side: -1});
for (const id of [10, 6]) {
  hold({s: 1, helm: id}); hold({s: 9, y: 1, run: 1}); hold({s: 6, y: .8, x: -.8}); hold({s: 9, y: -1, x: .3}); hold({s: 2, side: 1}); hold({s: 1, side: -1});
}
// Straight into its neighbours, the posts and the shallows. Briefly: a hull that scrapes for long turns rounding into metres.
hold({s: 1, helm: 13}); sail(BOATS[12].x, BOATS[12].z, {limit: 26}); hold({s: 6, y: 1, run: 1}); hold({s: 5, y: -1, x: 1});
sail(-3.65, 352, {limit: 40}); hold({s: 2, y: 1, run: 1}); hold({s: 5, y: -1}); sail(-30, 330, {limit: 6}); hold({s: 1, y: 1, run: 1}); hold({s: 3, y: -1, x: -1}); hold({s: 1, side: 1}); hold({s: 1, side: -1});

// A fisherman lends his boat once the other one is given back.
hold({s: 1, ask: 7, deaf: 1}); hold({s: 1, helm: 7}); hold({s: 6, ask: 7}); hold({s: 1, ask: 9}); hold({s: 1, helm: 7}); hold({s: 9, y: 1, run: 1, x: .4});
hold({s: 1, ask: 7, back: 1}); hold({s: 4, side: 1}); hold({s: 1, side: -1}); hold({s: 1, ask: 7, back: 1}); hold({s: 1, helm: 7}); hold({s: 1, ask: 5}); hold({s: 4, ask: 5, basket: 'completed'});

// The first pier: three boats, over the plank, out, back in, and down again.
for (const id of [1, 0, 2]) {
  const spot = firstPierSpot(id), at = [round(spot.x - Math.sign(spot.x + 3.65) * .5), spot.z, 1.2];
  hold({s: .5, at, use: 'pier-' + id, loaded: 1}); hold({s: 1, at: [at[0], at[1] + 3, 1.2], use: 'pier-' + id});
  hold({s: 1.5, at, use: 'pier-' + id}); hold({s: 2, busy: [spot.x, spot.z]}); hold({s: 6, busy: 0}); hold({s: 2, x: .4});
  if (id === 1) { hold({s: 9, use: 'abort'}); hold({s: 9, at, use: 'pier-1'}); }
  const way = id === 1 ? -1 : 1;
  hold({s: 2.5, y: way, run: 1}); hold({s: 1.5}); hold({s: 1.2, y: -way}); hold({s: 1, use: 'assist'}); hold({s: 1, use: 'hold'}); hold({s: 17, use: 'assist'});
  hold({s: 1, use: 'moor'}); hold({s: 1, use: 'abort'}); hold({s: 4, y: 1, x: .2}); hold({s: 3, y: -1});
  const gate = firstPierGate(id);
  sail(gate.x, gate.z, {run: 0, close: 1.2, limit: 40}); hold({s: 3});
  hold({s: 3, use: 'moor'}); hold({s: 24, use: 'assist'}); hold({s: 12});
}
// One of them stays in the channel of the others.
{
  const spot = firstPierSpot(2), at = [round(spot.x - .5), spot.z, 1.2], first = firstPierSpot(1), gate = firstPierGate(1);
  hold({s: 9, at, use: 'pier-2'}); hold({s: 12, use: 'assist'}); sail(gate.x + .6, gate.z - 1, {run: 0, close: 1, limit: 30}); hold({s: 1, side: 1}); hold({s: 1, side: -1});
  hold({s: 9, at: [round(first.x - .5), first.z, 1.2], use: 'pier-1'}); hold({s: 3, y: -1}); hold({s: 1, use: 'abort'}); hold({s: 9});
}
// The skiff goes out and comes home among the boats that he left at its gate.
hold({s: 1, helm: 3}); sail(21.4, 374, {limit: 90}); hold({s: 1, side: 1}); hold({s: 1, side: -1});
hold({s: 16, at: [24.3, 356.4, -1.5], use: 'board'}); hold({s: 6, y: 1}); hold({s: 8, y: 1, x: .5, run: 1}); hold({s: 7, y: -1, x: -.6}); hold({s: 60, use: 'home'}); hold({s: 6, use: 'land'}); hold({s: 2});

const lines = list => '[\n' + list.map(v => JSON.stringify(v)).join(',\n') + '\n]';
keep(new URL('../GTACore/Tests/GTACoreTests/Fixtures/free-boats.json', import.meta.url), `{"solids":${JSON.stringify(solids.map(b => Object.values(b)))},
"names":${JSON.stringify(BOATS.map((_, i) => boatName(i)))},
"wind":${JSON.stringify(wind)},
"touches":${lines(touches)},
"sweeps":${lines(sweeps)},
"falls":${lines(falls)},
"titles":${lines(titles)},
"steps":${lines(steps)},
"events":${lines(events)},
"rows":${lines(rows)}}
`, .05);  // Contacts are found in steps of 3 mm, so on another processor they may add up differently.
if (!process.argv.includes('--conferir')) {
  console.log(rows.length, 'linhas', steps.length, 'passos', knocks, 'batidas', (frame / 3600).toFixed(1), 'minutos');
  steps.forEach((s, i) => { if (s.use || s.side || s.helm !== undefined || s.ask !== undefined) console.log(events[i].frame, JSON.stringify(s), JSON.stringify(events[i]).slice(0, 210)); });
  const seen = {};
  for (const r of rows) seen[r.stage] = (seen[r.stage] ?? 0) + 1;
  console.log(JSON.stringify(seen), touches.filter(t => t.length > 4).length, sweeps.filter(t => t.length > 10).length, falls.filter(f => f.to.length).length);
}
