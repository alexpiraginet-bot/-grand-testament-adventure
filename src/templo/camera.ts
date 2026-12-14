import type { Vec2 } from "../missions.ts";
import { COURT, type Layout } from "./layout.ts";

const {hx, hz, gate, exit} = COURT;
// Wall boxes include the projecting jambs. The east and south openings are
// genuine gaps. Do not recenter the orbit when crossing a side of a gate.
const walls = [
  [-hx - 1, -hx, -hz - 1, hz + 1],
  [-hx - 1, hx + 1, -hz - 1, -hz],
  [-hx - 1, -gate.half, hz - .15, hz + 1.36],
  [gate.half, hx + 1, hz - .15, hz + 1.36],
  [hx - .15, hx + 1.17, -hz - 1, exit.z - exit.half],
  [hx - .15, hx + 1.17, exit.z + exit.half, hz + 1],
  // timber doorposts. The low parapets do not hide the view of Jerusalem.
  [-3.53, -3.01, hz + 1, hz + 3.45],
  [3.01, 3.53, hz + 1, hz + 3.45],
];
const padding = .144;

/** Cast a horizontal boom from the player's head to the eye. Stops even
 * during a fast turn. A column behind the player must not cover them. */
export function boomLimit(layout: Layout, p: Vec2, dx: number, dz: number, length: number): number {
  let max = length;
  const invX = 1 / (Math.abs(dx) < 1e-10 ? 1e-10 : dx);
  const invZ = 1 / (Math.abs(dz) < 1e-10 ? 1e-10 : dz);
  for (const [a,b,c,d] of walls) {
    const u=(a-padding-p.x)*invX, v=(b+padding-p.x)*invX;
    const s=(c-padding-p.z)*invZ, t=(d+padding-p.z)*invZ;
    const near=Math.max(Math.min(u,v),Math.min(s,t));
    const far=Math.min(Math.max(u,v),Math.max(s,t));
    if (near<=far && near>=0) max=Math.min(max,near);
  }
  for (const post of layout.columns) {
    const x=post.x-p.x, z=post.z-p.z;
    const along=x*dx+z*dz;
    if (along<=0||along>max+.8) continue;
    const delta=(.49+padding)**2-(x*dz-z*dx)**2;
    if (delta>0) max=Math.min(max,along-Math.sqrt(delta));
  }
  // The oriental leaves swing away from the court. Stay inside their
  // hinge line for low shots, even on the last step before travelling.
  if (dx>0 && Math.abs(p.z-exit.z) < exit.half + 5) max=Math.min(max,(COURT.eastStop-.17-p.x)*invX);
  return Math.max(0,max);
}

export function courtOrbit(layout: Layout, p: Vec2, yaw:number, pitch:number, distance:number, last:number, dt:number) {
  const dx=-Math.sin(yaw), dz=Math.cos(yaw);
  const desired=distance*Math.cos(pitch);
  const cap=boomLimit(layout,p,dx,dz,desired);
  const reach=Math.min(cap, last+(desired-last)*(1-Math.exp(-dt*5)));
  // At a tight corner the view lifts over the shoulders. Last 45 cm
  // use a near-eye view to keep the inside of the rig out of the frame.
  const near=Math.max(0,Math.min(1,(1.35-reach)/.9));
  const rise=1.55+Math.max(-.26,Math.tan(pitch)*reach) + .42*near;
  return {x:p.x+dx*reach, y:rise, z:p.z+dz*reach, reach, near, visible:reach>.45};
}
