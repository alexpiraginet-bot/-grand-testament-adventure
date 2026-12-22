// The player character in the court: the same reviewed model, skeleton and walk clip as in Galilee
// (character-quality.ts), plus one procedural acting layer for turning a table over. Only joint rotations change;
// skin, bind pose and the delivered clip stay as they are.
import * as THREE from "three/webgpu";
import { GLTFLoader } from "three/addons/loaders/GLTFLoader.js";
import roster from "../data/tripo-assets.json" with { type: "json" };
import { requireHero } from "../character-quality.ts";
import { WINDUP_S } from "./missions.ts";

export async function loadHero(signal?: AbortSignal) {
  const spec = roster.assets.heroi;
  const response = await fetch(import.meta.env.BASE_URL + spec.file, { signal });
  if (!response.ok) throw new Error("O personagem principal não chegou. Confira a conexão e tente novamente.");
  const bytes = await response.arrayBuffer();
  const digest = Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256", bytes)), b => b.toString(16).padStart(2, "0")).join("");
  if (digest !== spec.sha256) throw new Error("O arquivo do personagem principal não confere com o revisado.");
  return requireHero(await new GLTFLoader().parseAsync(bytes, ""));
}

// Root-space arm directions, forearm supination and wrist-local rotations
// fitted to the two asymmetric hands of the reviewed hero. The seat has
// side grips at 46 cm. The back has a high rail and the table has a lip.
const holds = {
  mesa: { bend: 36, lean: 1,
    Left: { arm: [-0.5184, -0.8368, 0.1759], fore: [0.3322, -0.635, -0.6974],
      roll: -1.3069, wrist: [-0.1594, -0.489, -0.3071, 0.8007] },
    Right: { arm: [0.5883, -0.7535, 0.2934], fore: [-0.2826, -0.6842, -0.6723],
      roll: 1.3479, wrist: [0.3014, 0.3837, -0.1162, 0.8651] },
  },
  encosto: { bend: 21, lean: 0.73,
    Left: { arm: [-0.1655, -0.9861, 0.0124], fore: [0.5485, 0.2372, -0.8017],
      roll: 1.3528, wrist: [-0.174, 0.0087, 0.2823, 0.9434] },
    Right: { arm: [0.2419, -0.9645, 0.1062], fore: [-0.5453, 0.1935, -0.8156],
      roll: -1.6061, wrist: [0.0918, -0.1458, 0.3293, 0.9284] },
  },
  assento: { bend: 38, lean: 1.88,
    Left: { arm: [-0.5021, -0.8641, 0.0352], fore: [0.2323, -0.7648, -0.6009],
      roll: -0.6558, wrist: [0.1459, -0.3609, -0.1189, 0.9134] },
    Right: { arm: [0.6276, -0.7611, 0.1641], fore: [-0.234, -0.7264, -0.6462],
      roll: 0.4487, wrist: [-0.0995, 0.2174, -0.1375, 0.9612] },
  },
} as const;
export type HeaveEdge = keyof typeof holds;

const JOINTS = ["Spine", "Spine2", "Neck", "LeftArm", "LeftForeArm", "RightArm", "RightForeArm", "LeftHand", "RightHand",
  "LeftUpLeg", "LeftLeg", "LeftFoot", "RightUpLeg", "RightLeg", "RightFoot"] as const;
type Joint = typeof JOINTS[number];
const smooth = (x: number) => { const t = Math.max(0, Math.min(1, x)); return t * t * (3 - 2 * t); };

/** How bent (0..1) and how far through the heave (0..1) the body is, `t` seconds after the hands took hold. */
export function heaveCurve(t: number): { crouch: number; lift: number } {
  if (t < 0) return { crouch: 0, lift: 0 };
  if (t < WINDUP_S) return { crouch: smooth(t / (WINDUP_S * 0.82)), lift: 0 };
  const after = t - WINDUP_S;
  return { crouch: 1 - smooth(after / 0.34), lift: after < 0.24 ? smooth(after / 0.24) : 1 - smooth((after - 0.42) / 0.55) };
}
export const HEAVE_S = WINDUP_S + 1.0;

/** Bends the knees and back to take the edge with both hands, then straightens and throws the arms up and forward.
 * Root-local axes as in hero-posture.ts: +X is the character's right, -Z is forward, each limb points down its own +Y. */
export function createHeavePose(root: THREE.Group) {
  const bones = new Map<Joint, THREE.Bone>();
  for (const name of JOINTS) {
    const node = root.getObjectByName(`mixamorig${name}`) ?? root.getObjectByName(`mixamorig:${name}`);
    if ((node as THREE.Bone | undefined)?.isBone) bones.set(name, node as THREE.Bone);
  }
  const available = bones.size === JOINTS.length;
  const base = new Map(JOINTS.filter(n => bones.has(n)).map(n => [n, bones.get(n)!.quaternion.clone()] as const));
  const rootQ = new THREE.Quaternion(), parentQ = new THREE.Quaternion(), q = new THREE.Quaternion(), identity = new THREE.Quaternion();
  const Z = new THREE.Vector3(0, 0, 1);
  const axis = new THREE.Vector3(), from = new THREE.Vector3(), to = new THREE.Vector3(), X = new THREE.Vector3(1, 0, 0);
  let applied = false, drop = 0;
  const rotate = (name: Joint, around: THREE.Vector3, degrees: number) => {
    const bone = bones.get(name)!;
    bone.parent!.updateWorldMatrix(true, false);            // the joints above may have just been turned
    bone.parent!.getWorldQuaternion(parentQ).invert();
    axis.copy(around).applyQuaternion(rootQ).applyQuaternion(parentQ).normalize();
    bone.quaternion.premultiply(q.setFromAxisAngle(axis, THREE.MathUtils.degToRad(degrees))).normalize();
  };
  const aim = (name: Joint, x: number, y: number, z: number, amount: number) => {
    const bone = bones.get(name)!;
    bone.parent!.updateWorldMatrix(true, false);
    bone.parent!.getWorldQuaternion(parentQ).invert();
    from.set(0, 1, 0).applyQuaternion(bone.quaternion).normalize();
    to.set(x, y, z).normalize().applyQuaternion(rootQ).applyQuaternion(parentQ);
    bone.quaternion.premultiply(q.setFromUnitVectors(from, to).slerp(identity, 1 - amount)).normalize();
  };
  return {
    available,
    /** How far the hips have come down, metres: the caller lowers the character by this so the feet stay on the floor. */
    get drop() { return drop; },
    /** Call before the actor's own update: puts back what the mixer left, so nothing accumulates. */
    restore() { if (applied) { for (const [name, value] of base) bones.get(name)!.quaternion.copy(value); applied = false; } },
    /** Call after the actor's own update. */
    apply(crouch: number, lift: number, edge: HeaveEdge = "mesa") {
      drop = 0;
      if (!available) return;
      for (const [name, value] of base) value.copy(bones.get(name)!.quaternion);
      const amount = Math.min(1, crouch + lift);
      if (amount < 0.002) return;
      applied = true;
      root.updateWorldMatrix(true, false);
      root.getWorldQuaternion(rootQ);
      const hold = holds[edge], bend = hold.bend * crouch;
      // These thighs and shins have a combined height of .811 m and
      // opposite depth offsets totalling .187 m in the neutral pose.
      for (const side of ["Left", "Right"] as const) {
        const turn = bend * (side === "Left" ? 1.012 : .988);
        rotate(`${side}UpLeg`, X, turn); rotate(`${side}Leg`, X, -2 * turn); rotate(`${side}Foot`, X, turn);
      }
      const rad = THREE.MathUtils.degToRad(bend), lean = hold.lean * crouch;
      drop = .811 * (1 - Math.cos(rad)) + .187 * Math.sin(rad);
      rotate("Spine", X, -(26 * lean - 9 * lift));
      rotate("Spine2", X, -(13 * lean - 9 * lift));
      rotate("Neck", X, 17 * lean - 5 * lift);
      // hands low on the edge, then up and forward with it
      const m = (a: number, b: number) => a + (b - a) * lift;
      for (const s of [-1, 1]) {
        const side = s > 0 ? "Right" : "Left";
        const { arm, fore, roll, wrist } = hold[side];
        aim(`${side}Arm`, m(arm[0], s * .24), m(arm[1], edge === "assento" ? -.20 : .09), m(arm[2], -.95), amount);
        aim(`${side}ForeArm`, m(fore[0], s * .06), m(fore[1], edge === "assento" ? .2 : .4), m(fore[2], -.9), amount);
        const grasp = amount * (1 - lift);
        bones.get(`${side}ForeArm`)!.rotateY(roll * grasp);
        bones.get(`${side}Hand`)!.quaternion.slerp(q.fromArray(wrist).normalize(), grasp);
        // Clear the rail from above and the seat from its sides. Soften
        // the last few degrees without delaying release on the first
        // physics step. Peak angles are 30 and 25 degrees respectively.
        const arc = grasp * grasp * (1 - grasp) ** .64;
        if (edge === "encosto") rotate(`${side}ForeArm`, X, 128 * arc);
        if (edge === "assento") rotate(`${side}Arm`, Z, s * 134 * arc * grasp);
      }
    },
  };
}
