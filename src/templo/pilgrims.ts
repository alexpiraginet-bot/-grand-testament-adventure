import { COURT } from "./layout.ts";

/** Quiet traffic beyond the parapets. These adults stay in the outer gallery,
 * separate from the people counted by the episode. No doors or quest targets.
 * Each pair walks at a shared pace round a stadium-shaped, tangent loop. */
export const galleries = {
  south: { half: 5.40, radius: 1.82, pace: .86, offsets: [0, 1.22, 10.4, 19.2, 26.9] },
  east:  { half: 6.58, radius: 2.22, pace: .97, offsets: [3.3, 4.68, 17.5, 28.7] },
} as const;

export function pilgrimAt(side: keyof typeof galleries, index: number, time: number) {
  const {half, radius, pace, offsets} = galleries[side];
  const straight = 2 * half, arc = Math.PI * radius;
  const walked = offsets[index] + pace * time;
  const distance = walked % (2 * (straight + arc));
  const sign = distance >= straight + arc ? -1 : 1;
  const along = distance - (sign < 0 ? straight + arc : 0);
  const t = Math.max(0, along - straight) / radius;
  const u = sign * (Math.min(along, straight) - half + radius * Math.sin(t));
  const v = -sign * radius * Math.cos(t);
  const a = sign * Math.cos(t), b = sign * Math.sin(t);
  const height = 1.60 + (index * 37 % 19) / 100;
  const lane = side === "south"
    ? { x: u, z: 29.65 + v, heading: Math.atan2(a, -b) }
    : { x: 34.45 - v, z: COURT.exit.z + u, heading: Math.atan2(-b, -a) };
  return { ...lane, height, build: .95 + .03 * (index % 4), speed: pace,
    stride: (walked * 2 * Math.PI) / (1.03 * height / 1.73), look: Math.sin(.61 * time + index) * .28 };
}
