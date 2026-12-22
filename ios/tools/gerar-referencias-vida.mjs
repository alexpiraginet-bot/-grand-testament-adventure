// Plays the ORIGINAL household and market in Node 24 and records every answer. The Swift tests compare the port with this file.
//   node ios/tools/gerar-referencias-vida.mjs            writes the fixture
//   node ios/tools/gerar-referencias-vida.mjs --conferir fails if the committed fixture no longer matches src/
import {root, THREE} from './cenario/gancho.mjs';
import {readFileSync, writeFileSync} from 'node:fs';
import {Household, fixturePoint} from '../../src/household.ts';
import {MarketPlay} from '../../src/market-play.ts';
import {VillagePhysics} from '../../src/village-physics.ts';
import {lighting} from '../../src/village-light.ts';
import {rng} from '../../src/world-layout.ts';
import {recordedStreets} from './gerar-ruas.mjs';

const target = new URL('../GTACore/Tests/GTACoreTests/Fixtures/life.json', import.meta.url);
const round = v => +v.toFixed(6);
const town = recordedStreets(JSON.parse(readFileSync(new URL('ios/Dados/ruas.json', root), 'utf8'))), physics = new VillagePhysics(town.terrain, town.homes, []);
const life = new Household(physics), kept = new Map();
const slot = {getItem: k => kept.get(k) ?? null, setItem: (k, v) => kept.set(k, v)};
life.bind('teste', slot);
const market = new MarketPlay(town.market, life), random = rng(1912), pick = list => list[Math.floor(random() * list.length)];
const state = () => [life.bag.grain, life.bag.water, life.bag.flour, life.bag.bread, life.trade.coins, life.trade.figs, life.trade.delivered,
  life.trade.destination, ['morning', 'sunset', 'night'].indexOf(life.period), life.lamps.size, physics.openDoors().length, life.job ? round(life.job.remaining) : 0];
const show = t => [t.id, t.label, ...[t.anchor.x, t.anchor.z, t.height, t.sight?.x ?? t.anchor.x, t.sight?.z ?? t.anchor.z].map(round)];

const steps = [], stalls = town.market.slice(0, 60);
for (let i = 0; i < 900; i++) {
  const inHouse = random() < .5, home = pick(town.homes), fixture = pick(home.fixtures), stall = i % 9 < 4 && market.destination || pick(stalls);
  const near = inHouse ? (i % 5 ? fixturePoint(home, fixture) : fixturePoint(home, {x: home.gate.x, z: home.gate.z})) : stall;
  const p = {x: round(near.x + (random() - .5) * 2.6), z: round(near.z + (random() - .5) * 2.6)};
  const list = [...life.targets(p), ...market.targets(p)].filter(t => t.available), chosen = list.length ? pick(list) : null;
  let ok = false;
  if (chosen) {
    const [kind, code] = chosen.id.split(':');
    ok = kind === 'station' ? market.use(+code) : life.use(chosen.id, p);
  }
  const wait = pick([.016, .2, .9, 2.4]);
  const said = life.notice;
  life.tick(wait, p); market.tick(wait);
  steps.push({at: [p.x, p.z], targets: list.map(show), use: chosen?.id ?? '', ok, said, wait, state: state(), bucket: market.bucket ?? -1});
}

// The light of the day, from the values three.js mixes in linear colour.
const scene = new THREE.Scene(), sun = new THREE.DirectionalLight(0xffe8c7, 3.24), dir = new THREE.Vector3(.68, .86, .45).normalize(), hemi = new THREE.HemisphereLight(0xdce8ff, 0x968061, 1.36);
scene.fog = new THREE.Fog(0xbbbdbe, 400, 16000);
const sky = new THREE.Mesh(new THREE.SphereGeometry(1, 4, 2), new THREE.MeshBasicMaterial());
const update = lighting(scene, sun, dir, hemi, sky, false), light = [];
for (const [period, frames] of [['morning', 1], ['sunset', 150], ['night', 150], ['morning', 40]])
  for (let i = 0; i < frames; i++) {
    update(period, 1 / 60);
    if (i % 10 === 0 || i === frames - 1) light.push([period, i, ...[...dir.toArray(), ...sun.color.toArray(), sun.intensity, ...hemi.color.toArray(), ...hemi.groundColor.toArray(),
      hemi.intensity, ...scene.fog.color.toArray(), scene.environmentIntensity].map(round)]);
  }

const text = JSON.stringify({fonte: 'ios/tools/gerar-referencias-vida.mjs', steps, record: kept.get('gta.village.r16.teste'), light}).replaceAll('},{', '},\n{') + '\n';
if (process.argv.includes('--conferir')) {
  if (readFileSync(target, 'utf8') !== text) { console.error('life.json is out of date: run gerar-referencias-vida.mjs'); process.exit(1); }
  console.log('life.json matches src/');
} else {
  writeFileSync(target, text);
  const uses = {}; for (const s of steps) if (s.use) { const k = s.use.split(':')[0] + (s.ok ? '' : ' (não)'); uses[k] = (uses[k] ?? 0) + 1; }
  console.log('life.json', text.length, 'bytes', JSON.stringify(uses), steps.at(-1).state.join());
}
