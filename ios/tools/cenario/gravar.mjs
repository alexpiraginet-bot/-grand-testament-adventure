// Writes shapes of the original modules in the container of ios/Assets/cenario.bin: chunks, instances, vertices, indices, pictures.
// The records are those of ios/tools/assar-cenario.mjs, which explains them and keeps its own copy for the village.
import {createHash} from 'node:crypto';
import {crc32, deflateRawSync, deflateSync} from 'node:zlib';
import {THREE} from './gancho.mjs';

const VERTEX = 24, INSTANCE = 32, CHUNK = 32;            // bytes, bytes, 32-bit words
export const FLAG = {casts: 1, receives: 2, sways: 4, door: 16, cover: 32, movable: 64, placed: 128};

/** A sheet collects materials, pictures and chunks. `file` puts them together with whatever else the header has to say. */
export function sheet() {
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
      map: map?.index ?? -1, normal: normal?.index ?? -1, rough: rough?.index ?? -1, color: m.color.toArray().map(round), lit,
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

  /** A mesh as it stands, moved by `world` when it is drawn alone. `pack` makes the geometry of all its faces or of a part of them. */
  function read({geometry: g, material: m, castShadow, receiveShadow}, world) {
    const mat = material(m), p = g.attributes.position.clone(), n = g.attributes.normal?.clone(), {start, count} = g.drawRange, wind = g.attributes.sway ?? g.attributes.flex;
    if (world) { p.applyMatrix4(world); n?.applyNormalMatrix(new THREE.Matrix3().getNormalMatrix(world)); }
    const all = g.index ? g.index.array : Uint32Array.from({length: p.count}, (_, k) => k), index = all.subarray(start, Math.min(all.length, start + count));
    const reader = {p, n, uv: g.attributes.uv, colors: mat.colors && g.attributes.color, wind, flip: mat.flip};
    return {mat, index, p, pack: (part = index) => pack(reader, part), flags: (castShadow ? FLAG.casts : 0) | (receiveShadow ? FLAG.receives : 0) | (wind ? FLAG.sways : 0)};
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
    chunks.push({name: e.name, table, geometry: g, instances});
  }
  /** Bytes of the file. `order` sorts the chunks, `header(chunks)` adds to the header after that. */
  function file(order, header) {
    const names = [], list = order(chunks), vertices = [], indices = [], instances = [];
    let v = 0, i = 0, n = 0, drawn = 0;
    for (const {name, table: u, geometry: g, instances: own} of list) {
      // Cells of the same instanced mesh share its geometry.
      if (!g.at) { g.at = [v, i]; vertices.push(g.vertices); indices.push(g.indices); v += u[3]; i += u[5]; }
      if (!names.includes(name)) names.push(name);
      [u[2], u[4]] = g.at; u[6] = n; u[27] = names.indexOf(name);
      instances.push(own); n += u[7]; drawn += u[5] / 3 * Math.max(1, u[7]);
    }
    let offset = 0;
    const pictures = textures.filter(t => t.png), none = [];
    const full = {version: 5, names, materials, chunks: list.length, vertices: v, indices: i, instances: n, rock: 0, soil: {x: 0, z: 0, width: 0, depth: 0, columns: 0, rows: 0},
      solids: Object.fromEntries(['homes', 'village', 'trees', 'harbor', 'doors', 'roots', 'loose', 'bodies', 'screens', 'later', 'stones', 'story'].map(k => [k, none])),
      quay: {piers: none, hulls: none, walk: none, sight: none, far: none, lamps: none, habitats: none},
      textures: textures.map(({png, key, ...t}) => png ? {...t, offset: (offset += png.length) - png.length, bytes: png.length} : t), ...header(list)};
    const json = Buffer.from(JSON.stringify(full)), front = Buffer.concat([json, Buffer.alloc((16 - json.length % 16) % 16, 32)]);
    const data = Buffer.concat([...list.map(c => new Uint8Array(c.table.buffer)), ...instances, ...vertices, ...indices]), body = Buffer.concat([data, Buffer.alloc(-data.length & 3)]);
    const images = Buffer.concat(pictures.map(t => t.png)), packed = deflateRawSync(body, {level: 9}), head = Buffer.alloc(16);
    head.write('GTAC'); head.writeUInt32LE(front.length, 4); head.writeUInt32LE(packed.length, 8); head.writeUInt32LE(body.length, 12);
    return {bytes: Buffer.concat([head, front, packed, images]), front, body, images, error, report: `${list.length} blocos, ${v} vértices, ${i / 3} triângulos (${(drawn / 1e6).toFixed(1)} milhões com as repetições), `
      + `${n} instâncias, ${materials.length} materiais, ${textures.length} texturas (${pictures.length} geradas)`};
  }
  return {material, read, chunk, file};
}

export function rectangle(a) {
  const r = [Infinity, Infinity, -Infinity, -Infinity];
  for (let i = 0; i < a.length; i += 3) {
    r[0] = Math.min(r[0], a[i]); r[1] = Math.min(r[1], a[i + 2]); r[2] = Math.max(r[2], a[i]); r[3] = Math.max(r[3], a[i + 2]);
  }
  return r;
}
export function nearest(boxes, x, z) {
  let best = 0, least = Infinity;
  boxes.forEach((b, i) => {
    const d = Math.hypot(Math.max(b[0] - x, 0, x - b[2]), Math.max(b[1] - z, 0, z - b[3])) + 1e-3 * Math.hypot((b[0] + b[2]) / 2 - x, (b[1] + b[3]) / 2 - z);
    if (d < least) { least = d; best = i; }
  });
  return best;
}
export function split(index, p, key) {
  const groups = new Map();
  for (let i = 0; i < index.length; i += 3) {
    const [a, b, c] = index.subarray(i, i + 3), k = key((p.getX(a) + p.getX(b) + p.getX(c)) / 3, (p.getZ(a) + p.getZ(b) + p.getZ(c)) / 3);
    groups.has(k) ? groups.get(k).push(a, b, c) : groups.set(k, [a, b, c]);
  }
  return groups;
}

/** 24 bytes a vertex: place in the box of the chunk and wind, octahedral normal, square root of the colour, uv. Equal vertices are joined. */
export function pack({p, n, uv, colors, wind, flip}, index) {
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
