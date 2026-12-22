// Runs the scenery modules of the Temple phase and writes what they draw, ready for Metal, to ios/Assets/templo.bin.
//   node ios/tools/assar-templo.mjs            writes the file
//   node ios/tools/assar-templo.mjs --conferir fails if it is not what the modules produce
// Only MIT code and the pictures of public/ take part: no private mesh is read. Needs `npm ci` once, for three.js.
import {statSync} from 'node:fs';
import {root} from './cenario/gancho.mjs';
import {Container} from './cenario/recipiente.mjs';
import {court} from './cenario/templo.mjs';

const {still, moving} = await court(), file = new Container();
file.scene(still);
for (const {name, object, frame} of moving) file.placed('Templo / ' + name, object, frame);
file.keep(new URL('../Assets/templo.bin', import.meta.url));
for (const t of file.textures) {
  const path = t.file && 'public/' + (t.file.startsWith('grove/') ? '' : 'textures/') + t.file;
  console.log(`  ${path ?? 'dentro do arquivo'} ${t.width}×${t.height}${path ? ` ${statSync(new URL(path, root)).size} bytes` : ''}`);
}
