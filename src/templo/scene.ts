// What the court looks like: floor, walls, the covered walk, tables, seats, cages, coins. Geometry only, built to
// the same measures the physics uses. Court stone is generated offline. Timber uses the shared CC0 wood set.
import * as THREE from "three/webgpu";
import { mergeGeometries } from "three/addons/utils/BufferGeometryUtils.js";
import wood from "../data/facade-materials-r13.json" with { type: "json" };
import { buildExterior, oliveAtlas } from "./exterior.ts";
import { ashlarBox, finishColumn, limestoneFloor, limestoneShaft, templeStone } from "./stone.ts";
import { CHAIR, COURT, TABLE, type Layout } from "./layout.ts";
import { BOX, CAGE, COIN, STOOL } from "./physics.ts";

type MapSet = { map: THREE.Texture; normalMap: THREE.Texture; roughnessMap: THREE.Texture };
export type CourtMaterials = {
  paving: THREE.MeshStandardMaterial; wall: THREE.MeshStandardMaterial; ashlar: THREE.MeshStandardMaterial;
  column: THREE.MeshStandardMaterial; wood: THREE.MeshStandardMaterial; darkWood: THREE.MeshStandardMaterial;
  oliveLeaf: THREE.Texture; wicker: THREE.MeshStandardMaterial; coin: THREE.MeshStandardMaterial; textures: THREE.Texture[];
};

export async function loadCourtMaterials(mobile: boolean): Promise<CourtMaterials> {
  const loader = new THREE.TextureLoader(), base = import.meta.env.BASE_URL, textures: THREE.Texture[] = [];
  const one = async (url: string, srgb: boolean) => {
    const t = await loader.loadAsync(base + url);
    t.wrapS = t.wrapT = THREE.RepeatWrapping; t.anisotropy = mobile ? 4 : 8;
    if (srgb) t.colorSpace = THREE.SRGBColorSpace;
    textures.push(t);
    return t;
  };
  const w = wood.profiles[mobile ? "mobile" : "desktop"];
  const [stone, map, normalMap, roughnessMap, oliveLeaf] = await Promise.all([
    templeStone(mobile, one), one(w.map.url, true), one(w.normalMap.url, false), one(w.roughnessMap.url, false), oliveAtlas(one),
  ]);
  const mat = (set: MapSet, color: number, roughness = 1, normal = 1) => new THREE.MeshStandardMaterial({
    ...set, color, roughness, metalness: 0, normalScale: new THREE.Vector2(normal, normal) });
  const woodSet = { map, normalMap, roughnessMap };
  return {
    ...stone, oliveLeaf, wood: mat(woodSet, 0xc9a274, 0.9, 1), darkWood: mat(woodSet, 0x7d5a3a, 0.92, 1),
    wicker: new THREE.MeshStandardMaterial({ color: 0xb48f58, roughness: 0.92, metalness: 0 }),
    // bright enough to be read on the paving from a few metres, in sun or in the shade of the walk
    coin: new THREE.MeshStandardMaterial({ color: 0xffffff, roughness: 0.3, metalness: 0.62, envMapIntensity: 1.8, emissive: 0x3a3424 }),
    textures,
  };
}

/** A box whose texture repeats every `tile` metres on every face, moved to (x, y, z). */
function box(w: number, h: number, d: number, tile: number, x = 0, y = 0, z = 0): THREE.BufferGeometry {
  const g = new THREE.BoxGeometry(w, h, d), uv = g.attributes.uv as THREE.BufferAttribute;
  const faces: [number, number][] = [[d, h], [d, h], [w, d], [w, d], [w, h], [w, h]];
  for (let f = 0; f < 6; f++) for (let i = 0; i < 4; i++) {
    const k = f * 4 + i;
    uv.setXY(k, (uv.getX(k) * faces[f][0]) / tile, (uv.getY(k) * faces[f][1]) / tile);
  }
  return g.translate(x, y, z);
}
const mesh = (parts: THREE.BufferGeometry[], material: THREE.Material, name: string) => {
  const m = new THREE.Mesh(mergeGeometries(parts, false)!, material);
  m.name = name; m.castShadow = m.receiveShadow = true;
  for (const p of parts) p.dispose();
  return m;
};

/** The court itself: ground, walls with their two gates, the covered walk on three sides, the great house beyond. */
export function buildCourt(layout: Layout, m: CourtMaterials, mobile = false): THREE.Group {
  const g = new THREE.Group(); g.name = "Pátio do Templo";
  const { hx, hz, wall: H, gate, exit, portico } = COURT, T = 1.0;
  const floor = new THREE.Mesh(limestoneFloor(150, layout.columns), m.paving);
  floor.name = "Chão"; floor.receiveShadow = true; g.add(floor);

  const walls: THREE.BufferGeometry[] = [], trim: THREE.BufferGeometry[] = [], GATE_H = 5.4;
  // Return walls tuck 3 cm behind the dressed faces at the corners.
  // Continuous courses above each lintel avoid a vertical seam at the gate.
  const run = (x0: number, z0: number, x1: number, z1: number, y0 = 0, y1: number = H) =>
    walls.push(ashlarBox(Math.abs(x1 - x0) || T, y1 - y0, Math.abs(z1 - z0) || T, (x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2));
  const X = hx + T / 2, Z = hz + T / 2, end = hz + .03;
  run(-hx - T, -Z, hx + T, -Z);
  run(-X, -end, -X, end);
  run(-hx - T, Z, gate.x - gate.half, Z, 0, GATE_H);
  run(gate.x + gate.half, Z, hx + T, Z, 0, GATE_H);
  run(-hx - T, Z, hx + T, Z, GATE_H);
  run(X, -end, X, exit.z - exit.half, 0, GATE_H);
  run(X, exit.z + exit.half, X, end, 0, GATE_H);
  run(X, -end, X, end, GATE_H);
  // a coping along the top and plain dressed jambs and lintels at the gates
  trim.push(box(2 * hx + 2 * T + 0.5, 0.45, T + 0.5, 2, 0, H + 0.22, -hz - T / 2), box(2 * hx + 2 * T + 0.5, 0.45, T + 0.5, 2, 0, H + 0.22, hz + T / 2),
    box(T + 0.5, 0.45, 2 * hz + 2 * T, 2, -hx - T / 2, H + 0.22, 0), box(T + 0.5, 0.45, 2 * hz + 2 * T, 2, hx + T / 2, H + 0.22, 0));
  for (const s of [-1, 1]) {
    trim.push(box(0.5, GATE_H, T + 0.3, 2, gate.x + s * (gate.half + 0.25), GATE_H / 2, hz + T / 2));
    trim.push(box(T + 0.3, GATE_H, 0.5, 2, hx + T / 2, GATE_H / 2, exit.z + s * (exit.half + 0.25)));
  }
  trim.push(box(2 * gate.half + 1.6, 0.7, T + 0.4, 2, gate.x, GATE_H + 0.35, hz + T / 2), box(T + 0.4, 0.7, 2 * exit.half + 1.6, 2, hx + T / 2, GATE_H + 0.35, exit.z));

  // the covered walk: columns, the beam they carry, a flat roof to the wall, cedar rafters under it
  const inX = hx - portico, inZ = hz - portico, TOP = 6.2, BEAM = 0.8, roofY = TOP + BEAM;
  trim.push(box(2 * inX + 1.3, BEAM, 0.95, 2, 0, TOP + BEAM / 2, -inZ));
  for (const s of [-1, 1]) trim.push(box(0.95, BEAM, hz + inZ, 2, s * inX, TOP + BEAM / 2, (hz - inZ) / 2));
  const roof = [box(2 * hx, 0.3, portico + 0.6, 3, 0, roofY + 0.15, -hz + (portico + 0.6) / 2)];
  for (const s of [-1, 1]) roof.push(box(portico + 0.6, 0.3, hz + inZ, 3, s * (hx - (portico + 0.6) / 2), roofY + 0.15, (hz - inZ) / 2));
  const rafters: THREE.BufferGeometry[] = [];
  for (let x = -hx + 1; x <= hx - 1; x += 1.75) rafters.push(box(0.2, 0.24, portico + 0.4, 0.5, x, roofY - 0.12, -hz + (portico + 0.4) / 2));
  for (const s of [-1, 1]) for (let z = -inZ + 1.2; z <= hz - 0.6; z += 1.75) rafters.push(box(portico + 0.4, 0.24, 0.2, 0.5, s * (hx - (portico + 0.4) / 2), roofY - 0.12, z));

  g.add(mesh(walls, m.wall, "Muros"), mesh(trim, m.ashlar, "Cantaria"), mesh(roof, m.ashlar, "Cobertura"), mesh(rafters, m.darkWood, "Caibros"), buildExterior(m, mobile));

  // one drum-built column, repeated
  const profile: [number, number][] = [[0.6, 0], [0.6, 0.14], [0.54, 0.22], [0.5, 0.34], [0.47, 0.42], [0.47, 2.3], [0.455, 3.6], [0.425, 5.25],
    [0.44, 5.33], [0.47, 5.4], [0.56, 5.62], [0.6, 5.7], [0.6, 5.86]];
  const shaft = limestoneShaft(profile);
  const abacus = box(1.26, TOP - 5.86, 1.26, 1.5, 0, (TOP + 5.86) / 2, 0);
  const column = mergeGeometries([shaft.toNonIndexed(), abacus.toNonIndexed()], false)!;
  finishColumn(column);
  shaft.dispose(); abacus.dispose();
  const columns = new THREE.InstancedMesh(column, m.column, layout.columns.length);
  columns.name = "Colunas"; columns.castShadow = columns.receiveShadow = true;
  const at = new THREE.Matrix4();
  layout.columns.forEach((c, i) => columns.setMatrixAt(i, at.makeRotationY(i * Math.PI / 2).setPosition(c.x, 0, c.z)));
  columns.instanceMatrix.needsUpdate = true;
  g.add(columns);
  return g;
}

const W = 0.5;      // the wood texture's tile, metres

/** A changer's table: three planks on a framed underside, four square legs. Origin on the floor, under its middle. */
export function tableGeometry(): THREE.BufferGeometry {
  const { length: L, depth: D, height: H, top: T, leg } = TABLE, legH = H - T, parts: THREE.BufferGeometry[] = [];
  const plank = (D - 0.008) / 3;
  for (let i = 0; i < 3; i++) parts.push(box(L - (i === 1 ? 0 : 0.012), T, plank - 0.004, W, 0, H - T / 2, (i - 1) * (plank + 0.004)));
  for (const sx of [-1, 1]) for (const sz of [-1, 1]) parts.push(box(leg, legH, leg, W, sx * (L / 2 - 0.1), legH / 2, sz * (D / 2 - 0.08)));
  for (const sz of [-1, 1]) parts.push(box(L - 0.2 - leg, 0.1, 0.028, W, 0, legH - 0.05, sz * (D / 2 - 0.08)));
  for (const sx of [-1, 1]) parts.push(box(0.028, 0.1, D - 0.16 - leg, W, sx * (L / 2 - 0.1), legH - 0.05, 0), box(0.03, 0.05, D - 0.16 - leg, W, sx * (L / 2 - 0.1), 0.2, 0));
  parts.push(box(L - 0.2, 0.04, 0.03, W, 0, 0.2, 0));
  return merged(parts);
}
/** A seller's seat: four legs, a board, two posts and two rails behind. Its back is at +z, its front at -z. */
export function chairGeometry(): THREE.BufferGeometry {
  const { width: Wd, depth: D, seat: S, back: B } = CHAIR, parts: THREE.BufferGeometry[] = [];
  parts.push(box(Wd, 0.04, D, W, 0, S - 0.02, 0));
  for (const sx of [-1, 1]) {
    parts.push(box(0.044, S - 0.04, 0.044, W, sx * (Wd / 2 - 0.03), (S - 0.04) / 2, -(D / 2 - 0.03)));
    parts.push(box(0.044, B, 0.044, W, sx * (Wd / 2 - 0.03), B / 2, D / 2 - 0.03));
    parts.push(box(0.026, 0.04, D - 0.1, W, sx * (Wd / 2 - 0.03), 0.16, 0));
  }
  for (const y of [B - 0.07, B - 0.27]) parts.push(box(Wd - 0.08, 0.09, 0.024, W, 0, y, D / 2 - 0.03));
  parts.push(box(Wd - 0.08, 0.035, 0.026, W, 0, 0.16, -(D / 2 - 0.03)));
  return merged(parts);
}
export function stoolGeometry(): THREE.BufferGeometry {
  const parts: THREE.BufferGeometry[] = [new THREE.CylinderGeometry(STOOL.radius, STOOL.radius - 0.012, 0.05, 20).translate(0, STOOL.height - 0.025, 0)];
  for (let i = 0; i < 3; i++) {
    const a = (i / 3) * Math.PI * 2 + 0.3, leg = new THREE.CylinderGeometry(0.02, 0.024, STOOL.height - 0.04, 8);
    leg.rotateZ(0.16).rotateY(-a).translate(Math.cos(a) * 0.1, (STOOL.height - 0.05) / 2, Math.sin(a) * 0.1);
    parts.push(leg);
  }
  return merged(parts);
}
export function boxGeometry(): THREE.BufferGeometry {
  return merged([box(BOX.x, BOX.y - 0.028, BOX.z, W, 0, -0.014, 0), box(BOX.x + 0.012, 0.024, BOX.z + 0.012, W, 0, BOX.y / 2 - 0.012, 0)]);
}
/** A domed wicker cage for doves, as tall and wide as its collider. Origin at half its height. */
export function cageGeometry(): THREE.BufferGeometry {
  const r = CAGE.radius - 0.015, wallH = 0.26, y0 = -CAGE.height / 2, parts: THREE.BufferGeometry[] = [];
  parts.push(new THREE.CylinderGeometry(r + 0.012, r + 0.012, 0.03, 24).translate(0, y0 + 0.015, 0));
  for (let i = 0; i < 16; i++) {
    const a = (i / 16) * Math.PI * 2;
    parts.push(new THREE.CylinderGeometry(0.0055, 0.0055, wallH, 5).translate(Math.cos(a) * r, y0 + 0.03 + wallH / 2, Math.sin(a) * r));
  }
  for (const y of [0.035, 0.16, 0.03 + wallH]) parts.push(new THREE.TorusGeometry(r, 0.008, 5, 28).rotateX(Math.PI / 2).translate(0, y0 + y, 0));
  const rise = (CAGE.height - 0.03 - wallH) / r;
  for (let i = 0; i < 8; i++) parts.push(new THREE.TorusGeometry(r, 0.0055, 5, 14, Math.PI).scale(1, rise, 1).rotateY((i / 8) * Math.PI).translate(0, y0 + 0.03 + wallH, 0));
  parts.push(new THREE.TorusGeometry(0.035, 0.007, 5, 12).translate(0, CAGE.height / 2 + 0.02, 0));
  return merged(parts);
}
function merged(parts: THREE.BufferGeometry[]): THREE.BufferGeometry {
  const g = mergeGeometries(parts.map(p => p.index ? p.toNonIndexed() : p), false)!;
  for (const p of parts) p.dispose();
  return g;
}

/** Every coin as one instanced mesh: mostly silver, some bronze. */
export function coinMesh(count: number, material: THREE.Material): THREE.InstancedMesh {
  const m = new THREE.InstancedMesh(new THREE.CylinderGeometry(COIN.radius, COIN.radius, COIN.half * 2, 14), material, count);
  m.name = "Moedas"; m.castShadow = true; m.receiveShadow = true; m.frustumCulled = false;
  const silver = new THREE.Color(0xf4f1e8), bronze = new THREE.Color(0xd9974a), worn = new THREE.Color(0xcfcbc0);
  for (let i = 0; i < count; i++) m.setColorAt(i, i % 5 === 3 ? bronze : i % 7 === 2 ? worn : silver);
  m.instanceColor!.needsUpdate = true;
  return m;
}

/** Low-frequency contact in the shade of the colonnade, independent of the sun's
 * shadow map. A single draw for everyone. The paving is perfectly flat at y=0. */
export function footContacts(capacity: number) {
  const size = 32, rgba = new Uint8Array(size * size * 4);
  for (let j = 0; j < size; j++) for (let i = 0; i < size; i++) {
    const r2 = ((2 * i + 1) / size - 1) ** 2 + ((2 * j + 1) / size - 1) ** 2;
    const base = (i + j * size) * 4;
    rgba[base] = rgba[base + 1] = rgba[base + 2] = 255;
    rgba[base + 3] = Math.round(255 * Math.max(0, 1 - r2) ** 3);
  }
  const map = new THREE.DataTexture(rgba, size, size);
  map.minFilter = map.magFilter = THREE.LinearFilter;
  map.needsUpdate = true;
  const mat = new THREE.MeshBasicMaterial({color: 0x251d16, transparent: true, opacity: .245, map, depthWrite: false});
  const mesh = new THREE.InstancedMesh(new THREE.PlaneGeometry(1.26, 1.26).rotateX(-Math.PI / 2), mat, capacity);
  mesh.name = "Contato dos pés";
  mesh.frustumCulled = false;
  mesh.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
  const pose = new THREE.Matrix4();
  mesh.count = 0;
  function place(x: number, z: number) {
    mesh.setMatrixAt(mesh.count++, pose.makeTranslation(x, .004, z));
  }
  return { mesh, place };
}
