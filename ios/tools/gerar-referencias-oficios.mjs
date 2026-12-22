// Plays the ORIGINAL workshop tables and the ORIGINAL cast net in Node 24 and records what happens. The Swift tests compare
// the port with this file.
//   node ios/tools/gerar-referencias-oficios.mjs            writes the fixture
//   node ios/tools/gerar-referencias-oficios.mjs --conferir fails if the committed fixture no longer matches src/
import {root, THREE} from './cenario/gancho.mjs';
import {readFileSync} from 'node:fs';
import {isDeepStrictEqual} from 'node:util';
import {keep} from './cenario/conferir.mjs';
import {VillagePhysics} from '../../src/village-physics.ts';
import {rng} from '../../src/world-layout.ts';
import {worktop} from '../../src/handwork-layout.ts';
import {Workshop} from '../../src/handwork-physics.ts';
import {fractureKit} from '../../src/handwork-clay.ts';
import {Fishing, fishingNet} from '../../src/harbor-fishing.ts';
import {PIER_SITES} from '../../src/harbor-pier.ts';
import {recordedStreets} from './gerar-ruas.mjs';

const target = new URL('../GTACore/Tests/GTACoreTests/Fixtures/crafts.json', import.meta.url);
const round = v => +v.toFixed(5), data = JSON.parse(readFileSync(new URL('ios/Dados/ruas.json', root), 'utf8'));

// 1. The workshop. He goes from piece to piece, takes, carries, sets down, lets go and throws.
const town = recordedStreets(data), physics = new VillagePhysics(town.terrain, town.homes, town.exterior);
const tables = data.work.map(({box: [x, z, , , rot, bottom]}, id) => worktop(id, x, z, bottom + .25, rot));
for (const t of tables) {
  // The port rebuilds each table from its box alone.
  const {x, z, hx, hz, rot, bottom, top} = t.box, box = data.work[t.id].box, a = data.work[t.id].approach;
  if ([x, z, hx, hz, rot, bottom, top].some((v, i) => Math.abs(v - box[i]) > 2e-5) || Math.hypot(t.approach.x - a[0], t.approach.z - a[1]) > 5e-5) throw Error('A mesa ' + t.id + ' não vem da sua caixa');
}
const shop = new Workshop(physics, tables), random = rng(8821), pick = list => list[Math.floor(random() * list.length)], hits = [];
shop.setBystander((x, z, r) => Math.sin(x * 1.7) * Math.cos(z * 1.3) > .985 - r * .02);
shop.onImpact = h => hits.push([h.id, h.broken ? 1 : 0]);
const row = v => [v.id, ['rest', 'held', 'moving', 'broken'].indexOf(v.mode), v.table, v.slot, ...[v.x, v.y, v.z, v.yaw, v.roll, v.rollAxis, v.leanX, v.leanZ, v.normalX, v.normalZ].map(round)];
const face = (a, b) => Math.atan2(b.x - a.x, -(b.z - a.z)), steps = [];
let hero = {pos: {x: tables[0].approach.x, z: tables[0].approach.z}, heading: 0, speed: 0};
for (let i = 0; i < 700; i++) {
  const loose = shop.items.filter(v => v.table < 0 && v.mode === 'rest'), broken = shop.debris.breaks, choice = random();
  if (!shop.held) {
    // To something on the ground, to fragments, or to one of the first tables.
    const goal = broken.length && choice < .25 ? pick(broken) : loose.length > 3 || loose.length && choice < .5 ? pick(loose) : pick(shop.items.slice(0, 24));
    const table = goal.table >= 0 ? tables[goal.table] : null, a = random() * 6.28;
    const at = table ? {x: table.approach.x + (random() - .5) * .8, z: table.approach.z + (random() - .5) * .3} : {x: goal.x + Math.sin(a) * .9, z: goal.z + Math.cos(a) * .9};
    hero = {pos: {x: round(at.x), z: round(at.z)}, heading: round(face(at, goal)), speed: 0};
  } else if (choice < .5) {
    const t = pick(tables.slice(0, 12)), at = {x: t.approach.x + (random() - .5) * .8, z: t.approach.z};
    hero = {pos: {x: round(at.x), z: round(at.z)}, heading: round(face(at, t) + (random() < .3 ? 3 : 0)), speed: round(random() * 4)};
  } else hero = {pos: hero.pos, heading: round(hero.heading + (random() - .5) * 3), speed: round(random() * 4)};
  const list = shop.targets(hero), use = list.length ? pick(list).id : '';
  hits.length = 0;
  const {ok, note} = use ? shop.use(use, hero) : {ok: false, note: ''}, start = {...hero.pos}, frames = pick([1, 8, 25, 60, 180]), dt = pick([.016667, .008333, .033333, .2]);
  const walk = random() < .5 ? round(random() * 3) : 0, from = {pos: start, heading: hero.heading, speed: hero.speed};
  for (let f = 0; f < frames; f++) {
    hero.pos = {x: hero.pos.x + Math.sin(hero.heading) * walk * dt, z: hero.pos.z - Math.cos(hero.heading) * walk * dt};
    shop.step(dt, hero.pos);
  }
  hero.pos = {x: round(hero.pos.x), z: round(hero.pos.z)};
  const near = shop.items.filter(v => v.mode === 'moving' || Math.hypot(v.x - hero.pos.x, v.z - hero.pos.z) < 5 && (v.table < 0 || i % 9 === 0));
  steps.push({at: [start.x, start.z, from.heading, from.speed], targets: list.map(t => [t.id, t.label, round(t.anchor.x), round(t.anchor.z), round(t.height)]), use, ok, note, frames, dt, walk,
    hits: hits.flat(), held: shop.held?.id ?? -1, active: shop.active, broken: shop.broken.map(b => [b.id, round(b.seconds)]), items: near.map(row),
    shards: shop.debris.breaks.map(b => [b.id, b.rest ? 1 : 0, round(b.time), ...b.parts.filter((_, k) => k % 5 === 0).flatMap(p => [p.x, p.y, p.z, p.yaw, p.tilt, p.sleep ? 1 : 0].map(round))])});
}
const record = shop.encode(), again = new Workshop(physics, tables);
if (!again.restore(record, false)) throw Error('O registro da oficina não volta');

const kits = Object.fromEntries(['jar', 'bowl'].map(kind => [kind, fractureKit(kind).map(s => [s.x, s.y, s.z, s.yaw, s.tilt, s.radius, s.supports.length, ...s.supports.flat().filter((_, k) => k % 5 < 3)].map(round))]));

// 2. The net: waits too little, catches one, catches three, lets it escape, tries again and walks away.
const pier = PIER_SITES[0], group = new THREE.Group(), wave = (x, z, t) => .03 * Math.sin(x * .5 + z * .3 + t), {act, animate} = fishingNet(group, false, wave);
const find = name => group.getObjectByName(name), [threads, floats] = [find('Trama e cordões da tarrafa'), find('Flutuadores de cortiça')], fish = [], rings = [];
group.traverse(o => { if (o.name === 'Captura da rede') fish.push(o); if (o.name === 'Ondas da pesca') rings.push(o); });
const net = [], place = {x: pier.x + .2, z: pier.z + pier.length - .9}, m = new THREE.Matrix4();
let t = 1;
const presses = {4: 'cast', 10: 'early', 48: 'one', 70: 'cast', 106: 'early', 122: 'three', 126: 'late', 145: 'cast', 246: 'again', 268: 'leave'};
for (let i = 0; i < 285; i++) {
  t = round(t + (i % 3 ? .06 : .09));
  if (i === 268) place.z -= 4;
  let answer = null;
  if (presses[i] && i !== 268) answer = act.use(place);
  animate(t, place);
  const shown = act.active, p = threads.geometry.attributes.position.array, n = shown ? threads.geometry.drawRange.count / 18 : 0;
  // The centre of each end of a thread, and its thickness.
  const thread = j => [0, 1].flatMap(e => [0, 1, 2].map(k => (p[j * 18 + e * 9 + k] + p[j * 18 + e * 9 + 3 + k] + p[j * 18 + e * 9 + 6 + k]) / 3));
  const thick = j => Math.hypot(...[0, 1, 2].map(k => p[j * 18 + k] - thread(j)[k]));
  net.push({t, at: [round(place.x), round(place.z)], use: !!answer, message: answer?.message ?? '', coins: answer?.coins ?? 0, label: act.targets(place)[0]?.label ?? '',
    phase: act.phase, casts: act.casts, fish: act.fish, elapsed: round(act.elapsed), gesture: act.gesture ? [act.gesture.reach, act.gesture.lift].map(round) : [], cords: n,
    threads: shown && i % 4 === 0 ? [0, 1, 50, 333, n - 60, n - 13, n - 1].map(j => [j, ...[...thread(j), thick(j)].map(v => +v.toFixed(4))]) : [],
    floats: shown && i % 4 === 0 ? [0, 7, 23].map(j => { floats.getMatrixAt(j, m); return m.toArray().map(v => +v.toFixed(4)); }) : [],
    catch: shown ? fish.filter(o => o.visible).map(o => (o.updateMatrix(), o.matrix.toArray().map(v => +v.toFixed(4)))) : [],
    rings: shown ? rings.filter(o => o.visible).map(o => [...o.position.toArray(), o.scale.x, o.material.opacity].map(v => +v.toFixed(4))) : []});
}
if (!isDeepStrictEqual([...new Set(net.map(s => s.phase))].sort(), ['empty', 'full', 'haul', 'idle', 'strike', 'throw', 'wait'])) throw Error('A pesca não passou por todas as fases: ' + [...new Set(net.map(s => s.phase))]);

const text = JSON.stringify({fonte: 'ios/tools/gerar-referencias-oficios.mjs', tables: tables.map(t => [t.x, t.z, t.rot, t.y].map(round)), kits, steps, record,
  pier: {x: pier.x, z: pier.z, length: pier.length, half: pier.half, top: pier.top, base: pier.base ?? 0, knots: []}, net}).replaceAll('},{', '},\n{') + '\n';
keep(target, text);
if (!process.argv.includes('--conferir')) {
  const uses = {}; for (const s of steps) if (s.use) { const k = s.use.replace(/-\d+$/, '') + (s.ok ? '' : ' (não)'); uses[k] = (uses[k] ?? 0) + 1; }
  console.log(JSON.stringify(uses), 'quebras', steps.reduce((n, s) => n + s.hits.filter((_, k) => k % 2).reduce((a, b) => a + b, 0), 0), 'impactos', steps.reduce((n, s) => n + s.hits.length / 2, 0));
}
process.exit(0);
