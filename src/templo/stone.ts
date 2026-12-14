// Jerusalem limestone. The floor and the wall each have one set of maps.
// Copings, lintels and turned stone share the wall's maps at their own finish.
import * as THREE from "three/webgpu";
import catalog from "../data/templo-stone.json" with { type: "json" };
import { COURT, rng, type Column } from "./layout.ts";

type LoadTexture = (url: string, srgb: boolean) => Promise<THREE.Texture>;
export const STONE_TILE = catalog.metres.limestone;
export const PAVING_TILE = catalog.metres.paving;

export async function templeStone(mobile: boolean, load: LoadTexture) {
  const profile = catalog.profiles[mobile ? "mobile" : "desktop"];
  const textures = async (key: keyof typeof profile) => {
    const entry = profile[key];
    const [map, normalMap, roughnessMap] = await Promise.all([
      load(entry.map.url, true), load(entry.normalMap.url, false), load(entry.roughnessMap.url, false),
    ]);
    return { map, normalMap, roughnessMap };
  };
  const [stone, slabs] = await Promise.all([textures("limestone"), textures("paving")]);
  const dress = (normal: number, roughness: number) => new THREE.MeshStandardMaterial({
    ...stone, roughness, normalScale: new THREE.Vector2(normal, normal),
  });
  const wall = dress(1.75, 1), column = dress(.73, .89);
  wall.vertexColors = column.vertexColors = true;
  wall.flatShading = true;
  return {
    paving: new THREE.MeshStandardMaterial({ ...slabs, vertexColors: true, normalScale: new THREE.Vector2(1.14, 1.14) }),
    wall, column, ashlar: dress(.95, .96),
  };
}

// Dry-set ashlar with a flat dressed margin around a low projecting boss.
// All relief goes *into* the wall's envelope. The 0.90 m course is a visual
// choice for this court: six courses to the lintel and ten to the coping.
const COURSE = .90;
const RECESS = .026;
type Corner = [number, number, number];

function bed(length: number, previous: number[], random: () => number) {
  const stops = [0];
  let x = 0;
  while (length - x > 3.65) {
    const low = x ? 1.85 : 1.17, high = Math.min(3.5, length - x - 1.4);
    let best = x, score = -1;
    for (let n = 0; n < 10; n++) {
      const joint = x + low + random() * (high - low);
      const gap = previous.reduce((d, y) => Math.min(d, Math.abs(joint - y)), 4);
      if (gap > score) { best = joint; score = gap; }
      if (score > .44) break;
    }
    stops.push(best); x = best;
  }
  stops.push(length);
  return stops;
}

/** One straight wall run. Front and back use the same bond. One indexed
 * mesh covers the faces, the returns, the top and the soffit of the run. */
export function ashlarBox(w: number, h: number, d: number, x: number, y: number, z: number) {
  const random = rng((x * 1013 + y * 2239 + z * 3433 + h * 5237 + 20897) | 0);
  const alongX = w >= d, half = Math.max(w, d) / 2, across = Math.min(w, d) / 2;
  const nx = alongX ? 0 : 1, nz = alongX ? 1 : 0, bottom = y - h / 2;
  const position: number[] = [], uv: number[] = [], color: number[] = [], index: number[] = [];
  const count = Math.max(1, Math.round(h / COURSE));
  const add = (a: number, b: number, c: number, u: number, v: number, shade: number, tint = 0) => {
    position.push(x + a * nz + c * nx, bottom + b, z - a * nx + c * nz);
    uv.push(u, v);
    color.push(shade * (1 + tint), shade, shade * (1 - tint));
  };
  const cap = (a: Corner, b: Corner, c: Corner, e: Corner) => {
    const i = position.length / 3;
    for (const p of [a, b, c, e]) add(...p, (p[0] + p[1]) / STONE_TILE, p[2] / STONE_TILE, .89);
    index.push(i, i + 1, i + 2, i, i + 2, i + 3);
  };
  let previous: number[] = [];
  for (let row = 0; row < count; row++) {
    const joints = bed(2 * half, previous, random);
    const low = h * row / count, high = h * (row + 1) / count;
    for (let j = 1; j < joints.length; j++) {
      const left = joints[j - 1] - half, right = joints[j] - half;
      const margin = .068 + random() * .038;
      const joint = .007 + .003 * random(), bevel = .014 + .003 * random(), face = .011 * random() ** 2;
      const tone = .86 + .21 * random(), tint = .102 * (random() - .5);
      // Uneven strokes at the drafted edge, occasionally taking a small
      // corner off the boss. Keep the shared bed line straight and closed.
      const chip = random() < .42 ? Math.floor(4 * random()) : -1;
      const corners = chip < 0 ? 4 : 5, size = .018 + random() * .066;
      const margins = Array.from({ length: 4 }, () => margin + .025 * (random() - .5));
      const rises = Array.from({ length: 4 }, () => .009 + .021 * random());
      for (const sign of [-1, 1]) {
        const u = random(), v = random(), first = position.length / 3;
        const ring = (stage: number, depth: number, shade: number) => {
          const base = position.length / 3;
          for (let k = 0; k < 4; k++) {
            const inset = (side: number) => stage < 2 ? stage * joint :
              margins[side] + (stage === 3 ? rises[side] : 0);
            const a = k === 1 || k === 2 ? right - inset(1) : left + inset(3);
            const b = k < 2 ? low + inset(0) : high - inset(2);
            const mark = (A: number, B: number, light: number) => {
              const dust = bottom + B < .3 ? .66 : 1;
              add(A, B, sign * (across - depth), sign * A / STONE_TILE + u, B / STONE_TILE + v, tone * light * dust, tint);
            };
            if (chip === k) {
              const x = k === 1 || k === 2 ? -size : size, y = k < 2 ? size * .79 : -size * .79;
              const broken = stage === 3 ? .86 : 1;
              mark(a + (k % 2 ? x : 0), b + (k % 2 ? 0 : y), shade * broken);
              mark(a + (k % 2 || stage < 2 ? 0 : x), b + (k % 2 && stage >= 2 ? y : 0), shade * broken);
            } else mark(a, b, shade);
          }
          if (base !== first) for (let k = 0; k < corners; k++) {
            const p = base - corners + k, q = base - corners + ((k + 1) % corners);
            if (sign > 0) index.push(p, q, q + corners, p, q + corners, p + corners);
            else index.push(p, q + corners, q, p, p + corners, q + corners);
          }
          return base;
        };
        ring(0, RECESS, .34);
        ring(1, bevel, .84);
        ring(2, bevel, 1.07);
        const i = ring(3, face, .93);
        for (let k = 2; k < corners; k++) {
          if (sign > 0) index.push(i, i + k - 1, i + k);
          else index.push(i, i + k, i + k - 1);
        }
      }
    }
    previous = joints;
  }
  const r = across - RECESS;
  for (const s of [-1, 1]) {
    const a = half * s, t = r * s, b = s > 0 ? h : 0;
    cap([a, 0, t], [a, 0, -t], [a, h, -t], [a, h, t]);
    cap([-half, b, t], [half, b, t], [half, b, -t], [-half, b, -t]);
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute("position", new THREE.Float32BufferAttribute(position, 3));
  g.setAttribute("color", new THREE.Float32BufferAttribute(color, 3));
  g.setAttribute("uv", new THREE.Float32BufferAttribute(uv, 2));
  g.setIndex(index);
  g.computeVertexNormals();
  return g;
}

// Keep the walking plane at zero. Stagger the pattern at a joint every
// six courses, varying the span slightly so cross joints don't line up.
export function limestoneFloor(width: number, columns: readonly Column[]) {
  const { hx, hz, gate, exit, portico } = COURT;
  const half = width / 2, random = rng(4711), origin = portico - hz - PAVING_TILE / 2;
  const position: number[] = [], uv: number[] = [], color: number[] = [], index: number[] = [];
  // Indirect light falls away at the permanent walls and at each plinth.
  // Only subdivide the beds near those contacts. Nothing follows the actor.
  const walls = [
    [-hx - 1, hx + 1, -hz - 1, -hz], [-hx - 1, -hx, -hz, hz],
    [-hx - 1, gate.x - gate.half, hz, hz + 1], [gate.x + gate.half, hx + 1, hz, hz + 1],
    [hx, hx + 1, -hz, exit.z - exit.half], [hx, hx + 1, exit.z + exit.half, hz],
  ];
  const shade = (x: number, z: number) => {
    let distance = .69;
    for (const [l, r, a, b] of walls) {
      distance = Math.min(distance, Math.hypot(Math.max(0, l - x, x - r), Math.max(0, a - z, z - b)));
    }
    for (const p of columns) distance = Math.min(distance, Math.max(0, Math.hypot(x - p.x, z - p.z) - .60));
    return 1 - .52 * (1 - distance / .69) ** 2;
  };
  const cuts = (lo: number, hi: number, values: number[]) =>
    [lo, ...new Set(values.filter(a => a > lo + .001 && a < hi - .001)), hi].sort((a, b) => a - b);
  const bank = (x: number) => [x - .69, x - .21, x, x + .21, x + .69];
  const foot = (x: number) => [x - 1.29, x - .79, x - .55, x, x + .55, x + .79, x + 1.29];
  for (let row = Math.floor((-half - origin) / PAVING_TILE); ; row++) {
    const start = origin + row * PAVING_TILE, end = start + PAVING_TILE;
    if (start >= half) break;
    const X: number[] = [], Z: number[] = [];
    for (const [l, r, a, b] of walls) if (a - .69 < end && b + .69 > start) {
      X.push(...bank(l), ...bank(r)); Z.push(...bank(a), ...bank(b));
    }
    for (const p of columns) if (p.z - 1.29 < end && p.z + 1.29 > start) {
      X.push(...foot(p.x)); Z.push(...foot(p.z));
    }
    const xs = cuts(-half, half, X), zs = cuts(Math.max(-half, start), Math.min(half, end), Z);
    const u = random(), scale = (.932 + .136 * random()) / PAVING_TILE;
    for (const z of zs) for (const x of xs) {
      const i = position.length / 3, j = i - xs.length, light = shade(x, z);
      position.push(x, 0, z);
      color.push(light, light, light);
      uv.push(u + x * scale, (start - z) / PAVING_TILE);
      if (x !== xs[0] && z !== zs[0]) index.push(i - 1, i, j, i - 1, j, j - 1);
    }
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute("position", new THREE.Float32BufferAttribute(position, 3));
  g.setAttribute("color", new THREE.Float32BufferAttribute(color, 3));
  g.setAttribute("uv", new THREE.Float32BufferAttribute(uv, 2));
  g.setIndex(index);
  g.computeVertexNormals();
  return g;
}

// LatheGeometry normally allocates equal texture space to every interval,
// which would stretch the shaft and compress the short mouldings.
const breaks = [2.30, 3.60];
export function limestoneShaft(profile: [number, number][]) {
  const points = profile.flatMap(([r, y]) => breaks.includes(y) ?
    [new THREE.Vector2(r, y - .015), new THREE.Vector2(r - .005, y), new THREE.Vector2(r, y + .015)] :
    [new THREE.Vector2(r, y)]);
  const shaft = new THREE.LatheGeometry(points, 28);
  const { position, uv } = shaft.attributes;
  for (let i = 0; i < uv.count; i++) uv.setXY(i, uv.getX(i) * 2, position.getY(i) / STONE_TILE);
  return shaft;
}

// A faint contact shadow at the floor, under the abacus and between drums.
export function finishColumn(geometry: THREE.BufferGeometry) {
  const p = geometry.attributes.position, color = new THREE.BufferAttribute(new Float32Array(p.count * 3), 3);
  for (let i = 0; i < p.count; i++) {
    const y = p.getY(i);
    const shade = breaks.some(h => Math.abs(y - h) < .001) ? .57 :
      y < .14 ? .62 : y < .36 ? .86 : y > 5.82 ? .83 : y > 5.25 ? .95 : 1;
    color.setXYZ(i, shade, shade, shade);
  }
  geometry.setAttribute("color", color);
}
