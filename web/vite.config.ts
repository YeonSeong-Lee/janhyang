import { readFileSync } from "node:fs";
import { defineConfig, loadEnv, type Plugin } from "vite";
import { localeHtml } from "./locale-html.ts";
import tossKorean from "./src/toss/ko.json" with { type: "json" };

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
// people who need it. It also reviews a non-game mini-app in light mode. The
// water is drawn dark, so the Toss build shows the whole page as its negative
// with the hues kept: pale water, dark strings. The root is the one element
// whose filter leaves fixed controls fixed to the screen.
const lightPage = `<style>html { filter: invert(1) hue-rotate(180deg); }</style>`;
const darkTheme = `<meta name="theme-color" content="#05070b" />`;

function tossHtml(): Plugin {
  return {
    name: "janhyang-toss-html",
    transformIndexHtml(html) {
      const viewport = "width=device-width, initial-scale=1, viewport-fit=cover";
      if (!html.includes(viewport) || !html.includes(darkTheme)) {
        throw new Error("The head the Toss build rewrites has changed");
      }
      return html.replace(viewport, `${viewport}, maximum-scale=1, user-scalable=no`)
        .replace(darkTheme, `<meta name="theme-color" content="#f6f8fc" />\n    ${lightPage}`);
    },
  };
}

// Toss asks every Korean sentence in a mini-app to end in 해요체. The open
// web keeps its own voice, so only the Toss build swaps these sentences in.
function tossCopy(): Plugin {
  const source = "src/locales/ko.json";
  const korean = JSON.parse(readFileSync(new URL(`./${source}`, import.meta.url), "utf8")) as Record<string, unknown>;
  const stale = Object.keys(tossKorean).filter(key => typeof korean[key] !== "string");
  if (stale.length) throw new Error(`src/toss/ko.json has keys ${source} no longer has: ${stale.join(", ")}`);
  return {
    name: "janhyang-toss-copy",
    generateBundle(_, bundle) {
      const assets = Object.values(bundle).filter(file =>
        file.type === "asset" && file.originalFileNames.some(name => name.endsWith(source)));
      if (assets.length !== 1) throw new Error(`Expected one emitted ${source}, found ${assets.length}`);
      const [asset] = assets;
      if (asset.type === "asset") asset.source = JSON.stringify({ ...korean, ...tossKorean });
    },
  };
}

// Without a rewarded ad group the Toss build asks for test ads, which is
// right for a QR test but not for a release; see docs/toss.md.
function warnTestAds(mode: string): void {
  if (mode !== "toss" || loadEnv(mode, process.cwd(), "VITE_").VITE_TOSS_REWARDED_AD) return;
  console.warn("[janhyang] VITE_TOSS_REWARDED_AD is not set: this Toss build shows test ads (ait-ad-test-rewarded-id).");
}

export default defineConfig(({ mode }) => {
  warnTestAds(mode);
  return {
    plugins: mode === "toss"
      ? [localeHtml({ ko: tossKorean }), tossHtml(), tossCopy()]
      : [localeHtml()],
    // Relative, so the same build works at a domain root and under a
    // GitHub Pages project path.
    base: "./",
    // `ait build` packs this directory; see apps-in-toss.config.ts.
    build: { outDir: mode === "toss" ? "dist-toss" : "dist" },
    server: { headers: isolation },
    preview: { headers: isolation },
  };
});
