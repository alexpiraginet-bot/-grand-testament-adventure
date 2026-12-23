// Assembles the towns around the lake with the original modules, for ios/tools/assar-galileia.mjs. The shells of the houses are
// not here: the app builds them from the plans (Homes/HouseBuilder.swift), as the web version does while the player walks.
import {homes as core, market, coreStations, boxes, thresholds, terrain, towns} from '../gerar-galileia.mjs';
import {root} from './gancho.mjs';

const load = name => import(new URL('src/' + name, root).href);
export {terrain, towns};

/** The parts of `record` in montar.mjs. Everything is built for all houses, as in the game, and only what belongs to the towns is visited. */
export async function assemble() {
  const {VillagePhysics} = await load('village-physics.ts'), {Household} = await load('household.ts');
  const maps = await (await load('facade-materials.ts')).loadFacadeMaterials(false, new AbortController().signal);
  const homes = [...core, ...towns.flatMap(t => t.homes)], all = [...boxes, ...thresholds, ...towns.flatMap(t => [...t.boxes, ...t.thresholds])];
  const physics = new VillagePhysics(terrain, homes, market.flatMap(s => s.colliders)), solids = [...all, ...market.flatMap(s => s.colliders)];
  const contents = (await load('village-furnishings.ts')).furnishings(homes, new Household(physics), maps, false);
  const stalls = (await load('market-scene.ts')).marketScene(market, maps, false);
  const quarter = (await load('quarter.ts')).quarter(terrain, homes, market, maps, false, solids);
  const roofs = (await load('roof-life.ts')).roofLife(homes, maps, false);
  const access = await load('roof-access.ts'), steps = access.roofLadders(homes, physics);
  const ladders = (await load('roof-ladder-art.ts')).roofLadderArt(steps, maps, false);
  await contents.ready;
  return {maps, physics, town: {homes: homes.slice(core.length)}, market: market.slice(coreStations), tables: [], parts: {
    interior: {root: contents.group, at: p => contents.update(p, 0)},
    feira: {root: stalls.group, at: p => stalls.update(p, null, 0)},
    bairro: {root: quarter.group, at: p => quarter.update(p, 0, 'sunset')},
    telhados: {root: roofs.group, at: p => roofs.update(p, 0)},
    escadas: {root: ladders.group, at: p => ladders.update(p)},
  }};
}
