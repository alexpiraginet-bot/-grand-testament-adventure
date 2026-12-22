// Where the houses, lanes and stalls of the five towns around the lake stand. The ORIGINAL modules place them, in the order
// of src/village-houses.ts; `Galilee(json:…)` reads this file and plans the same houses. A lot is enough: the walls, doors
// and steps follow from it and from the ground.
//   node ios/tools/gerar-galileia.mjs            writes ios/Dados/galileia.json
//   node ios/tools/gerar-galileia.mjs --conferir fails if the committed file no longer matches src/
import {root} from './cenario/gancho.mjs';
import {readFileSync} from 'node:fs';
import {fileURLToPath} from 'node:url';
import {keep} from './cenario/conferir.mjs';
import {homes, routes, simpleStreets, terrain, boxes, thresholds} from './gerar-ruas.mjs';
import {GalileeField} from '../../src/galilee-field.ts';
import {galileeRoads} from '../../src/galilee-roads.ts';
import {galileeTowns} from '../../src/galilee-towns.ts';
import {marketLayout} from '../../src/market-layout.ts';
import {planDwelling} from '../../src/dwelling-plan.ts';
import {sceneryHeight, SCENIC_RINGS} from '../../src/galilee-land-scenery.ts';

export {terrain, homes, routes, boxes, thresholds, simpleStreets};
terrain.extend(new GalileeField(new Uint8Array(readFileSync(new URL('public/world/galilee-r17.bin', root))), terrain));
export const roads = galileeRoads(terrain);
export const towns = galileeTowns(terrain, roads, homes.length);
const details = JSON.parse(readFileSync(new URL('ios/Dados/ruas.json', root), 'utf8')).details.map(([x, z, hx, hz, rot, bottom, top]) => ({x, z, hx, hz, rot, bottom, top}));
export const market = marketLayout(terrain, homes, routes, [...boxes, ...thresholds, ...details], towns, roads);
export const coreStations = simpleStreets(details).market.length;

const n = v => Number(v.toFixed(6)) + 0, point = p => [n(p.x), n(p.z)];
/** The lot before the planner chose the street side: the same house must come out of it. */
function lot(home) {
  const b = home.plan;
  for (const rot of [b.rot, b.rot - Math.PI]) {
    const short = [b.x, b.z, b.w, b.d, b.h, rot].map(n), [x, z, w, d, h, turn] = short;
    const again = planDwelling(terrain, {x, z, w, d, h, rot: turn, variant: b.variant, y: 0, foundation: 0}, home.id), q = again.plan;
    if (Math.abs(q.rot - b.rot) < 1e-5 && Math.abs(q.y - b.y) < 1e-4 && Math.abs(again.gate.x - home.gate.x) < 1e-5 && again.steps.length === home.steps.length) return [...short, b.variant];
  }
  throw Error('Casa sem lote: ' + home.id);
}
const station = s => [s.kind, n(s.x), n(s.z), n(s.rot), n(s.y), n(s.colliders[0].bottom), Number(s.canopy), s.district];

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const data = {fonte: 'ios/tools/gerar-galileia.mjs', lotes: '[x, z, w, d, h, rot, variant]', bancas: '[kind, x, z, rot, y, bottom, canopy, district]',
    firstHome: homes.length, firstStation: coreStations,
    towns: towns.map(t => ({id: t.id, lots: t.homes.map(lot), streets: t.streets.map(s => ({width: s.width, points: s.points.map(point)}))})),
    stations: market.slice(coreStations).map(station),
    // Heights beyond the surveyed square, in metres: 8 rings, 4 sides, 321 points 96 m apart. Only seen, never walked on.
    hills: SCENIC_RINGS.flatMap((_, ring) => [0, 1, 2, 3].map(side => Array.from({length: 321}, (_, i) => sceneryHeight(ring, side, i * 96 - 15360, i * 96 - 15360))))};
  keep(new URL('ios/Dados/galileia.json', root), JSON.stringify(data).replaceAll('],[', '],\n[') + '\n');
}
