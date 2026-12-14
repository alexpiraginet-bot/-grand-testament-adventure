import test from "node:test";
import assert from "node:assert/strict";
import {COURT} from "../src/templo/layout.ts";
import {galleries, pilgrimAt} from "../src/templo/pilgrims.ts";

test("the outer walk misses both the real procession and every pier, with a continuous gait",()=>{
  for (const side of ["south", "east"] as const) {
    const {pace, offsets} = galleries[side];
    for (let tick = 0; tick < 60 * 50; tick++) {
      const t = tick / 50;
      const group = offsets.map((_,i) => pilgrimAt(side, i, t));
      for (const [i, p] of group.entries()) {
        const next = pilgrimAt(side, i, t + .02);
        const dx = next.x-p.x, dz = next.z-p.z;
        assert.ok(Math.abs(Math.hypot(dx,dz)-pace*.02) < .00001);
        assert.ok(dx*Math.sin(p.heading)-dz*Math.cos(p.heading) > pace*.0199);
        for(const other of group.slice(0,i))assert.ok(Math.hypot(other.x-p.x,other.z-p.z) > .9);
        if(side==="south"){
          assert.ok(Math.abs(p.x)<7.80 && p.z>COURT.southStop+1 && p.z<32.92);
        }else{
          assert.ok(p.x>31.05 && p.x<38.3);
          for(let k=-6;k<=6;k++){
            const z = COURT.exit.z + (k - .5) * 4.4;
            assert.ok(Math.abs(p.z-z) > 1 || Math.abs(p.x-34.45)>1.18);
          }
        }
      }
    }
  }
});
