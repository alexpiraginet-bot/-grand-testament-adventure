// Copies the people of the street that the character workshop finished (ios/tools/oficina/personagens/rua.py) from
// ios/oficina-privada/novo/pessoas to ios/PrivateAssets/pessoas. Nothing is downloaded or published, and Git ignores both folders.
//   node ios/tools/importar-pessoas.mjs              checks size and SHA-256 against ios/Dados/pessoas.json and copies
//   node ios/tools/importar-pessoas.mjs --registrar  writes that list first, after somebody has looked at the new people
import { createHash } from 'node:crypto';
import { cpSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const at = path => fileURLToPath(new URL('../' + path, import.meta.url)), list = at('Dados/pessoas.json'), from = at('oficina-privada/novo/pessoas/'), own = 'PrivateAssets/pessoas/';
const stop = text => { console.error(text); process.exit(1); };
const read = path => existsSync(path) ? JSON.parse(readFileSync(path, 'utf8')) : stop(`Não encontrei ${path}. A oficina de personagens gera esse arquivo.`);
const people = read(process.argv.includes('--registrar') ? from + 'pessoas.json' : list), ids = new Set(), ready = [];
for (const p of people) {
  if (!/^[a-z]+$/.test(p.id) || ids.has(p.id)) stop(`Nome recusado: ${p.id}.`);
  ids.add(p.id);
  for (const f of [p.full, p.street, ...Object.values(p.maps)]) {
    if (!f.url.startsWith(`${own}${p.id}/`) || !/^[\w.-]+$/.test(f.url.slice(own.length + p.id.length + 1))) stop(`Caminho recusado: ${f.url}.`);
    const path = f.url.slice(own.length), source = from + path;
    if (!existsSync(source)) stop(`Não encontrei ${source}.`);
    const data = readFileSync(source), sha256 = createHash('sha256').update(data).digest('hex');
    if (data.length !== f.bytes || sha256 !== f.sha256) stop(`Arquivo recusado: ${path} tem ${data.length} bytes, SHA-256 ${sha256}.\nEsperado: ${f.bytes} bytes, SHA-256 ${f.sha256}.`);
    ready.push([source, path, f]);
  }
}
if (process.argv.includes('--registrar')) writeFileSync(list, JSON.stringify(people, null, 1) + '\n');
rmSync(at(own), { recursive: true, force: true });
for (const [source, path, f] of ready) {
  mkdirSync(dirname(at(own + path)), { recursive: true });
  cpSync(source, at(own + path));
  console.log(`${path} conferido e copiado: ${f.bytes} bytes, SHA-256 ${f.sha256}`);
}
console.log(`${ids.size} pessoas.`);
