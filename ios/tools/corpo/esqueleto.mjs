// A made-up person for the pose references: 65 joints with the names of Mixamo, plausible lengths, slightly twisted axes, two
// scaled and turned nodes above the hips as exporters write them, sandals of a few points and a walk of a few keys. No number
// here comes from the hero of the game, whose mesh is private.
import {THREE} from '../cenario/gancho.mjs';
import {rng} from '../../../src/world-layout.ts';

const V = (x, y, z) => new THREE.Vector3(x, y, z), Q = () => new THREE.Quaternion();
const fixed = (v, n = 6) => +(+v).toFixed(n) + 0;

/** Joint, parent, place in metres. The figure looks towards +z, so its left is +x. */
function joints() {
  const list = [['Hips', null, V(0, .951, .004)], ['Spine', 'Hips', V(0, 1.043, -.006)], ['Spine1', 'Spine', V(0, 1.148, -.016)], ['Spine2', 'Spine1', V(0, 1.267, -.015)],
    ['Neck', 'Spine2', V(0, 1.414, -.006)], ['Head', 'Neck', V(0, 1.503, .013)], ['HeadTop_End', 'Head', V(0, 1.716, .034)]];
  for (const [side, s] of [['Left', 1], ['Right', -1]]) {
    const add = (name, parent, p) => list.push([side + name, parent, p]), arm = V(s * .171, 1.366, -.019);
    const elbow = arm.clone().addScaledVector(V(s * .21, -.972, .06).normalize(), .277), wrist = elbow.clone().addScaledVector(V(s * .11, -.955, .26).normalize(), .238);
    add('Shoulder', 'Spine2', V(s * .052, 1.377, -.004)); add('Arm', side + 'Shoulder', arm); add('ForeArm', side + 'Arm', elbow); add('Hand', side + 'ForeArm', wrist);
    const down = V(s * .05, -.98, .19).normalize(), front = V(s * -.05, .19, .98).normalize();
    [['Index', .031, .088, .036], ['Middle', .009, .092, .040], ['Ring', -.013, .087, .037], ['Pinky', -.034, .078, .029]].forEach(([name, z, y, link]) => {
      for (let i = 0; i < 4; i++) add(`Hand${name}${i + 1}`, i ? `${side}Hand${name}${i}` : side + 'Hand', wrist.clone().addScaledVector(front, z).addScaledVector(down, y + link * i * (1 - .09 * i)));
    });
    for (let i = 0; i < 4; i++) add(`HandThumb${i + 1}`, i ? `${side}HandThumb${i}` : side + 'Hand', wrist.clone().addScaledVector(front, .026 + .021 * i).addScaledVector(down, .025 + .026 * i));
    add('UpLeg', 'Hips', V(s * .091, .921, .002)); add('Leg', side + 'UpLeg', V(s * .098, .512, .013)); add('Foot', side + 'Leg', V(s * .103, .101, -.022));
    add('ToeBase', side + 'Foot', V(s * .121, .050, .109)); add('Toe_End', side + 'ToeBase', V(s * .127, .047, .183));
  }
  return list;
}

/** Rest nodes: `parent` is an index or -1, turn is x, y, z, w. */
function nodes() {
  const random = rng(8123), list = joints(), at = new Map(list.map(([name, , p]) => [name, p]));
  const out = [{name: 'Figure_Meters', parent: -1, position: [0, 0, 0], turn: [-Math.SQRT1_2, 0, 0, Math.SQRT1_2].map(v => fixed(v, 9)), scale: .0123},
    {name: 'Armature', parent: 0, position: [.4, -.3, .2], turn: Q().setFromEuler(new THREE.Euler(.31, -.07, .12)).toArray().map(v => fixed(v, 9)), scale: 1.07}];
  const world = out.map(() => null), place = new Map();
  const locate = i => {
    const n = out[i], q = Q().fromArray(n.turn).normalize(), p = V(...n.position);
    const up = n.parent < 0 ? {p: V(0, 0, 0), q: Q(), s: 1} : world[n.parent];
    world[i] = {p: p.multiplyScalar(up.s).applyQuaternion(up.q).add(up.p), q: up.q.clone().multiply(q), s: up.s * n.scale};
  };
  locate(0); locate(1);
  for (const [name, parent, p] of list) {
    const next = list.find(([n, up]) => up === name && !/(Shoulder|UpLeg|Thumb1|Index1)$/.test(n)), y = (next ? at.get(next[0]).clone().sub(p) : V(0, 1, .1)).normalize();
    // Nobody rigs a joint exactly on its axis.
    y.add(V(random() - .5, random() - .5, random() - .5).multiplyScalar(.012)).normalize();
    const x = y.clone().cross(Math.abs(y.z) > .8 ? V(0, 1, 0) : V(0, 0, 1)).normalize(), z = x.clone().cross(y);
    const q = Q().setFromRotationMatrix(new THREE.Matrix4().makeBasis(x, y, z)).multiply(Q().setFromAxisAngle(V(0, 1, 0), (random() - .5) * .3));
    const up = parent === null ? 1 : place.get(parent), above = world[up], back = above.q.clone().invert();
    place.set(name, out.length);
    out.push({name: 'mixamorig:' + name, parent: up, position: p.clone().sub(above.p).applyQuaternion(back).divideScalar(above.s).toArray().map(v => fixed(v, 5)),
      turn: back.multiply(q).toArray().map(v => fixed(v, 7)), scale: 1});
    locate(out.length - 1);
  }
  return out;
}

/** Keys of a walk with two strides: [joint, path, times, values]. */
function walk(list) {
  const duration = 7 / 3, steps = 12, times = Array.from({length: steps + 1}, (_, i) => fixed(duration * i / steps, 5));
  const swings = [['Hips', 'y', .06, .4], ['Spine', 'y', .05, 3.4], ['Spine2', 'y', .06, 3.6], ['Neck', 'y', .04, .3], ['LeftUpLeg', 'x', .42, 0], ['RightUpLeg', 'x', .42, Math.PI],
    ['LeftLeg', 'x', .33, 1.9], ['RightLeg', 'x', .33, 1.9 + Math.PI], ['LeftFoot', 'x', .21, .6], ['RightFoot', 'x', .21, .6 + Math.PI], ['LeftToeBase', 'x', .11, 2.2],
    ['LeftArm', 'x', .30, Math.PI], ['RightArm', 'x', .30, 0], ['LeftForeArm', 'x', .16, 2.7], ['RightForeArm', 'x', .16, -.4], ['RightHand', 'z', .07, 1.1]];
  const axis = {x: V(1, 0, 0), y: V(0, 1, 0), z: V(0, 0, 1)}, index = name => list.findIndex(n => n.name === 'mixamorig:' + name), hips = index('Hips');
  const tracks = swings.map(([name, a, amount, phase]) => {
    const i = index(name), rest = Q().fromArray(list[i].turn).normalize();
    return [i, 'rotation', times, times.flatMap((_, k) => rest.clone().multiply(Q().setFromAxisAngle(axis[a], amount * Math.sin(4 * Math.PI * k / steps + phase))).toArray().map(v => fixed(v, 6)))];
  });
  const bob = times.flatMap((_, k) => list[hips].position.map((v, a) => fixed(v + 1.3 * Math.sin(8 * Math.PI * k / steps + a) - (a === 1 ? .6 : 0), 4)));
  return [...tracks, [hips, 'translation', times, bob]];
}

/** The points of both sandals in metres with their joints and weights. */
function soles(list) {
  const random = rng(517), index = name => list.findIndex(n => n.name === 'mixamorig:' + name), out = [];
  for (const [side, s] of [['Left', 1], ['Right', -1]]) {
    const foot = index(side + 'Foot'), toe = index(side + 'ToeBase'), shin = index(side + 'Leg');
    const put = (x, y, z) => {
      const ahead = THREE.MathUtils.smoothstep(z, .055, .135), calf = z < -.055 ? .17 : 0;
      out.push({at: [s * .108 + x, y, z].map(v => fixed(v, 4)), parts: [[foot, fixed((1 - ahead) * (1 - calf), 3)], [toe, fixed(ahead * (1 - calf), 3)], [shin, calf]].filter(p => p[1] > 0)});
    };
    for (let i = 0; i < 9; i++) for (let j = 0; j < 4; j++) {
      const u = i / 8, wide = .031 + .017 * Math.sin(Math.PI * Math.min(1, .15 + u));
      put(wide * (j / 1.5 - 1) + .002 * random(), .001 + .004 * random() + .009 * Math.max(0, u - .8) * 5, -.074 + .262 * u + .003 * random());
    }
    for (let k = 0; k < 14; k++) { const a = 2 * Math.PI * k / 14; put(.046 * Math.sin(a), .021 + .018 * random(), .057 + .136 * Math.cos(a)); }
  }
  return out;
}

export function person() {
  const list = nodes(), tracks = walk(list), sandals = soles(list);
  const made = list.map(n => {
    const o = n.name.startsWith('mixamorig') ? new THREE.Bone() : new THREE.Group();
    // As GLTFLoader names them.
    o.name = n.name.replace(':', '');
    o.position.fromArray(n.position); o.quaternion.fromArray(n.turn).normalize(); o.scale.setScalar(n.scale);
    return o;
  });
  const scene = new THREE.Group();
  list.forEach((n, i) => (n.parent < 0 ? scene : made[n.parent]).add(made[i]));
  scene.updateMatrixWorld(true);
  const bones = made.filter(o => o.isBone), skeleton = new THREE.Skeleton(bones);
  // The layers for the reviewed hero ask for his number of vertices. Those that are no sandal hang inside the trunk.
  const count = 13003, position = new Float32Array(count * 3), index = new Uint16Array(count * 4), weight = new Float32Array(count * 4), inside = made[list.findIndex(n => n.name === 'mixamorig:Spine1')].getWorldPosition(V());
  for (let i = 0; i < count; i++) {
    const v = sandals[i];
    position.set(v ? v.at : inside.toArray(), i * 3);
    (v ? v.parts : [[list.findIndex(n => n.name === 'mixamorig:Spine1'), 1]]).forEach(([j, w], k) => { index[i * 4 + k] = bones.indexOf(made[j]); weight[i * 4 + k] = w; });
  }
  const geometry = new THREE.BufferGeometry();
  geometry.setAttribute('position', new THREE.BufferAttribute(position, 3));
  geometry.setAttribute('skinIndex', new THREE.BufferAttribute(index, 4));
  geometry.setAttribute('skinWeight', new THREE.BufferAttribute(weight, 4));
  geometry.setIndex(new THREE.BufferAttribute(new Uint16Array(17481 * 3), 1));
  const mesh = new THREE.SkinnedMesh(geometry, new THREE.MeshStandardMaterial());
  made[0].add(mesh);
  scene.updateMatrixWorld(true);
  mesh.bind(skeleton, new THREE.Matrix4());
  mesh.normalizeSkinWeights();
  const clip = new THREE.AnimationClip('walk', -1, tracks.map(([i, path, times, values]) => path === 'rotation'
    ? new THREE.QuaternionKeyframeTrack(made[i].name + '.quaternion', times, values) : new THREE.VectorKeyframeTrack(made[i].name + '.position', times, values)));
  const bound = sandals.map(v => v.parts.flatMap(([j, w]) => [j, w, ...V(...v.at).applyMatrix4(skeleton.boneInverses[bones.indexOf(made[j])]).toArray().map(p => fixed(p, 5))]));
  return {scene, clip, bones, made, fixture: {nodes: list.map(n => [n.name, n.parent, ...n.position, ...n.turn, n.scale]), tracks, soles: bound}};
}
