// The player character in the court: the same reviewed model, skeleton and walk clip as in Galilee
// (character-quality.ts), plus one procedural acting layer for turning a table over. Only joint rotations change;
// skin, bind pose and the delivered clip stay as they are.
import * as THREE from "three/webgpu";
import { GLTFLoader } from "three/addons/loaders/GLTFLoader.js";
import roster from "../data/tripo-assets.json";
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

const JOINTS = ["Spine", "Spine2", "Neck", "LeftArm", "LeftForeArm", "RightArm", "RightForeArm",
  "LeftUpLeg", "LeftLeg", "LeftFoot", "RightUpLeg", "RightLeg", "RightFoot"] as const;
type Joint = typeof JOINTS[number];
const smooth = (x: number) => { const t = Math.max(0, Math.min(1, x)); return t * t * (3 - 2 * t); };

/** How bent (0..1) and how far through the heave (0..1) the body is, `t` seconds after the hands took hold. */
export function heaveCurve(t: number): { crouch: number; lift: number } {
  if (t < 0) return { crouch: 0, lift: 0 };
  if (t < WINDUP_S) return { crouch: smooth(t / (WINDUP_S * 0.7)), lift: 0 };
  const after = t - WINDUP_S;
  return { crouch: 1 - smooth(after / 0.34), lift: after < 0.2 ? smooth(after / 0.2) : 1 - smooth((after - 0.42) / 0.55) };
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
    apply(crouch: number, lift: number) {
      drop = 0;
      if (!available) return;
      for (const [name, value] of base) value.copy(bones.get(name)!.quaternion);
      const amount = Math.max(crouch, lift);
      if (amount < 0.002) return;
      applied = true;
      root.updateWorldMatrix(true, false);
      root.getWorldQuaternion(rootQ);
      const bend = 36 * crouch;
      for (const side of ["Left", "Right"] as const) {
        rotate(`${side}UpLeg`, X, bend); rotate(`${side}Leg`, X, -2 * bend); rotate(`${side}Foot`, X, bend);
      }
      drop = 0.86 * (1 - Math.cos(THREE.MathUtils.degToRad(bend)));
      rotate("Spine", X, -(26 * crouch - 9 * lift));
      rotate("Spine2", X, -(13 * crouch - 9 * lift));
      rotate("Neck", X, 17 * crouch - 5 * lift);
      // hands low on the edge, then up and forward with it
      const m = (a: number, b: number) => a + (b - a) * lift;
      for (const s of [-1, 1]) {
        const side = s > 0 ? "Right" : "Left";
        aim(`${side}Arm`, s * m(0.2, 0.24), m(-0.6, 0.2), m(-0.78, -0.95), amount);
        aim(`${side}ForeArm`, s * m(0.02, 0.06), m(-0.22, 0.42), m(-0.97, -0.9), amount);
      }
    },
  };
}
