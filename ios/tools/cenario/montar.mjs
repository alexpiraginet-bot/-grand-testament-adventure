// Assembles Capernaum with the original modules, in the order of src/main.ts, and records everything they can draw.
import {readFileSync} from 'node:fs';
import {THREE, root} from './gancho.mjs';
import {AT_THE_WELL, well} from './poco.mjs';
import {animalFood} from './animais.mjs';
import {fairground} from './feira.mjs';
import {inTheWind} from './telhados.mjs';

const load = name => import(new URL('src/' + name, root).href);
const {rigging} = await import('./barcos.mjs');
const FLEET = await load('harbor-fleet.ts');
const json = path => JSON.parse(readFileSync(new URL(path, root)));

/**
 * A dry-stone wall with the measures of the private model, which this public file cannot contain. The model decides where
 * the walls and then the stalls fit, so without it the town would not be the one of the web version.
 */
async function wall(maps) {
  const {rng} = await load('world-layout.ts'), {mergeGeometries} = await import('three/addons/utils/BufferGeometryUtils.js');
  const {min, max} = json('src/data/tripo-assets.json').assets['muro-pedra'].bounds, r = rng(90), stones = [], c = new THREE.Color();
  const put = (x0, x1, y0, y1, depth) => {
    const w = x1 - x0, h = y1 - y0, g = new THREE.BoxGeometry(w, h, depth, 2, 2, 2), p = g.attributes.position, uv = g.attributes.uv, at = [r() * 3, r() * 3];
    for (let i = 0; i < p.count; i++) {
      // Edges and corners worn round, a little differently on each stone.
      const e = [p.getX(i) / w * 2, p.getY(i) / h * 2, p.getZ(i) / depth * 2], edges = e.filter(v => Math.abs(v) > .9).length, k = [1, 1.012, .95, .86][edges];
      const [x, y, z] = [p.getX(i) * k, p.getY(i) * k, p.getZ(i) * k];
      uv.setXY(i, (Math.abs(e[0]) > .9 && edges === 1 ? z : x) / 1.4 + at[0], (Math.abs(e[1]) > .9 && edges === 1 ? z : y) / 1.4 + at[1]);
      p.setXYZ(i, x, y, z);
    }
    g.rotateY((r() - .5) * .09).rotateZ((r() - .5) * .05).translate((x0 + x1) / 2, (y0 + y1) / 2, 0);
    g.computeVertexNormals();
    c.setHSL(.075 + r() * .03, .06 + r() * .08, .4 + r() * .2);
    g.setAttribute('color', new THREE.Float32BufferAttribute(Array.from({length: p.count}, () => [c.r, c.g, c.b]).flat(), 3));
    stones.push(g);
  };
  for (let y = min[1], row = 0; y < max[1] - .05; row++) {
    const top = max[1] - y < .3 ? max[1] : y + .17 + r() * .08;
    for (let x = min[0]; x < max[0] - .02;) {
      const next = max[0] - x < .5 ? max[0] : x + .24 + r() * .3;
      put(x, next, y, top, (max[2] - min[2]) * (.98 - row * .045 - r() * .06));
      x = next;
    }
    y = top;
  }
  const mesh = new THREE.Mesh(mergeGeometries(stones), new THREE.MeshStandardMaterial({name: 'Muro de pedra seca', roughness: .95, vertexColors: true, ...maps.stone}));
  // The layout reads the box, so it has to be exactly the one of the model.
  const g = mesh.geometry, p = g.attributes.position;
  g.computeBoundingBox();
  const {min: low, max: high} = g.boundingBox.clone();
  for (let i = 0; i < p.count; i++) for (let k = 0; k < 3; k++) {
    const t = (p.getComponent(i, k) - low.getComponent(k)) / (high.getComponent(k) - low.getComponent(k));
    p.setComponent(i, k, t === 1 ? max[k] : min[k] + t * (max[k] - min[k]));
  }
  const scene = new THREE.Group();
  scene.add(mesh);
  return {scene};
}

export async function assemble() {
  const {Terrain, decodeHeights} = await load('terrain.ts');
  const terrain = new Terrain(json('public/world/cafarnaum.json'), decodeHeights(json('public/world/cafarnaum-heights.json')));
  const world = await load('world.ts'), {missionRoutes} = await load('world-layout.ts');
  const maps = await (await load('facade-materials.ts')).loadFacadeMaterials(false, new AbortController().signal);
  const roads = (await load('galilee-roads.ts')).galileeRoads(terrain), keep = missionRoutes(terrain);
  const cap = terrain.meta.places?.find(p => p.id === 'Capernaum') ?? {x: 0, z: 0};
  const town = world.houses(terrain, cap.x, cap.z, keep, {'muro-pedra': await wall(maps)}, maps, false, roads);
  // Night on the piers and dusk in the streets, so that the lamps are recorded too. The app decides when they burn.
  const shore = new THREE.Scene();
  shore.environmentIntensity = .171;
  const harbor = (await load('harbor.ts')).setupHarbor(shore, terrain, maps, false, undefined);
  const life = new ((await load('household.ts')).Household)(town.physics);
  const contents = (await load('village-furnishings.ts')).furnishings(town.homes, life, maps, false);
  const market = (await load('market-scene.ts')).marketScene(town.market, maps, false);
  const quarter = (await load('quarter.ts')).quarter(terrain, town.homes, town.market, maps, false, town.boxes);
  const roofs = (await load('roof-life.ts')).roofLife(town.homes, maps, false);
  // What is only solid for the hero (counters, rungs, awning beams), and what only hides him from the camera.
  const bodies = [], screens = [], posts = [], {physics} = town, own = {body: physics.addBody, still: physics.addStationary, sight: physics.sight.put};
  physics.addBody = box => { bodies.push(box); own.body.call(physics, box); };
  physics.addStationary = box => {
    const [b, s] = [bodies.length, screens.length];
    own.still.call(physics, box);
    bodies.length = b; screens.length = s;
    posts.push(box);
  };
  physics.sight.put = (item, box, reach) => { screens.push(item); own.sight.call(physics.sight, item, box, reach); };
  const point = ([x, z]) => ({x, z}), {start, beach} = terrain.meta.points;
  const story = (await load('town-life-layout.ts')).townLife({terrain, start: point(start), beach: point(beach), routes: keep,
    plans: town.plans.slice(0, town.coreCount), boxes: town.boxes, margin: 60})?.keepClear ?? [];
  const tables = (await load('handwork-layout.ts')).workSites({terrain, physics, homes: town.homes, stations: town.market, keep: [...keep, ...story],
    obstacles: [...town.boxes, ...town.thresholds]});
  const shop = new ((await load('handwork-physics.ts')).Workshop)(physics, tables), work = (await load('handwork-art.ts')).handworkArt(maps, tables, false);
  const outdoors = town.boxes.length;
  town.boxes.push(...shop.boxes);
  physics.addMarketCovers(town.market);
  for (const box of shop.boxes) physics.addBody(box);
  const access = await load('roof-access.ts'), steps = access.roofLadders(town.homes, physics);
  access.registerRoofAccess(physics, steps);
  town.boxes.push(...steps.map(access.roofFootprint));
  const ladders = (await load('roof-ladder-art.ts')).roofLadderArt(steps, maps, false);
  const lanes = [...roads, ...town.towns.flatMap(t => t.streets)];
  const props = world.props(terrain, [...keep, ...story], 1, {}, [...town.boxes, ...town.thresholds, ...harbor.obstacles], lanes);
  physics.addBody = own.body;
  physics.addStationary = own.still;
  physics.sight.put = own.sight;
  const site = {routes: [...keep, ...story], obstacles: [...town.boxes, ...harbor.obstacles], doors: town.thresholds,
    trees: props.userData.treeSpots, low: false, ultra: true};
  const cover = (await load('ground-cover-shapes.ts')).groundShape, {createCoverField} = await load('ground-cover-layout.ts');
  const soil = (await load('ground-village.ts')).villageFloor(keep, false), {VILLAGE_FLOOR} = await load('ground-village.ts');
  soil.bindVillage(town.boxes, town.thresholds, props.userData.treeSpots);
  const strand = (await load('fishing-shore.ts')).fishingShore(terrain, maps, site);
  await Promise.all([props.userData.ready, contents.ready].filter(Boolean));
  // The things that can be pushed or taken. A pool that only listens takes the place of the engine of the web version.
  const loose = [], pool = {add: spec => (loose.push(spec), spec)}, pebbles = new THREE.Scene();
  (await load('physics/placement.ts')).register(pool, town, market, harbor, contents);
  (await load('physics/stones.ts')).placeStones(pool, pebbles, town.physics, harbor.piers);
  // The first pose separates the goods of a stall into the pieces that can be taken.
  const {yaw} = await load('physics/props.ts'), pose = (s, up = 0) => s.paint({position: new THREE.Vector3(s.center.x, s.center.y + up, s.center.z), rotation: new THREE.Quaternion().copy(yaw(s.angle ?? 0))});
  for (const s of loose) pose(s);
  return {terrain, town, market: town.market, tables: tables.map(t => ({x: t.x, z: t.z})), props, harbor, site, cover, createCoverField, soil: {map: soil.map, ...VILLAGE_FLOOR}, loose, pose, bodies, screens, posts, outdoors, story, quay: {...await quay(harbor, shore), habitats: habitats(terrain, keep, props.userData.treeSpots)}, stones: town.stoneWalls, parts: {
    casas: {root: town.group, at: p => town.sync(p)},
    porto: {root: shore, at: p => harbor.update(0, p)},
    interior: {root: contents.group, at: p => contents.update(p, 0)},
    feira: {root: market.group, at: p => market.update(p, null, 0, 0, null)},
    bairro: {root: quarter.group, at: p => quarter.update(p, 0, 'sunset')},
    telhados: {root: roofs.group, at: inTheWind(roofs, town.homes)},
    escadas: {root: ladders.group, at: p => ladders.update(p)},
    plantas: {root: props, at: p => props.userData.update(p.x, p.z, 0)},
    praia: {root: strand.group, at: p => strand.update(p.x, p.z, 0)},
    seixos: {root: pebbles, at() {}},
    oficios: {root: work.group, at(p) {
      // Only the tables. What stands on them can be taken, so the app places it.
      work.begin(p);
      work.end();
    }},
  }, crafts: [...await crafts(work.group), ...boats(shore, harbor), ...await helmGear(shore, maps), ...await pastimes(town.terrain ?? terrain), ...await well(maps), ...await animalFood(), ...await fairground(maps)]};
}

/** The shapes that the app places itself: what stands on the workshop tables, each fragment of what breaks, and the catch of the net. */
async function crafts(group) {
  const {brokenPottery} = await load('handwork-debris.ts'), {fractureKit} = await load('handwork-clay.ts'), {fishingNet} = await load('harbor-fishing.ts');
  const own = name => group.children.find(o => o.name === name), found = [];
  for (const kind of ['jar', 'basket', 'bowl', 'yarn']) for (const range of ['próximo', 'distante']) found.push({name: `Ofício / ${kind} ${range}`, object: own(`${kind} ${range}`)});
  found.push({name: 'Ofício / Contato', object: own('Contato')});
  const pottery = own('jar próximo').material;
  for (const kind of ['jar', 'bowl']) fractureKit(kind).forEach((shape, n) => {
    // One fragment alone, upright at the origin and in the plain colour.
    const {mesh, draw} = brokenPottery(pottery, [0xffffff], false), part = {shape, x: 0, y: 0, z: 0, floor: 0, yaw: 0, tilt: 0, normalX: 0, normalZ: 0, sleep: false};
    draw([{id: 0, kind, x: 0, z: 0, time: 0, rest: false, parts: [part]}], {x: 0, z: 0}, 1, () => {});
    const {count} = mesh.geometry.drawRange, g = new THREE.BufferGeometry();
    for (const [key, a] of Object.entries(mesh.geometry.attributes)) g.setAttribute(key, new THREE.BufferAttribute(a.array.slice(0, count * a.itemSize), a.itemSize));
    found.push({name: `Caco / ${kind} ${n}`, object: Object.assign(new THREE.Mesh(g, pottery), {castShadow: true, receiveShadow: true})});
  });
  const net = new THREE.Group();
  fishingNet(net, false, () => 0);
  for (const name of ['Flutuadores de cortiça', 'Captura da rede']) found.push({name: 'Pesca / ' + name, object: net.getObjectByName(name)});
  return found;
}

/** The stone that he skips over the lake and a drop of its water. */
async function pastimes(terrain) {
  const {pebble} = await load('shore-skipping.ts'), {createSwimWake} = await load('swim-wake.ts'), scene = new THREE.Scene();
  createSwimWake(scene, terrain, false, false);
  const drop = scene.children.find(o => o.name === 'Gotas do lago');
  // Long in z here: the app turns z to where it flies.
  drop.geometry.rotateX(Math.PI / 2);
  return [{name: 'Praia / Seixo', object: pebble()}, {name: 'Praia / Gota', object: drop}];
}

/** The boats and what belongs to the one he rows: the app moves all of it. A boat of the horizon is shared by those of the same sail and colour. */
function boats(shore, harbor) {
  const {BOATS, boatPose, SKIFF} = FLEET, found = [], m = new THREE.Matrix4(), kinds = new Map();
  const own = name => ({name: 'Barco / ' + name, object: shore.getObjectByName({remo: 'Remo com pá de cedro', prancha: 'Prancha de embarque', água: 'Contato dos cascos com a água'}[name])});
  const beside = (x, z, p) => Math.hypot(x - p.x, z - p.z) < .01;
  BOATS.forEach((plan, i) => {
    const pose = boatPose(plan, 0, i), key = plan.sail + plan.ink;
    // The app builds the hulls (GTACore/Boats/Shipwright.swift): only mast, ropes and sail come from here.
    const keep = (name, o, detail) => {
      if (/Velame/.test(o.name)) found.push({name: name + ' vela', object: o});
      else if (plan.sail !== 'bare') found.push({name: name + ' mastro', object: rigging(o, plan, detail)});
    };
    harbor.update(0, pose);
    shore.updateMatrixWorld();
    shore.traverse(o => { if (/^(Pranchas, remos|Velame)/.test(o.name) && beside(o.matrixWorld.elements[12], o.matrixWorld.elements[14], pose)) keep(`Barco / ${i}`, o, true); });
    if (kinds.has(key)) return;
    kinds.set(key, i);
    harbor.update(0, {x: pose.x, z: pose.z + 80});
    shore.traverse(o => {
      if (!/^Frota ao longe/.test(o.name) || !o.visible) return;
      for (let k = 0; k < o.count; k++) if (o.getMatrixAt(k, m), beside(m.elements[12], m.elements[14], pose)) keep(`Barco / longe ${i}`, o, false);
    });
  });
  found.push(own('remo'), own('prancha'), own('água'));
  // The app gives the foam the light of the hour.
  found.at(-1).object.material.color.setScalar(1);
  // The lost basket of a fisherman, and the straps that hold it to a back.
  found.push({name: 'Barco / cesto', object: harbor.basket.model(true)}, {name: 'Barco / cesto ao longe', object: harbor.basket.model(false)});
  harbor.carrier.update(0, 0, {x: 0, z: 0}, 'returned', new THREE.Group(), null, boatPose(BOATS[SKIFF], 0, SKIFF));
  found.push({name: 'Barco / alças', object: shore.getObjectByName('Alças de junco')});
  if (found.length < 2 * BOATS.filter(p => p.sail !== 'bare').length || !BOATS[SKIFF]) throw Error('Faltam barcos no cenário: ' + found.map(f => f.name).join());
  return found;
}
/** Tiller, forks and pole of the boats that he can borrow, and one board of the plank of the first pier. */
async function helmGear(shore, maps) {
  const {createFreeBoatRig} = await load('free-boat-rig.ts'), {harborMaterials} = await load('harbor-mesh.ts'), rig = new THREE.Group();
  createFreeBoatRig(rig, harborMaterials(maps, false), false, () => 0);
  const own = (name, from, mirrored = false) => {
    const o = rig.getObjectByName(from) ?? shore.getObjectByName(from);
    if (!o) throw Error('Falta a peça ' + from);
    let g = o.geometry;
    if (mirrored) {
      // To port: the corners of each triangle go the other way around.
      g = g.index ? g.toNonIndexed() : g.clone();
      g.scale(1, 1, -1);
      for (const a of Object.values(g.attributes)) for (let i = 0; i < a.count; i += 3) for (let k = 0; k < a.itemSize; k++) {
        const v = a.getComponent(i, k);
        a.setComponent(i, k, a.getComponent(i + 2, k));
        a.setComponent(i + 2, k, v);
      }
    }
    return {name: 'Barco / ' + name, object: Object.assign(new THREE.Mesh(g, o.material), {castShadow: o.castShadow, receiveShadow: o.receiveShadow})};
  };
  return [own('forquetas', 'Forquetas dos remos'), own('cunho', 'Moita e cunho da escota'), own('cana', 'Cana do leme'), own('leme', 'Pá do leme de popa'),
    own('varejão', 'Varejão de manobra'), own('apoios dos remos', 'Apoios dos remos'), own('apoios do varejão', 'Apoios do varejão', true),
    own('soquete', 'Soquete do varejão'), own('soquete a bombordo', 'Soquete do varejão', true), own('tábua', 'Prancha articulada')];
}
/** Drawn by `boats`, so not a fixed part of the harbour. */
const AFLOAT = /^(Pranchas, remos|Velame de linho|Frota ao longe|Contato dos cascos|Amarras dos barcos|Prancha de embarque|Cordas de embarque|Cesto de junco e boias|Alças de junco)/;

/** Where birds sing and the lake is heard, as src/main.ts chooses them along the way. */
function habitats(terrain, keep, trees) {
  const away = p => Math.min(...keep.map(s => {
    const dx = s.bx - s.ax, dz = s.bz - s.az, l = dx * dx + dz * dz, u = l ? Math.max(0, Math.min(1, ((p.x - s.ax) * dx + (p.z - s.az) * dz) / l)) : 0;
    return Math.hypot(p.x - s.ax - u * dx, p.z - s.az - u * dz);
  })), found = [];
  const choose = (kind, spots, reach, apart) => {
    const near = spots.map(p => ({...p, away: away(p)})).filter(p => p.away <= reach).sort((a, b) => a.away - b.away), own = [];
    for (const p of near) if (own.length < 24 && !own.some(q => Math.hypot(p.x - q.x, p.z - q.z) < apart)) own.push(p);
    found.push(...own.map(p => [kind, p.x, p.y, p.z]));
  };
  choose(0, trees.map(({x, y, z}) => ({x, y: y + 2, z})), 65, 55);
  choose(1, terrain.meta.shoreline.map(([x, z]) => ({x, y: .1, z})).filter(p => terrain.inside(p.x, p.z)), 45, 45);
  return found;
}

/** What a walker or a swimmer finds on the piers: posts with the height of the rope, rails, moored hulls and the faces of rock that look up. */
async function quay(harbor, shore) {
  const {BOATS, BOAT_METRES, SKIFF, boatPose} = FLEET, skiff = BOATS[SKIFF], rock = [], v = new THREE.Vector3(), m = new THREE.Matrix4();
  const piers = harbor.piers.map((p, index) => ({x: p.x, z: p.z, length: p.length, half: p.half, top: p.top, base: p.base, masonry: p.masonry, knots: p.knots.map((row, j) =>
    // The rope opens where the boat of the first voyage is boarded (dockProfiles in src/pier-grip.ts).
    row.map(([x, line, z], i) => [x, line, z, index === 1 && j === 0 && i > 0 && row[i - 1][2] < skiff.z && z > skiff.z ? 0 : .135]))}));
  shore.traverse(o => {
    if (o.name !== 'Rampa e alvenaria de basalto' && o.name !== 'Blocos da margem') return;
    const {position} = o.geometry.attributes, index = o.geometry.index?.array;
    for (let i = 0; i < (o.isInstancedMesh ? o.count : 1); i++) {
      o.isInstancedMesh ? o.getMatrixAt(i, m) : m.identity();
      for (let j = 0; j < (index?.length ?? position.count); j += 3) {
        const c = [0, 1, 2].flatMap(k => v.fromBufferAttribute(position, index ? index[j + k] : j + k).applyMatrix4(m).toArray());
        if ((c[3] - c[0]) * (c[8] - c[2]) - (c[5] - c[2]) * (c[6] - c[0]) < -1e-8) rock.push(...c);
      }
    }
  });
  const hulls = BOATS.map((plan, i) => ({...boatPose(plan, 0, i, () => 0), scale: plan.scale}))
    .map(b => [b.x, b.z, b.yaw, BOAT_METRES.length / 2 * b.scale, BOAT_METRES.beam / 2 * b.scale]);
  // Boats of the same sail and colour look the same from afar: the first of them has the shape.
  const far = BOATS.map(b => BOATS.findIndex(o => o.sail === b.sail && o.ink === b.ink));
  return {piers, hulls, far, rock, lamps: harbor.lamps.map(l => [l.x, l.y, l.z]), deck: harbor.piers.map(p => ({x: p.x, z: p.z + p.length / 2, hx: p.half, hz: p.length / 2, rot: 0, bottom: -2, top: p.top}))};
}

const sample = g => {
  const a = g.attributes.position.array;
  let h = a.length;
  for (let i = 0; i < a.length; i += Math.max(1, a.length >> 6)) h = (h * 31 + a[i]) % 1e12;
  return h;
};

/** Visits the houses and stalls (and a grid, for the parts seen from afar), asking the part what it shows there. */
export function record({town, market, tables, parts}, part) {
  const {root: group, at} = parts[part], away = {x: 9e4, z: 9e4}, m = new THREE.Matrix4(), box = new THREE.Box3(), centre = new THREE.Vector3();
  const spots = [...town.homes.map(h => ({x: h.plan.x, z: h.plan.z})), ...market.map(s => ({x: s.x, z: s.z})), ...tables];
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
      if (!o.isMesh || !o.geometry.attributes.position.count || part === 'porto' && AFLOAT.test(o.name) || part === 'feira' && AT_THE_WELL.test(o.name)) return;
      // House sectors are rebuilt as the player walks, so the content identifies them.
      // The goods of the stalls are separate meshes of a few shared shapes: here they become instances.
      const goods = part === 'feira' && !o.isInstancedMesh && / · [123]$/.test(o.name);
      const id = o.isInstancedMesh ? o.uuid : goods ? o.geometry.uuid + o.material.uuid : o.name + o.material.uuid + sample(o.geometry);
      let e = seen.get(id);
      if (!e) {
        box.setFromBufferAttribute(o.geometry.attributes.position).applyMatrix4(o.matrixWorld).getCenter(centre);
        seen.set(id, e = {part, id, repeats: o.isInstancedMesh || goods, name: o.name || o.parent?.name || '', object: o, world: o.matrixWorld.clone(), items: new Map(), near: Infinity, far: 0,
          visits: 0, x: centre.x, z: centre.z});
      }
      if (goods) {
        const key = o.matrixWorld.elements.join(), d = Math.hypot(o.matrixWorld.elements[12] - p.x, o.matrixWorld.elements[14] - p.z);
        if (!e.items.has(key)) e.items.set(key, {matrix: o.matrixWorld.toArray(), color: [1, 1, 1]});
        e.near = Math.min(e.near, d); e.far = Math.max(e.far, d);
        return;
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
  swaps([...seen.values()]);
  return [...seen.values()];
}

/**
 * A nearest distance is only real where a finer version of the same thing ends. Otherwise it is just how close the samples
 * came, and the thing would vanish in front of the player. Where there is a finer version, both meet at the same distance.
 */
function swaps(list) {
  const cell = (x, z) => Math.round(x) + ' ' + Math.round(z), at = new Map();
  for (const e of list) for (const [x, z] of e.repeats ? [...e.items.values()].map(i => [i.matrix[12], i.matrix[14]]) : [[e.x, e.z]]) {
    const key = cell(x, z);
    at.has(key) ? at.get(key).add(e) : at.set(key, new Set([e]));
  }
  const around = e => {
    const found = new Set();
    for (const [x, z] of e.repeats ? [...e.items.values()].map(i => [i.matrix[12], i.matrix[14]]) : [[e.x, e.z]])
      for (let i = -1; i <= 1; i++) for (let j = -1; j <= 1; j++) for (const o of at.get(cell(x + i, z + j)) ?? []) found.add(o);
    return found;
  };
  const meets = new Map();
  for (const e of list) {
    if (!(e.near > 1.5)) continue;
    const finer = [...around(e)].filter(o => o !== e && o.near < e.near - 1 && o.far <= e.near + 1 && o.far > e.near * .55);
    if (!finer.length) { e.bare = true; continue; }
    for (const o of finer) meets.set(o, Math.min(meets.get(o) ?? Infinity, e.near));
  }
  for (const e of list) if (e.bare) e.near = 0;
  for (const [e, d] of meets) { e.far = Math.max(e.far, d); e.meets = true; }
}

/**
 * Finds the instances that draw each loose object. Everything is lifted, each object to a height of its own, and recorded
 * again: what moved with an object belongs to it. `item.loose` becomes its index plus one.
 */
export function link(scene, part, pieces) {
  const {loose, pose} = scene, up = i => 64 + i * 16, linked = new Set();
  loose.forEach((s, i) => pose(s, up(i)));
  for (const e of record(scene, part)) for (const {matrix: [,,,,,,,,,,,, x, y, z], color} of e.items.values()) {
    if (y < 60) continue;
    let index = -1, least = 2.6;
    for (let i = Math.max(0, Math.floor((y - 200) / 16)); i <= Math.min(loose.length - 1, (y - 40) / 16); i++) {
      const c = loose[i].center, d = Math.hypot(x - c.x, y - up(i) - c.y, z - c.z);
      if (d < least) { least = d; index = i; }
    }
    let rest, close = .01;
    for (const item of pieces.find(r => r.id === e.id)?.items.values() ?? []) {
      const d = Math.hypot(item.matrix[12] - x, item.matrix[13] - y + up(index), item.matrix[14] - z) + (item.color.join() === color.join() ? 0 : .005);
      if (!item.loose && d < close) { close = d; rest = item; }
    }
    if (index < 0 || !rest) throw Error(`Peça sem objeto em ${part}: ${e.name} ${x} ${y} ${z}`);
    rest.loose = index + 1; linked.add(index);
  }
  return linked;
}
