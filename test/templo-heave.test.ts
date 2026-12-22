import { test } from "node:test";
import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import * as THREE from "three/webgpu";
import { GLTFLoader } from "three/addons/loaders/GLTFLoader.js";
import { requireHero } from "../src/character-quality.ts";
import roster from "../src/data/tripo-assets.json" with { type: "json" };
import { createHeavePose, heaveCurve, HEAVE_S, type HeaveEdge } from "../src/templo/hero.ts";
import { WINDUP_S } from "../src/templo/missions.ts";
import { TABLE, CHAIR } from "../src/templo/layout.ts";

const file = new URL("../public/" + roster.assets.heroi.file, import.meta.url);
const native = { skip: existsSync(file) ? false : "Prepare the reviewed hero GLB" };
async function fixture() {
  // Strip only material images in the in-memory copy. The mesh, bind
  // matrices, skeleton, weights and walk clip go through the game loader.
  const bytes = readFileSync(file), size = bytes.readUInt32LE(12);
  const doc = JSON.parse(bytes.toString("utf8", 20, 20 + size));
  delete doc.images; delete doc.textures; doc.materials = [{}];
  for (const mesh of doc.meshes) for (const p of mesh.primitives) p.material = 0;
  const json = JSON.stringify(doc);
  assert.ok(Buffer.byteLength(json) <= size);
  bytes.fill(32, 20, 20 + size); bytes.write(json, 20, "utf8");
  const actor = requireHero(await new GLTFLoader().parseAsync(
    bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer, ""));
  const root = actor.root, mesh = root.getObjectByProperty("isSkinnedMesh", true) as THREE.SkinnedMesh;
  const pose = createHeavePose(root), bones = mesh.skeleton.bones;
  assert.ok(pose.available);
  assert.equal(bones.length, 65);
  assert.deepEqual(actor.diagnostics().clips, ["walk"]);
  actor.update(0, 1 / 60);
  return { actor, root, mesh, bones, pose };
}

test("the acting layer is reversible at every grip and ignores a missing skeleton", native, async () => {
  const missing = createHeavePose(new THREE.Group());
  missing.apply(1, 0);
  assert.ok(!missing.available && !missing.drop);
  assert.deepEqual(heaveCurve(WINDUP_S), { crouch: 1, lift: 0 });
  assert.deepEqual(heaveCurve(HEAVE_S), { crouch: 0, lift: 0 });
  const { pose, bones, root, mesh } = await fixture();
  const geometry = mesh.geometry;
  const snapshot = () => bones.flatMap(b => [...b.position.toArray(), ...b.quaternion.toArray(), ...b.scale.toArray()]);
  const original = snapshot();
  for (const edge of ["mesa", "assento", "encosto"] as const) {
    let previous = bones.map(b => b.quaternion.clone());
    for (let frame = 0; frame <= 98; frame++) {
      const { crouch, lift } = heaveCurve(frame / 60);
      pose.apply(crouch, lift, edge);
      for (let i = 0; i < bones.length; i++) {
        const q = bones[i].quaternion;
        assert.ok(q.angleTo(previous[i]) < .45, edge + " " + bones[i].name + " at " + frame);
        previous[i].copy(q);
      }
      pose.restore();
      assert.deepEqual(snapshot(), original);
      assert.equal(root.position.lengthSq(), 0);
      assert.equal(mesh.geometry, geometry);
    }
  }
});

// Near surfaces of the three supports in the actor's facing frame.
// The nearest plank stops 2 mm short of its nominal half depth.
const box = (x: number, y: number, z: number, width: number, height: number, depth: number) =>
  new THREE.Box3().setFromCenterAndSize(new THREE.Vector3(x, y, z), new THREE.Vector3(width, height, depth));
const grip: Record<HeaveEdge, THREE.Box3> = {
  mesa: box(0, TABLE.height - TABLE.top / 2, -.442 - .1266667, TABLE.length - .012, TABLE.top, .2533334),
  assento: box(0, CHAIR.seat - .02, -.44 - CHAIR.depth / 2, CHAIR.width, .04, CHAIR.depth),
  encosto: box(0, CHAIR.back - .07, -.47, CHAIR.width - .08, .09, .024),
};

test("both real hands reach each edge with both sandals still on the court", native, async () => {
  const { actor, pose, root, mesh, bones } = await fixture();
  const skin = mesh.geometry.attributes.skinIndex;
  const groups = Array.from({ length: skin.count }, (_, i) => bones[skin.getX(i)].name);
  const point = new THREE.Vector3(), surface = new THREE.Matrix4();
  for (const edge of ["mesa", "assento", "encosto"] as const) {
    for (const yaw of [-1.38, 2.35]) {
      root.rotation.y = yaw;
      root.position.set(-8.4, 0, 12);
      surface.makeRotationY(yaw).setPosition(root.position).invert();
      actor.update(0, 1 / 60);
      pose.apply(1, 0, edge);
      root.position.y = -pose.drop;
      root.updateMatrixWorld(true);
      const hands = [1, 1], feet = [1, 1];
      for (let i = 0; i < groups.length; i++) {
        const group = groups[i], side = group.includes("Left") ? 0 : 1;
        if (!/Hand|Foot|Toe/.test(group)) continue;
        mesh.getVertexPosition(i, point).applyMatrix4(mesh.matrixWorld).applyMatrix4(surface);
        if (group.includes("Hand")) hands[side] = Math.min(hands[side], grip[edge].distanceToPoint(point));
        else feet[side] = Math.min(feet[side], point.y);
      }
      assert.ok(hands.every(d => d > 0 && d < .005), edge + " hand gaps " + hands);
      assert.ok(feet.every(y => y > -.003 && y < .006), edge + " soles " + feet);
      pose.restore();
    }
  }
});
