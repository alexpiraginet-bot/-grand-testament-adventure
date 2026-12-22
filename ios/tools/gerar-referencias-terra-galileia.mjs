// What the ORIGINAL modules draw of the land around the lake: ground, roads and houses at several places, as sums and samples.
// GalileeLandTests repeats the walks and compares.
//   node ios/tools/gerar-referencias-terra-galileia.mjs            writes galilee-land.json
//   node ios/tools/gerar-referencias-terra-galileia.mjs --conferir fails if the committed file no longer matches src/
import {THREE, root} from './cenario/gancho.mjs';
import {keep} from './cenario/conferir.mjs';
import {homes, roads, terrain, towns} from './gerar-galileia.mjs';
import {accessTrails} from '../../src/galilee-access.ts';
import {galileeRaster} from '../../src/galilee-atlas.ts';
import {galileeLand} from '../../src/galilee-land.ts';
import {CORE, STRIDE} from '../../src/galilee-land-grid.ts';
import {roadField} from '../../src/galilee-land-surface.ts';
import {terrainHills} from '../../src/far-surface.ts';
import {buildCourts} from '../../src/quarter-house.ts';
import {streetSectors} from '../../src/quarter-lod.ts';

const round = (v, d = 5) => Number(v.toFixed(d)) + 0, all = [...homes, ...towns.flatMap(t => t.homes)];
const lanes = [...roads, ...accessTrails(), ...towns.flatMap(t => t.streets)];
const maps = () => ({albedo: new THREE.Texture(), roughness: new THREE.Texture(), normal: new THREE.Texture(), dirtAlbedo: new THREE.Texture(),
  dirtNormalRoughness: new THREE.Texture(), sandAlbedo: new THREE.Texture(), sandNormalRoughness: new THREE.Texture()});
/** Depends on the order too, so two equal sets of numbers in another order differ. */
const sum = (a, stride, k, skip = () => false) => { let s = 0; for (let i = 0; i * stride < a.length; i++) if (!skip(i)) s += a[i * stride + k] * (i % 7 + 1); return round(s, 3); };

function village() {
  const g = new THREE.PlaneGeometry(terrain.size, terrain.size, terrain.n - 1, terrain.n - 1);
  g.rotateX(-Math.PI / 2);
  const p = g.attributes.position;
  for (let i = 0; i < p.count; i++) p.setY(i, terrain.heightAt(p.getX(i), p.getZ(i)));
  g.computeVertexNormals();
  g.setAttribute('color', new THREE.BufferAttribute(new Float32Array(p.count * 3).fill(.5), 3));
  const m = new THREE.MeshStandardNodeMaterial();
  m.colorNode = new THREE.MeshStandardNodeMaterial().colorNode ?? (THREE.TSL?.vec3?.(1, 1, 1) ?? null);
  terrainHills(g, m, new THREE.Texture());
  return new THREE.Mesh(g, m);
}
const core = village(), hillside = core.geometry.attributes.hillside.array;

function land(mobile) {
  const scene = new THREE.Scene();
  scene.add(core);
  const land = galileeLand(scene, terrain, maps(), mobile), group = scene.children[1], shown = [];
  const look = (at, frames) => {
    const d = land.diagnostics(), s = {at, frames, levels: d.levels.map(l => l.patches), triangles: d.triangles, vertices: d.vertices, pending: d.pending, shadows: 0, index: 0, sums: Array(STRIDE).fill(0), samples: []};
    group.children.forEach((mesh, n) => {
      const g = mesh.geometry, v = g.attributes.position.data.array.subarray(0, g.userData.vertices * STRIDE), own = i => Math.max(Math.abs(v[i * STRIDE]), Math.abs(v[i * STRIDE + 2])) === CORE;
      s.shadows += Number(mesh.castShadow);
      s.index += sum(g.index.array.subarray(0, g.drawRange.count), 1, 0);
      // The light of the common border comes from the village, which each side draws in its own way.
      for (let k = 0; k < STRIDE; k++) s.sums[k] += sum(v, STRIDE, k, k > 2 && k < 15 ? own : undefined);
      if (n % 9 === 4) for (let i = n * 5; i < g.userData.vertices; i += 1511) if (!own(i)) s.samples.push([n, i, ...[...v.subarray(i * STRIDE, (i + 1) * STRIDE)].map(x => round(x, 4))]);
    });
    s.sums = s.sums.map(x => round(x, 2));
    shown.push(s);
  };
  look([0, 0], 0);
  for (const [x, z, frames] of [[900, -3300, 1], [900, -3300, 60], [1500, -3300, 4], [-15284, 15294, 90]]) {
    for (let i = 0; i < frames; i++) land.update({x, z});
    look([x, z], frames);
  }
  scene.remove(core);
  land.dispose();
  return shown;
}

function field(mobile) {
  const f = roadField(lanes, mobile), {data: table} = f.lookup.image, {data} = f.atlas.image, samples = [];
  for (let i = 0; i < data.length; i += 7919) if (data[i]) samples.push([i, data[i]]);
  let lookup = 0, cover = 0, road = 0;
  for (let i = 0; i < table.length; i++) lookup += table[i] * (i % 7 + 1);
  for (let i = 0; i < data.length; i++) { cover += data[i]; road += data[i] === 255; }
  return {page: f.page, count: f.count, resolution: f.res, stride: f.stride, size: f.size, segments: f.segments, pages: f.pages, lookup, cover, road, samples: samples.slice(0, 60)};
}

const chosen = [434, 437, 441, 520, 655, 700, 1033, 1100, 1247, 1300, 1500, 1678, 3, 60, 217].map(id => all[id]);
function mesh(name, {position, normal, uv, color, index}) {
  const samples = [];
  for (let i = 5; i < position.length / 3; i += Math.max(1, Math.ceil(position.length / 3 / 7))) {
    // The original takes the light from places rounded to half a millimetre, so only faces of some size can be compared.
    const f = i - i % 4, at = k => new THREE.Vector3().fromArray(position, k * 3), big = at(f).distanceTo(at(f + 1)) > .15 && at(f + 1).distanceTo(at(f + 2)) > .15;
    samples.push([i, ...[...position.subarray(i * 3, i * 3 + 3), ...uv.subarray(i * 2, i * 2 + 2), ...color.subarray(i * 3, i * 3 + 3)].map(x => round(x, 4)), ...(big && name !== 'wood' ? [...normal.subarray(i * 3, i * 3 + 3)].map(x => round(x, 3)) : [])]);
  }
  return {name, vertices: position.length / 3, indices: index.length, index: sum(index, 1, 0), position: [0, 1, 2].map(k => sum(position, 3, k)), uv: [0, 1].map(k => sum(uv, 2, k)), color: [0, 1, 2].map(k => sum(color, 3, k)), samples};
}
const plain = new THREE.MeshStandardMaterial();
function silhouettes(h) {
  const group = new THREE.Group();
  streetSectors([h], group, false, plain, plain, () => ({group: new THREE.Group(), triangles: 0}));
  return group.children.map(o => {
    const {position, normal, uv, color} = o.geometry.attributes, k = o.name.endsWith('stone') ? 1 / 255 : 1;
    // The stone keeps its colour in bytes here. `sync` empties the drawn part, not the list.
    return mesh(o.name.split(' / ')[1], {position: position.array, normal: Float32Array.from(normal.array, x => x / 127), uv: uv.array, color: Float32Array.from(color.array, x => x * k), index: o.geometry.index.array});
  });
}
const houses = chosen.map(h => {
  const work = buildCourts([h]);
  let step = work.next();
  while (!step.done) step = work.next();
  return {id: h.id, whole: step.value.map(p => mesh(p.material, p)), far: silhouettes(h)};
});
const sectors = [true, false].map(mobile => {
  const s = streetSectors(all, new THREE.Group(), mobile, plain, plain, () => ({group: new THREE.Group(), triangles: 0})), square = towns[3].center, walks = [];
  for (const [x, z] of [[square.x, square.z], [square.x + 1, square.z], [square.x + 27, square.z + 6], [square.x + 29.5, square.z + 6], [square.x + 60, square.z - 90], [0, 26]]) {
    const homes = s.sync({x, z});
    walks.push({at: [round(x), round(z)], homes: homes?.map(h => h.id) ?? null, near: s.stats.near, distant: s.stats.distant});
  }
  return {mobile, sectors: s.stats.sectors, walks};
});

function picture() {
  const rgba = galileeRaster(terrain.region), samples = [];
  let total = 0;
  for (let i = 0; i < rgba.length; i++) total += rgba[i] * (i % 7 + 1);
  for (let i = 0; i < rgba.length; i += 81919) samples.push([i, rgba[i]]);
  return {bytes: rgba.length, total, samples};
}

const data = {picture: picture(), lands: [land(true), land(false)], fields: [field(true), field(false)], houses, sectors,
  hillside: Array.from({length: Math.ceil(terrain.n ** 2 / 397)}, (_, k) => [k * 397, ...hillside.subarray(k * 397 * 4, k * 397 * 4 + 4)]).filter(r => r[4] > 0 || r[0] % 5 === 0)};
keep(new URL('ios/GTACore/Tests/GTACoreTests/Fixtures/galilee-land.json', root), JSON.stringify(data) + '\n', 1e-3);
for (const l of data.lands) console.log(l.map(s => [s.levels.join('/'), s.triangles, s.vertices, s.pending, s.samples.length].join(' ')).join(' | '));
console.log(JSON.stringify(data.fields.map(({samples, ...f}) => f)));
console.log(houses.map(h => h.id + ' ' + h.whole.map(m => m.vertices).join('/') + ' ' + h.far.map(m => m.vertices).join('/')).join('\n'));
console.log(JSON.stringify(sectors));
