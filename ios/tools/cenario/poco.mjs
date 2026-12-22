// The moving parts of the well that he uses, from src/well-lift.ts: shapes that the app places in every frame (WellPicture.swift).
import {root} from './gancho.mjs';

const load = name => import(new URL('src/' + name, root).href);
const NAMES = {stone: 'pedra', coping: 'borda', posts: 'postes', spindle: 'eixo', guide: 'argola', lever: 'alavanca', pail: 'balde', rivets: 'ferragens',
  bow: 'alça', grip: 'punho', knot: 'nó', jar: 'cantil', return: 'volta'};

/** What marketScene shows at the well beside the hero, which the app draws itself. */
export const AT_THE_WELL = /^(Well \/ |Espelho no balde|Água no cantil|Água vertida|Ondas no poço|Gotas do poço)/;

/** One shape per part, in its own axes. The ropes and the surfaces of the water change their form, so the app makes them; `volta` has the material of the ropes. */
export async function well(maps) {
  const {wellLift} = await load('well-lift.ts'), {material} = await load('village-geometry.ts');
  // The materials of the market, with the lighter shapes of the web version for phones.
  const {group} = wellLift(material(maps.wood, .62), material(maps.stone, .79), true, maps);
  const found = Object.entries(NAMES).map(([key, name]) => ({name: 'Poço / ' + name, object: group.getObjectByName('Well / ' + key)}));
  found.push({name: 'Poço / gota', object: group.getObjectByName('Gotas do poço')});
  const lost = found.filter(f => !f.object);
  if (lost.length) throw Error('Faltam peças do poço: ' + lost.map(f => f.name).join());
  // On the web the flask fades in and out. Here it is there, with its shadow, or not.
  const flask = found.find(f => f.name === 'Poço / cantil').object;
  flask.castShadow = true;
  flask.material.transparent = false;
  return found;
}
