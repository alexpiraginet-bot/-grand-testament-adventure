// Places the loose things with the ORIGINAL TypeScript in Node 24 and records what it did. The iPhone reads both files.
//   node ios/tools/gerar-objetos.mjs            writes the layout and the test fixture
//   node ios/tools/gerar-objetos.mjs --conferir fails if a committed file no longer matches src/
//
// objetos.json is where each jar, basket, bench, stall and stone stands. object-physics.json is how the original engine,
// Rapier, moves them in the scenes of the Swift tests. Another solver cannot repeat those numbers, only come close.
import './cenario/gancho.mjs';
import { readFileSync, writeFileSync } from 'node:fs';
import { THREE } from './cenario/gancho.mjs';
const { terrain, details, homes, stations, maps } = await import('../../tools/quarter/fixture.ts');
const { setupHarbor } = await import('../../src/harbor.ts');
const { furnishings } = await import('../../src/village-furnishings.ts');
const { marketScene } = await import('../../src/market-scene.ts');
const { Household } = await import('../../src/household.ts');
const { VillagePhysics } = await import('../../src/village-physics.ts');
const { GalileePhysics, STEP, register, placeStones } = await import('../../src/physics/world.ts');
const { GOODS } = await import('../../src/physics/materials.ts');

const round = (v, digits = 5) => Number(v.toFixed(digits)) + 0;
const lines = list => '[\n' + list.map(row => JSON.stringify(row)).join(',\n') + '\n]';

async function layout() {
  const scene = new THREE.Scene();
  const village = new VillagePhysics(terrain, homes, [...details.boxes, ...stations.flatMap(s => s.colliders)]);
  const harbor = setupHarbor(scene, terrain, maps), sim = await GalileePhysics.create();
  register(sim.props, { looseJars: details.looseJars, market: stations }, marketScene(stations, maps, false), harbor,
    furnishings(homes, new Household(village), maps, false));
  placeStones(sim.props, scene, village, harbor.piers);
  const all = [...sim.props.all.values()], kinds = Object.keys(GOODS);
  const poses = all.map(p => [kinds.indexOf(p.kind), ...[p.center.x, p.center.y, p.center.z, p.half.x, p.half.y, p.half.z,
    p.angle ?? 0].map(v => round(v))]);
  const boxes = all.flatMap(({ box: b }, i) => b ? [[i, ...[b.x, b.z, b.hx, b.hz, b.rot, b.bottom, b.top].map(v => round(v))]] : []);
  const piers = harbor.piers.map(p => [p.x, p.z, p.length, p.half, p.top, p.base].map(v => round(v)));
  sim.dispose();
  return `{"kinds":${JSON.stringify(kinds)},\n"ids":${lines(all.map(p => p.id))},\n"poses":${lines(poses)},\n"boxes":${lines(boxes)},\n"piers":${lines(piers)}}\n`;
}

const flat = { ground: () => 0, surfaces() {}, replaceObstacle() {} };
const size = kind => {
  const y = kind === 'bench' ? .237 : kind === 'jar' ? .3835 : .225, x = kind === 'bench' ? .854 : kind === 'jar' ? .271 : .31;
  return { x, y, z: kind === 'bench' ? .232 : x };
};
const tilt = q => 2 * (q.x ** 2 + q.z ** 2);

/** One contact of a walker, then six seconds alone. */
async function nudge(kind, speed, door) {
  const sim = await GalileePhysics.create(), half = size(kind), at = { x: 2, z: 2 - half.z - .31 };
  const p = sim.props.add({ id: 'load', kind, center: { x: 2, y: half.y, z: 2 }, half });
  const leaf = { x: 2, z: 3.14, hx: .86, hz: .028, bottom: 0, top: 2.2, rot: 0 };
  sim.terrain({ ...flat, surfaces: (_, __, out) => { if (door) out.add(leaf); } });
  sim.advance(1 / 60, at);
  sim.foot.touch(at, 0, 0, speed);
  const start = p.body.linvel().z;
  let lean = 0, farthest = 2, back = 0;
  for (let tick = 0; tick < 720; tick++) {
    if (door === 'open' && tick === 1) { leaf.rot = Math.PI / 2; leaf.x = 1.14; leaf.z = 4; }
    sim.advance(STEP, at);
    lean = Math.max(lean, tilt(p.rotation)); farthest = Math.max(farthest, p.position.z); back = Math.min(back, p.body.linvel().z);
  }
  const out = { kind, speed, door: door ?? '', start, lean, farthest: farthest - 2, back, end: p.position.z - 2, height: p.position.y };
  sim.dispose();
  return out;
}

async function hands(kind, floor = 0) {
  const sim = await GalileePhysics.create(), stone = kind === 'stone', at = { x: 1, z: 1 }, hero = { pos: at, heading: Math.PI };
  const half = stone ? { x: .081, y: .024, z: .064 } : { x: .26, y: .21, z: .26 };
  const p = sim.props.add({ id: 'tray:4', kind, center: { x: 1, y: half.y, z: 1.73 }, half });
  sim.terrain({ ...flat, ground: () => floor });
  sim.advance(1 / 60, at);
  const walk = seconds => {
    let high = 0, flight = 0;
    for (let i = 0; i < Math.round(seconds / STEP); i++) {
      sim.advance(STEP, at); sim.hands.follow(STEP, hero, floor < 0 ? 0 : floor, null);
      high = Math.max(high, p.position.y);
      if (!flight && !sim.hands.carrying && p.position.y < p.half.y + .03) flight = (i + 1) * STEP;
    }
    return { high, flight };
  };
  return { sim, p, at, hero, walk };
}

async function release(kind, toss) {
  const { sim, p, hero, walk } = await hands(kind);
  sim.hands.use('prop:take:tray:4', hero, 0, false); walk(.5);
  const from = { ...p.position };
  sim.hands.use(toss ? 'prop:throw' : 'prop:place', hero, 0, false);
  const { high, flight } = walk(6), out = { kind, toss, from: [from.x, from.y, from.z], high, flight, end: [p.position.x, p.position.y, p.position.z] };
  sim.dispose();
  return out;
}

async function lake(kind) {
  const { sim, p, at } = await hands(kind, -2);
  sim.water.lake = { wave: () => 0, bed: () => -2, splash() {} };
  sim.props.activate(p); p.body.setLinvel({ x: .3, y: -.3, z: .1 }, true);
  for (let i = 0; i < 360; i++) sim.advance(1 / 60, at);
  const out = { kind, density: GOODS[kind].density, end: [p.position.x, p.position.y, p.position.z], depth: (p.half.y - p.position.y) / (2 * p.half.y) };
  sim.dispose();
  return out;
}

async function skip() {
  const { sim, p, at, hero, walk } = await hands('stone', -2);
  const strikes = [];
  sim.water.lake = { wave: () => 0, bed: () => -2, splash: (...a) => strikes.push(a) };
  sim.hands.use('prop:take:tray:4', hero, 0, false); walk(.6);
  sim.hands.use('prop:throw', hero, 0, false); walk(6);
  const out = { skips: sim.water.skips, strikes, end: [p.position.x, p.position.y, p.position.z] };
  sim.dispose();
  return out;
}

async function reference() {
  const nudges = [];
  for (const kind of ['bench', 'basket', 'jar', 'coil', 'fruit', 'amphora', 'stall']) for (const speed of [1.6, 5.2]) nudges.push(await nudge(kind, speed));
  for (const door of ['closed', 'open']) nudges.push(await nudge('basket', 5.2, door));
  const light = Object.keys(GOODS).filter(k => GOODS[k].mass <= 5), releases = [], floats = [];
  for (const kind of light) for (const toss of [false, true]) releases.push(await release(kind, toss));
  for (const kind of ['basket', 'bench', 'fish', 'jar', 'coil', 'stone']) floats.push(await lake(kind));
  const tidy = (_, v) => typeof v === 'number' ? round(v) : v;
  return JSON.stringify({ nudges, releases, floats, skip: await skip() }, tidy, 1) + '\n';
}

const files = [
  [new URL('../GTACore/Sources/GTACore/Resources/objetos.json', import.meta.url), await layout()],
  [new URL('../GTACore/Tests/GTACoreTests/Fixtures/object-physics.json', import.meta.url), await reference()],
];
for (const [url, text] of files) {
  const name = url.pathname.split('/').at(-1);
  if (!process.argv.includes('--conferir')) { writeFileSync(url, text); console.log(name, text.length, 'bytes'); continue; }
  if (readFileSync(url, 'utf8').replaceAll('\r\n', '\n') !== text) { console.error(name + ' is out of date: run node ios/tools/gerar-objetos.mjs'); process.exit(1); }
  console.log(name, 'matches src/');
}
