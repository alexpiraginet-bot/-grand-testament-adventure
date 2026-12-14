// A scenic interpretation of the land outside the court, not a survey.
// The gate, route to the east and playing surface belong to the existing
// layout. Only the high mass north of the court replaces its earlier proxy.
import * as THREE from "three/webgpu";
import { COURT, rng } from "./layout.ts";
import { treeMeshes } from "../grove-shapes.ts";
import { textures } from "../grove-textures.ts";

type Stonework = { ashlar: THREE.MeshStandardMaterial; column: THREE.MeshStandardMaterial; darkWood: THREE.MeshStandardMaterial; oliveLeaf: THREE.Texture };
type V = [number, number, number];
type Tone = number | THREE.Color;
const { sin, cos, PI, hypot, max, min } = Math;
const tint = (hex: number, gain = 1) => new THREE.Color(hex).multiplyScalar(gain);
const distance = (a: V, b: V) => hypot(b[0] - a[0], b[1] - a[1], b[2] - a[2]);

/** Indexed quads sharing a material. Coordinates use metres, including the
 * texture repeat. Keep hard edges and darken the foot of each course a bit. */
class Mason {
  p: number[] = []; uv: number[] = []; color: number[] = []; ix: number[] = [];
  tile = 2;
  face(a: V, b: V, c: V, d: V, tone: Tone, foot = 1, offset = 0) {
    const i = this.p.length / 3, w = distance(a, b) / this.tile, h = distance(a, d) / this.tile;
    const r = typeof tone === "number" ? tone : tone.r;
    const g = typeof tone === "number" ? tone : tone.g;
    const blue = typeof tone === "number" ? tone : tone.b;
    this.p.push(...a, ...b, ...c, ...d);
    this.color.push(r * foot, g * foot, blue * foot, r * foot, g * foot, blue * foot, r, g, blue, r, g, blue);
    this.uv.push(offset, 0, offset + w, 0, offset + w, h, offset, h);
    this.ix.push(i, i + 1, i + 2, i, i + 2, i + 3);
  }
  // y is the bottom. A positive flare gives the upper edge an overhang.
  block(x: number, y: number, z: number, w: number, h: number, d: number,
      tone: Tone = 1, flare = 0, foot = .88) {
    const l = x - w / 2, r = l + w, a = z - d / 2, b = a + d, top = y + h;
    const A: V = [l, y, b], B: V = [r, y, b], C: V = [r, y, a], D: V = [l, y, a];
    const E: V = [l - flare, top, b + flare], F: V = [r + flare, top, b + flare];
    const G: V = [r + flare, top, a - flare], H: V = [l - flare, top, a - flare];
    this.face(A, B, F, E, tone, foot, x + y);
    this.face(B, C, G, F, tone, foot, z);
    this.face(C, D, H, G, tone, foot, y - x);
    this.face(D, A, E, H, tone, foot, -z);
    this.face(E, F, G, H, tone); this.face(D, C, B, A, tone);
  }
  geometry() {
    const g = new THREE.BufferGeometry();
    g.setAttribute("position", new THREE.Float32BufferAttribute(this.p, 3));
    g.setAttribute("uv", new THREE.Float32BufferAttribute(this.uv, 2));
    g.setAttribute("color", new THREE.Float32BufferAttribute(this.color, 3));
    g.setIndex(this.ix); g.computeVertexNormals(); g.computeBoundingSphere();
    return g;
  }
}

const pose = (x: number, y: number, z: number, angle = 0, w = 1, h = 1, d = 1) =>
  new THREE.Matrix4().makeRotationY(angle).scale(new THREE.Vector3(w, h, d)).setPosition(x, y, z);

function batch(root: THREE.Group, part: Mason | THREE.BufferGeometry, material: THREE.Material, name: string,
    shadow: boolean, placements?: THREE.Matrix4[]) {
  const g = part instanceof Mason ? part.geometry() : part;
  const mesh = placements ? new THREE.InstancedMesh(g, material, placements.length) : new THREE.Mesh(g, material);
  if (placements && mesh instanceof THREE.InstancedMesh) {
    placements.forEach((m, i) => mesh.setMatrixAt(i, m));
    mesh.computeBoundingSphere();
  }
  mesh.name = name;
  mesh.castShadow = mesh.receiveShadow = shadow;
  root.add(mesh);
  return mesh;
}

/** A ring of tapered stone voussoirs. The open arcade uses a continuous
 * soffit and filled spandrels. The south wall carries only a relieving arch. */
function arch(work: Mason, base: number, r: number, R: number, z: number, depth: number, n: number, top = 0) {
  for (let i = 0; i < n; i++) {
    const a = i * PI / n, b = (i + 1) * PI / n;
    const stone = i === (n - 1) / 2 ? 1.09 : .90 + .092 * sin(i * 13.7);
    const point = (radius: number, angle: number, dz: number): V =>
      [radius * cos(angle), base + radius * sin(angle), z + dz];
    const I = point(r, a, depth), J = point(r, b, depth), A = point(R, a, depth), B = point(R, b, depth);
    const K = point(r, a, 0), L = point(r, b, 0), C = point(R, a, 0), D = point(R, b, 0);
    work.face(I, A, B, J, stone);
    work.face(I, J, L, K, .51);
    work.face(C, D, B, A, .76);
    if (top) {
      work.face(K, L, D, C, stone);
      work.face(B, A, [A[0], top, A[2]], [B[0], top, B[2]], .77);
      work.face(C, D, [D[0], top, D[2]], [C[0], top, C[2]], .72);
    }
  }
}

function southGate(stone: Mason, doors: Mason, bronze: Mason, mobile: boolean) {
  const { gate, hz } = COURT, front = hz + 1, random = rng(782);
  doors.tile = .5;
  // The planked leaves lie flat against the existing jambs. There is no
  // additional projection into the opening, even at the hinge pins.
  for (const s of [-1, 1]) {
    const x = gate.x + s * (gate.half + 1.76);
    doors.block(x, .06, front + .031, 2.51, 5.21, .064, .35);
    for (let i = 0; i < 10; i++) {
      const center = x + (i - 4.5) * .25;
      doors.block(center, .11, front + .083, .236, 5.095, .058, 1.36 + random() * .92, 0, .58);
    }
    for (const edge of [-1, 1]) doors.block(x + edge * 1.135, .075, front + .121, .20, 5.15, .064, 2.15);
    for (const y of [.10, 1.14, 2.49, 3.89, 5.01]) {
      doors.block(x, y, front + .121, 2.068, .19, .064, 2.56);
      bronze.block(x - s * .48, y + .048, front + .163, 1.59, .09, .026, .75);
      bronze.block(x - s * 1.27, y - .028, front + .09, .126, .24, .19, .63);
      for (let k = 0; k < (mobile ? 3 : 5); k++) {
        const cx = x + s * (-1.12 + k * (mobile ? .66 : .33));
        bronze.block(cx, y + .063, front + .19, .064, .056, .038, 1.37, -.009);
      }
    }
    // Suspended pull in front of a dark escutcheon, including the inner rim.
    const u = x + s * .82;
    bronze.block(u, 1.58, front + .116, .235, .256, .035, .46);
    bronze.block(u, 1.66, front + .16, .086, .092, .096, 1.29);
    const n = mobile ? 10 : 18;
    const ring = (i: number, r: number, dz: number): V =>
      [u + r * cos(2 * PI * i / n), 1.572 + r * sin(2 * PI * i / n), front + dz];
    for (let i = 0; i < n; i++) {
      const a = ring(i, .12, .202), b = ring(i + 1, .12, .202);
      const c = ring(i + 1, .152, .202), d = ring(i, .152, .202);
      bronze.face(a, d, c, b, 1.28);
      bronze.face(a, b, ring(i + 1, .12, .166), ring(i, .12, .166), .7);
      bronze.face(ring(i, .152, .166), ring(i + 1, .152, .166), c, d, .86);
    }
    // A narrow dressed margin inside each existing post.
    for (let k = 0; k < 6; k++) stone.block(gate.x + s * (gate.half + .25), k * .9 + .012, front + .163,
      .409, .876, .039, .89 + .14 * random(), 0, .94);
  }
  stone.block(0, 6.09, front + .08, 7.03, .135, .25, 1.02, .065);
  arch(stone, 6.225, 2.23, 2.69, front - .02, .178, mobile ? 11 : 19);
  for (let i = -7; i <= 7; i++) stone.block(i * .405, 5.91, front + .23, .225, .18, .127, .92);
  // These low cheeks describe the limits of the playable landing. Even
  // the cap is well below the lowest camera orbit, including shake.
  for (const s of [-1, 1]) {
    const x = s * (gate.half + .312);
    stone.block(x, 0, 20.54, .56, .115, 8.76, .70);
    stone.block(x, .115, 20.54, .48, .39, 8.75, .74);
    for (let j = 0; j < 7; j++) {
      const z = 16.175 + (j + .5) * 1.245;
      stone.block(x, .121, z, .515, .39, 1.236, .80 + .17 * random());
      stone.block(x, .511, z, .57, .132, 1.191, 1.01, .023);
      stone.block(x, .643, z, .616, .042, 1.237, 1.04, -.018);
    }
  }
  const end = COURT.start.z + 3.68;
  stone.block(0, 0, end, 6.41, .57, .59, .80);
  for (let i = -2; i <= 2; i++) stone.block(1.29 * i, .57, end, 1.253, .126, .64, .99, .016);
}

/** The porticoes flanking the landing continue the proportions of the
 * covered walk. The ring mouldings and entasis are in the shared shaft. */
function porch(stone: Mason, cedar: Mason, col: Mason, mobile: boolean) {
  const placements: THREE.Matrix4[] = [];
  const profile = [[.45, .49], [.45, .61], [.405, .68], [.37, .77], [.33, .83],
    [.324, 1.7], [.283, 4.41], [.297, 4.47], [.293, 4.54], [.42, 4.78], [.47, 4.81], [.47, 4.92]];
  const n = mobile ? 9 : 16;
  for (let i = 0; i < n; i++) {
    const a = 2 * PI * i / n, b = 2 * PI * (i + 1) / n;
    const at = (j: number, t: number): V => [profile[j][0] * sin(t), profile[j][1], profile[j][0] * cos(t)];
    for (let j = 1; j < profile.length; j++) {
      col.face(at(j - 1, a), at(j - 1, b), at(j, b), at(j, a), j === 8 ? .77 : .96, j === 6 ? .87 : .98, i * .072);
    }
  }
  col.block(0, .29, 0, 1.04, .20, 1.04, .85);
  col.block(0, 4.92, 0, 1.07, .225, 1.07, .96);
  for (const side of [-1, 1]) {
    const left = side * 9.45, right = side * 14.5, middle = (left + right) * .5, z = 24.55;
    stone.block(middle, 0, z, 7.52, .15, 16.96, .72);
    stone.block(middle, .15, z, 7.08, .14, 16.89, .84);
    for (const x of [left, right]) {
      for (let i = 0; i < 5; i++) placements.push(pose(x, 0, z + (i - 2) * 3.68));
      stone.block(x, 5.145, z, .77, .51, 16.69, .82);
      stone.block(x, 5.655, z, .818, .12, 16.75, .89, .053);
    }
    // Dark reveals between the cedar joists lend the roof some depth.
    const slots = mobile ? 11 : 19;
    for (let i = 0; i < slots; i++) {
      cedar.block(middle, 5.78, z - 8.28 + 16.56 * i / (slots - 1), 6.66, .215, .20, .96);
    }
    cedar.block(middle, 5.995, z, 6.17, .106, 16.815, .53);
    stone.block(middle, 6.10, z, 6.61, .224, 16.9, .86, .084);
    stone.block(middle, 6.324, z, 6.81, .088, 17.10, 1.06);
    stone.block(middle, 6.412, z, 6.34, .26, 16.66, .92);
    stone.block(middle, 6.672, z, 6.45, .12, 16.8, .97);
    // A screen set back behind the outer row. These are blind stone
    // panels, so there is no suggestion of streets leading off the map.
    stone.block(side * 16.05, 0, z, .77, 4.33, 16.87, .69);
    for (let i = 0; i < 5; i++) {
      stone.block(side * 15.74, 0, z + (i - 2) * 3.68, .45, 4.59, .62, .79);
    }
    stone.block(side * 16.05, 4.33, z, 1.02, .295, 16.94, .90);
  }
  return placements;
}

function eastGallery(work: Mason, mobile: boolean) {
  // The last occupied point on any departure route has x = 30.
  // Keep the arcade beyond that point and the view open down the valley.
  const bay = 4.4, spring = 2.89, crown = 5.33;
  arch(work, spring, 1.77, bay / 2, -.48, .96, mobile ? 9 : 15, crown);
  const u = -bay / 2;
  work.block(u, 0, 0, 1.08, .20, 1.26, .68);
  work.block(u, .20, 0, .96, .20, 1.10, .87);
  work.block(u, .4, 0, .837, 2.17, .93, .87);
  work.block(u, 2.57, 0, .89, .18, .95, .81, .072);
  work.block(u, 2.75, 0, 1.07, .14, 1.13, .98);
  work.block(0, crown, 0, bay, .31, 1.16, .85);
  work.block(0, crown + .31, 0, bay, .17, 1.43, 1.04);
  work.block(0, crown + .48, 0, bay, .516, .88, .79);
  work.block(0, crown + .996, 0, bay, .15, 1.09, .98);
  const frames: THREE.Matrix4[] = [];
  for (let i = -6; i <= 6; i++) frames.push(pose(34.45, 0, COURT.exit.z + i * bay, -PI / 2));
  return frames;
}

function parapets(work: Mason) {
  // Cap all four outward vistas before the end of the original slab.
  for (const x of [-39.3, 39.3]) {
    work.block(x, 0, 0, .99, 1.26, 68.7, .79);
    work.block(x, 1.26, 0, 1.12, .176, 68.77, .93);
  }
  work.block(0, 0, 33.97, 77.71, 1.22, .73, .76);
  work.block(0, 1.22, 33.97, 77.79, .175, .94, .93);
  for (let i = -9; i <= 9; i++) {
    const z = 33.97;
    work.block(i * 4.09, 0, z, .62, 1.405, 1.09, .95);
    work.block(i * 4.09, 1.4, z, .79, .18, 1.23, 1.02);
  }
  work.block(34.45, 0, COURT.exit.z + 6.5 * 4.4, 1.24, 6.48, 1.04, .84);
  work.block(34.45, 0, COURT.exit.z - 6.5 * 4.4, 1.28, 6.48, 1.16, .89);
  work.block(0, 0, -34.12, 78.32, 4.1, .71, .88);
}

/** Retain the original silhouette of the tall house. This is a lateral
 * view. Shallow projecting courses and an unbroken crown, no added doors. */
function northernStone(work: Mason, mobile: boolean) {
  const z = -COURT.hz - 34, front = z + 11, outer = -COURT.hz - 19;
  work.tile = 4;
  work.block(0, 0, z, 34, 38, 22, .945);
  work.block(0, 36.45, z, 34.22, .405, 22.22, .78);
  work.block(0, 36.855, z, 34.32, .62, 22.32, 1.04, .56);
  work.block(0, 37.475, z, 35.53, .525, 23.53, .88);
  work.block(0, 38, z, 36.5, .46, 24.5, 1.02);
  work.block(0, 38.46, z, 35.39, .89, 23.39, .92);
  work.block(0, 39.35, z, 35.82, .25, 23.82, 1.07);
  for (const side of [-1, 1]) {
    work.block(side * 16.23, 12.8, front + .06, 1.55, 23.66, .41, 1.035);
    work.block(side * 16.23, 35.9, front + .36, 1.74, .55, .22, .97);
    work.block(side * 20.89, 0, z + 1.1, 7.78, 17.41, 19.4, .83);
    work.block(side * 20.89, 17.41, z + 1.1, 7.78, .38, 19.4, 1.05, .29);
    work.block(side * 20.89, 17.79, z + 1.1, 8.54, .31, 20.16, .94);
  }
  for (const y of [20.02, 29.31]) {
    work.block(0, y, z, 34.37, .235, 22.37, .93, .091);
    work.block(0, y + .235, z, 34.64, .16, 22.64, .88);
  }
  for (let i = -3; i <= 3; i++) {
    const x = i * 4.03;
    work.block(x, 13, front + .024, .9, 23.45, .285, 1.03, 0, .75);
    for (const y of [19.71, 29, 36.12]) work.block(x, y, front + .12, .921, .31, .287, .87, .054);
  }
  const random = rng(8217);
  // Large dressed courses, visible as faint joints from across the court.
  const courses = mobile ? 12 : 17;
  for (let row = 0; row < courses; row++) {
    const height = 23.4 / courses;
    const start = 13 + row * height;
    let x = -15.51;
    while (x < 15.5) {
      const end = x + (mobile ? 4 : 2.7) + 1.5 * random(), r = end > 13.66 ? 15.51 : end;
      const c = .86 + random() * .12;
      work.face([x, start, front + .036], [r, start, front + .036],
        [r, start + height, front + .036], [x, start + height, front + .036], c, .97, row * .351);
      x = r;
    }
  }
  work.block(0, 0, outer, 58, 12.26, 3, .82);
  work.block(0, 12.26, outer, 58, .385, 3, .95, .21);
  work.block(0, 12.645, outer, 58.64, .355, 3.64, 1.03);
  for (let i = -6; i <= 6; i++) work.block(i * 4.68, 0, outer + 1.54, 1.07, 12.27, .45, .88);
  if (!mobile) for (let i = -14; i <= 14; i++) {
    work.block(1.14 * i, 37.50, front + .85, .638, .41, .54, .90);
  }
}

const smooth = (v: number, a: number, b: number) => THREE.MathUtils.smoothstep(v, a, b);
const swell = (d: number, width: number) => 1 / (1 + (d / width) ** 2);

// A dry valley to the east and overlapping ridges. The ground meets the
// slab under the parapets. Scale and colours compress the distant country
// to the existing sky dome without adding fog to the whole scene.
function land(x: number, z: number) {
  const r = hypot(x, z), near = smooth(r, 62, 110);
  const fold = 5 * sin(.037 * x + .019 * z) + 2.7 * cos(.093 * z - .024 * x) + 2.2 * sin(.108 * x + .071 * z);
  const east = 24 * swell(x - 168 + 19 * sin(z * .021), 37);
  const west = 25 * swell(x + 145 - 21 * sin(z * .033), 43);
  const south = 14 * swell(z - 123 + 14 * sin(x * .031), 29);
  const ridges = 33 * swell(r - 245 + 23 * cos(x * .023 + z * .029), 54)
    + 68 * swell(r - 420 + 39 * sin(x * .015 + z * .011), 88);
  return -2.5 + 4.1 * smooth(r, 54, 70)
    + near * (east + west + south + ridges + fold * (1 + r * .0028) - 7.8);
}

type Surface = (x: number, z: number) => number;
function hills(mobile: boolean, map: THREE.Texture | null) {
  const steps = mobile ? 98 : 184;
  const radii = mobile
    ? [51, 63, 72, 80, 91, 101, 112, 127, 143, 162, 182, 205, 231, 257, 289, 344, 397, 433, 486]
    : [51, 63, 72, 77, 83, 89, 95, 101, 107, 114, 121, 128, 136, 145, 155, 165, 177, 190, 204,
       219, 235, 253, 274, 297, 320, 350, 378, 404, 431, 456, 486];
  const g = new THREE.BufferGeometry(), p: number[] = [], uv: number[] = [], rgb: number[] = [], ix: number[] = [];
  const sky = tint(0xc1ddf8), olive = tint(0x848961), marl = tint(0xe4c795);
  for (const [j, r] of radii.entries()) for (let i = 0; i < steps; i++) {
    const a = 2 * PI * i / steps, d = r + sin(i * 31 + j * 1.7) * min(1.6, r / 86);
    const x = sin(a) * d, z = cos(a) * d, y = land(x, z);
    const slope = land(x + 1, z) - land(x - 1, z) + land(x, z + 1) - land(x, z - 1);
    const chalk = .56 + .22 * sin(.065 * x + .217 * z) + .15 * cos(.302 * x - .064 * z);
    const c = olive.clone().lerp(marl, chalk).multiplyScalar(1.08 - .39 * Math.tanh(slope));
    c.lerp(sky, .08 + .77 * smooth(d, 84, 450));
    p.push(x, y, z); rgb.push(c.r, c.g, c.b); uv.push(x / 49, z / 49);
    if (j === 0) continue;
    const k = (j - 1) * steps + i, l = (j - 1) * steps + (i + 1) % steps;
    ix.push(k, k + steps, l, l, k + steps, l + steps);
  }
  g.setAttribute("position", new THREE.Float32BufferAttribute(p, 3));
  g.setAttribute("color", new THREE.Float32BufferAttribute(rgb, 3));
  g.setAttribute("uv", new THREE.Float32BufferAttribute(uv, 2));
  g.setIndex(ix); g.computeBoundingSphere();
  const mesh = new THREE.Mesh(g, new THREE.MeshBasicMaterial({ map, vertexColors: true }));
  mesh.name = "Colinas da Judeia";
  // Project onto the actual triangles, not the continuous height function.
  // The polar grid narrows every query to one sector. Include the court
  // slab inside its existing 150 m footprint.
  const ray = new THREE.Ray(new THREE.Vector3(), new THREE.Vector3(0, -1, 0));
  const a = new THREE.Vector3(), b = a.clone(), c = a.clone(), hit = a.clone();
  const surface: Surface = (x, z) => {
    const sector = Math.floor((Math.atan2(x, z) / (2 * PI) + 1) * steps) % steps;
    const slab = Math.max(Math.abs(x), Math.abs(z)) <= 75;
    ray.origin.set(x, 130, z);
    for (let j = 6 * sector; j < ix.length; j += 6 * steps) {
      for (let k = j; k < j + 6; k += 3) {
        a.fromArray(p, ix[k] * 3); b.fromArray(p, ix[k + 1] * 3); c.fromArray(p, ix[k + 2] * 3);
        if (ray.intersectTriangle(a, b, c, false, hit)) return slab ? max(0, hit.y) : hit.y;
      }
    }
    return 0;
  };
  return { mesh, surface };
}

// Front elevations have real recessed openings. Reveal depth, the shaded
// underside of the lintel and the pale sill stay visible at oblique angles.
type Opening = [centre: number, width: number, sill: number, lintel: number];
function room(part: Mason, x: number, y: number, z: number, w: number, h: number, d: number,
    stone: THREE.Color, holes: Opening[], upper = false) {
  const left = x - w / 2, right = left + w, front = z + d / 2, back = front - .31, top = y + h;
  const dark = tint(0x42382f), edge = tint(0xffe9c7), jamb = tint(0xb49d77);
  const panel = (l: number, r: number, a: number, b: number, depth: number, colour: Tone, shade: number) =>
    part.face([l, a, depth], [r, a, depth], [r, b, depth], [l, b, depth], colour, shade, l);
  const side = (u: number, a: number, b: number, aZ: number, bZ: number, tone: Tone) =>
    part.face([u, a, aZ], [u, a, bZ], [u, b, bZ], [u, b, aZ], tone, .71);
  part.block(x, y, z - .155, w, h, d - .31, stone, 0, upper ? .68 : .45);
  side(left, y, top, back, front, stone);
  side(right, y, top, front, back, stone);
  const foot = upper ? .72 : .45;
  let start = left;
  for (const [u, width, lo, hi] of holes) {
    const l = u - width / 2, r = u + width / 2;
    panel(start, l, y, top, front, stone, foot);
    // Use a continuous vertical colour falloff across all front strips.
    const gain = (t: number) => foot + (1 - foot) * (t - y) / h;
    panel(l, r, y, lo, front, stone.clone().multiplyScalar(gain(lo)), foot / gain(lo));
    panel(l, r, hi, top, front, stone, gain(hi));
    side(l, lo, hi, front, back, jamb);
    side(r, lo, hi, back, front, jamb);
    part.face([l, hi, back], [r, hi, back], [r, hi, front], [l, hi, front], jamb, .46);
    part.face([l, lo, front], [r, lo, front], [r, lo, back], [l, lo, back], edge, .7);
    panel(l, r, lo, hi, back + .024, dark, 1.85);
    if (lo > 1.2) {
      part.block(u, lo - .126, front + .058, width + .196, .126, .236, edge, .016, .60);
      if (width > .74) part.block(u, lo, front - .17, .074, hi - lo, .094, tint(0x99785b));
    } else {
      panel(l + .066, r - .066, lo, hi - .2, back + .076, tint(0x906849), .47);
    }
    part.block(u, hi, front + .032, width + .263, .166, .158, tint(0xd4b58a), .015, .63);
    start = r;
  }
  panel(start, right, y, top, front, stone, foot);
  panel(left, right, top - .128, top, front + .026, tint(0x957657), 1.23);
}

function dwelling(type: number, mobile: boolean) {
  const style = type === 3 ? 2 : type;
  const part = new Mason(), stone = tint(0xfff2d7), roof = tint(0xb9a98d);
  const sand = tint(style ? 0xede2cd : 0xfff6e2);
  part.tile = 3.6;
  // Only the level street has a doorway facing the court. On the uphill
  // rows the view is of the back of each house above the retaining wall.
  const openings: Opening[] = type === 3
    ? [[-1.87, .66, 1.89, 2.96], [.07, .96, .04, 2.32], [1.87, .66, 1.89, 2.96]]
    : style === 1 ? [[-1.1, .73, 1.78, 2.86], [1.65, .54, 2.34, 2.93]]
    : style === 2 ? [[-1.47, .58, 1.98, 2.97], [.69, 1.28, 2.34, 2.93]]
    : [[-1.73, .75, 1.91, 2.94], [1.15, .89, 1.91, 2.94]];
  room(part, 0, -6.6, 0, 6.46, 10.37, 5.17, sand, openings);
  for (const s of [-1, 1]) for (let i = 0; i < 5; i++) {
    const x = s * 3.22, l = x - s * (i % 2 ? .31 : .495), y = i * .717;
    const a = min(x, l), b = max(x, l);
    part.face([a, y, 2.606], [b, y, 2.606], [b, y + .704, 2.606], [a, y + .704, 2.606],
      stone.clone().multiplyScalar(.85 + .13 * sin(i * 17 + s)), .96);
  }
  part.block(0, 3.77, 0, 6.53, .22, 5.24, roof, .09, .63);
  for (const s of [-1, 1]) {
    part.block(0, 3.99, s * 2.51, 6.55, .445, .225, stone, 0, .63);
    part.block(s * 3.146, 3.99, 0, .22, .445, 4.796, stone);
    if (!mobile) part.block(s * 3.165, 4.435, 0, .276, .097, 4.77, stone);
  }
  part.block(0, 4.435, 2.51, 6.62, .097, .27, stone);
  if (style === 2) {
    room(part, .54, 3.99, .09, 4.87, 2.39, 4.48, tint(0xe2c59b),
      [[-.48, .529, 5.07, 5.90], [.76, .529, 5.07, 5.90], [1.99, .529, 5.07, 5.90]], true);
    part.block(.54, 6.38, .09, 5.12, .23, 4.77, roof, .066, .52);
    part.block(.54, 6.61, 2.26, 5.01, .41, .19, sand);
    part.block(.54, 7.02, 2.26, 5.13, .138, .247, stone);
    for (const x of [-1.86, 2.95]) part.block(x, 6.61, .11, .19, .43, 4.11, sand);
  } else if (style) {
    room(part, -1.1, 3.99, -.31, 3.54, 2.86, 3.79, tint(0xf7ecd4), [[-1.32, .81, 5.03, 6]], true);
    part.block(-1.1, 6.85, -.31, 3.8, .26, 4.06, stone, .063);
    const bark = tint(0x9a7350);
    for (const z of [1.88, -.57]) part.block(2.81, 3.99, z, .135, 2.15, .135, bark);
    part.block(2.81, 6.14, .72, .17, .185, 3.02, bark);
    part.block(1.86, 6.325, .72, 2.43, .108, 3.02, tint(0xc29662));
  } else {
    part.block(1.76, 3.98, -1.5, 1.94, 1.03, 1.65, roof);
    part.block(1.76, 5.01, -1.5, 2.16, .16, 1.87, stone);
  }
  return part;
}

// Shade for a flat roof. The slats extend beyond the outer beam and an
// uneven reed mat covers only part of the frame, leaving sky between them.
function pergola(mobile: boolean) {
  const p = new Mason(), timber = tint(0x966c43), reed = tint(0xd5ad71);
  for (const x of [-2.405, .46]) for (const z of [-1.03, 1.945]) {
    p.block(x, 3.99, z, .132, 2.234, .132, timber, -.012);
  }
  for (const z of [-1.03, 1.945]) p.block(-.973, 6.224, z, 3.396, .155, .169, timber);
  const slats = mobile ? 6 : 9;
  for (let i = 0; i < slats; i++) {
    const x = -2.41 + i * 2.89 / (slats - 1);
    p.block(x, 6.379, .48, .109, .115, 3.43 + sin(i) * .139, timber);
  }
  p.block(-1.52, 6.494, .48, 2.28, .069, 3.42, reed, .017);
  p.block(-1.52, 6.306, 2.22, 2.286, .239, .055, reed, .009, .73);
  return p;
}

function jars(mobile: boolean) {
  const p = new Mason(), sides = mobile ? 6 : 9;
  const jar = (x: number, r: number, h: number, clay: number) => {
    const profile = [[.51, 0], [1, .47], [.87, .75], [.41, .913], [.48, 1]];
    const lip = tint(clay, 1.28);
    for (let i = 0; i < sides; i++) {
      const at = (j: number, k: number): V => {
        const a = k * 2 * PI / sides, [w, y] = profile[j];
        return [x + w * r * sin(a), y * h, w * r * cos(a)];
      };
      for (let j = 1; j < profile.length; j++) {
        p.face(at(j - 1, i), at(j - 1, i + 1), at(j, i + 1), at(j, i), j === 4 ? lip : tint(clay), j === 1 ? .38 : .91);
      }
    }
  };
  jar(-.23, .253, .865, 0xb46135);
  jar(.29, .186, .661, 0xdf945c);
  return p;
}

/** A woven cloth drying over a coping. Keep the lower hem uneven. */
function cloth() {
  const p = new Mason(), linen = tint(0xffe7b4);
  for (let i = 0; i < 7; i++) {
    const at = (j: number, h: number): V =>
      [(j - 3.5) * .173, h + .047 * cos(j * .98) * h, .061 + sin(j * 2.43) * .044 - h * .05];
    const band = (a: number, b: number, colour: Tone) => p.face(at(i, a), at(i + 1, a), at(i + 1, b), at(i, b), colour, .85);
    band(-.91, -.767, linen);
    band(-.767, -.678, tint(0x774534));
    band(-.678, .022, linen);
    p.face(at(i, .022), at(i + 1, .022), [(i - 2.5) * .173, .022, -.34], [(i - 3.5) * .173, .022, -.34], linen);
  }
  return p;
}

function terraces(root: THREE.Group, material: THREE.Material, mobile: boolean, surface: Surface) {
  const random = rng(8423), groups: THREE.Matrix4[][] = [[], [], [], []];
  const shades: THREE.Matrix4[] = [], pitchers: THREE.Matrix4[] = [], fabrics: THREE.Matrix4[] = [];
  for (let row = 0; row < 8; row++) for (let i = -7; i <= 7; i++) {
    const west = row >= 4, j = row % 4;
    const u = i * 9.7 + j * 3.7 + 1.73 * random(), v = 55 + 12.7 * j + 4 * random();
    const x = west ? -v : u, z = west ? u - 14 : v;
    const use = random(), tall = random() < (j === 0 ? .18 : .54);
    const yaw = (west ? PI / 2 : PI) + .60 * (random() - .5) + .22 * sin(i);
    const w = .93 + .27 * random(), h = .82 + .46 * random() + (west && j === 3 ? .24 : 0), d = .92 + .38 * random();
    const close = !west && Math.abs(x) < 33 && j < 3;
    if (use < (mobile && !close ? .35 : .20) || (west && z > 45) || (!west && x > 39 && j < 2)) continue;
    const home = pose(x, surface(x, z), z, yaw, w, h, d), style = !tall ? 0 : use > .61 ? 2 : 1;
    groups[style === 2 && close && j === 0 ? 3 : style].push(home);
    if (!close) continue;
    // Keep props in the corresponding roof's frame, including its scale.
    const place = (x: number, y: number, z: number) => home.clone().multiply(pose(x, y, z));
    if (!style && (i + j) % 2) shades.push(home);
    if (!style && use > .41) pitchers.push(place(1.79, 3.99, 1.79));
    if (style === 2) pitchers.push(place(-.99, 6.61, 1.68));
    if ((i - j) % 3 === 0) fabrics.push(place(style ? -.95 : .78, 4.532, 2.645));
  }
  const names = ["Telhados de Jerusalém", "Casas altas", "Açoteias do bairro", "Rua dos terraços"];
  for (const [i, placements] of groups.entries()) {
    const mesh = batch(root, dwelling(i, mobile), material, names[i], false, placements);
    if (mesh instanceof THREE.InstancedMesh) {
      const colours = [0xe8c99a, 0xfff5de, 0xc8baa3, 0xebd6b3];
      for (let k = 0; k < placements.length; k++) {
        const c = colours[Math.floor(random() * colours.length)];
        mesh.setColorAt(k, tint(c, .75 + .58 * random()));
      }
    }
  }
  batch(root, pergola(mobile), material, "Pérgolas de vime", false, shades);
  batch(root, jars(mobile), material, "Cântaros nos terraços", false, pitchers);
  const dryer = batch(root, cloth(), material, "Tecidos ao sol", false, fabrics);
  if (dryer instanceof THREE.InstancedMesh) {
    const dyes = [0xbc7448, 0x66989a, 0xffedce, 0x6b798e];
    fabrics.forEach((_, i) => dryer.setColorAt(i, tint(dyes[i % dyes.length], 1.27)));
  }
}

/** Terraces follow the sampled slopes; only the exposed edge and the cap
 * need geometry. The porches and arcades hide the underside. */
function banks(surface: Surface, mobile: boolean) {
  const walls = new Mason(), random = rng(772);
  for (let row = 0; row < (mobile ? 8 : 10); row++) {
    const east = row > 3, steps = mobile ? 23 : 36;
    const r = east ? 67 + (row - 4) * 10 : 49 + row * 12.7;
    const stone = tint(east ? 0xd9caaa : 0xe5d5af);
    const point = (i: number) => {
      const u = 56 * (2 * i / steps - 1), v = r + (east ? 3.7 * sin(u * .074 + row) : 0);
      const x = east ? v : -u, z = east ? u : v;
      const height = (east ? .58 : 1.54) + .22 * random();
      return { x, z, y: surface(x, z) + (i === 0 || i === steps ? -1.2 : height) };
    };
    let a = point(0);
    for (let i = 1; i <= steps; i++) {
      const b = point(i), dx = east ? .64 : 0, dz = east ? 0 : .64;
      const A: V = [a.x, a.y, a.z], B: V = [b.x, b.y, b.z];
      const C: V = [a.x + dx, a.y, a.z + dz], D: V = [b.x + dx, b.y, b.z + dz];
      walls.face([a.x, a.y - 3, a.z], [b.x, b.y - 3, b.z], B, A, stone, .44);
      walls.face(A, B, D, C, tint(0xe5d5b1));
      a = b;
    }
  }
  return walls;
}

/** Both olive LODs in grove-shapes use just the "crown" quarter of the
 * botanical atlas. Keep that patch and the original UVs; the texture
 * transform also works on meshes in the WebGL2 backend. If canvas is
 * unavailable the same UVs can sample the complete atlas unchanged. */
export async function oliveAtlas(load: (url: string, srgb: boolean) => Promise<THREE.Texture>) {
  const entry = textures.find(([key, size]) => key === "leaf" && size === 1024)!;
  const leaf = await load("grove/" + entry[2], true);
  leaf.wrapS = leaf.wrapT = THREE.ClampToEdgeWrapping;
  leaf.name = "Oliveira · copa";
  if (typeof document !== "undefined" && leaf.image instanceof HTMLImageElement) {
    const image = document.createElement("canvas");
    image.width = image.height = entry[1] / 4;
    const ctx = image.getContext("2d");
    if (ctx) {
      const w = image.width;
      ctx.drawImage(leaf.image, 0, w * 2, w, w, 0, 0, w, w);
      leaf.image = image;
      leaf.repeat.set(4, 4);
      leaf.offset.set(0, -1);
      leaf.needsUpdate = true;
    }
  }
  return leaf;
}

function gardenBed(mobile: boolean) {
  const bed = new Mason(), n = mobile ? 10 : 14, random = rng(811);
  const at = (i: number, r: number, y: number): V => [r * sin(i * 2 * PI / n), y, r * cos(i * 2 * PI / n)];
  for (let i = 0; i < n; i++) {
    const j = i + 1, tint = .78 + .21 * random();
    const a = at(i, 1.27, .242), b = at(j, 1.27, .242);
    const c = at(i, 1.23, .289), d = at(j, 1.23, .289);
    const e = at(i, .97, .289), f = at(j, .97, .289);
    bed.face(at(i, 1.27, 0), at(j, 1.27, 0), b, a, tint, .39);
    bed.face(a, b, d, c, tint);
    bed.face(c, d, f, e, tint);
    bed.face(e, f, at(j, .97, .097), at(i, .97, .097), .76);
    bed.face(at(i, .97, .104), at(j, .97, .104), at(j, .14, .123), at(i, .14, .123),
      new THREE.Color(0x66452c), 1.62);
  }
  return bed;
}

function olives(root: THREE.Group, m: Stonework, mobile: boolean, surface: Surface) {
  const random = rng(371), slope: THREE.Matrix4[] = [], garden: THREE.Matrix4[] = [], beds: THREE.Matrix4[] = [];
  // The game camera never leaves the precinct. Place the articulated
  // sprays in the sightline from the south landing, the sparse LOD uphill.
  for (let row = 0; row < 6; row++) for (let i = -8; i <= 8; i++) {
    const z = 8 * i + row * 1.2 + random() * 4.8;
    const x = 72 + 10 * row + 3.7 * sin(z * .074 + row + 4) + random() * 4;
    const size = .61 + .47 * random(), turn = random() * PI;
    if (random() < (mobile ? .55 : .32)) continue;
    slope.push(pose(x, surface(x, z), z, turn, size, size, size));
  }
  for (const [x, z, size] of [[-29, 47, .79], [-19.5, 43, .96], [-15.4, 44, .68],
      [-11, 62, .71], [-2.1, 71, .68], [5.7, 47, .89], [14, 41, 1.13], [19.8, 46, .81], [26, 44, .95]]) {
    const tree = pose(x, surface(x, z), z, random() * PI, size, size, size);
    garden.push(tree);
    if (z < 49) beds.push(tree);
  }
  const trunk = new THREE.MeshStandardMaterial({
    map: m.darkWood.map, color: 0xcdaf91, roughness: .94, vertexColors: true,
  });
  const sprays = new THREE.MeshStandardMaterial({
    map: m.oliveLeaf, vertexColors: true, roughness: .84, side: THREE.DoubleSide,
    alphaTest: .235, emissive: 0x151d10,
  });
  const bed = m.ashlar.clone();
  bed.vertexColors = true;
  batch(root, gardenBed(mobile), bed, "Canteiros de pedra", false, beds).receiveShadow = true;
  for (const tier of ["lane", "ridge"] as const) {
    const { bark, leaves } = treeMeshes("olive", tier);
    bark.deleteAttribute("sway"); leaves.deleteAttribute("sway");
    const where = tier === "lane" ? "do bairro" : "da encosta";
    const placements = tier === "lane" ? garden : slope;
    batch(root, bark, trunk, "Oliveiras " + where, tier === "lane", placements);
    const tops = batch(root, leaves, sprays, "Copas " + where, tier === "lane", placements);
    if (tops instanceof THREE.InstancedMesh) for (let i = 0; i < placements.length; i++) {
      tops.setColorAt(i, tint(i % 3 ? 0xfff9dd : 0xe3ecd0, .94 + random() * .45));
    }
  }
}

/** All detail bands are static. The camera is confined to the court and
 * its landing, so screen size follows placement. No per-frame traversal,
 * additional lights, GPU downloads, custom shaders or texture ownership. */
export function buildExterior(m: Stonework, mobile = false): THREE.Group {
  const root = new THREE.Group();
  root.name = "Jerusalém · entorno do pátio";
  const copy = (material: THREE.MeshStandardMaterial) => {
    const shaded = material.clone(); shaded.vertexColors = true;
    return shaded;
  };
  const ashlar = copy(m.ashlar), columns = copy(m.column), timber = copy(m.darkWood);
  const alloy = new THREE.MeshStandardMaterial({ color: 0xa37a42, metalness: .58, roughness: .58, vertexColors: true });
  const city = new THREE.MeshStandardMaterial({ map: m.ashlar.map, vertexColors: true, roughness: 1, envMapIntensity: .93, emissive: 0x17212a });
  const entry = new Mason(), doors = new Mason(), hinges = new Mason();
  southGate(entry, doors, hinges, mobile);
  batch(root, entry, ashlar, "Cantaria da entrada", true);
  batch(root, doors, timber, "Folhas abertas", true);
  batch(root, hinges, alloy, "Ferragens do portão", true);
  const beams = new Mason(), cedar = new Mason(), shaft = new Mason();
  cedar.tile = .5;
  const frames = porch(beams, cedar, shaft, mobile);
  batch(root, beams, ashlar, "Terraços do sul", true);
  batch(root, cedar, timber, "Madeiramento dos terraços", true);
  batch(root, shaft, columns, "Pórticos do sul", true, frames);
  const arc = new Mason(), cityWall = new Mason(), house = new Mason();
  batch(root, arc, ashlar, "Arcada oriental", false, eastGallery(arc, mobile));
  parapets(cityWall); northernStone(house, mobile);
  batch(root, cityWall, ashlar, "Parapeitos da esplanada", false);
  batch(root, house, ashlar, "Casa ao fundo", false);
  const terrain = hills(mobile, m.ashlar.map);
  terraces(root, city, mobile, terrain.surface);
  olives(root, m, mobile, terrain.surface);
  batch(root, banks(terrain.surface, mobile), city, "Muros de arrimo", false);
  root.add(terrain.mesh);
  return root;
}
