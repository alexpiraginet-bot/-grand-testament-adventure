// What stands around the lake outside the towns, built with the original modules: one shape of every tree, stone and crop, and
// the yards, piers and boats of the four landings. For ios/tools/assar-galileia.mjs.
import {accessTrails} from '../../../src/galilee-access.ts';
import {pierPlans} from '../../../src/lake-voyage-ports.ts';
import {quayLayout} from '../../../src/lake-quay-layout.ts';
import {roads, terrain, towns} from '../gerar-galileia.mjs';
import {rigging} from './barcos.mjs';
import {THREE, root} from './gancho.mjs';

const load = name => import(new URL('src/' + name, root).href), away = {x: 9e4, z: 9e4};

/** Name of the chunk and mesh, for each kind and tier of `GalileeGrove`. The crown of a tree is a chunk of its own. */
export async function plants() {
  const scene = new THREE.Scene(), core = new THREE.Group(), village = (await load('grove.ts')).grove(terrain, [], [], false);
  // The region borrows materials and close shapes from the grove of the village, as in the game.
  core.add(...village.pools);
  core.userData.treeBlocked = () => false;
  scene.add(core);
  const grove = (await load('galilee-grove.ts')).galileeGrove(scene, terrain, roads, [], false);
  await Promise.all([village.ready, grove.ready]);
  const found = [];
  scene.traverse(o => {
    const [, kind, tier, part] = /^galilee-(\w+)-(\d)-(\d)$/.exec(o.name) ?? [];
    if (!kind) return;
    // The ears glow a little through the light, as leaves do.
    if (kind === 'grain') o.material.name = 'ear-leaf';
    found.push([`Bosque / ${kind} ${tier}${part === '1' ? ' copa' : ''}`, o]);
  });
  return found;
}

/** The four landings: what never moves, with the distances at which it is seen, and the shapes that the app places. */
export async function landings(maps, physics) {
  const {harborMaterials} = await load('harbor-mesh.ts'), {quayMaterials, quayScene} = await load('lake-quay-scene.ts'), {windlass} = await load('lake-quay-yard.ts');
  const {voyageRig} = await load('lake-voyage-rig.ts'), {boatGeometry} = await load('harbor-fleet.ts'), {regionalBoatId, regionalBoatPlan} = await load('regional-boat.ts');
  const blocked = (x, z) => physics.blocked(x, z), ports = pierPlans(terrain, blocked, .475 * .93), lanes = [...roads, ...accessTrails(), ...towns.flatMap(t => t.streets)];
  const mats = harborMaterials(maps, false), {skin} = quayMaterials(mats, false, maps), fixed = [], placed = [];
  const place = (name, object) => placed.push([name, object]);

  const water = new THREE.Group(), pilot = {port: null, phase: 'free', onPier: false, elapsed: 0, hoist: 0, windHeel: 0}, rig = voyageRig(water, mats, false, ports);
  ports.forEach((port, i) => {
    const q = quayLayout(terrain, port, lanes, blocked), land = new THREE.Group(), lift = windlass(), scene = quayScene(land, q, lift, mats, skin, false, {}), spot = {x: q.x, z: q.z};
    const layer = name => land.getObjectByName(name);
    for (let k = 0; k < 4000 && !(layer('Oficinas da margem') && layer('Perfil das oficinas')); k++) scene.update(0, spot, 0);
    if (!layer('Oficinas da margem')) throw Error('O pátio não ficou pronto: ' + port.site.label);
    land.updateMatrixWorld(true);
    for (const [name, near, far] of [['Oficinas da margem', 0, 148], ['Perfil das oficinas', 148, 413]]) for (const o of layer(name).children) {
      const {position: p, sway} = o.geometry.attributes;
      // Two shapes of the wind in the original; here the reach of the leaf, and the shader of the app moves it.
      if (o.geometry.morphAttributes.position && !sway)
        o.geometry.setAttribute('sway', new THREE.Float32BufferAttribute(Array.from({length: p.count}, (_, k) => .104 * THREE.MathUtils.smoothstep(p.getY(k), 1.5, 7.1)), 1));
      fixed.push({name: 'Cais / ' + o.name, object: o, near, far, at: spot});
    }
    if (q.pieces[0].kind === 'hoist') {
      const crane = layer('Guincho de carga'), own = {'Cesto suspenso': 'cesto', 'Estropos e carga': 'estropos', 'Figos do pomar': 'figos'};
      for (const [name, short] of Object.entries(own)) if (crane.getObjectByName(name)) place(`Cais / carga ${i} ${short}`, crane.getObjectByName(name));
      if (!i) { place('Cais / cabo', crane.getObjectByName('Cabo do guincho')); place('Cais / manivela', crane.getObjectByName('Manivela com tambor')); }
    }
    const id = regionalBoatId(port), plan = regionalBoatPlan(port);
    for (const [detail, range] of [[true, 'perto'], [false, 'longe']]) for (const o of boatGeometry(plan, mats, detail, 379 + id - 41).children)
      /Velame/.test(o.name) ? place(`Cais / barca ${id} ${range} vela`, o) : place(`Cais / barca ${id} ${range} mastro`, rigging(o, plan, detail));

    rig.update(port.site, pilot, {...port.site, y: 0, roll: 0, yaw: 0, pitch: 0}, 0);
    const dock = water.getObjectByName(port.site.label);
    water.updateMatrixWorld(true);
    fixed.push({name: 'Cais / Estacas, cordas e tábuas', object: dock.getObjectByName('Estacas, cordas e tábuas'), near: 0, far: 363, at: spot});
    const warps = dock.getObjectByName('Amarras');
    place('Cais / amarras ' + i, new THREE.Mesh(warps.geometry.clone().applyMatrix4(warps.matrixWorld), warps.material));
    if (!i) for (const name of ['Travessa articulada', 'Mastro e estais', 'Verga']) place('Cais / ' + {T: 'prancha', M: 'mastro', V: 'verga'}[name[0]], water.getObjectByName(name));
  });
  rig.update(away, pilot, {...away, y: 0, roll: 0, yaw: 0, pitch: 0}, 0);
  return {fixed, placed, linen: mats.fabric};
}
