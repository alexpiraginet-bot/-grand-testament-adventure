// Builds the court of the Temple with the original modules, in the order of src/templo/main.ts.
import {readFileSync} from 'node:fs';
import {THREE, root} from './gancho.mjs';

// The olive branches are cut out of their picture only in a page. Here the whole picture serves, as the module foresees.
globalThis.HTMLImageElement ??= class {};
const load = name => import(new URL('src/templo/' + name, root).href);

/** `still` is the scene at rest; `moving` lists each shape that the app places, with the axes in which it is told. */
export async function court() {
  const art = await load('scene.ts'), {temploLayout} = await load('layout.ts'), {eastDoor} = await load('east-door.ts');
  const {nivel} = JSON.parse(readFileSync(new URL('src/data/templo.json', root), 'utf8'));
  const materials = await art.loadCourtMaterials(false), door = eastDoor(materials, false), still = new THREE.Group(), moving = [];
  still.add(art.buildCourt(temploLayout(nivel), materials, false), door.root);
  const shape = (name, geometry, material) => {
    const mesh = new THREE.Mesh(geometry, material);
    mesh.castShadow = mesh.receiveShadow = true;
    moving.push({name, object: mesh});
  };
  shape('mesa', art.tableGeometry(), materials.wood);
  shape('cadeira', art.chairGeometry(), materials.wood);
  shape('banco', art.stoolGeometry(), materials.darkWood);
  shape('gaiola', art.cageGeometry(), materials.wicker);
  shape('caixa', art.boxGeometry(), materials.darkWood);
  moving.push({name: 'moeda', object: art.coinMesh(1, materials.coin)}, {name: 'contato', object: art.footContacts(1).mesh});
  for (const side of ['norte', 'sul']) {
    const leaf = door.root.getObjectByName('Folha ' + side);
    leaf.visible = false;
    for (const part of leaf.children) moving.push({name: `folha ${side} ${part.name}`, object: part, frame: leaf});
  }
  return {still, moving};
}
