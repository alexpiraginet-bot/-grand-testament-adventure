// The ground of the wider Galilee for the planners: the original classes with ios/Dados/mundo.bin around them, so that a house stands
// here at the same height as in the game. The same steps as WiderField.swift.
import {root} from '../cenario/gancho.mjs';
import {readFileSync} from 'node:fs';
import {terrain} from '../gerar-ruas.mjs';
import {GalileeField} from '../../../src/galilee-field.ts';
import {HALF, SURVEY} from './lugares.mjs';

const N = 1281, STEP = 48, raw = readFileSync(new URL('ios/Dados/mundo.bin', root)), at = k => raw.readInt16LE(2 * k) / 10;
function sample(x, z) {
  const gx = (x + HALF) / STEP, gz = (z + HALF) / STEP, i = Math.min(N - 2, Math.max(0, Math.floor(gx))), j = Math.min(N - 2, Math.max(0, Math.floor(gz))), k = j * N + i, u = gx - i, v = gz - j;
  return (at(k) * (1 - u) + at(k + 1) * u) * (1 - v) + (at(k + N) * (1 - u) + at(k + N + 1) * u) * v;
}
/** The land goes on beyond the map as its own mirror. */
const fold = v => { const w = ((v + HALF) % (4 * HALF) + 4 * HALF) % (4 * HALF); return (w > 2 * HALF ? 4 * HALF - w : w) - HALF; };
export const survey = new GalileeField(new Uint8Array(readFileSync(new URL('public/world/galilee-r17.bin', root))), terrain);
export function heightAt(x, z) {
  const u = Math.max(-SURVEY, Math.min(SURVEY, x)), v = Math.max(-SURVEY, Math.min(SURVEY, z)), dx = Math.abs(x - u), dz = Math.abs(z - v);
  if (dx === 0 && dz === 0) return survey.heightAt(x, z);
  const value = sample(fold(x), fold(z));
  return dx >= STEP || dz >= STEP ? value : value + (survey.heightAt(u, v) - sample(u, v)) * (1 - dx / STEP) * (1 - dz / STEP);
}
terrain.extend({size: 2 * HALF, heightAt});
export {root, terrain};
