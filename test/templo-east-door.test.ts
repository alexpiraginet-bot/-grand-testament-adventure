import { test } from "node:test";
import assert from "node:assert/strict";
import * as THREE from "three/webgpu";
import { COURT } from "../src/templo/layout.ts";
import { eastDoor } from "../src/templo/east-door.ts";

function setup(mobile = false) {
  const mat = () => new THREE.MeshStandardMaterial({ map: new THREE.Texture() });
  const m = { ashlar: mat(), darkWood: mat() };
  const gate = eastDoor(m, mobile), root = gate.root;
  root.updateMatrixWorld(true);
  return { gate, root, m, north: root.getObjectByName("Folha norte")!, south: root.getObjectByName("Folha sul")! };
}
const z = COURT.exit.z, stop = COURT.hx + 3;
const walker = (x: number, lane = 0) => ({ x, z: z + lane, mode: "leave" });

test("The east landing has solid cheeks and a low gate, with the gallery in view", () => {
  for (const mobile of [false, true]) {
    const { root, m } = setup(mobile);
    let meshes = 0, triangles = 0;
    root.traverse(o => {
      if (!(o instanceof THREE.Mesh)) return;
      meshes++;
      assert.ok(o.castShadow && o.receiveShadow);
      assert.ok(!o.material.map || o.material.map === m.ashlar.map || o.material.map === m.darkWood.map);
      triangles += o.geometry.index.count / 3;
    });
    assert.ok(!m.ashlar.vertexColors && !m.darkWood.vertexColors);
    assert.equal(meshes, 6);
    assert.ok(triangles <= (mobile ? 2_500 : 3_300));
    const ray = new THREE.Raycaster();
    for (const s of [-1, 1]) {
      ray.set(new THREE.Vector3(stop - .85, .64, z), new THREE.Vector3(0, 0, s));
      const edge = ray.intersectObject(root)[0].distance;
      assert.ok(edge >= COURT.exit.half && edge < COURT.exit.half + .01);
      for (const lane of [.03, .9, 1.95]) {
        ray.set(new THREE.Vector3(stop - 1, .52, z + lane * s), new THREE.Vector3(1, 0, 0));
        const barrier = ray.intersectObject(root)[0].point;
        assert.ok(barrier.x >= stop && barrier.x < stop + .15);
        ray.ray.origin.y = 1.44;
        assert.equal(ray.intersectObject(root).length, 0);
      }
    }
  }
});

test("The two leaves rotate outwards, never across the hero or one another", () => {
  const { gate, root, north, south } = setup();
  let last = 0;
  for (let step = 0; step <= 60; step++) {
    if (step) gate.update(1 / 60, [walker(stop - 1.8)]);
    assert.ok(gate.open >= last && gate.open - last < .028);
    assert.ok(Math.abs(north.rotation.y + south.rotation.y) < 1e-9);
    root.updateMatrixWorld(true);
    const a = new THREE.Box3().setFromObject(north, true), b = new THREE.Box3().setFromObject(south, true);
    assert.ok(a.max.z < z - .01 && b.min.z > z + .01);
    for (const bounds of [a, b]) {
      assert.ok(bounds.min.x >= stop && bounds.max.x < stop + 2.32);
      assert.ok(bounds.min.y > .06 && bounds.max.y < 1.32);
    }
    last = gate.open;
  }
  assert.equal(gate.open, 1);
  const a = new THREE.Box3().setFromObject(north, true), b = new THREE.Box3().setFromObject(south, true);
  assert.ok(a.max.z < z - 2.04 && b.min.z > z + 2.04);
});

test("A walker in any of the three lanes has room for the whole stride, even at 15 Hz", () => {
  for (const hz of [15, 30, 60]) {
    const { gate } = setup(hz === 15);
    const people = [walker(21, -.9), walker(20.1), walker(19.2, .9)];
    let held = 0;
    for (let frame = 0; frame < hz * 10; frame++) {
      let crossing = false;
      for (const p of people) {
        p.x += 1.5 / hz;
        if (p.x > 26.2) p.z += 1.5 / 3.8 * 1.5 / hz;
        if (p.x >= 30) p.mode = "gone";
        if (p.x + .3 > stop && p.x - .3 < stop + 2.32) {
          crossing = true;
          assert.ok(Math.abs(p.z - z) + .3 < 2.04);
        }
      }
      gate.update(1 / hz, people);
      if (crossing) { assert.equal(gate.open, 1); held++; }
    }
    assert.ok(held > 2 * hz);
    assert.equal(gate.open, 0);
  }
});

test("The gate ignores bystanders, respects pause and stays open between walkers", () => {
  const { gate } = setup();
  gate.update(2, [{ ...walker(25), mode: "watch" }, walker(22), walker(25, 5)]);
  assert.equal(gate.open, 0);
  gate.update(.48, [walker(23)]);
  assert.ok(Math.abs(gate.open - .5) < 1e-7);
  gate.update(0, [walker(25)]);
  assert.equal(gate.open, .5);
  gate.update(1 / 60, [walker(25)]);
  assert.equal(gate.open, 1);
  gate.update(.82, []);
  assert.equal(gate.open, 1);
  gate.update(.03, [walker(23)]);
  gate.update(.88 + .62, []);
  assert.ok(Math.abs(gate.open - .5) < 1e-7);
  gate.update(.63, []);
  assert.equal(gate.open, 0);
});
