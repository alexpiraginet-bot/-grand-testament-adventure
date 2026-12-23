// Copies the bodies that the character workshop finished (ios/tools/oficina/personagens) from ios/oficina-privada/novo to the folder
// that goes into the app. Nothing is downloaded or published, and Git ignores both folders.
//   node ios/tools/importar-corpo.mjs              checks size and SHA-256 against ios/Dados/corpos.json and copies
//   node ios/tools/importar-corpo.mjs --registrar  writes that list, after somebody has looked at the new bodies
import { createHash } from 'node:crypto';
import { copyFileSync, existsSync, readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const at = path => fileURLToPath(new URL('../' + path, import.meta.url)), list = at('Dados/corpos.json');
const names = { 'heroi-4096.glb': 'jesus-4096.glb', 'heroi.glb': 'jesus.glb', 'heroi-medio.glb': 'jesus-medio.glb' };
const known = existsSync(list) ? JSON.parse(readFileSync(list, 'utf8')) : {}, register = process.argv.includes('--registrar'), next = {}, ready = [];
for (const [from, to] of Object.entries(names)) {
  const source = at('oficina-privada/novo/' + from);
  if (!existsSync(source)) { console.error(`Não encontrei ${source}. A oficina de personagens gera esse arquivo.`); process.exit(1); }
  const data = readFileSync(source), sha256 = createHash('sha256').update(data).digest('hex');
  next[to] = { bytes: data.length, sha256 };
  if (!register && (known[to]?.bytes !== data.length || known[to]?.sha256 !== sha256)) {
    console.error(`Arquivo recusado: ${from} tem ${data.length} bytes, SHA-256 ${sha256}.\nEsperado: ${known[to]?.bytes ?? 'nada'} bytes, SHA-256 ${known[to]?.sha256 ?? 'nenhum'}.`);
    process.exit(1);
  }
  ready.push([source, to]);
}
if (register) writeFileSync(list, JSON.stringify(next, null, 1) + '\n');
for (const [source, to] of ready) { copyFileSync(source, at('PrivateAssets/' + to)); console.log(`${to} conferido e copiado: ${next[to].bytes} bytes, SHA-256 ${next[to].sha256}`); }
