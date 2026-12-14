import { test } from "node:test";
import assert from "node:assert/strict";
import * as THREE from "three/webgpu";
import { buildExterior, oliveAtlas } from "../src/templo/exterior.ts";
import { COURT } from "../src/templo/layout.ts";

const material = () => new THREE.MeshStandardMaterial({ map: new THREE.Texture() });
const surfaces = { ashlar: material(), column: material(), darkWood: material() };
const materials = { ...surfaces, oliveLeaf: new THREE.Texture() };
const maps = new Set([...Object.values(surfaces).map(m => m.map), materials.oliveLeaf]);
const vec = (x = 0, y = 0, z = 0) => new THREE.Vector3(x, y, z);

const homes = ["Telhados de Jerusalém", "Casas altas", "Açoteias do bairro", "Rua dos terraços"];

test("Temple olives load one existing small colour atlas", async () => {
  const urls: string[] = [];
  const leaf = await oliveAtlas(async (url, srgb) => {
    urls.push(url);
    assert.ok(srgb);
    return new THREE.Texture();
  });
  assert.equal(urls.length, 1);
  assert.match(urls[0], /^grove\/leaf-1024-[a-f0-9]+\.webp$/);
  assert.equal(leaf.wrapS, THREE.ClampToEdgeWrapping);
  assert.equal(leaf.wrapT, THREE.ClampToEdgeWrapping);
});

for (const mobile of [false, true]) {
  const profile = mobile ? "phone" : "desktop";
  const world = buildExterior(materials, mobile);
  world.updateMatrixWorld(true);
  const meshes = world.children as THREE.Mesh[];
  test(`Temple surroundings on ${profile}: opaque static batches with shared textures`, () => {
    let draws = 0, instances = 0, triangles = 0, casters = 0, bytes = 0;
    const add = (a: THREE.BufferAttribute | THREE.InterleavedBufferAttribute) => {
      assert.ok(a.array.every(Number.isFinite));
      bytes += a.array.byteLength;
    };
    for (const o of meshes) {
      assert.ok(o instanceof THREE.Mesh);
      assert.ok(o.material instanceof THREE.MeshBasicMaterial || o.material instanceof THREE.MeshStandardMaterial);
      assert.ok(!o.material.transparent && o.material.vertexColors);
      assert.ok(!o.material.map || maps.has(o.material.map));
      assert.equal(o.frustumCulled, true);
      const g = o.geometry;
      assert.ok(g.boundingSphere && Number.isFinite(g.boundingSphere.radius));
      assert.ok(g.index && g.index.count % 3 === 0);
      assert.ok(g.index.array.every(i => i < g.attributes.position.count));
      for (const a of Object.values(g.attributes)) add(a);
      add(g.index);
      if (o instanceof THREE.InstancedMesh) {
        instances += o.count;
        assert.equal(o.instanceMatrix.usage, THREE.StaticDrawUsage);
        add(o.instanceMatrix);
        if (o.instanceColor) add(o.instanceColor);
      }
      const count = g.index.count / 3 * (o instanceof THREE.InstancedMesh ? o.count : 1);
      draws++; triangles += count;
      if (o.castShadow) casters += count;
    }
    for (const m of Object.values(surfaces)) assert.equal(m.vertexColors, false);
    assert.ok(draws <= 23 && instances >= 100);
    assert.ok(bytes < (mobile ? 870_000 : 1_240_000), `${bytes} bytes`);
    assert.ok(triangles <= (mobile ? 50_000 : 74_000), `${triangles} triangles`);
    assert.ok(casters <= (mobile ? 14_000 : 18_000), `${casters} shadow triangles`);
  });

  test(`Temple surroundings on ${profile}: court, south landing and departing people stay clear`, () => {
    const { hx, hz, gate, start, exit } = COURT;
    const boxes = [
      new THREE.Box3(vec(-hx, 0, -hz), vec(hx, 10, hz)),
      // The hero's centre can reach start.z + 3. Include the full body radius.
      new THREE.Box3(vec(gate.x - gate.half, 0, hz), vec(gate.x + gate.half, 5.399, start.z + 3 + .32)),
      // Extra clearance for the lowest orbit over the low stone cheeks.
      new THREE.Box3(vec(-7, .75, hz + 1.30), vec(7, 5.4, start.z + 8)),
      // The last path points are at hx+8, spread over three lanes.
      new THREE.Box3(vec(hx, 0, exit.z - exit.half), vec(hx + 8.4, 5.399, exit.z + exit.half + .4)),
    ];
    const a = vec(), b = vec(), c = vec(), e = vec(), f = vec(), bounds = new THREE.Box3();
    const matrix = new THREE.Matrix4();
    for (const o of meshes) {
      const { index, attributes: { position } } = o.geometry;
      const count = o instanceof THREE.InstancedMesh ? o.count : 1;
      for (let i = 0; i < count; i++) {
        matrix.identity();
        if (o instanceof THREE.InstancedMesh) o.getMatrixAt(i, matrix);
        matrix.premultiply(o.matrixWorld);
        for (let k = 0; k < index!.count; k += 3) {
          a.fromBufferAttribute(position, index!.getX(k)).applyMatrix4(matrix);
          b.fromBufferAttribute(position, index!.getX(k + 1)).applyMatrix4(matrix);
          c.fromBufferAttribute(position, index!.getX(k + 2)).applyMatrix4(matrix);
          const area = e.subVectors(b, a).cross(f.subVectors(c, a)).lengthSq();
          if (!(area > 1e-13)) assert.fail(`${o.name} degenerate triangle`);
          bounds.makeEmpty().expandByPoint(a).expandByPoint(b).expandByPoint(c);
          for (const box of boxes) if (box.intersectsBox(bounds)) assert.fail(`${o.name} in a route or camera volume`);
        }
      }
    }
    // The stone ring and clear opening are both present east of the exit.
    const ray = new THREE.Raycaster(vec(hx, 1.55, exit.z), vec(1, 0, 0));
    const arc = world.getObjectByName("Arcada oriental")!;
    assert.equal(ray.intersectObject(arc).length, 0);
    ray.ray.origin.y = 4.95;
    assert.ok(ray.intersectObject(arc)[0]?.distance > 10);
    ray.ray.origin.set(0, 1.55, start.z);
    ray.ray.direction.set(0, 0, 1);
    const first = ray.intersectObject(world)[0];
    assert.ok(first && first.distance > 9, "the foreground remains open but the slab has a backdrop");
  });

  test(`Temple surroundings on ${profile}: trees and homes sit on the rendered slope or paving`, () => {
    const hill = world.getObjectByName("Colinas da Judeia")!;
    const ray = new THREE.Raycaster(vec(), vec(0, -1, 0));
    const matrix = new THREE.Matrix4(), p = vec();
    for (const name of [...homes, "Oliveiras da encosta", "Oliveiras do bairro"]) {
      const group = world.getObjectByName(name);
      assert.ok(group instanceof THREE.InstancedMesh && group.count > 0);
      for (let i = 0; i < group.count; i++) {
        group.getMatrixAt(i, matrix);
        p.setFromMatrixPosition(matrix);
        ray.ray.origin.set(p.x, 130, p.z);
        const floor = ray.intersectObject(hill)[0]?.point.y ?? -Infinity;
        const support = Math.max(Math.abs(p.x), Math.abs(p.z)) <= 75 ? Math.max(floor, 0) : floor;
        assert.ok(Math.abs(p.y - support) < .0001, `${name} ${i}: ${p.y} vs. ${support}`);
        if (!homes.includes(name)) continue;
        for (const x of [-3.23, 3.23]) for (const z of [-2.585, 2.585]) {
          p.set(x, -6.6, z).applyMatrix4(matrix);
          ray.ray.origin.set(p.x, 130, p.z);
          const terrain = ray.intersectObject(hill)[0]?.point.y ?? -Infinity;
          const ground = Math.max(Math.abs(p.x), Math.abs(p.z)) <= 75 ? Math.max(terrain, 0) : terrain;
          assert.ok(p.y < ground, name + " has a supported corner");
          p.set(x, 3.77, z).applyMatrix4(matrix);
          assert.ok(p.y > ground, name + " cornice clears the slope");
        }
      }
    }
  });

  test(`Temple olives on ${profile}: anchored Galilee branches use only the crown atlas patch`, () => {
    for (const [place, tier] of [["do bairro", "lane"], ["da encosta", "ridge"]]) {
      const foliage = world.getObjectByName("Copas " + place), stem = world.getObjectByName("Oliveiras " + place);
      assert.ok(foliage instanceof THREE.InstancedMesh && stem instanceof THREE.InstancedMesh);
      assert.equal(stem.geometry.name, "olive-wood-" + tier);
      assert.equal(foliage.geometry.name, "olive-buds-" + tier);
      assert.deepEqual(stem.instanceMatrix.array, foliage.instanceMatrix.array);
      assert.equal(foliage.material.map, materials.oliveLeaf);
      assert.equal(foliage.material.side, THREE.DoubleSide);
      assert.ok(foliage.material.alphaTest > .15 && foliage.material.alphaTest < .35);
      const uv = foliage.geometry.attributes.uv;
      for (let i = 0; i < uv.count; i++) {
        assert.ok(uv.getX(i) > 0 && uv.getX(i) < .25);
        assert.ok(uv.getY(i) > .25 && uv.getY(i) < .5);
      }
    }
  });

  test(`Temple district on ${profile}: masonry depth and terrace supports survive the mobile LOD`, () => {
    const homesInScene = homes.map(name => world.getObjectByName(name)!);
    const street = world.getObjectByName("Rua dos terraços");
    assert.ok(street instanceof THREE.InstancedMesh);
    const model = new THREE.Mesh(street.geometry, street.material);
    const distance = (x: number) => new THREE.Raycaster(vec(x, 2.55, 4), vec(0, 0, -1)).intersectObject(model)[0].distance;
    const depth = distance(-1.87) - distance(-1.24);
    assert.ok(depth > .24 && depth < .32, "real opening with an inset back");
    const pose = new THREE.Matrix4(), direction = vec(0, -1, 0);
    for (const [name, point] of [
      ["Pérgolas de vime", vec(-2.405, 3.99, 1.945)],
      ["Cântaros nos terraços", vec(-.23, 0, 0)],
      ["Tecidos ao sol", vec(0, 0, -.12)],
    ] as const) {
      const props = world.getObjectByName(name);
      assert.ok(props instanceof THREE.InstancedMesh && props.count > 0);
      for (let i = 0; i < props.count; i++) {
        props.getMatrixAt(i, pose);
        const at = point.clone().applyMatrix4(pose);
        at.y += .044;
        const hit = new THREE.Raycaster(at, direction, 0, .09).intersectObjects(homesInScene)[0];
        assert.ok(hit && Math.abs(hit.distance - .044) < .001, name + " rests on the roof");
      }
    }
  });
}
