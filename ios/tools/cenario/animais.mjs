// The grain and the water that he offers to an animal, from src/fauna-gestures.ts, as shapes that the app places itself.
// ios/tools/cenario/montar.mjs adds them to its list: crafts: [...await crafts(work.group), ...boats(shore, harbor), ...await animalFood()].
import {THREE} from './gancho.mjs';
import {mergeGeometries} from 'three/addons/utils/BufferGeometryUtils.js';

export async function animalFood() {
  const {presentFood} = await import('../../../src/fauna-gestures.ts'), meshes = kind => {
    const parent = new THREE.Group();
    presentFood(parent, {kind, x: 0, z: 0, scale: 1});
    parent.updateMatrixWorld(true);
    return parent.children[0].children;
  };
  const [grain] = meshes('chicken'), bowl = meshes('donkey'), water = bowl.at(-1);
  // Clay and the darker rings become one mesh with the colour in the vertices.
  const parts = bowl.slice(0, -1).map(({geometry, matrixWorld, material}) => {
    const g = geometry.clone().applyMatrix4(matrixWorld), {count} = g.attributes.position;
    return g.setAttribute('color', new THREE.BufferAttribute(Float32Array.from({length: count * 3}, (_, i) => material.color.toArray()[i % 3]), 3));
  });
  const shape = (name, geometry, material) => ({name: 'Bicho / ' + name, object: Object.assign(new THREE.Mesh(geometry, material), {castShadow: true, receiveShadow: true})});
  return [
    shape('Trigo', grain.geometry, grain.material),
    shape('Vasilha', mergeGeometries(parts), new THREE.MeshStandardMaterial({vertexColors: true, roughness: .83})),
    // Lies flat, with its centre at the origin: the app gives it the height in the bowl.
    shape('Água', water.geometry.clone().rotateX(-Math.PI / 2), water.material),
  ];
}
