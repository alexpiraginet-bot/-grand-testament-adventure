// A low double gate on the outward side of the east landing. Its height
// keeps the gallery and hills visible. Coordinates in metres as in layout.ts.
import * as THREE from "three/webgpu";
import { mergeGeometries } from "three/addons/utils/BufferGeometryUtils.js";
import { COURT, rng } from "./layout.ts";

type Materials = { ashlar: THREE.MeshStandardMaterial; darkWood: THREE.MeshStandardMaterial };
type Person = { x: number; z: number; mode: string };
const stop = COURT.eastStop, pivot = stop + .17, half = COURT.exit.half - .24;
const swing = 94 * Math.PI / 180, centre = COURT.exit.z;

/** Bake the hardware and planking once. Only the two hinge transforms
 * change at runtime. Geometry and materials share the scene's lifetime. */
class Parts {
  pieces: THREE.BufferGeometry[] = [];
  tile = 2;
  add(g: THREE.BufferGeometry, x: number, y: number, z: number, gain: number) {
    const a = new Float32Array(g.attributes.position.count * 3);
    g.setAttribute("color", new THREE.BufferAttribute(a.fill(gain), 3));
    this.pieces.push(g.translate(x, y, z));
  }
  box(x: number, y: number, z: number, w: number, h: number, d: number, tone = 1, pitch = 0) {
    const g = new THREE.BoxGeometry(w, h, d), uv = g.attributes.uv;
    for (let i = 0; i < uv.count; i++) {
      const u = i < 8 ? d : w, v = i >= 8 && i < 16 ? d : h;
      uv.setXY(i, uv.getX(i) * u / this.tile + z * 1.61, uv.getY(i) * v / this.tile + y * .43);
    }
    if (pitch) g.rotateX(pitch);
    this.add(g, x, y, z, tone);
  }
  finish(group: THREE.Group, m: THREE.Material, name: string) {
    const mesh = new THREE.Mesh(mergeGeometries(this.pieces, false)!, m);
    for (const g of this.pieces) g.dispose();
    mesh.name = name;
    mesh.castShadow = mesh.receiveShadow = true;
    mesh.geometry.computeBoundingSphere();
    group.add(mesh);
  }
}

function landing(stone: Parts, metal: Parts, s: number, sides: number) {
  const z = centre + s * (COURT.exit.half + .31);
  const post = centre + s * (COURT.exit.half + .18), pin = centre + s * half;
  // Flush with the existing dressed jamb. The inside edge never crosses
  // the extension of the 4.80 m opening, even at the widest coping.
  const start = COURT.hx + 1.15, length = stop - start;
  stone.box(start + length / 2, .055, z, length, .11, .58, .77);
  for (let i = 0; i < 2; i++) {
    const x = start + (i + .5) * length * .5;
    stone.box(x, .318, z, length * .5 - .008, .416, .522, .90 + s * .04);
    stone.box(x, .581, z, length * .5 - .008, .11, .58, 1.03);
    stone.box(x, .653, z, length * .5 - .01, .034, .614, 1.06);
  }
  stone.box(stop + .25, .115, post, .5, .23, .606, .78);
  stone.box(stop + .25, .797, post, .452, 1.134, .541, .94);
  stone.box(stop + .25, 1.383, post, .48, .038, .576, .78);
  stone.box(stop + .25, 1.466, post, .5, .128, .62, 1.04);
  stone.box(stop + .25, 1.563, post, .416, .066, .527, .97);
  for (const y of [.276, .921]) {
    metal.box(pivot, y, pin + s * .104, .134, .117, .192, .68);
    metal.add(new THREE.CylinderGeometry(.072, .072, .216, sides), pivot, y, pin, .88);
    for (const k of [-1, 1]) {
      metal.add(new THREE.CylinderGeometry(.081, .081, .029, sides), pivot, y + .102 * k, pin, 1.41);
    }
  }
}

function leaf(s: number, sides: number, wood: THREE.MeshStandardMaterial, bronze: THREE.MeshStandardMaterial) {
  const panel = new THREE.Group(), boards = new Parts(), straps = new Parts();
  panel.name = s < 0 ? "Folha norte" : "Folha sul";
  panel.position.set(pivot, 0, centre + s * half);
  const dir = -s, random = rng(3149 + s), span = half - .067;
  boards.tile = .50;
  // The bottom panels guard the threshold, open rails above lighten the
  // silhouette. The diagonal brace bears on the lower hinge at the back.
  const mid = dir * (.053 + span / 2);
  boards.box(.022, .559, mid, .012, .847, span - .021, .63);
  for (let i = 0; i < 12; i++) {
    const u = .059 + (i + .5) * (span - .012) / 12;
    boards.box(0, .559, dir * u, .063, .862, (span - .012) / 12 - .008, 1.53 + random() * 1.07);
  }
  for (const u of [.124, half - .091]) boards.box(-.01, .641, dir * u, .122, 1.117, .14, 1.82);
  for (let i = 1; i <= 7; i++) boards.box(0, 1.071, dir * (.17 + .227 * i), .064, .231, .071, 2.25);
  for (const y of [.276, .921]) {
    boards.box(-.052, y, mid, .055, .157, span, 2.48);
    straps.box(-.086, y, dir * .567, .026, .086, 1.047, .88);
    for (const u of [.148, .422, .707, 1.002, half - .097]) {
      const nail = new THREE.CylinderGeometry(.022, .028, .025, sides).rotateZ(Math.PI / 2);
      straps.add(nail, -.106, y, dir * u, 1.57);
    }
    straps.box(-.085, y, dir * (half - .117), .024, .098, .201, .68);
  }
  boards.box(.051, .608, mid, .054, .116, 1.915, 1.68, -dir * .327);
  boards.box(0, 1.218, mid, .153, .099, span, 2.32);
  boards.box(0, 1.281, mid, .134, .027, span - .012, 2.59);
  // One free-hanging pull on each approach face. The farthest point of
  // the ring stays east of x=25 in every pose, including the first frame.
  const handle = dir * (half - .354);
  straps.box(-.045, .728, handle, .044, .183, .154, .62);
  straps.box(-.088, .738, handle, .095, .067, .067, 1.17);
  const ring = new THREE.TorusGeometry(.091, .016, 5, sides * 2).rotateY(Math.PI / 2);
  straps.add(ring, -.125, .652, handle, 1.47);
  boards.finish(panel, wood, "Travessas e pranchas");
  straps.finish(panel, bronze, "Ferragens e argola");
  return panel;
}

export function eastDoor(m: Materials, mobile = false) {
  const root = new THREE.Group();
  root.name = "Cancela oriental";
  const ashlar = m.ashlar.clone(), wood = m.darkWood.clone();
  ashlar.vertexColors = wood.vertexColors = true;
  const bronze = new THREE.MeshStandardMaterial({
    color: 0xa37a42, metalness: .58, roughness: .58, vertexColors: true,
  });
  const sides = mobile ? 7 : 12;
  const stone = new Parts(), pins = new Parts();
  for (const side of [-1, 1]) landing(stone, pins, side, sides);
  stone.finish(root, ashlar, "Patamar oriental");
  pins.finish(root, bronze, "Gonzos de bronze");
  const north = leaf(-1, sides, wood, bronze), south = leaf(1, sides, wood, bronze);
  root.add(north, south);
  let progress = 0, open = 0, hold = 0;
  return {
    root,
    get open() { return open; },
    update(dt: number, people: readonly Person[]) {
      if (!(dt > 0)) return;
      let approaching = false, crossing = false;
      for (const p of people) {
        if (p.mode !== "leave" || p.x < stop - 2.5 || p.x > pivot + half + .6 || Math.abs(p.z - centre) > 3) continue;
        approaching = true;
        if (p.x >= stop - .55) { crossing = true; break; }
      }
      // At 1.50 m/s both leaves settle before the first walker gets
      // here. Keep the opening clear through short gaps in the group.
      const old = progress;
      if (approaching) {
        hold = .88;
        progress = crossing ? 1 : Math.min(1, progress + dt / .96);
      } else {
        progress = Math.max(0, progress - Math.max(0, dt - hold) / 1.24);
        hold = Math.max(0, hold - dt);
      }
      if (old === progress) return;
      open = progress * progress * (3 - 2 * progress);
      north.rotation.y = open * swing;
      south.rotation.y = -north.rotation.y;
    },
  };
}
