import type RAPIER from "@dimforge/rapier3d-compat";

// Vite uses the native ESM bindings and streams the separate WASM asset.
// Node's type-stripping test runner uses the matching self-contained build.
// A compile-time flag keeps the base64 copy out of every browser chunk.
declare const __BROWSER_RAPIER__: boolean;
async function engine(): Promise<typeof RAPIER> {
  if (typeof __BROWSER_RAPIER__ !== "undefined" && __BROWSER_RAPIER__) {
    // The releases have distinct nominal declarations for the same bindings.
    // test/templo-engine.test.ts checks both binaries byte for byte.
    return (await import("@dimforge/rapier3d")).default as unknown as typeof RAPIER;
  }
  const { default: runtime } = await import("@dimforge/rapier3d-compat");
  await runtime.init();
  return runtime;
}
let ready: ReturnType<typeof engine> | null = null;

/** Share the module, never the scene's bodies or collision rules. */
export function loadRapier() {
  return ready ??= engine().catch(error => {
    ready = null;
    throw error;
  });
}
