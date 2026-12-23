// Copies the first private hero, whose skeleton the workshop and the tests use, into ios/oficina-privada/molde after checking its size and SHA-256. Nothing is downloaded or published.
//   node ios/tools/importar-heroi.mjs [--de CAMINHO_DO_GLB]
import { createHash } from 'node:crypto';
import { copyFileSync, existsSync, mkdirSync, readFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../../', import.meta.url));
const { file, sha256, bytes } = JSON.parse(readFileSync(join(root, 'src/data/tripo-assets.json'), 'utf8')).assets.heroi;
const option = process.argv.indexOf('--de');
const candidates = option > 0 ? [resolve(process.argv[option + 1] ?? '')] : [join(root, 'public', file)];
if (option < 0) {
  try { // a worktree finds the mesh in the main checkout
    const common = execFileSync('git', ['rev-parse', '--path-format=absolute', '--git-common-dir'], { cwd: root, encoding: 'utf8' }).trim();
    candidates.push(join(dirname(common), 'public', file));
  } catch { /* a copy without Git has only its own folder */ }
}
const source = candidates.find(existsSync);
if (!source) { console.error('Não encontrei o herói. Procurei em:\n' + candidates.join('\n') + '\nUse --de CAMINHO.'); process.exit(1); }
const data = readFileSync(source), found = createHash('sha256').update(data).digest('hex');
if (data.length !== bytes || found !== sha256) {
  console.error(`Arquivo recusado: ${data.length} bytes, SHA-256 ${found}.\nEsperado: ${bytes} bytes, SHA-256 ${sha256}.`);
  process.exit(1);
}
mkdirSync(join(root, 'ios/oficina-privada/molde'), { recursive: true });
copyFileSync(source, join(root, 'ios/oficina-privada/molde/heroi.glb'));
console.log(`Herói conferido e copiado: ${bytes} bytes, SHA-256 ${found}`);
