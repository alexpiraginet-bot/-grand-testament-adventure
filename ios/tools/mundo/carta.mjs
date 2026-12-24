// The relief as a map: light from the north-west, water blue, higher ground paler. Used only to look at the results.
export function shade(raw, x0, z0, side, size) {
  const n = 1281, step = 48, half = 30720, rgb = new Uint8Array(size * size * 3), at = (i, j) => raw.readInt16LE(2 * (j * n + i)) / 10;
  // Beyond its edge the land goes on as its own mirror, as in WiderField.swift.
  const fold = v => { const t = (((v + half) % (4 * half)) + 4 * half) % (4 * half); return (t > 2 * half ? 4 * half - t : t) - half; };
  const height = (x, z) => {
    const gx = Math.min(n - 1.001, (fold(x) + half) / step), gz = Math.min(n - 1.001, (fold(z) + half) / step), i = Math.floor(gx), j = Math.floor(gz), u = gx - i, v = gz - j;
    return (at(i, j) * (1 - u) + at(i + 1, j) * u) * (1 - v) + (at(i, j + 1) * (1 - u) + at(i + 1, j + 1) * u) * v;
  };
  const e = Math.max(side / size, step) / 2;
  for (let j = 0; j < size; j++) for (let i = 0; i < size; i++) {
    const x = x0 + (i + .5) / size * side, z = z0 + (j + .5) / size * side, h = height(x, z), dx = (height(x + e, z) - height(x - e, z)) / (2 * e), dz = (height(x, z + e) - height(x, z - e)) / (2 * e);
    const light = .5 + .5 * Math.max(-1, Math.min(1, 1.9 * (dx * .6 + dz * .7))), t = Math.min(1, h / 1100);
    const c = h < 0 ? [70, 128, 150].map(v => v + h * 4) : [[150, 163, 110], [196, 178, 128], [222, 212, 190]].reduce((a, b, k, all) => { const s = t * 2 - k; return s >= 0 && all[k + 1] ? b.map((v, m) => v + (all[k + 1][m] - v) * Math.min(1, s)) : a; }, [150, 163, 110]);
    for (let k = 0; k < 3; k++) rgb[(j * size + i) * 3 + k] = Math.max(0, Math.min(255, h < 0 ? c[k] : c[k] * (.45 + 1.1 * light)));
  }
  return rgb;
}
