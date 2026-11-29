import { defineConfig } from "@apps-in-toss/web-framework/config";
import { TOSS_APP_NAME } from "./src/toss-app";

export default defineConfig({
  appName: TOSS_APP_NAME,
  permissions: [],
  // The water fills the screen, so Toss's own buttons float over it.
  navigationBar: {
    withBackButton: false,
    withHomeButton: false,
    withTitle: false,
    transparentBackground: true,
    theme: "dark",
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
