// Runs the original modules of the open region and writes what stands around the lake, ready for Metal, to ios/Assets/galileia.bin:
// the contents of the five towns, one shape of everything that grows and the four landings. The houses, the ground, the roads and
// the places of the plants are computed by the app (Galilee/ in GTACore).
//   node ios/tools/assar-galileia.mjs            writes the file
//   node ios/tools/assar-galileia.mjs --conferir fails if it is not what the modules produce
// Only MIT code and CC0 pictures take part: no private mesh is read. Needs `npm ci` once, for three.js.
import {existsSync, mkdirSync, readFileSync, writeFileSync} from 'node:fs';
import {inflateRawSync} from 'node:zlib';
import {root} from './cenario/gancho.mjs';
import {assemble} from './cenario/galileia.mjs';
import {FLAG, nearest, sheet, split} from './cenario/gravar.mjs';
import {landings, plants} from './cenario/margem.mjs';
import {record} from './cenario/montar.mjs';

const CORE = 1536, inside = (x, z) => Math.max(Math.abs(x), Math.abs(z)) <= CORE;
const {read, chunk, material, file} = sheet(), scene = await assemble();
const rooms = scene.town.homes.map(({plan: h}) => {
  const c = Math.abs(Math.cos(h.rot)), n = Math.abs(Math.sin(h.rot)), x = (h.w * c + h.d * n) / 2, z = (h.w * n + h.d * c) / 2;
  return [h.x - x, h.z - z, h.x + x, h.z + z];
});
const groups = (items, key) => {
  const found = new Map();
  for (const i of items) { const k = key(i.matrix[12], i.matrix[14]); found.has(k) ? found.get(k).push(i) : found.set(k, [i]); }
  return [...found];
};

// ---- the towns. The village is recorded with them, so that the numbers of the houses are those of the game, and left out here.
for (const part of Object.keys(scene.parts)) for (const e of record(scene, part)) {
  // The app places these for whoever works at home, with the shapes of cenario.bin.
  if (/^Casa \/ (rotor|lever|flame|embers|kernels)$/.test(e.name)) continue;
  if (!e.repeats) { shade(e, scene.parts[part].at); continue; }
  const items = [...e.items.values()].filter(i => !inside(i.matrix[12], i.matrix[14]));
  if (!items.length) continue;
  const {mat, pack, flags} = read(e.object), geometry = pack(), room = e.name.startsWith('Interior / '), cell = Math.min(160, Math.max(26, e.far * .8));
  // The contents of a room only exist for who is in the house or at its door.
  if (room) for (const [k, own] of groups(items, (x, z) => nearest(rooms, x, z))) chunk(e, mat, flags, geometry, own, 0, 4, rooms[k]);
  else for (const [, own] of groups(items, (x, z) => Math.floor(x / cell) + ' ' + Math.floor(z / cell))) chunk(e, mat, flags, geometry, own, e.near < 1.5 ? 0 : Math.round(e.near), Math.round(e.far + .3), null);
}

/** The soft shade at the foot of walls, stalls and jars, a mesh for all houses of which the original draws what lies within 43 m. */
function shade(e, visit) {
  if (!e.name.startsWith('Contato de')) throw Error('Malha sem repetição nas cidades: ' + e.name);
  const {geometry: g} = e.object, {position: p, color} = g.attributes, faces = new Map(), cells = new Map();
  for (const spot of [...scene.town.homes.map(h => h.plan), ...scene.market]) {
    visit(spot);
    const {array} = g.index;
    for (let i = 0; i < g.drawRange.count; i += 3) faces.set(array[i] * 4e6 + array[i + 1], [array[i], array[i + 1], array[i + 2]]);
  }
  // The strength is the alpha of the corners there. It is the same in a whole patch, so here it belongs to the material.
  for (const [a, b, c] of faces.values()) {
    const x = (p.getX(a) + p.getX(b) + p.getX(c)) / 3, z = (p.getZ(a) + p.getZ(b) + p.getZ(c)) / 3, key = [color.getW(a).toFixed(4), Math.floor(x / 44), Math.floor(z / 44)].join(' ');
    if (!inside(x, z)) cells.has(key) ? cells.get(key).push(a, b, c) : cells.set(key, [a, b, c]);
  }
  const looks = new Map();
  for (const [key, own] of [...cells].sort((a, b) => a[0] < b[0] ? -1 : 1)) {
    const strength = key.split(' ')[0];
    if (!looks.has(strength)) {
      const m = e.object.material.clone();
      m.vertexColors = false; m.opacity = +strength; m.color.setRGB(3 / 255, 2 / 255, 1 / 255);
      looks.set(strength, read({geometry: g, material: m, castShadow: false, receiveShadow: false}, e.world));
    }
    const {mat, pack, flags} = looks.get(strength);
    chunk(e, mat, flags, pack(own), null, 0, 43, null);
  }
}

// ---- the landings and the shapes that the app places
const {fixed, placed, linen} = await landings(scene.maps, scene.physics);
for (const {name, object, near, far, at} of fixed) {
  const {mat, index, p, pack, flags} = read(object, object.matrixWorld), most = 60000, parts = Math.ceil(p.count / most);
  // Too many corners for indices of 16 bits: the yard is cut across.
  const {x} = at, faces = parts > 1 ? split(index, p, (a, b) => Math.floor((a - x + 64) / (128 / (parts * 2)))) : [[0, index]];
  for (const [, own] of faces) chunk({name}, mat, flags, pack(own), null, near, far, [at.x, at.z, at.x, at.z]);
}
for (const [name, object] of placed) { const {mat, pack, flags} = read(object); chunk({name}, mat, flags | FLAG.placed, pack(), null, 0, 1e6, null); }
for (const [name, object] of await plants()) { const {mat, pack, flags} = read(object); chunk({name}, mat, flags | FLAG.cover, pack(), null, 0, 1e6, null); }

// The materials of what the app builds by itself: the shells of the houses and the cloth of the sail.
const plain = (await import(new URL('src/village-geometry.ts', root).href)).material;
const surfaces = Object.fromEntries([['stone', .9], ['wood', .64], ['earth', .37], ['reed', .69], ['paving', .83]].map(([key, strength]) => [key, material(plain(scene.maps[key], strength)).index]));
surfaces.linen = material(linen).index;

/** Neighbours are kept together, so that the app only asks the chunks of the squares near the player. */
const SQUARE = 128, bounds = c => { const f = new Float32Array(c.table.buffer), [x, z, r] = [f[19], f[21], f[22]]; return f[23] <= f[25] ? [...f.subarray(23, 27)] : [x - r, z - r, x + r, z + r]; };
const reach = c => new Float32Array(c.table.buffer)[18], shape = c => c.table[1] & (FLAG.placed | FLAG.cover);
const square = c => { const b = bounds(c); return shape(c) ? 'formas' : [Math.floor((b[0] + b[2]) / 2 / SQUARE), Math.floor((b[1] + b[3]) / 2 / SQUARE), reach(c) > 60 ? 'longe' : 'perto'].join(' '); };
const order = chunks => chunks.map((c, i) => [square(c), i, c]).sort((a, b) => a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : a[1] - b[1]).map(c => c[2]);
const header = list => {
  const areas = [];
  let last;
  list.forEach((c, i) => {
    const key = square(c), b = bounds(c);
    if (key === 'formas') return;
    if (key !== last) areas.push({first: i, count: 0, box: b, far: 0});
    last = key;
    const a = areas.at(-1);
    a.count++; a.far = Math.max(a.far, reach(c));
    a.box = [Math.min(a.box[0], b[0]), Math.min(a.box[1], b[1]), Math.max(a.box[2], b[2]), Math.max(a.box[3], b[3])].map(x => +x.toFixed(2));
  });
  return {surfaces, areas};
};
const {bytes, front, body, images, error, report} = file(order, header), target = new URL('../Assets/galileia.bin', import.meta.url);
if (process.argv.includes('--conferir')) {
  // The compressed bytes depend on the zlib of each Node, so the contents are compared.
  const old = existsSync(target) ? readFileSync(target) : Buffer.alloc(16), a = 16 + old.readUInt32LE(4), z = a + old.readUInt32LE(8);
  if (old.length <= 16 || !old.subarray(16, a).equals(front) || !inflateRawSync(old.subarray(a, z)).equals(body)) { console.error('ios/Assets/galileia.bin está desatualizado. Rode node ios/tools/assar-galileia.mjs'); process.exit(1); }
  console.log('Região confere: ' + report);
} else {
  mkdirSync(new URL('.', target), {recursive: true});
  writeFileSync(target, bytes);
  console.log(`${report}\n${(bytes.length / 1e6).toFixed(1)} MB (${(body.length / 1e6).toFixed(1)} MB na memória, imagens ${(images.length / 1e6).toFixed(1)} MB), erro máximo de pose ${error.toExponential(1)}`);
}
