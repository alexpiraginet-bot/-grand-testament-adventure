// The ground of the world: heights from public/world/<id>-heights.json (made by tools/build_world.py from real elevation data).
// x grows to the east, z to the south, y up; y = 0 is the surface of the lake.

export type WorldMeta = {
  id: string;
  size: number;
  n: number;
  step: number;
  lake_level_m: number;
  relief_range_m: [number, number];
  center: { lugar: string; nome: string; lon: number; lat: number };
  shoreline: [number, number][];
  points: Record<"start" | "beach" | "simao" | "barco" | "barco_margem", [number, number]>;
  level_design: { empregados: number; [k: string]: unknown };
  places: { id: string; nome: string; tipo: string; x: number; z: number }[];
  sources: Record<string, string | number>;
};

export class Terrain {
  readonly meta: WorldMeta;
  readonly h: Float32Array;     // metres, row-major, row 0 = north
  readonly n: number;
  readonly size: number;
  readonly step: number;
  region?:{readonly size:number;heightAt(x:number,z:number):number};

  /** Preserve the dense surveyed core. The wider DEM only supplies points
   * beyond its boundary, in the same metric coordinates and elevation datum. */
  extend(field:{readonly size:number;heightAt(x:number,z:number):number}){
    if(!Number.isFinite(field.size)||field.size<=this.size||!Number.isInteger((field.size-this.size)/(2*this.step)))
      throw Error('Extensão regional desalinhada.');
    this.region=field;
    return this;
  }
  get extent(){return this.region?.size??this.size;}

  constructor(meta: WorldMeta, cm: Int16Array) {
    if (cm.length !== meta.n * meta.n) throw new Error(`terrain: ${cm.length} heights, expected ${meta.n * meta.n}`);
    this.meta = meta;
    this.n = meta.n;
    this.size = meta.size;
    this.step = meta.step;
    this.h = new Float32Array(cm.length);
    for (let i = 0; i < cm.length; i++) this.h[i] = cm[i] / 100;
  }

  /** Height of the ground at (x, z), bilinear between grid points; clamped at the edge. */
  heightAt(x: number, z: number): number {
    if(this.region&&(Math.abs(x)>this.size/2||Math.abs(z)>this.size/2))return this.region.heightAt(x,z);
    const n = this.n;
    const gx = Math.min(n - 1.0001, Math.max(0, (x + this.size / 2) / this.step));
    const gz = Math.min(n - 1.0001, Math.max(0, (z + this.size / 2) / this.step));
    const i = Math.floor(gx), j = Math.floor(gz), fx = gx - i, fz = gz - j;
    const a = this.h[j * n + i], b = this.h[j * n + i + 1], c = this.h[(j + 1) * n + i], d = this.h[(j + 1) * n + i + 1];
    return (a * (1 - fx) + b * fx) * (1 - fz) + (c * (1 - fx) + d * fx) * fz;
  }

  /** Slope (rise over run) at (x, z). */
  slopeAt(x: number, z: number): number {
    const e = this.step * 0.5;
    const dx = this.heightAt(x + e, z) - this.heightAt(x - e, z);
    const dz = this.heightAt(x, z + e) - this.heightAt(x, z - e);
    return Math.hypot(dx, dz) / (2 * e);
  }

  inside(x: number, z: number, margin = 0): boolean {
    const r = this.extent / 2 - margin;
    return Math.abs(x) <= r && Math.abs(z) <= r;
  }
}

export type HeightsFile = { format: string; unit: "cm" | "dm"; n: number; sha256: string; b64: string };

/** The int16 grid of a heights file (little-endian int16 in base64). */
export function decodeHeights(f: HeightsFile): Int16Array {
  const bin = atob(f.b64);
  const out = new Int16Array(bin.length / 2);
  for (let i = 0; i < out.length; i++) {
    const v = bin.charCodeAt(2 * i) | (bin.charCodeAt(2 * i + 1) << 8);
    out[i] = v > 32767 ? v - 65536 : v;
  }
  if (out.length !== f.n * f.n) throw new Error(`heights: ${out.length} values, expected ${f.n * f.n}`);
  return out;
}
