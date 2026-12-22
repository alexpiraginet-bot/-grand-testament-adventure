// The ladders and all that stands on the terraces are fixed pieces of the bake already. What was still missing is the wind in their cloths.
import {THREE} from './gancho.mjs';

/** The swing of the gusts of the app (sceneryPlace in Shaders.metal) for a vertex of strength 1. */
const GUST = .95;

/**
 * Gives the awnings and the washing of `roofLife` the attribute `sway`, as plants have it: how far each vertex goes in the original wind,
 * measured by letting it blow for a minute. Returns what shows the terraces around a place, with the cloths at rest.
 */
export function inTheWind(roofs, homes) {
  const cloths = ['Pano de sombra', 'Panos no varal'].map(name => {
    const mesh = roofs.group.getObjectByName(name), {position} = mesh.geometry.attributes;
    return {mesh, position, rest: position.array.slice(), most: new Float32Array(position.count)};
  });
  const calm = 60;
  for (const {mesh, position, rest, most} of cloths) {
    const near = homes.find(h => (roofs.update(h.plan, 0), mesh.visible));
    for (let k = 1; k <= calm * 20; k++) {
      roofs.update(near.plan, k / 20);
      for (let i = 0; i < position.count; i++) most[i] = Math.max(most[i], Math.abs(position.getZ(i) - rest[3 * i + 2]) / GUST);
    }
    mesh.geometry.setAttribute('sway', new THREE.BufferAttribute(most, 1));
  }
  // The original leaves a cloth alone while its clock stands still.
  for (const {position, rest} of cloths) position.array.set(rest);
  return p => roofs.update(p, calm);
}
