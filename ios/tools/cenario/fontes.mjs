// node ios/tools/cenario/fontes.mjs PATH... : fails when a module that the assar scripts import is in none of these paths. cenarios.sh would then not notice when it changes.
import { existsSync, readFileSync, statSync } from 'node:fs';
import { dirname, relative, resolve } from 'node:path';

const paths = process.argv.slice(2), seen = new Set(), next = ['cenario', 'galileia', 'templo'].map(a => resolve(`ios/tools/assar-${a}.mjs`));
while (next.length) {
  const file = next.pop();
  if (seen.has(file)) continue;
  seen.add(file);
  if (!/\.(ts|m?js)$/.test(file)) continue;
  for (const [, to] of readFileSync(file, 'utf8').matchAll(/(?:from|import)\s*\(?\s*['"](\.[^'"]+)['"]/g)) {
    const at = resolve(dirname(file), to), found = ['', '.ts', '.mjs', '.js', '/index.ts'].map(e => at + e).find(f => existsSync(f) && statSync(f).isFile());
    if (found) next.push(found);
  }
}
const names = [...seen].map(f => relative(process.cwd(), f).replaceAll('\\', '/')), out = names.filter(f => !paths.some(p => f === p || f.startsWith(p + '/')));
for (const f of out) console.error('Fora da lista de fontes de ios/tools/cenarios.sh: ' + f);
if (!out.length) console.log(names.length + ' fontes dos cenários, todas na lista.');
process.exit(out.length ? 1 : 0);
