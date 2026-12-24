// The towns and roads beyond those of the web version, for `Galilee(…, wider:)`.
//   node ios/tools/mundo/gerar-mundo.mjs            writes ios/Dados/mundo.json (needs ios/Dados/mundo.bin of relevo.mjs)
//   node ios/tools/mundo/gerar-mundo.mjs --conferir fails if the committed file is not what this script makes
import {root} from './terreno.mjs';
import {readFileSync} from 'node:fs';
import {keep} from '../cenario/conferir.mjs';
import {measure, road} from './estradas.mjs';
import {at, FORD, MARKS, TOWNS} from './lugares.mjs';
import {square, town} from './vilas.mjs';

const old = JSON.parse(readFileSync(new URL('src/data/galilee-roads-r17.json', root), 'utf8')).trails, region = JSON.parse(readFileSync(new URL('ios/Dados/galileia.json', root), 'utf8'));
const nodes = {};
for (const t of old) { nodes[t.from] = t.points[0]; nodes[t.to] = t.points.at(-1); }
const sites = TOWNS.map(t => ({...t, square: square(t.near)}));
for (const t of sites) nodes[t.id] = [t.square.x, t.square.z];
// Junctions of the game, and where the great roads leave the map.
Object.assign(nodes, {
  outflow: [-1650, 18900], ford: [FORD[0] - 190, FORD[1] + 20], crossing: [FORD[0] + 260, FORD[1] + 30], yarmukmouth: [3300, 25900], hippos: [6500, 11600], golani: [-15650, 11800], sepphoris: [-27300, 14700], taborfoot: [-18450, 20950],
  tabor: [at(...MARKS[0].at).x, at(...MARKS[0].at).z], hazor: [-300, -14700], hula: [-900, -23500], northgate: [-700, -30600], westgate: [-30600, 8400], jezreel: [-29600, 26800], pella: [2600, 30600], golan: [21500, -13800], damascus: [29900, -25800],
});
/** From, to, width. The wide ones have the most travellers. */
const links = [
  ['fields', 'cana', 3.8], ['south', 'golani', 4], ['golani', 'cana', 3.8], ['golani', 'nazareth', 4.2], ['cana', 'sepphoris', 4], ['sepphoris', 'nazareth', 4.2], ['cana', 'westgate', 3.7],
  ['nazareth', 'daberath', 3.8], ['golani', 'taborfoot', 3.8], ['taborfoot', 'daberath', 3.8], ['taborfoot', 'tabor', 2.6], ['daberath', 'nain', 3.8], ['nazareth', 'jezreel', 3.7], ['nain', 'jezreel', 3.6],
  ['tiberias', 'outflow', 4.4], ['outflow', 'ford', 4.2], ['ford', 'crossing', 3.6, {wet: true}], ['crossing', 'yarmukmouth', 3.8], ['yarmukmouth', 'gadara', 3.8], ['yarmukmouth', 'pella', 3.6], ['outflow', 'daberath', 3.7],
  ['bethsaida', 'gergesa', 3.8], ['gergesa', 'hippos', 3.8], ['hippos', 'crossing', 3.8], ['upland', 'hippos', 3.4], ['ridge', 'hazor', 3.8], ['hazor', 'hula', 3.8], ['hula', 'northgate', 3.7], ['east', 'golan', 3.6], ['golan', 'damascus', 3.6],
];
const roads = links.map(([from, to, width, how]) => ({id: from + '--' + to, from, to, width, points: road(nodes[from], nodes[to], how)}));
let id = region.firstHome + region.towns.reduce((n, t) => n + t.lots.length, 0);
const all = [...old, ...roads], towns = sites.map(t => {
  const place = at(...t.at), plan = town(t.id, t.square, all, id), r = v => Math.round(v * 10) / 10;
  id += plan.lots.length;
  return {id: t.id, name: t.name, place: [r(place.x), r(place.z)], square: [t.square.x, t.square.z], ...plan};
});
const marks = MARKS.map(m => { const p = at(...m.at); return {id: m.id, name: m.name, at: [Math.round(p.x), Math.round(p.z)]}; });
if (!process.argv.includes('--conferir')) {
  for (const r of roads) console.log(r.id.padEnd(24), JSON.stringify(measure(r.points)));
  for (const t of towns) console.log(t.id, t.square, 'a', Math.round(Math.hypot(t.square[0] - t.place[0], t.square[1] - t.place[1])), 'm do lugar;', t.lots.length, 'casas', t.streets.length, 'vielas');
  console.log(Math.round(roads.reduce((n, r) => n + measure(r.points).length, 0) / 1000), 'km de estradas');
}
const data = {fonte: 'ios/tools/mundo/gerar-mundo.mjs', lotes: '[x, z, w, d, h, rot, variant]', towns, trails: roads, marks};
keep(new URL('ios/Dados/mundo.json', root), JSON.stringify(data).replaceAll('],[', '],\n[') + '\n');
