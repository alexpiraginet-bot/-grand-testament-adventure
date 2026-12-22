// Copies the private hen and donkey into ios/PrivateAssets after checking size and SHA-256 against the original manifest.
// Nothing is downloaded or published, and Git ignores that folder.
//   node ios/tools/importar-animais.mjs [--de PASTA_DOS_GLB]
import { createHash } from 'node:crypto';
import { copyFileSync, existsSync, readFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { basename, dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { FAUNA_ASSET_PROFILES } from '../../src/fauna-assets-manifest.ts';

const root = fileURLToPath(new URL('../../', import.meta.url));
const names = { chicken: 'galinha', donkey: 'jumento' };
const option = process.argv.indexOf('--de');
const folders = option > 0 ? [resolve(process.argv[option + 1] ?? '')] : [join(root, 'public/models/fauna-r8')];
if (option < 0) {
  try { // a worktree finds the meshes in the main checkout
    const common = execFileSync('git', ['rev-parse', '--path-format=absolute', '--git-common-dir'], { cwd: root, encoding: 'utf8' }).trim();
    folders.push(join(dirname(common), 'public/models/fauna-r8'));
  } catch { /* a copy without Git has only its own folder */ }
}

// All four are checked before the first one is copied.
const files = FAUNA_ASSET_PROFILES.flatMap(({ kind, desktop, mobile }) => [[desktop, 1024], [mobile, 512]].map(([asset, size]) => {
  const name = basename(asset.url), source = folders.map(f => join(f, name)).find(existsSync);
  if (!source) { console.error(`Não encontrei ${name}. Procurei em:\n${folders.join('\n')}\nUse --de PASTA.`); process.exit(1); }
  const data = readFileSync(source), found = createHash('sha256').update(data).digest('hex');
  if (data.length !== asset.expectedBytes || found !== asset.sha256) {
    console.error(`Arquivo recusado: ${name} tem ${data.length} bytes, SHA-256 ${found}.\nEsperado: ${asset.expectedBytes} bytes, SHA-256 ${asset.sha256}.`);
    process.exit(1);
  }
  return { source, target: `${names[kind]}-${size}.glb`, bytes: data.length, found };
}));
for (const f of files) {
  copyFileSync(f.source, join(root, 'ios/PrivateAssets', f.target));
  console.log(`${f.target} conferido e copiado: ${f.bytes} bytes, SHA-256 ${f.found}`);
}
