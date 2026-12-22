import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFile } from "node:fs/promises";
import { test } from "node:test";
import sharp from "sharp";
import * as THREE from "three/webgpu";
import catalog from "../src/data/templo-stone.json" with { type: "json" };
import { COURT, temploLayout } from "../src/templo/layout.ts";
import { buildCourt } from "../src/templo/scene.ts";
import { ashlarBox, limestoneFloor, PAVING_TILE, STONE_TILE, templeStone } from "../src/templo/stone.ts";

const layout = temploLayout({ mesas: 5, cadeiras: 4 });
const point = (x: number, y: number, z: number) => new THREE.Vector3(x, y, z);
const close = (a: number, b: number) => assert.ok(Math.abs(a - b) < .00001, `${a} versus ${b}`);

test("Temple stone ships six original maps per device with intact colour, normals and roughness", async () => {
  for (const mobile of [true, false]) {
    const profile = catalog.profiles[mobile ? "mobile" : "desktop"];
    const width = mobile ? 512 : 1024;
    let bytes = 0, pixels = 0;
    for (const group of Object.values(profile)) for (const [name, entry] of Object.entries(group)) {
      assert.ok(entry.url.startsWith("textures/templo/"));
      const raw = await readFile(new URL("../public/" + entry.url, import.meta.url));
      assert.equal(createHash("sha256").update(raw).digest("hex"), entry.sha256);
      assert.equal(raw.byteLength, entry.bytes);
      const { data, info } = await sharp(raw).removeAlpha().toColourspace("srgb").raw().toBuffer({ resolveWithObject: true });
      assert.equal(info.width, name === "roughnessMap" ? width / 2 : width);
      assert.equal(info.height, entry.width); assert.equal(info.height, info.width);
      bytes += raw.length; pixels += info.width * info.height;
      let r = 0, g = 0, b = 0, samples = 0, minimum = 255, maximum = 0;
      for (let k = 0; k < data.length; k += 3 * 41) {
        r += data[k]; g += data[k + 1]; b += data[k + 2]; samples++;
        minimum = Math.min(minimum, data[k + 1]); maximum = Math.max(maximum, data[k + 1]);
      }
      r /= samples; g /= samples; b /= samples;
      assert.ok(maximum - minimum > 14, entry.url);
      if (name === "map") assert.ok(r > g && g > b && b > 138 && r < 230);
      if (name === "normalMap") assert.ok(Math.abs(r - 127.5) < 2 && Math.abs(g - 127.5) < 2 && b > 245);
      if (name === "roughnessMap") assert.ok(g > 128 && g < 225);
    }
    assert.ok(bytes <= (mobile ? 180000 : 830000));
    assert.ok(pixels * 4 * 4 / 3 <= (mobile ? 6 : 24) * 1024 ** 2);

    const requests: string[] = [];
    const m = await templeStone(mobile, async (url, srgb) => {
      assert.equal(srgb, url.includes("-map-")); requests.push(url);
      return new THREE.Texture();
    });
    assert.equal(requests.length, 6); assert.equal(new Set(requests).size, 6);
    assert.equal(m.column.map, m.wall.map); assert.equal(m.ashlar.normalMap, m.wall.normalMap);
    assert.equal(m.column.roughnessMap, m.ashlar.roughnessMap);
    assert.notEqual(m.paving.map, m.wall.map);
    for (const material of Object.values(m)) assert.ok(material.isMeshStandardMaterial);
  }
});

test("bosses fit inside the collision envelope, have a drafted margin and keep a metric grain", () => {
  const wall = ashlarBox(16, 9, 1, 0, 4.5, 0), { position, uv, color } = wall.attributes;
  const second = ashlarBox(16, 9, 1, 0, 4.5, 0);
  assert.deepEqual(position.array, second.attributes.position.array);
  assert.deepEqual(color.array, second.attributes.color.array);
  const levels = new Set<number>();
  let shallow = 0, deep = 0;
  for (let i = 0; i < position.count; i++) {
    const x = position.getX(i), y = position.getY(i), z = Math.abs(position.getZ(i));
    assert.ok(Math.abs(x) <= 8 && y >= 0 && y <= 9 && z <= .5);
    if (z >= .492) shallow++;
    if (Math.abs(z - .474) < 1e-6) {
      deep++;
      if (Math.abs(y / .9 - Math.round(y / .9)) < 1e-5) levels.add(Math.round(y / .9));
    }
  }
  assert.ok(shallow > 200 && deep > 200); assert.equal(levels.size, 11);
  close(Math.abs(uv.getX(1) - uv.getX(0)) * STONE_TILE, Math.abs(position.getX(1) - position.getX(0)));
  const index = wall.index!.array;
  const a = new THREE.Vector3(), b = a.clone(), c = a.clone();
  for (let i = 0; i < index.length; i += 3) {
    a.fromBufferAttribute(position, index[i]); b.fromBufferAttribute(position, index[i + 1]);
    c.fromBufferAttribute(position, index[i + 2]);
    assert.ok(b.sub(a).cross(c.sub(a)).lengthSq() > 1e-12);
  }
});

test("the two gates still pass below their lintels and closed courses run above both", async () => {
  const m = await templeStone(false, async () => new THREE.Texture());
  const wood = new THREE.MeshStandardMaterial();
  const group = buildCourt(layout, { ...m, wood, darkWood: wood, coin: wood, wicker: wood, oliveLeaf: new THREE.Texture(), textures: [] });
  group.updateMatrixWorld(true);
  const walls = group.getObjectByName("Muros") as THREE.Mesh;
  assert.ok(walls.isMesh && walls.material === m.wall && walls.geometry.index!.count / 3 < 36000);
  const { hx, hz, gate, exit } = COURT;
  for (const south of [true, false]) {
    const centre = south ? gate.x : exit.z, half = south ? gate.half : exit.half;
    for (const sign of [-1, 1]) {
      const hit = (s: number, y: number) => {
        const start = south ? point(s, y, hz + .5 - 2 * sign) : point(hx + .5 - 2 * sign, y, s);
        const dir = south ? point(0, 0, sign) : point(sign, 0, 0);
        return new THREE.Raycaster(start, dir, 0, 4).intersectObject(walls).length > 0;
      };
      for (const s of [centre - half + .012, centre, centre + half - .012]) {
        assert.equal(hit(s, 5.38), false); assert.equal(hit(s, 5.43), true);
      }
      for (const s of [centre - half - .04, centre + half + .04]) {
        assert.ok(hit(s, .25)); assert.ok(hit(s, 2.1)); assert.ok(hit(s, 7.3));
      }
    }
  }
  const columns = group.getObjectByName("Colunas") as THREE.InstancedMesh;
  assert.equal(columns.count, layout.columns.length);
  assert.ok(columns.geometry.attributes.color);
  close(columns.geometry.attributes.uv.getY(1) * STONE_TILE, columns.geometry.attributes.position.getY(1));
});

test("flagstones share the physics plane and darken at the actual column feet", () => {
  const g = limestoneFloor(150, layout.columns), { position, normal, color, uv } = g.attributes;
  assert.ok(g.index!.count / 3 < 8500);
  const { x, z } = layout.columns[0];
  const floor = new THREE.Mesh(g, new THREE.MeshBasicMaterial());
  const lightAt = (a: number, b: number) => {
    const hit = new THREE.Raycaster(point(a, 1, b), point(0, -1, 0)).intersectObject(floor)[0];
    const { face, barycoord: weight } = hit;
    assert.ok(face && weight);
    return color.getX(face.a) * weight.x + color.getX(face.b) * weight.y + color.getX(face.c) * weight.z;
  };
  for (let i = 0; i < position.count; i++) {
    close(position.getY(i), 0); close(normal.getY(i), 1);
    assert.ok(uv.getY(i) >= -1.00001 && uv.getY(i) <= .00001);
  }
  assert.ok(lightAt(x + .61, z) < .67);
  close(lightAt(0, 0), 1);
  close(lightAt(COURT.gate.x, COURT.hz + .5), 1);
  close(lightAt(COURT.hx + .5, COURT.exit.z), 1);
  close(PAVING_TILE, 4.8);
});
