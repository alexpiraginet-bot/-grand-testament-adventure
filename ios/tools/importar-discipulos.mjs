// Copies the bodies of Simão, André, Tiago and João that the character workshop finished (ios/tools/oficina/personagens) from
// ios/oficina-privada/novo/discipulos to ios/PrivateAssets. Nothing is downloaded or published, and Git ignores both folders.
//   node ios/tools/importar-discipulos.mjs              checks size and SHA-256 against ios/Dados/discipulos.json and copies
//   node ios/tools/importar-discipulos.mjs --registrar  writes that list first, after somebody has looked at the new bodies
import { createHash } from 'node:crypto';
import { copyFileSync, existsSync, readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const at = path => fileURLToPath(new URL('../' + path, import.meta.url)), list = at('Dados/discipulos.json'), register = process.argv.includes('--registrar');
const known = JSON.parse(readFileSync(list, 'utf8')), next = {};
for (const file of ['simao', 'andre', 'tiago', 'joao'].flatMap(n => [`${n}.glb`, `${n}-medio.glb`])) {
  const source = at('oficina-privada/novo/discipulos/' + file);
  if (!existsSync(source)) { console.error(`Não encontrei ${source}. A oficina de personagens gera esse arquivo.`); process.exit(1); }
  const data = readFileSync(source), sha256 = createHash('sha256').update(data).digest('hex');
  next[file] = { bytes: data.length, sha256 };
  if (!register && (known[file]?.bytes !== data.length || known[file]?.sha256 !== sha256)) {
    console.error(`Arquivo recusado: ${file} tem ${data.length} bytes, SHA-256 ${sha256}.\nEsperado: ${known[file]?.bytes ?? 'nada'} bytes, SHA-256 ${known[file]?.sha256 ?? 'nenhum'}.`);
    process.exit(1);
  }
}
if (register) writeFileSync(list, JSON.stringify(next, null, 1) + '\n');
for (const file of Object.keys(next)) {
  copyFileSync(at('oficina-privada/novo/discipulos/' + file), at('PrivateAssets/' + file));
  console.log(`${file} conferido e copiado: ${next[file].bytes} bytes, SHA-256 ${next[file].sha256}`);
}
