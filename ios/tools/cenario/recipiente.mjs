// Writes three.js meshes in the container that Scenery.swift opens, for a scene that is drawn whole: one chunk a mesh.
// The records are those of ios/tools/assar-cenario.mjs, which cuts the village by distance and so keeps its own writer.
import {createHash} from 'node:crypto';
import {existsSync, mkdirSync, readFileSync, writeFileSync} from 'node:fs';
import {crc32, deflateRawSync, deflateSync, inflateRawSync} from 'node:zlib';
import {THREE} from './gancho.mjs';

const VERTEX = 24, INSTANCE = 32, CHUNK = 32;            // bytes, bytes, 32-bit words
const FLAG = {casts: 1, receives: 2, placed: 128}, ALWAYS = 1e6;
const round = x => +x.toFixed(4);

export class Container {
  #textures = []; #materials = []; #names = []; #chunks = []; #vertices = []; #indices = []; #instances = [];
  #known = new Map(); #count = {vertices: 0, indices: 0, instances: 0};
  triangles = 0; error = 0;

  get textures() { return this.#textures.map(({png, key, ...t}) => t); }
  get materials() { return this.#materials.length; }
  get chunks() { return this.#chunks.length; }

  /** Everything below `root`, where it stands. */
  scene(root) {
    root.updateWorldMatrix(true, true);
    root.traverseVisible(o => { if (o.isMesh) this.#mesh(o.name, o, o.matrixWorld, 0); });
  }
  /** A shape that the app places, in the axes of `frame`. */
  placed(name, object, frame) {
    object.updateWorldMatrix(true, false);
    frame?.updateWorldMatrix(true, false);
    this.#mesh(name, object, frame ? frame.matrixWorld.clone().invert().multiply(object.matrixWorld) : new THREE.Matrix4(), FLAG.placed);
  }

  #mesh(name, o, world, placed) {
    if (!name) throw Error('Malha sem nome');
    const m = this.#material(o.material), g = m.flat ? o.geometry.clone().toNonIndexed() : o.geometry;
    if (m.flat) g.computeVertexNormals();
    const repeats = o.isInstancedMesh && !placed, p = g.attributes.position.clone(), n = g.attributes.normal?.clone();
    if (!repeats) { p.applyMatrix4(world); n?.applyNormalMatrix(new THREE.Matrix3().getNormalMatrix(world)); }
    const shape = pack({p, n, uv: g.attributes.uv, colors: m.colors && g.attributes.color, flip: m.flip},
      g.index?.array ?? Uint32Array.from({length: p.count}, (_, k) => k));
    const items = repeats ? Array.from({length: o.count}, (_, i) => {
      const at = new THREE.Matrix4(), color = new THREE.Color(1, 1, 1);
      o.getMatrixAt(i, at);
      if (o.instanceColor) o.getColorAt(i, color);
      return {matrix: at.premultiply(world), color: color.toArray()};
    }) : [];
    const own = new THREE.Box3(new THREE.Vector3(...shape.min), new THREE.Vector3(...shape.min.map((x, k) => x + shape.size[k])));
    const bright = repeats ? Math.max(1e-6, ...items.flatMap(i => i.color)) : 1, bounds = repeats ? new THREE.Box3() : own;
    for (const {matrix, color} of items) {
      this.#instances.push(this.#instance(matrix, color.map(x => x / bright)));
      bounds.union(own.clone().applyMatrix4(matrix));
    }
    const table = new Uint32Array(CHUNK), f = new Float32Array(table.buffer), sphere = bounds.getBoundingSphere(new THREE.Sphere()), at = this.#count;
    const vertices = shape.vertices.length / VERTEX, indices = shape.indices.length / 2;
    table.set([m.index, placed | (o.castShadow ? FLAG.casts : 0) | (o.receiveShadow ? FLAG.receives : 0), at.vertices, vertices, at.indices, indices, at.instances, items.length]);
    // The last four say that the distance is measured to the sphere, not to a rectangle.
    f.set([...shape.min, ...shape.size, 0, shape.bright, bright, 0, ALWAYS, ...sphere.center.toArray(), sphere.radius, 1, 1, -1, -1], 8);
    table[27] = this.#once(this.#names, 'n' + name, () => name);
    at.vertices += vertices; at.indices += indices; at.instances += items.length;
    this.triangles += indices / 3 * Math.max(1, items.length);
    this.#vertices.push(shape.vertices); this.#indices.push(shape.indices); this.#chunks.push(Buffer.from(table.buffer));
  }

  #instance(matrix, color) {
    const b = Buffer.alloc(INSTANCE), at = new THREE.Vector3(), turn = new THREE.Quaternion(), size = new THREE.Vector3();
    matrix.decompose(at, turn, size);
    new THREE.Matrix4().compose(at, turn, size).elements.forEach((x, j) => { this.error = Math.max(this.error, Math.abs(x - matrix.elements[j])); });
    at.toArray().forEach((x, j) => b.writeFloatLE(x, j * 4));
    color.forEach((x, j) => b.writeUInt8(Math.round(Math.sqrt(Math.max(0, x)) * 255), 12 + j));
    turn.toArray().forEach((x, j) => b.writeInt16LE(Math.round(x * 32767), 16 + j * 2));
    size.toArray().forEach((x, j) => b.writeUInt16LE(THREE.DataUtils.toHalfFloat(x), 24 + j * 2));
    return b;
  }

  #once(list, key, make) {
    if (!this.#known.has(key)) this.#known.set(key, list.push(make()) - 1);
    return this.#known.get(key);
  }

  #texture(t) {
    if (!t) return undefined;
    const {image} = t, repeat = t.wrapS === THREE.RepeatWrapping, srgb = t.colorSpace === THREE.SRGBColorSpace, png = image.path ? undefined : encode(image);
    const key = [image.path ?? createHash('sha256').update(png).digest('hex'), repeat, srgb].join();
    const index = this.#once(this.#textures, 't' + key, () => ({key, png, file: image.path?.split('/').slice(-2).join('/'), width: image.width, height: image.height, repeat, srgb}));
    return {index, flip: t.flipY !== !!image.flipped};
  }

  #material(m) {
    const [map, normal, rough] = [m.map, m.normalMap, m.roughnessMap].map(t => this.#texture(t)), flips = new Set([map, normal, rough].filter(Boolean).map(t => t.flip));
    if (flips.size > 1) throw Error('Mapas com orientações diferentes em ' + m.name);
    const flip = flips.has(true), lit = !m.isMeshBasicMaterial;
    const value = {
      map: map?.index ?? -1, normal: normal?.index ?? -1, rough: rough?.index ?? -1, color: m.color.toArray().map(round), lit,
      emissive: lit ? m.emissive.clone().multiplyScalar(m.emissiveIntensity).toArray().map(round) : [0, 0, 0],
      // Green points up the picture: with the row order of the files that is against v.
      roughness: lit ? round(m.roughness) : 1, metalness: lit ? round(m.metalness) : 0, normalScale: lit ? [round(m.normalScale.x), round(m.normalScale.y) * (flip ? -1 : 1)] : [1, 1],
      opacity: m.transparent ? round(m.opacity) : 1, alphaTest: m.alphaTest, blend: m.transparent ? 'alpha' : 'none', twoSided: m.side === THREE.DoubleSide, leaf: m.alphaTest > 0,
    };
    return {index: this.#once(this.#materials, 'm' + JSON.stringify(value), () => value), flip, flat: !!m.flatShading, colors: m.vertexColors};
  }

  /** Writes the file, or with --conferir ends the process when its contents are no longer these. */
  keep(target) {
    if (this.error > 1e-4) throw Error('Instância que não é só lugar, giro e tamanho: ' + this.error);
    const none = [], pictures = this.#textures.filter(t => t.png), body = Buffer.concat([...this.#chunks, ...this.#instances, ...this.#vertices, ...this.#indices]);
    const whole = Buffer.concat([body, Buffer.alloc(-body.length & 3)]);
    let offset = 0;
    const header = {version: 5, names: this.#names, materials: this.#materials, chunks: this.chunks, ...this.#count, rock: 0,
      solids: Object.fromEntries(['homes', 'village', 'trees', 'harbor', 'doors', 'roots', 'loose', 'bodies', 'screens', 'later', 'stones', 'story'].map(k => [k, none])),
      quay: Object.fromEntries(['piers', 'hulls', 'walk', 'sight', 'far', 'lamps', 'habitats'].map(k => [k, none])), soil: {x: 0, z: 0, width: 1, depth: 1, columns: 0, rows: 0},
      textures: this.#textures.map(({png, key, ...t}) => png ? {...t, offset: (offset += png.length) - png.length, bytes: png.length} : t)};
    const text = Buffer.from(JSON.stringify(header)), json = Buffer.concat([text, Buffer.alloc((16 - text.length % 16) % 16, 32)]);
    const packed = deflateRawSync(whole, {level: 9}), head = Buffer.alloc(16), name = String(target).split('/').slice(-3).join('/');
    head.write('GTAC'); head.writeUInt32LE(json.length, 4); head.writeUInt32LE(packed.length, 8); head.writeUInt32LE(whole.length, 12);
    if (process.argv.includes('--conferir')) {
      // The compressed bytes depend on the zlib of each Node, so the contents are compared.
      const old = existsSync(target) ? readFileSync(target) : Buffer.alloc(16), a = 16 + old.readUInt32LE(4), z = a + old.readUInt32LE(8);
      if (old.length <= 16 || !old.subarray(16, a).equals(json) || !inflateRawSync(old.subarray(a, z)).equals(whole)) { console.error(name + ' está desatualizado.'); process.exit(1); }
      return console.log(name + ' confere com src/');
    }
    const file = Buffer.concat([head, json, packed, ...pictures.map(t => t.png)]);
    mkdirSync(new URL('.', target), {recursive: true});
    writeFileSync(target, file);
    console.log(`${name}: ${file.length} bytes (${whole.length} na memória), ${this.chunks} blocos, ${this.triangles} triângulos, ${this.#count.instances} instâncias, ${this.materials} materiais, ${this.#textures.length} texturas`);
  }
}

/** 24 bytes a vertex: place in the box of the chunk, octahedral normal, square root of the colour, uv. Equal vertices are joined. */
function pack({p, n, uv, colors, flip}, index) {
  const min = [Infinity, Infinity, Infinity], max = [-Infinity, -Infinity, -Infinity];
  let bright = colors ? 1e-6 : 1;
  for (const i of index) for (let k = 0; k < 3; k++) {
    const x = p.getComponent(i, k);
    min[k] = Math.min(min[k], x); max[k] = Math.max(max[k], x);
    if (colors) bright = Math.max(bright, colors.getComponent(i, k));
  }
  const size = max.map((x, k) => Math.max(1e-6, x - min[k])), one = Buffer.alloc(VERTEX), rows = [], seen = new Map(), out = new Uint16Array(index.length);
  index.forEach((i, at) => {
    for (let k = 0; k < 3; k++) {
      one.writeUInt16LE(Math.round((p.getComponent(i, k) - min[k]) / size[k] * 65535), k * 2);
      one.writeUInt8(Math.round(Math.sqrt(Math.max(0, colors ? colors.getComponent(i, k) : 1) / bright) * 255), 12 + k);
    }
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
  return {min, size, bright, vertices: Buffer.concat(rows), indices: Buffer.from(out.buffer)};
}

function encode({data, width, height}) {
  const raw = Buffer.alloc((width * 4 + 1) * height);
  for (let y = 0; y < height; y++) raw.set(data.subarray(y * width * 4, (y + 1) * width * 4), y * (width * 4 + 1) + 1);
  const block = (type, body) => {
    const b = Buffer.alloc(12 + body.length);
    b.writeUInt32BE(body.length); b.write(type, 4); body.copy(b, 8); b.writeUInt32BE(crc32(b.subarray(4, 8 + body.length)), 8 + body.length);
    return b;
  };
  const head = Buffer.alloc(13);
  head.writeUInt32BE(width); head.writeUInt32BE(height, 4); head.set([8, 6, 0, 0, 0], 8);
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), block('IHDR', head), block('IDAT', deflateSync(raw, {level: 9})), block('IEND', Buffer.alloc(0))]);
}
