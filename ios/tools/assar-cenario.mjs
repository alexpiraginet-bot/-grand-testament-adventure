// Runs the scenery modules of the web game and writes what they draw, ready for Metal, to ios/Assets/cenario.bin.
//   node ios/tools/assar-cenario.mjs            writes the file and the reference of the ground cover for the tests
//   node ios/tools/assar-cenario.mjs --conferir fails if they are not what the modules produce
// Only MIT code and CC0 pictures take part: no private mesh is read. Needs `npm ci` once, for three.js.
import {createHash} from 'node:crypto';
import {existsSync, mkdirSync, readFileSync, writeFileSync} from 'node:fs';
import {isMainThread, parentPort, Worker, workerData} from 'node:worker_threads';
import {crc32, deflateRawSync, deflateSync, inflateRawSync} from 'node:zlib';

const RAISED = {casas: /^(Basalto|Terra batida e reboco|Vigas, vergas e ombreiras|Ramos e palha|Lajes dos pátios|Quarteirões distantes)/, any: /^(Cantos de basalto|Embasamento de pedra|Umbreiras talhadas|Postigos abertos)/};
const PARTS = ['casas', 'porto', 'interior', 'feira', 'bairro', 'telhados', 'escadas', 'plantas', 'praia', 'seixos', 'oficios', 'chao'], MOVABLE = ['casas', 'porto', 'interior', 'feira', 'seixos'];
const VERTEX = 24, INSTANCE = 32, CHUNK = 32;            // bytes, bytes, 32-bit words
const FLAG = {casts: 1, receives: 2, sways: 4, door: 16, cover: 32, movable: 64, placed: 128};
const BURNS = /^(Pavios ao entardecer|Reflexo nas fachadas|Lamparinas a óleo)/, WORKS = ['rotor', 'lever', 'flame', 'embers', 'kernels'];

if (isMainThread) await main(); else parentPort.postMessage(await bake(workerData));

async function main() {
  const baked = await Promise.all(PARTS.map(part => new Promise((resolve, reject) =>
    new Worker(new URL(import.meta.url), {workerData: part}).on('message', resolve).on('error', reject))));
  const textures = [], materials = [], names = [], chunks = [], vertices = [], indices = [], instances = [];
  const known = new Map(), once = (list, key, value) => known.get(key) ?? (known.set(key, list.push(value) - 1), list.length - 1);
  let v = 0, i = 0, n = 0, drawn = 0, place;
  for (const b of baked) {
    const t = b.textures.map(x => once(textures, 't' + x.key, x));
    const m = b.materials.map(x => {
      const own = {...x, map: t[x.map] ?? -1, normal: t[x.normal] ?? -1, rough: t[x.rough] ?? -1};
      return once(materials, 'm' + JSON.stringify(own), own);
    });
    for (const c of b.chunks) {
      const u = c.table;
      // Cells of the same instanced mesh share its geometry.
      if (c.vertices) { place = [v, i]; vertices.push(c.vertices); indices.push(c.indices); v += u[3]; i += u[5]; }
      u[0] = m[u[0]]; [u[2], u[4]] = place; u[6] = n; u[27] = once(names, 'n' + c.name, c.name);
      instances.push(c.instances); chunks.push(new Uint8Array(u.buffer));
      n += u[7]; drawn += u[5] / 3 * Math.max(1, u[7]);
    }
  }
  // Every loose object has to be drawn by something, and in the order in which the physics knows them.
  const {ids} = JSON.parse(readFileSync(new URL('../GTACore/Sources/GTACore/Resources/objetos.json', import.meta.url))), drawnObjects = new Set(baked.flatMap(b => b.linked));
  if (baked[0].ids.join() !== ids.join()) throw Error('objetos.json é de outra vila. Rode node ios/tools/gerar-objetos.mjs');
  if (drawnObjects.size !== ids.length) throw Error('Sem desenho: ' + ids.filter((_, k) => !drawnObjects.has(k)).join(' '));
  let offset = 0;
  const pictures = textures.filter(t => t.png), {soil, rock} = baked.at(-1), header = {version: 5, names, materials, chunks: chunks.length, vertices: v, indices: i, instances: n, solids: baked[0].solids, quay: baked[0].quay, rock: rock.length / 36, soil: soil.area,
    textures: textures.map(({png, key, ...t}) => png ? {...t, offset: (offset += png.length) - png.length, bytes: png.length} : t)};
  const json = Buffer.from(JSON.stringify(header)), pad = Buffer.alloc((16 - json.length % 16) % 16, 32);
  const front = Buffer.concat([...chunks, ...instances, ...vertices, ...indices, soil.texels]), body = Buffer.concat([front, Buffer.alloc(-front.length & 3), rock]), images = Buffer.concat(pictures.map(t => t.png));
  const packed = deflateRawSync(body, {level: 9}), head = Buffer.alloc(16);
  head.write('GTAC'); head.writeUInt32LE(json.length + pad.length, 4); head.writeUInt32LE(packed.length, 8); head.writeUInt32LE(body.length, 12);
  const file = Buffer.concat([head, json, pad, packed, images]), target = new URL('../Assets/cenario.bin', import.meta.url);
  const reference = new URL('../GTACore/Tests/GTACoreTests/Fixtures/cover.json', import.meta.url), cover = JSON.stringify(soil.reference);
  const report = `${chunks.length} blocos, ${v} vértices, ${i / 3} triângulos (${(drawn / 1e6).toFixed(1)} milhões com as repetições), ${n} instâncias, ${materials.length} materiais, ${textures.length} texturas (${pictures.length} geradas)`;
  if (process.argv.includes('--conferir')) {
    // The compressed bytes depend on the zlib of each Node, so the contents are compared.
    const old = existsSync(target) ? readFileSync(target) : Buffer.alloc(16), a = 16 + old.readUInt32LE(4), z = a + old.readUInt32LE(8);
    const same = old.length > 16 && old.subarray(16, a).equals(Buffer.concat([json, pad])) && inflateRawSync(old.subarray(a, z)).equals(body);
    if (!same || !existsSync(reference) || readFileSync(reference, 'utf8') !== cover) { console.error('ios/Assets/cenario.bin ou cover.json está desatualizado. Rode node ios/tools/assar-cenario.mjs'); process.exit(1); }
    return console.log('Cenário confere: ' + report);
  }
  mkdirSync(new URL('.', target), {recursive: true});
  writeFileSync(target, file);
  writeFileSync(reference, cover);
  console.log(`${report}\n${(file.length / 1e6).toFixed(1)} MB (${(body.length / 1e6).toFixed(1)} MB na memória, imagens ${(images.length / 1e6).toFixed(1)} MB), erro máximo de pose ${Math.max(...baked.map(b => b.error)).toExponential(1)}`);
}

async function bake(part) {
  const {assemble, record, link} = await import('./cenario/montar.mjs'), {THREE} = await import('./cenario/gancho.mjs');
  const scene = await assemble(), pieces = part === 'chao' ? [] : record(scene, part);
  const linked = MOVABLE.includes(part) ? [...link(scene, part, pieces)] : [];
  const textures = [], materials = [], chunks = [], keys = new Map();
  let error = 0;

  function texture(t) {
    if (!t) return undefined;
    const {image} = t, flip = t.flipY !== !!image.flipped, repeat = t.wrapS === THREE.RepeatWrapping, srgb = t.colorSpace === THREE.SRGBColorSpace;
    const png = image.path ? undefined : encode(image);
    const key = [image.path ?? createHash('sha256').update(png).digest('hex'), repeat, srgb].join();
    if (!keys.has(key)) keys.set(key, textures.push({key, png, file: image.path?.split('/').slice(-2).join('/'), width: image.width, height: image.height, repeat, srgb}) - 1);
    return {index: keys.get(key), flip};
  }
  function material(m) {
    if (keys.has(m)) return keys.get(m);
    const map = texture(m.map), normal = texture(m.normalMap), rough = texture(m.roughnessMap), flips = [map, normal, rough].filter(Boolean).map(t => t.flip);
    if (new Set(flips).size > 1) throw Error('Mapas com orientações diferentes em ' + m.name);
    const flip = !!flips[0], round = x => +x.toFixed(4), lit = !m.isMeshBasicMaterial && !m.isMeshBasicNodeMaterial;
    const value = {index: 0, flip, colors: m.vertexColors};
    value.index = materials.push({
      map: map?.index, normal: normal?.index, rough: rough?.index, color: m.color.toArray().map(round), lit,
      emissive: lit ? m.emissive.clone().multiplyScalar(m.emissiveIntensity).toArray().map(round) : [0, 0, 0],
      roughness: lit ? round(m.roughness) : 1, metalness: lit ? round(m.metalness) : 0, normalScale: m.normalScale?.toArray().map(round) ?? [1, 1],
      opacity: m.transparent ? round(m.opacity) : 1, alphaTest: m.alphaTest, blend: !m.transparent ? 'none' : m.blending === THREE.AdditiveBlending ? 'add' : 'alpha',
      twoSided: m.side === THREE.DoubleSide, leaf: /spray|leaf/.test(m.name),
    }) - 1;
    // Green points up the picture: with the row order of the files that is against v.
    if (flip) materials[value.index].normalScale[1] *= -1;
    keys.set(m, value);
    return value;
  }

  // House sectors: the far silhouette of a block of houses is swapped for the detailed one by the distance to the same rectangle.
  const sectors = [];
  if (part === 'casas') for (const e of pieces) if (/reboco/.test(e.name)) sectors.push(rectangle(e.object.geometry.attributes.position.array, e.world));
  const homes = scene.town.homes.map(({plan: h}) => {
    const c = Math.abs(Math.cos(h.rot)), n = Math.abs(Math.sin(h.rot)), x = (h.w * c + h.d * n) / 2, z = (h.w * n + h.d * c) / 2;
    return [h.x - x, h.z - z, h.x + x, h.z + z];
  });
  const EDGE = 37, REACH = 670;

  for (const e of pieces) {
    // The app raises the houses itself from the plans (GTACore/Homes).
    if (RAISED[part]?.test(e.name) || RAISED.any.test(e.name)) continue;
    if (/^Casa \/ (rotor|lever|flame|embers|kernels)$/.test(e.name)) continue;
    if (BURNS.test(e.name)) {
      // Full strength here: the shader applies the hour and the flicker.
      e.object.material.opacity = 1;
      if (/^Pavios/.test(e.name)) e.object.material.color.set(0xfff4cd);
    }
    const {object: o} = e, g = o.geometry, mat = material(o.material), count = g.attributes.position.count;
    const p = g.attributes.position.clone(), n = g.attributes.normal?.clone(), uv = g.attributes.uv, colors = mat.colors && g.attributes.color;
    const wind = g.attributes.sway ?? g.attributes.flex, single = !e.repeats;
    if (single) { p.applyMatrix4(e.world); n?.applyNormalMatrix(new THREE.Matrix3().getNormalMatrix(e.world)); }
    const range = g.drawRange, all = g.index ? g.index.array : Uint32Array.from({length: count}, (_, k) => k);
    const index = all.subarray(range.start, Math.min(all.length, range.start + range.count));
    const flags = (o.castShadow ? FLAG.casts : 0) | (o.receiveShadow ? FLAG.receives : 0) | (wind ? FLAG.sways : 0);
    const reader = {p, n, uv, colors, wind, flip: mat.flip};
    if (/^Folhas móveis/.test(e.name)) {
      // The app turns the leaves itself, from the doors of the simulation.
      if (e.name === 'Folhas móveis') chunk(e, mat, flags | FLAG.door, pack(reader, index), null, 0, 1e6, null);
      continue;
    }
    if (e.name.startsWith('Interior / ')) {
      // The contents of a room only exist for who is in the house or at its door.
      const rooms = new Map(), geometry = pack(reader, index);
      for (const item of e.items.values()) {
        const k = nearest(homes, item.matrix[12], item.matrix[14]);
        rooms.has(k) ? rooms.get(k).push(item) : rooms.set(k, [item]);
      }
      for (const [k, items] of [...rooms.entries()].sort((a, b) => a[0] - b[0])) chunk(e, mat, flags, geometry, items, 0, 4, homes[k]);
      continue;
    }
    if (!single) {
      const cell = Math.min(160, Math.max(26, e.far * .8)), cells = new Map();
      for (const item of e.items.values()) {
        const key = Math.floor(item.matrix[12] / cell) + ' ' + Math.floor(item.matrix[14] / cell);
        cells.has(key) ? cells.get(key).push(item) : cells.set(key, [item]);
      }
      const geometry = pack(reader, index);
      for (const items of [...cells.entries()].sort((a, b) => a[0] < b[0] ? -1 : 1).map(x => x[1]))
        chunk(e, mat, flags, geometry, items, e.near < 1.5 ? 0 : Math.round(e.near), Math.round(e.far + .3), null);
      continue;
    }
    let groups;
    if (/^Quarteirões distantes/.test(e.name)) {
      groups = split(index, p, (x, z) => nearest(sectors, x, z));
      for (const [key, part] of groups) chunk(e, mat, flags, pack(reader, part), null, EDGE, REACH, sectors[key]);
    } else if (part === 'casas') {
      const box = rectangle(p.array), mid = nearest(sectors, (box[0] + box[2]) / 2, (box[1] + box[3]) / 2);
      chunk(e, mat, flags, pack(reader, index), null, 0, EDGE, sectors[mid]);
    } else {
      const box = rectangle(p.array), wide = Math.max(box[2] - box[0], box[3] - box[1]) > 70 && !Number.isFinite(e.far);
      groups = wide ? split(index, p, (x, z) => Math.floor(x / 44) + ' ' + Math.floor(z / 44)) : new Map([[0, index]]);
      for (const part of groups.values())
        chunk(e, mat, flags, pack(reader, part), null, Math.round(e.near), Number.isFinite(e.far) ? Math.round(e.far + (e.meets ? 0 : 4)) : 1e6,
          wide || !Number.isFinite(e.far) ? null : [e.x, e.z, e.x, e.z]);
    }
  }
  // What moves with the work of the house, on the tables or in the net is only a shape here, placed by the app.
  const shapes = part === 'oficios' ? scene.crafts : part === 'interior' ? WORKS.map(key => ({name: 'Casa / ' + key, object: scene.parts.interior.root.getObjectByName('Casa / ' + key)})) : [];
  for (const {name, object: o} of shapes) {
    const {position: p, normal: n, uv, color} = o.geometry.attributes, mat = material(o.material);
    const index = o.geometry.index?.array ?? Uint32Array.from({length: p.count}, (_, k) => k);
    chunk({name}, mat, FLAG.placed | (o.castShadow ? FLAG.casts : 0) | (o.receiveShadow ? FLAG.receives : 0), pack({p, n, uv, colors: mat.colors && color, flip: mat.flip}, index), null, 0, 1e6, null);
  }
  const box = b => [b.x, b.z, b.hx, b.hz, b.rot, b.bottom ?? -100, b.top ?? 100].map(x => +x.toFixed(4)), homesBoxes = scene.town.homes.length;
  // The boxes of the loose objects belong to the physics, which adds them itself.
  const theirs = new Set(scene.loose.map(s => s.box).filter(Boolean)), fixed = b => !theirs.has(b), outside = scene.town.boxes.slice(homesBoxes, scene.outdoors);
  const solids = {
    homes: scene.town.boxes.slice(0, homesBoxes).map(box), village: [...outside.filter(fixed), ...scene.posts].map(box), harbor: scene.harbor.obstacles.filter(fixed).map(box),
    loose: [...theirs].map(box), bodies: scene.bodies.map(box), screens: scene.screens.map(box), later: scene.town.boxes.slice(scene.outdoors).map(box),
    trees: (scene.props.userData.trunks ?? []).map(box), doors: scene.site.doors.map(box), roots: scene.site.trees.map(t => [t.x, t.z, t.r].map(x => +x.toFixed(4))),
    stones: scene.stones.map(box), story: scene.story.map(s => [s.ax, s.az, s.bx, s.bz, s.r]),
  };
  const short = x => +x.toFixed(4), {rock, piers, hulls, far, lamps, deck} = scene.quay;
  const quay = {piers: piers.map(p => ({...Object.fromEntries(['x', 'z', 'length', 'half', 'top', 'base', 'masonry'].map(k => [k, short(p[k])])), knots: p.knots.map(r => r.map(k => k.map(short)))})),
    hulls: hulls.map(h => h.map(short)), far, lamps: lamps.map(l => l.map(short)), habitats: scene.quay.habitats.map(h => h.map(short)), walk: scene.harbor.walkSolids.filter(fixed).map(box), sight: [...scene.harbor.solids.filter(fixed), ...deck].map(box)};
  return {textures, materials, chunks, error, solids, quay, rock: part === 'chao' ? Buffer.from(new Float32Array(rock).buffer) : undefined, linked, ids: scene.loose.map(s => s.id), soil: part === 'chao' ? ground() : undefined};

  /** Shapes of the stones and tufts, the map of worn soil and some tiles for the tests. The app places the pieces itself. */
  function ground() {
    for (const kind of ['stone', 'straw', 'leaf', 'grass', 'herb']) {
      const g = scene.cover(kind, false), plant = kind === 'grass' || kind === 'herb', {position: p, normal: n, color: colors, bend: wind} = g.attributes;
      const mat = material(new THREE.MeshStandardMaterial({name: 'ground-cover', vertexColors: true, side: THREE.DoubleSide, roughness: plant ? .898 : .976, metalness: 0}));
      chunk({name: 'ground-cover-' + kind}, mat, FLAG.cover | FLAG.receives | (plant ? FLAG.sways | FLAG.casts : kind === 'stone' ? FLAG.casts : 0),
        pack({p, n, colors, wind, flip: false}, g.index.array), null, 0, 1e6, null);
    }
    const {map, ...area} = scene.soil, {data, width, height} = map.image, round = x => +x.toFixed(6);
    const solid = ([x, z, hx, hz, rot]) => ({x, z, hx, hz, rot});
    const field = scene.createCoverField(scene.terrain, {routes: scene.site.routes, obstacles: [...solids.homes, ...solids.village, ...solids.harbor, ...solids.loose, ...solids.later].map(solid),
      doors: solids.doors.map(solid), trees: solids.roots.map(([x, z, r]) => ({x, z, r})), low: false, ultra: true});
    const reference = [[-3, 8], [-2, 8], [0, 26], [-5, 47], [-2, 66], [-3, 80], [-4, 81], [22, 11], [-24, 4], [3, 15], [-200, -125], [150, -300]].map(([ix, iz]) =>
      ({ix, iz, samples: field.tile(ix, iz).map(s => [s.kind, ...[s.x, s.y, s.z, s.dx, s.dz, s.heading, s.width, s.height, s.depth, s.value].map(round), s.hex])}));
    return {texels: Buffer.from(data), area: {...area, columns: width, rows: height}, reference};
  }

  function chunk(e, mat, flags, g, items, near, far, box) {
    const table = new Uint32Array(CHUNK), f = new Float32Array(table.buffer), instances = Buffer.alloc((items?.length ?? 0) * INSTANCE);
    const at = new THREE.Vector3(), turn = new THREE.Quaternion(), size = new THREE.Vector3(), m = new THREE.Matrix4(), again = new THREE.Matrix4();
    const bounds = new THREE.Box3(), own = new THREE.Box3(new THREE.Vector3(...g.min), new THREE.Vector3(...g.min).add(new THREE.Vector3(...g.size)));
    let bright = items ? 1e-6 : 1; // alone, the piece is drawn once with a white instance
    for (const {color} of items ?? []) bright = Math.max(bright, ...color);
    items?.forEach((item, k) => {
      const b = k * INSTANCE;
      m.fromArray(item.matrix).decompose(at, turn, size);
      again.compose(at, turn, size).elements.forEach((x, j) => { error = Math.max(error, Math.abs(x - item.matrix[j])); });
      at.toArray().forEach((x, j) => instances.writeFloatLE(x, b + j * 4));
      item.color.forEach((x, j) => instances.writeUInt8(Math.round(Math.sqrt(Math.max(0, x) / bright) * 255), b + 12 + j));
      turn.toArray().forEach((x, j) => instances.writeInt16LE(Math.round(x * 32767), b + 16 + j * 2));
      size.toArray().forEach((x, j) => instances.writeUInt16LE(THREE.DataUtils.toHalfFloat(x), b + 24 + j * 2));
      instances.writeUInt16LE(item.loose ?? 0, b + 30);
      bounds.union(own.clone().applyMatrix4(m));
    });
    const sphere = (items ? bounds : own).getBoundingSphere(new THREE.Sphere());
    table.set([mat.index, flags | (items?.some(i => i.loose) ? FLAG.movable : 0), 0, g.vertices.length / VERTEX, 0, g.indices.length / 2, 0, items?.length ?? 0]);
    f.set([...g.min, ...g.size, g.windy, g.bright, bright, near, far, ...sphere.center.toArray(), sphere.radius, ...(box ?? [1, 1, -1, -1])], 8);
    chunks.push({name: e.name, table, vertices: g.stored ? null : g.vertices, indices: g.stored ? null : g.indices, instances});
    g.stored = true;
  }
}

function rectangle(a) {
  const r = [Infinity, Infinity, -Infinity, -Infinity];
  for (let i = 0; i < a.length; i += 3) {
    r[0] = Math.min(r[0], a[i]); r[1] = Math.min(r[1], a[i + 2]); r[2] = Math.max(r[2], a[i]); r[3] = Math.max(r[3], a[i + 2]);
  }
  return r;
}
function nearest(boxes, x, z) {
  let best = 0, least = Infinity;
  boxes.forEach((b, i) => {
    const d = Math.hypot(Math.max(b[0] - x, 0, x - b[2]), Math.max(b[1] - z, 0, z - b[3])) + 1e-3 * Math.hypot((b[0] + b[2]) / 2 - x, (b[1] + b[3]) / 2 - z);
    if (d < least) { least = d; best = i; }
  });
  return best;
}
function split(index, p, key) {
  const groups = new Map();
  for (let i = 0; i < index.length; i += 3) {
    const [a, b, c] = index.subarray(i, i + 3), k = key((p.getX(a) + p.getX(b) + p.getX(c)) / 3, (p.getZ(a) + p.getZ(b) + p.getZ(c)) / 3);
    groups.has(k) ? groups.get(k).push(a, b, c) : groups.set(k, [a, b, c]);
  }
  return groups;
}

/** 24 bytes a vertex: place in the box of the chunk and wind, octahedral normal, square root of the colour, uv. Equal vertices are joined. */
function pack({p, n, uv, colors, wind, flip}, index) {
  const min = [Infinity, Infinity, Infinity], max = [-Infinity, -Infinity, -Infinity];
  let bright = 1e-6, windy = 1e-6;
  for (const i of index) {
    for (let k = 0; k < 3; k++) {
      const x = p.getComponent(i, k);
      min[k] = Math.min(min[k], x); max[k] = Math.max(max[k], x);
      if (colors) bright = Math.max(bright, colors.getComponent(i, k));
    }
    if (wind) windy = Math.max(windy, wind.getX(i));
  }
  if (!colors) bright = 1;
  const size = max.map((x, k) => Math.max(1e-6, x - min[k])), one = Buffer.alloc(VERTEX), rows = [], seen = new Map(), out = new Uint16Array(index.length);
  index.forEach((i, at) => {
    for (let k = 0; k < 3; k++) {
      one.writeUInt16LE(Math.round((p.getComponent(i, k) - min[k]) / size[k] * 65535), k * 2);
      one.writeUInt8(Math.round(Math.sqrt(Math.max(0, colors ? colors.getComponent(i, k) : 1) / bright) * 255), 12 + k);
    }
    one.writeUInt16LE(wind ? Math.round(Math.max(0, wind.getX(i)) / windy * 65535) : 0, 6);
    let x = n ? n.getX(i) : 0, y = n ? n.getY(i) : 1, z = n ? n.getZ(i) : 0;
    const l = Math.abs(x) + Math.abs(y) + Math.abs(z) || 1;
    x /= l; y /= l; z /= l;
    if (z < 0) [x, y] = [(1 - Math.abs(y)) * (x < 0 ? -1 : 1), (1 - Math.abs(x)) * (y < 0 ? -1 : 1)];
    one.writeInt16LE(Math.round(x * 32767), 8); one.writeInt16LE(Math.round(y * 32767), 10);
    one.writeFloatLE(uv ? uv.getX(i) : 0, 16); one.writeFloatLE(uv ? (flip ? 1 - uv.getY(i) : uv.getY(i)) : 0, 20);
    const key = one.toString('latin1');
    let k = seen.get(key);
    if (k === undefined) { seen.set(key, k = rows.length); rows.push(Buffer.from(one)); }
    out[at] = k;
  });
  if (rows.length > 65536) throw Error('Bloco grande demais para índices de 16 bits');
  return {min, size, bright, windy, vertices: Buffer.concat(rows), indices: Buffer.from(out.buffer)};
}

function encode({data, width, height}) {
  const step = data.length / (width * height), raw = Buffer.alloc((width * 4 + 1) * height);
  for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) {
    const from = (y * width + x) * step, to = y * (width * 4 + 1) + 1 + x * 4;
    for (let k = 0; k < 4; k++) raw[to + k] = k < step ? data[from + k] : k === 3 ? 255 : 0;
  }
  const block = (type, body) => {
    const b = Buffer.alloc(12 + body.length);
    b.writeUInt32BE(body.length); b.write(type, 4); body.copy(b, 8); b.writeUInt32BE(crc32(b.subarray(4, 8 + body.length)), 8 + body.length);
    return b;
  };
  const head = Buffer.alloc(13);
  head.writeUInt32BE(width); head.writeUInt32BE(height, 4); head.set([8, 6, 0, 0, 0], 8);
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), block('IHDR', head), block('IDAT', deflateSync(raw, {level: 9})), block('IEND', Buffer.alloc(0))]);
}
