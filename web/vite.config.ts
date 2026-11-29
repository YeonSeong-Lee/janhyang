import { defineConfig, type Plugin } from "vite";
import { localeHtml } from "./locale-html.ts";

// The file makes its own sound on an audio thread, and a browser shares
// memory with threads only on a page served with these two headers.
const isolation = {
  "Cross-Origin-Opener-Policy": "same-origin",
  "Cross-Origin-Embedder-Policy": "require-corp",
  "Cross-Origin-Resource-Policy": "same-origin",
  "X-Content-Type-Options": "nosniff",
  "Referrer-Policy": "strict-origin-when-cross-origin",
};

// Toss reviews a mini-app for pinch zoom, which the open web keeps for
// people who need it.
function tossHtml(): Plugin {
  return {
    name: "janhyang-toss-html",
    transformIndexHtml(html) {
      const viewport = "width=device-width, initial-scale=1, viewport-fit=cover";
      if (!html.includes(viewport)) throw new Error("The viewport meta the Toss build rewrites has changed");
      return html.replace(viewport, `${viewport}, maximum-scale=1, user-scalable=no`);
    },
  };
}

export default defineConfig(({ mode }) => ({
  plugins: [localeHtml(), ...(mode === "toss" ? [tossHtml()] : [])],
  // Relative, so the same build works at a domain root and under a
  // GitHub Pages project path.
  base: "./",
  // `ait build` packs this directory; see apps-in-toss.config.ts.
  build: { outDir: mode === "toss" ? "dist-toss" : "dist" },
  server: { headers: isolation },
  preview: { headers: isolation },
}));
