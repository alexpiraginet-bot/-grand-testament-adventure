// The app builds the hulls of the boats (GTACore/Boats/Shipwright.swift); mast, ropes and sails still come from the original ones.
import {THREE, root} from './gancho.mjs';

const {boatGeometry} = await import(new URL('src/harbor-fleet.ts', root).href);

/** What stands above the planks of a boat of src/harbor-fleet.ts. Its planks come first in the mesh, as many as the same boat has without a sail. */
export function rigging(o, plan, detail) {
  const own = plan.sail, whole = o.geometry;
  plan.sail = 'bare';
  const first = boatGeometry(plan, {wood: o.material, fabric: o.material}, detail).children[0].geometry.attributes.position.count;
  plan.sail = own;
  const g = new THREE.BufferGeometry(), index = [...whole.index.array].filter(i => i >= first);
  for (const [name, a] of Object.entries(whole.attributes)) g.setAttribute(name, new THREE.Float32BufferAttribute(a.array.slice(first * a.itemSize), a.itemSize));
  g.setIndex(index.map(i => i - first));
  if (!index.length || index.length % 3 || first >= whole.attributes.position.count) throw Error('O cordame não se separou do casco');
  return Object.assign(new THREE.Mesh(g, o.material), {castShadow: o.castShadow, receiveShadow: o.receiveShadow});
}
