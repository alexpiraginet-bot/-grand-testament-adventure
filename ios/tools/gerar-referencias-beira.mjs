// Runs the ORIGINAL footpaths, benches and skipped stones in Node 24. The Swift tests compare the port with this file.
//   node ios/tools/gerar-referencias-beira.mjs            writes the fixture
//   node ios/tools/gerar-referencias-beira.mjs --conferir fails if the committed fixture no longer matches src/
import {root, THREE} from './cenario/gancho.mjs';
import {readFileSync} from 'node:fs';
import {keep} from './cenario/conferir.mjs';
import {footpath, WalkingGuide} from '../../src/cartography-route.ts';
import {benchRest} from '../../src/bench-rest.ts';
import {createShoreSkipping} from '../../src/shore-skipping.ts';
import {createSwimWake} from '../../src/swim-wake.ts';
import {fixturePoint} from '../../src/household.ts';
import {doorPose} from '../../src/dwelling-plan.ts';
import {buildingPoint, rng} from '../../src/world-layout.ts';
import {lakeElevation} from '../../src/lake-surface.ts';
import {Traversal} from '../../src/traversal.ts';
import {VillagePhysics} from '../../src/village-physics.ts';
import {recordedStreets} from './gerar-ruas.mjs';

const round = v => +(+v).toFixed(5) + 0, at = p => [round(p.x), round(p.z)];
const town = recordedStreets(JSON.parse(readFileSync(new URL('ios/Dados/ruas.json', root), 'utf8'))), {terrain, homes, market} = town;
const physics = new VillagePhysics(terrain, homes, market.flatMap(s => s.colliders)), random = rng(5521), pick = list => list[Math.floor(random() * list.length)];
const street = () => { for (;;) { const h = pick(homes), p = {x: round(h.plan.x + 30 * (random() - .5)), z: round(h.plan.z + 30 * (random() - .5))}; if (!physics.blocked(p.x, p.z)) return p; } };
const swing = id => { const d = homes[id].plan; physics.toggle(id, {x: d.x + 90, z: d.z}); for (let i = 0; i < 90; i++) physics.step(1 / 60, {x: d.x + 90, z: d.z}); };

// 1. Footpaths: the street, rooms behind shut and open doors, things to stand beside, and the recess behind an open leaf.
const mesh = {blocked: (x, z) => physics.blocked(x, z), heightAt: (x, z) => physics.heightAt(x, z), clearLine: (a, b) => physics.clearLine(a, b), homes,
  gateOpen: id => physics.openDoors().includes(id)};
const opened = homes.filter((h, i) => i % 3 === 0).map(h => h.id);
opened.forEach(swing);
const finish = job => { for (;;) { const r = job.next(); if (r.done) return r.value; } };
const paths = [];
for (let i = 0; i < 150; i++) {
  const inside = h => { for (let k = 0; k < 60; k++) { const p = buildingPoint(h.plan, (random() - .5) * h.plan.w, (random() - .5) * h.plan.d); if (!physics.blocked(p.x, p.z)) return {x: round(p.x), z: round(p.z)}; } return street(); };
  const near = pick(homes), leaf = doorPose(near, 1);
  const from = i % 5 === 1 ? inside(near) : i % 5 === 2 && opened.includes(near.id) ? (p => physics.blocked(p.x, p.z) ? street() : {x: round(p.x), z: round(p.z)})(buildingPoint(leaf, .2 - .5 * random(), -.35 - .3 * random())) : street();
  const goal = homes.filter(h => Math.hypot(h.plan.x - from.x, h.plan.z - from.z) < 75);
  const other = pick(goal), f = pick(other.fixtures);
  const to = i % 4 === 0 ? street() : i % 4 === 1 ? inside(other) : fixturePoint(other, f);
  const budget = i % 11 === 3 ? 60 : 7600, r = finish(footpath(mesh, from, to, budget));
  paths.push({from: [from.x, from.z], to: [to.x, to.z], budget, visits: r.visits, gate: r.gate ?? -1, close: r.close ? 1 : 0, rear: r.rear ? 1 : 0, points: r.points.flatMap(at)});
}

// 2. The guide of the map follows a walker through doors that he opens and closes.
const guide = new WalkingGuide(mesh), trips = [];
for (let n = 0; n < 14; n++) {
  const h = homes[(n * 7 + 3) % homes.length], goal = fixturePoint(h, h.fixtures[n % h.fixtures.length]), log = [];
  let start = street();
  while (Math.hypot(start.x - h.plan.x, start.z - h.plan.z) > 45) start = street();
  let p = start, now = 1000 * n;
  for (let k = 0; k < 60; k++) {
    guide.sync(p, goal, now); while (guide.pending) guide.advance(Infinity);
    log.push([...at(p), guide.points.length, guide.gate ?? -1, guide.hint === 'Abra a porta' ? 1 : guide.hint === 'Feche a porta' ? 2 : 0]);
    const next = guide.points[1];
    if (guide.hint) swing(guide.gate);
    else if (next && Math.hypot(next.x - p.x, next.z - p.z) > .001) { const d = Math.hypot(next.x - p.x, next.z - p.z), s = Math.min(d, 2.1); p = {x: round(p.x + (next.x - p.x) * s / d), z: round(p.z + (next.z - p.z) * s / d)}; if (physics.blocked(p.x, p.z)) break; }
    else break;
    now += 200;
  }
  trips.push({start: [start.x, start.z], goal: at(goal), house: h.id, log});
}

// 3. Benches: from every side, with a push of the stick, a jump, the button, or somebody who sits down first.
const benches = [], seats = market.filter(s => s.kind === 'seat');
for (let n = 0; n < 60; n++) {
  const s = seats[n % seats.length], guest = {x: 1e6, z: 0}, busy = (x, z) => Math.hypot(x - guest.x, z - guest.z) < .5;
  const rest = benchRest(physics, busy), motion = new Traversal(), p = buildingPoint(s, (random() - .5) * 4, (random() - .5) * 3);
  const hero = {pos: {x: round(p.x), z: round(p.z)}, heading: round(random() * 6.28)}, start = [hero.pos.x, hero.pos.z, hero.heading];
  if (physics.blocked(hero.pos.x, hero.pos.z)) { n--; continue; }
  motion.reset(hero.pos, physics.heightAt(hero.pos.x, hero.pos.z));
  const space = {support: (x, z, y, on) => physics.supportAt(x, z, y, on), ceiling: (x, z, y) => physics.ceilingAt(x, z, y), move: (q, dx, dz, y, on) => physics.moveBody(q, dx, dz, y, on)};
  const how = ['wait', 'push', 'jump', 'button', 'guest'][n % 5], when = 20 + Math.floor(random() * 260), taken = rest.begin(s, hero, motion), rows = [];
  for (let i = 0; i < 360 && taken; i++) {
    const drive = {x: 0, z: 0, run: false, jump: false};
    if (i >= when && how === 'push') drive.x = .8;
    if (i === when && how === 'jump') drive.jump = true;
    if (i === when && how === 'button') rest.leave();
    if (i === when && how === 'guest') Object.assign(guest, buildingPoint(s, 0, .3));
    motion.update(1 / 60, hero, rest.guide(hero, motion, drive, 1 / 60), space);
    const d = rest.diagnostics();
    if (i % 12 === 0 || i === 359) rows.push([i, ...at(hero.pos), round(hero.heading), round(motion.y), d ? ['walk', 'turn', 'lower', 'sit', 'rise'].indexOf(d.stage) : -1, round(d?.weight ?? 0), round(d?.surface ?? 0), round(d?.inset ?? 0), round(rest.cameraDrop), round(rest.cameraTilt)]);
  }
  benches.push({id: s.id, start, how, when, taken: taken ? 1 : 0, rows});
}

// 4. Stones over the lake, from the beach and at different slopes; some lanes are crossed by a hull or a swimmer.
let time = 0;
const hull = {x: 18, z: 352, r: 3.1}, notes = [], drops = [], kept = new Map();
const wave = (x, z) => lakeElevation(x, z, time, -terrain.heightAt(x, z));
const skipping = createShoreSkipping(new THREE.Scene(), new THREE.Group(), terrain, {
  clear: (x, z) => !physics.blocked(x, z, .32) && Math.hypot(x - hull.x, z - hull.z) > hull.r, wave,
  skip: (x, z, strength, heading) => drops.push([x, z, strength, heading].map(round)), say: note => notes.push(note),
  storage: {getItem: k => kept.get(k) ?? null, setItem: (k, v) => kept.set(k, v)}});
const chances = [], stones = [];
for (let i = 0; i < 400; i++) {
  const x = round(-60 + 140 * random()), z = round(322 + 22 * random()), feet = round(Math.max(0, terrain.heightAt(x, z)) + (i % 7 ? 0 : .3)), yaw = round(Math.PI + 1.6 * (random() - .5));
  const ok = skipping.canStart({x, z}, feet, yaw);
  chances.push([x, z, feet, yaw, ok ? 1 : 0]);
  if (!ok || stones.length >= 40) continue;
  const n = stones.length, pitch = round(-.1 + .55 * random()), walk = n % 6 === 5, stray = n % 9 === 8, p = {x, z}, rows = [];
  drops.length = 0; notes.length = 0; time = round(random() * 80);
  const begun = time, started = skipping.start(p, feet, yaw, pitch);
  for (let k = 0; k < 400 && skipping.busy; k++) {
    const dt = n % 4 === 3 ? .07 : 1 / 60;
    time += dt;
    if (walk && k > (n % 12 === 5 ? 10 : 45)) p.x += .05;
    skipping.update(dt, p, yaw, stray && k === 34);
    const d = skipping.diagnostics();
    if (k % 6 === 0 && d.stone) rows.push([k, d.stone.x, d.stone.y, d.stone.z, d.skips].map(round));
  }
  stones.push({from: [x, z, feet, yaw, pitch], time: begun, started: started ? 1 : 0, walk: walk ? 1 : 0, stray: stray ? 1 : 0, rows, drops: drops.map(d => [...d]), note: notes[0] ?? '', record: skipping.diagnostics().record});
}

// 5. The foam: he wades in, swims, turns, kicks forward, stops, wades out, dives in and skips a stone.
const lake = new THREE.Scene(), wake = createSwimWake(lake, terrain, false, false), foamMesh = lake.children.find(o => /Espuma/.test(o.name)), dropMesh = lake.children.find(o => /Gotas/.test(o.name));
const swimmer = {x: 9, z: 346, heading: Math.PI, speed: 0, depth: 0, wet: false, swim: 0, stroke: 0, splash: 0, kick: false, walkTime: 0}, frames = [], m4 = new THREE.Matrix4();
for (let i = 0; i < 1500; i++) {
  const dt = i % 200 < 150 ? round(1 / 60) : .04, s = swimmer, bed = -terrain.heightAt(s.x, s.z);
  s.swim += ((bed > .96 ? 1 : 0) - s.swim) * .1;
  s.speed = i < 30 || i > 860 && i < 920 ? 0 : s.swim > .5 ? 1.6 : 1.9;
  if (i > 560 && i < 660) s.heading += .013;
  if (i > 920) s.heading += Math.atan2(Math.sin(-.3 - s.heading), Math.cos(-.3 - s.heading)) * .05;
  s.x = round(s.x + Math.sin(s.heading) * s.speed * dt); s.z = round(s.z - Math.cos(s.heading) * s.speed * dt); s.heading = round(s.heading);
  s.depth = round(Math.max(0, Math.min(1.24, -terrain.heightAt(s.x, s.z)))); s.wet = s.depth > 0; s.swim = round(s.swim);
  s.walkTime = round(s.walkTime + (s.speed > 0 ? dt : 0)); s.stroke = round(s.stroke + dt * 3.4 * s.swim);
  s.splash = i === 800 ? .8 : i === 530 ? .55 : 0; s.kick = i === 530;
  if (i % 211 === 210) wake.skip(s.x + 3, s.z + 2, .7, 1.2);
  wake.update(dt, s);
  const row = [round(dt), s.x, s.z, s.heading, s.speed, s.depth, s.swim, s.stroke, s.splash, s.kick ? 1 : 0, s.walkTime], d = wake.diagnostics();
  const g = foamMesh.geometry, count = foamMesh.visible ? g.drawRange.count : 0, shown = i % 60 === 20 ? [] : null;
  if (shown) for (let t = 0; t < count; t += 3 * 17) shown.push([0, 1, 2].map(k => g.index.getX(t + k)).reduce((sum, v) => sum.map((n, k) => n + [g.attributes.position.getX(v), g.attributes.position.getY(v), g.attributes.position.getZ(v), g.attributes.color.getW(v), g.attributes.uv.getX(v), g.attributes.uv.getY(v), g.attributes.color.getX(v)][k] / 3), Array(7).fill(0)).map(round));
  const drops = shown && dropMesh.visible ? Array.from({length: Math.min(3, dropMesh.count)}, (_, k) => (dropMesh.getMatrixAt(k, m4), m4.elements.slice(12, 15).map(round))) : [];
  frames.push({s: row, ...shown ? {count, drops: dropMesh.visible ? dropMesh.count : 0, first: drops, seen: [d.steps, d.strokes, d.kicks, d.splashes, d.skips], foam: shown} : {}});
}
const pixels = foamMesh.material.map.image.data, texels = [0, 1, 2, 3].map(k => pixels.reduce((n, v, i) => i % 4 === k ? n + v : n, 0));

const text = JSON.stringify({fonte: 'ios/tools/gerar-referencias-beira.mjs', opened, paths, trips, benches, hull: [hull.x, hull.z, hull.r], chances, stones, frames, texels, kept: [...kept.values()][0] ?? ''}).replaceAll('},{', '},\n{') + '\n';
keep(new URL('../GTACore/Tests/GTACoreTests/Fixtures/shore.json', import.meta.url), text);
if (!process.argv.includes('--conferir')) {
  const count = (list, f) => { const c = {}; for (const v of list) c[f(v)] = (c[f(v)] ?? 0) + 1; return JSON.stringify(c); };
  console.log('caminhos', count(paths, p => (p.points.length ? 'achado' : 'nenhum') + (p.gate >= 0 ? ' porta' : '') + (p.close ? ' fechar' : '') + (p.rear ? ' atrás' : '')), Math.max(...paths.map(p => p.visits)));
  console.log('guia', trips.map(t => t.log.length + ':' + t.log.map(r => r[4]).filter(Boolean).join('')).join(' '));
  console.log('bancos', count(benches, b => b.how + b.taken + '/' + [...new Set(b.rows.map(r => r[5]))].join('')));
  console.log('espuma', JSON.stringify(wake.diagnostics()));
  console.log('lances', count(chances, c => c[4]), count(stones, s => s.note || 'parou'));
}
