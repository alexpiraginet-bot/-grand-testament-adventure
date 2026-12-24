// Roads between places: the cheapest way over the ground, which goes around steep slopes and climbs in bends. These are ways for the
// game, not a reconstruction of ancient roads.
import {heightAt} from './terreno.mjs';

const STEP = 24, moves = [];
for (let a = -2; a <= 2; a++) for (let b = -2; b <= 2; b++) if (Math.max(Math.abs(a), Math.abs(b)) === 1 || Math.abs(a * b) === 2) moves.push([a, b, Math.hypot(a, b) * STEP]);

class Queue {
  a = [];
  put(k, s) { const a = this.a; let i = a.length; while (i > 0) { const p = i - 1 >> 1; if (s >= a[p][1]) break; a[i] = a[p]; i = p; } a[i] = [k, s]; }
  pop() { const a = this.a, first = a[0], last = a.pop(); if (a.length) { let i = 0; for (;;) { let j = 2 * i + 1; if (j >= a.length) break; if (j + 1 < a.length && a[j + 1][1] < a[j][1]) j++; if (last[1] <= a[j][1]) break; a[i] = a[j]; i = j; } a[i] = last; } return first; }
}

/** From one point to another. `wet` lets the way wade: only for the ford. `steep` is the grade that is still taken lightly. */
export function road(from, to, {wet = false, steep = .1} = {}) {
  const halo = Math.max(1200, Math.min(5000, Math.hypot(to[0] - from[0], to[1] - from[1]) * .45)), grid = v => Math.floor(v / STEP) * STEP;
  const x0 = grid(Math.min(from[0], to[0]) - halo), z0 = grid(Math.min(from[1], to[1]) - halo), nx = Math.ceil((Math.max(from[0], to[0]) + halo - x0) / STEP) + 1, nz = Math.ceil((Math.max(from[1], to[1]) + halo - z0) / STEP) + 1;
  const id = p => Math.round((p[0] - x0) / STEP) + Math.round((p[1] - z0) / STEP) * nx, X = k => x0 + k % nx * STEP, Z = k => z0 + Math.floor(k / nx) * STEP;
  const h = new Float32Array(nx * nz).fill(NaN), cost = new Float64Array(nx * nz).fill(Infinity), prev = new Int32Array(nx * nz).fill(-1), done = new Uint8Array(nx * nz), q = new Queue();
  const read = k => Number.isNaN(h[k]) ? h[k] = heightAt(X(k), Z(k)) : h[k], a = id(from), b = id(to);
  cost[a] = 0; q.put(a, 0);
  while (q.a.length) {
    const [k] = q.pop();
    if (k === b) break;
    if (done[k]) continue;
    done[k] = 1;
    const col = k % nx, row = Math.floor(k / nx), y = read(k);
    for (const [u, v, length] of moves) {
      if (col + u < 0 || col + u >= nx || row + v < 0 || row + v >= nz) continue;
      const j = k + u + v * nx, w = read(j);
      if (done[j] || !wet && w < .7) continue;
      const mid = heightAt(X(k) + u * STEP / 2, Z(k) + v * STEP / 2);
      if (!wet && mid < .7) continue;
      const grade = 2 * Math.max(Math.abs(mid - y), Math.abs(w - mid)) / length;
      if (grade > .42) continue;
      // The slope across the way makes it narrow and is as tiring to build as a climb.
      const cross = Math.abs(heightAt(X(j) - v * 9, Z(j) + u * 9) - heightAt(X(j) + v * 9, Z(j) - u * 9)) / (18 * Math.hypot(u, v));
      const c = cost[k] + length * (1 + 9 * (grade / steep) ** 2 * .1 + 190 * Math.max(0, grade - .14) ** 2 + 3.4 * cross * cross + 24 * Math.max(0, cross - .24) ** 2);
      if (c < cost[j]) { cost[j] = c; prev[j] = k; q.put(j, c + Math.hypot(to[0] - X(j), to[1] - Z(j))); }
    }
  }
  if (!Number.isFinite(cost[b])) throw Error(`Sem caminho de ${from} a ${to}`);
  const list = [to];
  for (let k = prev[b]; k !== a && k >= 0; k = prev[k]) list.push([X(k), Z(k)]);
  list.push(from);
  return smooth(list.reverse());
}

/** Rounds the corners of the grid and drops the points that a straight line does not need. */
function smooth(list) {
  for (let n = 0; n < 3; n++) {
    const out = [list[0]];
    for (let i = 1; i < list.length; i++) {
      const [a, b] = [list[i - 1], list[i]];
      if (i > 1) out.push([a[0] * .75 + b[0] * .25, a[1] * .75 + b[1] * .25]);
      if (i < list.length - 1) out.push([a[0] * .25 + b[0] * .75, a[1] * .25 + b[1] * .75]);
    }
    out.push(list.at(-1));
    list = out;
  }
  const keep = [];
  (function part(i, j) {
    const a = list[i], b = list[j], l = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1;
    let worst = .9, at = -1;
    for (let k = i + 1; k < j; k++) { const d = Math.abs((b[0] - a[0]) * (list[k][1] - a[1]) - (b[1] - a[1]) * (list[k][0] - a[0])) / l; if (d > worst) { worst = d; at = k; } }
    if (at < 0 && j > i + 1 && l > 110) at = i + j >> 1;
    if (at < 0) return keep.push(a);
    part(i, at); part(at, j);
  })(0, list.length - 1);
  return [...keep, list.at(-1)].map(p => p.map(v => Math.round(v * 10) / 10));
}
/** Length, climb and the steepest twelve metres of a way. */
export function measure(points) {
  let length = 0, climb = 0, worst = 0, lowest = Infinity;
  for (let i = 1; i < points.length; i++) {
    const [a, b] = [points[i - 1], points[i]], l = Math.hypot(b[0] - a[0], b[1] - a[1]), n = Math.max(1, Math.round(l / 12));
    for (let k = 0; k < n; k++) {
      const at = t => heightAt(a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t), y = at(k / n), w = at((k + 1) / n);
      climb += Math.max(0, w - y); lowest = Math.min(lowest, y); if (l / n > 6) worst = Math.max(worst, Math.abs(w - y) / (l / n));
    }
    length += l;
  }
  return {length: Math.round(length), climb: Math.round(climb), worst: +worst.toFixed(2), lowest: +lowest.toFixed(1)};
}
