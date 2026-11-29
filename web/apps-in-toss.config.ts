import { defineConfig } from "@apps-in-toss/web-framework/config";
import { TOSS_APP_NAME } from "./src/toss-app";

export default defineConfig({
  appName: TOSS_APP_NAME,
  permissions: [],
  // The water fills the screen, so Toss's own buttons float over it. Review
  // asks for a visible back button; on the only screen it closes the app.
  navigationBar: {
    withBackButton: true,
    withHomeButton: false,
    withTitle: false,
    transparentBackground: true,
    // The Toss build shows the water light; see vite.config.ts.
    theme: "light",
  },
  // A stroke that starts at the screen's edge draws a string. It must not
  // scroll the page or leave it.
  webView: {
    bounces: false,
    overScrollMode: "never",
    allowsBackForwardNavigationGestures: false,
  },
  webBundleDir: "dist-toss",
});
