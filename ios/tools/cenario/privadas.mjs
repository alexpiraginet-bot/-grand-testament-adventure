// The private meshes: found in public/models of this checkout or of the main one, checked by size and SHA-256, and copied into
// ios/PrivateAssets, which Git ignores. Nothing is downloaded or published.
import { createHash } from 'node:crypto';
import { copyFileSync, existsSync, readFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { basename, dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../../../', import.meta.url));

/** `versions`: { url below public/, bytes, sha256, target }. `--de PASTA` looks for them all in one other folder. */
export function bring(versions) {
  const option = process.argv.indexOf('--de'), own = option > 0 ? resolve(process.argv[option + 1] ?? '') : null;
  const bases = [join(root, 'public')];
  try { // a worktree finds the meshes in the main checkout
    const common = execFileSync('git', ['rev-parse', '--path-format=absolute', '--git-common-dir'], { cwd: root, encoding: 'utf8' }).trim();
    bases.push(join(dirname(common), 'public'));
  } catch { /* a copy without Git has only its own folder */ }
  // All are checked before the first one is copied.
  const files = versions.map(({ url, bytes, sha256, target }) => {
    const places = own ? [join(own, basename(url))] : bases.map(base => join(base, url)), source = places.find(existsSync);
    if (!source) { console.error(`Não encontrei ${basename(url)}. Procurei em:\n${places.join('\n')}\nUse --de PASTA.`); process.exit(1); }
    const data = readFileSync(source), found = createHash('sha256').update(data).digest('hex');
    if (data.length !== bytes || found !== sha256) {
      console.error(`Arquivo recusado: ${basename(url)} tem ${data.length} bytes, SHA-256 ${found}.\nEsperado: ${bytes} bytes, SHA-256 ${sha256}.`);
      process.exit(1);
    }
    return { source, target, bytes, found };
  });
  for (const f of files) {
    copyFileSync(f.source, join(root, 'ios/PrivateAssets', f.target));
    console.log(`${f.target} conferido e copiado: ${f.bytes} bytes, SHA-256 ${f.found}`);
  }
}

/** Sizes and hashes for the check in the app. */
export const manifest = versions => JSON.stringify(Object.fromEntries(versions.map(({ target, bytes, sha256 }) => [target, { bytes, sha256 }])), null, 1) + '\n';
