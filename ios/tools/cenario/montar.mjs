// Assembles Capernaum with the original modules, in the order of src/main.ts, and records everything they can draw.
import {readFileSync} from 'node:fs';
import {THREE, root} from './gancho.mjs';

const load = name => import(new URL('src/' + name, root).href);
const json = path => JSON.parse(readFileSync(new URL(path, root)));

export async function assemble() {
  const {Terrain, decodeHeights} = await load('terrain.ts');
  const terrain = new Terrain(json('public/world/cafarnaum.json'), decodeHeights(json('public/world/cafarnaum-heights.json')));
  const world = await load('world.ts'), {missionRoutes} = await load('world-layout.ts');
  const maps = await (await load('facade-materials.ts')).loadFacadeMaterials(false, new AbortController().signal);
  const roads = (await load('galilee-roads.ts')).galileeRoads(terrain), keep = missionRoutes(terrain);
  const cap = terrain.meta.places?.find(p => p.id === 'Capernaum') ?? {x: 0, z: 0};
  const town = world.houses(terrain, cap.x, cap.z, keep, {}, maps, false, roads);
  const shore = new THREE.Scene();
  const harbor = (await load('harbor.ts')).setupHarbor(shore, terrain, maps, false, undefined);
  const life = new ((await load('household.ts')).Household)(town.physics);
  const contents = (await load('village-furnishings.ts')).furnishings(town.homes, life, maps, false);
  const market = (await load('market-scene.ts')).marketScene(town.market, maps, false);
  const quarter = (await load('quarter.ts')).quarter(terrain, town.homes, town.market, maps, false, town.boxes);
  const roofs = (await load('roof-life.ts')).roofLife(town.homes, maps, false);
  const ladders = (await load('roof-ladder-art.ts')).roofLadderArt(
    (await load('roof-access.ts')).roofLadders(town.homes, town.physics), maps, false);
  const lanes = [...roads, ...town.towns.flatMap(t => t.streets)];
  const props = world.props(terrain, keep, 1, {}, [...town.boxes, ...town.thresholds, ...harbor.obstacles], lanes);
  const site = {routes: keep, obstacles: [...town.boxes, ...harbor.obstacles], doors: town.thresholds,
    trees: props.userData.treeSpots, low: false, ultra: true};
  const cover = (await load('ground-cover-shapes.ts')).groundShape, {createCoverField} = await load('ground-cover-layout.ts');
  const soil = (await load('ground-village.ts')).villageFloor(keep, false), {VILLAGE_FLOOR} = await load('ground-village.ts');
  soil.bindVillage(town.boxes, town.thresholds, props.userData.treeSpots);
  const strand = (await load('fishing-shore.ts')).fishingShore(terrain, maps, site);
  await Promise.all([props.userData.ready, contents.ready].filter(Boolean));
  return {terrain, town, market: town.market, props, harbor, site, cover, createCoverField, soil: {map: soil.map, ...VILLAGE_FLOOR}, parts: {
    casas: {root: town.group, at: p => town.sync(p)},
    porto: {root: shore, at: p => harbor.update(0, p)},
    interior: {root: contents.group, at: p => contents.update(p, 0)},
    feira: {root: market.group, at: p => market.update(p, null, 0)},
    bairro: {root: quarter.group, at: p => quarter.update(p, 0, 'morning')},
    telhados: {root: roofs.group, at: p => roofs.update(p, 0)},
    escadas: {root: ladders.group, at: p => ladders.update(p)},
    plantas: {root: props, at: p => props.userData.update(p.x, p.z, 0)},
    praia: {root: strand.group, at: p => strand.update(p.x, p.z, 0)},
  }};
}

const sample = g => {
  const a = g.attributes.position.array;
  let h = a.length;
  for (let i = 0; i < a.length; i += Math.max(1, a.length >> 6)) h = (h * 31 + a[i]) % 1e12;
  return h;
};

/** Visits the houses and stalls (and a grid, for the parts seen from afar), asking the part what it shows there. */
export function record({town, market, parts}, part) {
  const {root: group, at} = parts[part], away = {x: 9e4, z: 9e4}, m = new THREE.Matrix4(), box = new THREE.Box3(), centre = new THREE.Vector3();
  const spots = [...town.homes.map(h => ({x: h.plan.x, z: h.plan.z})), ...market.map(s => ({x: s.x, z: s.z}))];
  if (part === 'plantas' || part === 'porto' || part === 'praia') {
    const x = spots.map(p => p.x), z = spots.map(p => p.z);
    for (let i = Math.min(...x) - 90; i < Math.max(...x) + 90; i += 24)
      for (let j = Math.min(...z) - 90; j < Math.max(...z) + 90; j += 24) spots.push({x: i, z: j});
  }
  const seen = new Map();
  for (const p of spots) {
    at(away); at(p);
    group.updateMatrixWorld();
    group.traverseVisible(o => {
      if (!o.isMesh || !o.geometry.attributes.position.count) return;
      // House sectors are rebuilt as the player walks, so the content identifies them.
      const id = o.isInstancedMesh ? o.uuid : o.name + o.material.uuid + sample(o.geometry);
      let e = seen.get(id);
      if (!e) {
        box.setFromBufferAttribute(o.geometry.attributes.position).applyMatrix4(o.matrixWorld).getCenter(centre);
        seen.set(id, e = {part, name: o.name || o.parent?.name || '', object: o, world: o.matrixWorld.clone(), items: new Map(), near: Infinity, far: 0,
          visits: 0, x: centre.x, z: centre.z});
      }
      if (!o.isInstancedMesh) {
        const d = Math.hypot(e.x - p.x, e.z - p.z);
        e.visits++; e.near = Math.min(e.near, d); e.far = Math.max(e.far, d);
        return;
      }
      for (let i = 0; i < o.count; i++) {
        const a = o.instanceMatrix.array.subarray(i * 16, i * 16 + 16), c = o.instanceColor?.array.subarray(i * 3, i * 3 + 3);
        const key = c ? a.join() + '|' + c.join() : a.join();
        let item = e.items.get(key);
        if (!item) e.items.set(key, item = {matrix: m.fromArray(a).premultiply(o.matrixWorld).toArray(), color: c ? [...c] : [1, 1, 1]});
        const d = Math.hypot(item.matrix[12] - p.x, item.matrix[14] - p.z);
        e.near = Math.min(e.near, d); e.far = Math.max(e.far, d);
      }
    });
  }
  for (const e of seen.values()) if (e.visits === spots.length) { e.near = 0; e.far = Infinity; }
  return [...seen.values()];
}
