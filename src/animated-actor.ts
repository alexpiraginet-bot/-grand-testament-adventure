import type {BoardingPath} from './boarding-feet.ts';
import * as THREE from 'three/webgpu';
import { createHeroPosture } from './hero-posture.ts';
import {restoreHandling} from './handwork-pose.ts';
import {footPlacement,type SupportHeight} from './foot-placement.ts';

/** A held neutral pose derived from the complete supplied walk cycle.
 * This is explicitly not a separately authored idle animation. */
export function standingPose(walk: THREE.AnimationClip): THREE.AnimationClip {
  const tracks = walk.tracks.map(track => {
    const sample = (track as THREE.KeyframeTrack & { createInterpolant(result: Float32Array): THREE.Interpolant })
      .createInterpolant(new Float32Array(track.getValueSize()));
    let value = Array.from(sample.evaluate(0));
    for (let i=1;i<24;i++) {
      const next = Array.from(sample.evaluate(walk.duration*i/24));
      if (track.ValueTypeName === 'quaternion') {
        value = new THREE.Quaternion().fromArray(value).slerp(new THREE.Quaternion().fromArray(next),1/(i+1)).toArray();
      } else value=value.map((v,k)=>(v*i+next[k])/(i+1));
    }
    const result = track.clone();
    result.times = new Float32Array([0, 1]);
    result.values = new Float32Array([...value, ...value]);
    return result;
  });
  return new THREE.AnimationClip('standing-derived-from-walk', 1, tracks);
}

export function animatedActor(scene: THREE.Group, clips: THREE.AnimationClip[]) {
  const walk = clips.find(c => c.name.toLowerCase() === 'walk');
  if (!walk) throw new Error('Animated actor requires the reviewed walk clip');
  let bones = 0, skinnedMeshes = 0;
  scene.traverse(o => {
    if ((o as THREE.Bone).isBone) bones++;
    if ((o as THREE.Mesh).isMesh) {
      const mesh = o as THREE.Mesh;
      mesh.castShadow = mesh.receiveShadow = true;
    }
    if ((o as THREE.SkinnedMesh).isSkinnedMesh) {
      skinnedMeshes++;
      // The original GLB packs five attributes in 52 bytes per vertex.
      // The saddle updates positions, and reaching for an animal updates
      // skin weights. Split those two streams once, before any WebGPU pass
      // compiles a pipeline. Every pose then has the same stride and slots.
      const geometry = (o as THREE.SkinnedMesh).geometry;
      for (const name of ['position','skinWeight']) {
        const a = geometry.getAttribute(name);
        if (!a || !('data' in a) || !(a.array instanceof Float32Array) || a.normalized) continue;
        const packed = new Float32Array(a.count*a.itemSize);
        for (let i=0;i<a.count;i++) {
          for (let j=0;j<a.itemSize;j++) packed[i*a.itemSize+j]=a.getComponent(i,j);
        }
        geometry.setAttribute(name, new THREE.BufferAttribute(packed,a.itemSize));
      }
      // The only hero is always near the camera. Rest-pose bounds must not cull moving limbs.
      o.frustumCulled = false;
    }
  });
  if (!skinnedMeshes || !bones) throw new Error('Animated actor has no skin/skeleton');
  const root = new THREE.Group();
  const visual = new THREE.Group();
  visual.rotation.y = Math.PI; // delivered +Z -> gameplay -Z; bones and mesh turn together
  root.add(visual); visual.add(scene);
  const mixer = new THREE.AnimationMixer(scene);
  const walkAction = mixer.clipAction(walk).play();
  const idleAction = mixer.clipAction(standingPose(walk)).play();
  let weight = 0, load = 0;
  walkAction.setEffectiveWeight(0);
  idleAction.setEffectiveWeight(1);
  mixer.update(0);
  root.updateMatrixWorld(true);
  const standingOffset=-new THREE.Box3().setFromObject(root,true).min.y;
  visual.position.y=standingOffset;
  const posture=createHeroPosture(root,scene);
  let feet:ReturnType<typeof footPlacement>=null;
  return {
    root,
    get walkTime(){return walkAction.time;},
    // Calibrate once against the neutral, skinned pose before the first update.
    setGround(heightAt:SupportHeight,boarding?:()=>BoardingPath|undefined){
      if(!feet)feet=footPlacement(root,visual,scene,heightAt,boarding);
    },
    update(speed: number, dt: number, inviting=false, loaded=false) {
      if (dt <= 0) return;
      weight = THREE.MathUtils.damp(weight, speed > 0.06 ? 1 : 0, 12, dt);
      // Keep one load blend for cadence, reach, trunk and handwork release.
      load = THREE.MathUtils.damp(load,loaded?1:0,10,dt);
      walkAction.setEffectiveWeight(weight);
      idleAction.setEffectiveWeight(1 - weight);
      visual.position.y=standingOffset*(1-weight);
      walkAction.setEffectiveTimeScale(feet?feet.cadence(speed,load):THREE.MathUtils.clamp(speed / 2.5, 0.55, 2.1));
      restoreHandling(root);
      posture.restore();
      feet?.restore();
      mixer.update(dt);
      posture.apply(speed,dt,1-weight,inviting,feet?walkAction.time:null,load);
      feet?.apply(speed,dt,weight,walkAction.time,load);
    },
    diagnostics() {
      const box = new THREE.Box3().setFromObject(root, true);
      const skeleton: number[] = [];
      scene.traverse(o => { if ((o as THREE.Bone).isBone) skeleton.push(...o.quaternion.toArray()); });
      const pose=posture.diagnostics();
      return { bones, skinnedMeshes, clips: clips.map(c => c.name), walkTime: walkAction.time,
        walkWeight: weight, load, idle: 'derived-standing-pose', gestureWeight:pose.weight, gestureBones:pose.bones,
        posture:pose, feet:feet?.diagnostics()??null, bounds: { min: box.min.toArray(), max: box.max.toArray() }, skeleton };
    },
  };
}
