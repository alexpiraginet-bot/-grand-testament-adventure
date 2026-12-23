// What the street and the beach of the reference film have and the web version does not: awnings on ropes, sacks, heaps of net, a net
// over a gunwale, basalt, a tent, a press and the carved posts of the boats. Shapes that the app places itself (Fair/ in GTACore).
// Cloth and stone come from the workshop (ios/tools/oficina, Blender), which is not needed here: its pieces are in ios/Dados/oficina.
import {createHash} from 'node:crypto';
import {readFileSync} from 'node:fs';
import {root, THREE} from './gancho.mjs';

const load = name => import(new URL('src/' + name, root).href), {sin, cos, PI, min, abs, hypot} = Math, TAU = 2 * PI;
const mix = (a, b, k) => a + (b - a) * k, SHOP = new URL('ios/Dados/oficina/', root);

/** The pieces of the workshop as geometries, in the order of exportar.py. */
function* workshop() {
  const {pecas, sha256} = JSON.parse(readFileSync(new URL('pecas.json', SHOP))), file = readFileSync(new URL('pecas.bin', SHOP));
  if (createHash('sha256').update(file).digest('hex') !== sha256) throw Error('pecas.bin does not match its list: run ios/tools/oficina/oficina.sh');
  for (const {name, material, vertices: n, triangles, offset, low, size, uv: [u, v, du, dv], bright} of pecas) {
    let at = offset;
    const take = (Type, count) => { const a = new Type(file.buffer.slice(file.byteOffset + at, file.byteOffset + at + count * Type.BYTES_PER_ELEMENT)); at += Math.ceil(a.byteLength / 4) * 4; return a; };
    const p = take(Uint16Array, 3 * n), o = take(Int16Array, 2 * n), t = take(Uint16Array, 2 * n), c = take(Uint8Array, 3 * n), index = take(Uint16Array, 3 * triangles), normal = new Float32Array(3 * n);
    for (let i = 0; i < n; i++) {
      let x = o[2 * i] / 32767, y = o[2 * i + 1] / 32767;
      const z = 1 - abs(x) - abs(y);
      if (z < 0) [x, y] = [(1 - abs(y)) * (x < 0 ? -1 : 1), (1 - abs(x)) * (y < 0 ? -1 : 1)];
      const l = hypot(x, y, z);
      normal.set([x / l, y / l, z / l], 3 * i);
    }
    const g = new THREE.BufferGeometry(), set = (key, array, width) => g.setAttribute(key, new THREE.BufferAttribute(array, width));
    set('position', Float32Array.from(p, (q, i) => low[i % 3] + q / 65535 * size[i % 3]), 3);
    set('normal', normal, 3);
    set('uv', Float32Array.from(t, (q, i) => i % 2 ? v + q / 65535 * dv : u + q / 65535 * du), 2);
    set('color', Float32Array.from(c, q => (q / 255) ** 2 * bright), 3);
    g.setIndex(new THREE.BufferAttribute(index, 1));
    g.computeBoundingSphere();
    yield {name, material, geometry: g};
  }
}

function picture(size, texel, name) {
  const pixels = new Uint8Array(size * size * 4);
  for (let j = 0; j < size; j++) for (let i = 0; i < size; i++) pixels.set(texel(i, j), (j * size + i) * 4);
  const map = new THREE.DataTexture(pixels, size, size);
  Object.assign(map, {name, wrapS: THREE.RepeatWrapping, wrapT: THREE.RepeatWrapping, generateMipmaps: true, magFilter: THREE.LinearFilter,
    minFilter: THREE.LinearMipmapLinearFilter, colorSpace: THREE.SRGBColorSpace, needsUpdate: true});
  return map;
}

export async function fairground(maps) {
  const {Surface, harborMaterials} = await load('harbor-mesh.ts'), {rng} = await load('world-layout.ts');
  const {wood, wicker, fabric, rock: basalt} = harborMaterials(maps, false), noise = rng(81733), found = [];
  // Coarse sackcloth, and the diamonds of a net with a knot where the threads cross.
  const burlap = picture(128, (i, j) => {
    const over = (i >> 2) + (j >> 2) & 1, thread = over ? abs(i % 4 - 1.5) : abs(j % 4 - 1.5), v = 214 - thread * 26 + (noise() - .5) * 34;
    return [v, v - 5, v - 14, 255];
  }, 'juta');
  const mesh = picture(256, (i, j) => {
    const a = (i + j) % 32, b = (i - j + 256) % 32, d = min(min(a, 32 - a), min(b, 32 - b)), knot = hypot(min(a, 32 - a), min(b, 32 - b));
    const on = d < 2.6 || knot < 6, v = 236 - d * 22 + (noise() - .5) * 30;
    return [v, v, v, on ? 255 : 0];
  }, 'malha');
  const cloth = (map, more) => new THREE.MeshStandardMaterial({vertexColors: true, side: THREE.DoubleSide, metalness: 0, roughness: .93, map, ...more});
  const jute = cloth(burlap, {name: 'Juta'}), twine = cloth(mesh, {name: 'Malha de rede', alphaTest: .5});
  // The plaster of the houses has the only picture without joints. The colour of the pieces turns it into old basalt.
  const rock = new THREE.MeshStandardMaterial({name: 'Rocha de basalto', vertexColors: true, metalness: 0, roughness: .93, normalScale: new THREE.Vector2(.9, .9), ...maps.earth});
  const add = (name, surface, material) => found.push({name: 'Feira / ' + name, object: surface.mesh(material, name)});

  const materials = {fabric, jute, twine, wood, wicker, basalt, rock};
  for (const {name, material, geometry} of workshop()) {
    const object = new THREE.Mesh(geometry, materials[material]);
    object.name = name;
    object.castShadow = object.receiveShadow = true;
    found.push({name, object});
  }

  // ---- the poles of an awning, with their ropes. The corners are the ones of toldos.py; the back is higher, for a wall or two tall poles.
  const W = 3.5, D = 2.75, back = 2.72, front = 2.24;
  const poles = new Surface();
  for (const [u, v] of [[0, 0], [1, 0], [0, 1], [1, 1]]) {
    const [x, y, z] = [(u - .5) * W, mix(back, front, v), (v - .5) * D], s = x < 0 ? -1 : 1, t = z < 0 ? -1 : 1, foot = [x + s * .1, -.35, z + t * .06], top = [x + s * .02, y + .13, z + t * .02];
    poles.tint(0x8a6a4a, 1.7).pipe(k => [mix(foot[0], top[0], k) + .02 * sin(k * 5 + u), mix(foot[1], top[1], k), mix(foot[2], top[2], k) + .016 * sin(k * 7 + v)], 6, .052, .036, 7, true);
    poles.tint(0xc6a273, 1.7);
    for (let k = 0; k < 3; k++) poles.pipe(q => [x + s * .02 + .05 * cos(q * TAU), y + .02 + k * .021, z + t * .02 + .05 * sin(q * TAU)], 8, .009, .009, 4);
    poles.line([x + s * .03, y + .05, z + t * .03], [x + s * .62, -.02, z + t * .55], .008, .03, 4);
  }
  add('estacas', poles, wood);

  // ---- a cart at rest on its shafts
  const cart = new Surface(), board = (x, y, z, w, h, d, tone = 1) => cart.tint(0x8d6f52, 1.75 * tone).box(x, y, z, w, h, d, 0, noise() * 3);
  for (let i = 0; i < 6; i++) board(-.4 + i * .16, .7, 0, .152, .035, 1.62, .86 + .26 * noise());
  for (const s of [-1, 1]) {
    cart.tint(0x7b5b40, 1.7).beam([s * .36, .655, .86], [s * .3, .4, -2.35], .042, .03, 7);
    for (const y of [.86, 1.05]) board(s * .47, y, 0, .034, .085, 1.62, .8 + .3 * noise());
    for (const z of [-.76, 0, .76]) board(s * .47, .9, z, .05, .5, .055, .8);
    // Wheels with a rim of planks, eight spokes and an iron tyre.
    const x = s * .64, spin = .2 + noise(), turn = (a, q, o = 0) => [x + o, .52 + q * sin(a), q * cos(a)];
    for (const [q, r, tone, sides] of [[.455, .046, 0x80604a, 6], [.505, .017, 0x4a4540, 5]]) cart.tint(tone, 1.7).pipe(k => turn(k * TAU, q), 28, r, r, sides);
    for (let k = 0; k < 8; k++) cart.tint(0x86684c, 1.6 + .3 * noise()).beam(turn(spin + k * PI / 4, .06), turn(spin + k * PI / 4, .45), .026, .02, 6);
    cart.tint(0x6b4e38, 1.7).beam([x - .1, .52, 0], [x + .1, .52, 0], .085, .07, 10);
  }
  cart.beam([-.7, .52, 0], [.7, .52, 0], .036, .036, 7);
  for (const y of [.86, 1.05]) board(0, y, .79, .92, .085, .034);
  board(0, .5, -2.28, .74, .05, .06);
  add('carroça', cart, wood);

  // ---- a basket for the ground beside a stall, open, with a rim to see
  const basket = new Surface(), wall = [[0, .01], [0, .17], [.05, .215], [.17, .25], [.27, .262], [.285, .275], [.262, .272], [.24, .25], [.1, .222], [.055, .02]];
  basket.tint(0xb68a55, 1.75).patch(36, wall.length - 1, (u, v) => {
    const a = u * TAU, i = Math.round(v * (wall.length - 1)), [h, r] = wall[i];
    return [(r + .006 * sin(18 * a + i * PI)) * cos(a), h, -(r + .006 * sin(18 * a + i * PI)) * sin(a)];
  }, 3.2, 1.2, 0, (u, v) => .84 + .16 * sin(u * TAU * 18 + v * 28));
  add('cesto', basket, wicker);
  return found;
}
