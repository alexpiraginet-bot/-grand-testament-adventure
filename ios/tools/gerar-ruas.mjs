// What stands in the streets of Capernaum besides the houses and the stalls: walls and jars, workshop tables, roof
// ladders, trunks, piers and the ways of the story. The ORIGINAL modules place it, in the order of src/main.ts.
// `StreetPlan(json:…)` reads this file, and with it the iPhone has the same inhabitants as the web without the region.
//   node ios/tools/gerar-ruas.mjs            writes ios/Dados/ruas.json
//   node ios/tools/gerar-ruas.mjs --conferir fails if the committed file no longer matches src/
import {root, THREE} from './cenario/gancho.mjs';
import {mkdirSync, readFileSync, writeFileSync} from 'node:fs';
import {fileURLToPath} from 'node:url';
import {Terrain, decodeHeights} from '../../src/terrain.ts';
import {buildingPoint, missionRoutes, settlementLayout} from '../../src/world-layout.ts';
import {districts} from '../../src/districts.ts';
import {planDwelling, STEP_RUN, STEP_WIDTH} from '../../src/dwelling-plan.ts';
import {settlementDetails} from '../../src/settlement-details.ts';
import {marketLayout} from '../../src/market-layout.ts';
import {VillagePhysics} from '../../src/village-physics.ts';
import {townLife} from '../../src/town-life-layout.ts';
import {workSites} from '../../src/handwork-layout.ts';
import {roofFootprint, roofLadders} from '../../src/roof-access.ts';
import {setupHarbor} from '../../src/harbor.ts';
import {plantVillage} from '../../src/grove-layout.ts';

const file = new URL('ios/Dados/ruas.json', root);
const json = path => JSON.parse(readFileSync(new URL(path, root), 'utf8'));
const point = ([x, z]) => ({x, z});

export const terrain = new Terrain(json('public/world/cafarnaum.json'), decodeHeights(json('public/world/cafarnaum-heights.json')));
export const routes = missionRoutes(terrain);
const center = terrain.meta.places.find(p => p.id === 'Capernaum');
export const homes = districts(terrain, settlementLayout(terrain, routes, center.x, center.z), routes).map((b, i) => planDwelling(terrain, b, i));
const plans = homes.map(h => h.plan);
export const boxes = plans.map(b => ({x: b.x, z: b.z, rot: b.rot, hx: b.w / 2 + .04, hz: b.d / 2 + .04, bottom: b.y - b.foundation, top: b.y + b.h + .45}));
export const thresholds = homes.map(h => {
  const b = h.plan, d = STEP_RUN * h.steps.length + .52;
  return {...buildingPoint(b, h.gate.x, b.d / 2 + d / 2), rot: b.rot, hx: STEP_WIDTH / 2, hz: d / 2};
});

/** The houses and the stalls that `Cafarnaum` and `marketLayout` can compute alone. */
export function simpleStreets(details = []) {
  const market = marketLayout(terrain, homes, routes, [...boxes, ...thresholds, ...details]);
  const exterior = [...details, ...market.flatMap(s => s.colliders)];
  return {terrain, homes, routes, market, exterior, obstacles: [...boxes, ...thresholds, ...exterior]};
}

/** The complete street, from the recorded file: the port and the original start from the same numbers. */
export function recordedStreets(data) {
  const box = ([x, z, hx, hz, rot, bottom, top]) => ({x, z, hx, hz, rot, bottom, top});
  const street = simpleStreets(data.details.map(box)), {piers, lamps} = data.harbor;
  street.obstacles.push(...[...data.work.map(t => t.box), ...data.ladders, ...data.trunks, ...data.harbor.obstacles].map(box));
  const height = (p, z) => p.base + Math.min(1, Math.max(0, (z - p.z) / 4.5)) * (p.top - p.base);
  return {...street, work: data.work.map(t => ({approach: point(t.approach)})),
    story: data.story.map(([ax, az, bx, bz, r]) => ({ax, az, bx, bz, r})),
    harbor: {piers, barriers: data.harbor.obstacles.slice(piers.length).map(box), lamps: lamps.map(point), deckHeight(x, z) {
      const p = piers.find(p => z >= p.z && z <= p.z + p.length && Math.abs(x - p.x) <= p.half + 1e-7);
      return p ? height(p, z) : null;
    }}};
}

export function record(digits = 5) {
  // Only the size of the wall model matters for its place.
  const {min, max} = json('src/data/tripo-assets.json').assets['muro-pedra'].bounds;
  const wall = new THREE.BoxGeometry(...max.map((v, i) => v - min[i])).translate(...max.map((v, i) => (v + min[i]) / 2));
  const details = settlementDetails(terrain, plans, routes, [...boxes, ...thresholds], new THREE.Mesh(wall)).boxes;
  const {market} = simpleStreets(details), exterior = [...details, ...market.flatMap(s => s.colliders)];
  const town = [...boxes, ...exterior], physics = new VillagePhysics(terrain, homes, exterior);
  const life = townLife({terrain, start: point(terrain.meta.points.start), beach: point(terrain.meta.points.beach), routes, plans, boxes: town, margin: 60});
  const story = life?.keepClear ?? [], keep = [...routes, ...story];
  const work = workSites({terrain, physics, homes, stations: market, keep, obstacles: [...town, ...thresholds]});
  physics.addMarketCovers(market);
  for (const t of work) physics.addBody(t.box);
  const ladders = roofLadders(homes, physics).map(roofFootprint);
  const harbor = setupHarbor(new THREE.Scene(), terrain, {}, true);
  const {trunks} = plantVillage(terrain, keep, [...town, ...work.map(t => t.box), ...ladders, ...thresholds, ...harbor.obstacles], true);
  const n = v => Number(v.toFixed(digits)), box = b => [b.x, b.z, b.hx, b.hz, b.rot, b.bottom, b.top].map(n);
  return {fonte: 'ios/tools/gerar-ruas.mjs', caixas: '[x, z, hx, hz, rot, bottom, top]', details: details.map(box),
    work: work.map(t => ({box: box(t.box), approach: [n(t.approach.x), n(t.approach.z)]})),
    story: story.map(s => [s.ax, s.az, s.bx, s.bz, s.r].map(n)), ladders: ladders.map(box), trunks: trunks.map(box),
    harbor: {piers: harbor.piers.map(p => ({x: p.x, z: p.z, length: p.length, half: p.half, base: n(p.base), top: p.top})),
      obstacles: harbor.obstacles.map(box), lamps: harbor.lamps.map(l => [n(l.x), n(l.z)])}};
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const text = JSON.stringify(record()).replaceAll('],[', '],\n[') + '\n';
  if (process.argv.includes('--conferir')) {
    if (readFileSync(file, 'utf8') !== text) { console.error('ruas.json is out of date: run gerar-ruas.mjs'); process.exit(1); }
    console.log('ruas.json matches src/');
  } else {
    mkdirSync(new URL('.', file), {recursive: true});
    writeFileSync(file, text);
    console.log('ruas.json', text.length, 'bytes');
  }
}
