import { defineConfig, mergeConfig } from "vite";
import game from "./vite.config.ts";

// The Temple episode's page (templo.html), built on its own after the game into the same dist/, for the same reason
// as the devs' panel (vite.painel.config.ts): as a second page of the game's build it would move shared pieces into
// separate files and change what the game itself downloads.
export default mergeConfig(game, defineConfig({
  // Vite still needs to see public/ to resolve fonts and the favicon under a
  // nested base path. Only skip the copy that the main build already made.
  build: {
    outDir: "dist", emptyOutDir: false, copyPublicDir: false,
    rolldownOptions: { input: "templo.html" },
  },
}));
