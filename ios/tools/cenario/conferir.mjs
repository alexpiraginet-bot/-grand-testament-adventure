// Compares a committed text with what the generator writes now. The committed files come from an x64 PC; the ARM processor of
// a Mac may round the last digit of a sine or of a physics step differently, so numbers may differ by a stated tolerance there.
import { readFileSync, writeFileSync } from 'node:fs';

const NUMBER = /-?\d+(?:\.\d+)?(?:e[+-]?\d+)?/g;

/** Null when both say the same, or a sentence about the first difference. */
export function difference(old, now, tolerance) {
  if (old === now) return null;
  if (old.replace(NUMBER, '#') !== now.replace(NUMBER, '#')) return 'o texto ou a quantidade de valores mudou';
  const a = old.match(NUMBER), b = now.match(NUMBER);
  let wrong = 0, first = '', worst = 0;
  for (let i = 0; i < a.length; i++) {
    if (a[i] === b[i]) continue;
    const x = Number(a[i]), y = Number(b[i]), gap = Math.abs(x - y) / Math.max(1, Math.abs(x));
    // Counts, colours and checksums are exact everywhere.
    const exact = Number.isInteger(x) && Number.isInteger(y) && Math.abs(x) > 1;
    worst = Math.max(worst, gap);
    if (exact || gap > tolerance) { wrong++; first ||= `valor ${i} de ${a.length}: ${a[i]} agora ${b[i]}`; }
  }
  return wrong ? `${wrong} valores fora da tolerância ${tolerance}, o primeiro é o ${first} (maior diferença ${worst.toPrecision(3)})` : null;
}

/** Writes the file, or with --conferir ends the process with an error when it no longer matches. */
export function keep(target, text, tolerance = 1e-3) {
  const name = String(target).split(/[\\/]/).at(-1);
  if (!process.argv.includes('--conferir')) { writeFileSync(target, text); return console.log(`${name}: ${text.length} bytes`); }
  const why = difference(readFileSync(target, 'utf8').replaceAll('\r\n', '\n'), text, process.arch === 'x64' ? 0 : tolerance);
  if (why) { console.error(`DIFERENTE ${name}: ${why}`); process.exit(1); }
  console.log(`${name} confere com src/`);
}
