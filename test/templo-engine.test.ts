import { test } from "node:test";
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";

test("browser and headless Temple physics ship the same Rapier 0.21 binary", () => {
  const expected = "17cfa80eebd8de0291b948496dbffba724b98b489687f8272ca236a7bbf1dd4b";
  for (const dir of ["rapier3d", "rapier3d-compat/dist"]) {
    const binary = readFileSync(new URL("../node_modules/@dimforge/" + dir + "/rapier_wasm3d_bg.wasm", import.meta.url));
    assert.equal(createHash("sha256").update(binary).digest("hex"), expected, dir);
  }
});
