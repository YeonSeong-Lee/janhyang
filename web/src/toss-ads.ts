// Rewarded ads, the Toss build's only way to hand out a skin, and the app's
// storage that keeps what they earned. Only toss.ts imports this module, so
// the SDK stays out of every other build.
import { loadFullScreenAd, showFullScreenAd, Storage } from "@apps-in-toss/web-framework";
import type { AdState, SkinChannel, SkinStore } from "./skins";

// The console issues a rewarded ad group's ID. Testing with a real one breaks
// the ad policy, so a build without one set uses the documented test group.
export const REWARDED_AD: string = import.meta.env.VITE_TOSS_REWARDED_AD || "ait-ad-test-rewarded-id";
// Where the Toss app keeps earned skins for this mini-app, beyond the page's storage.
const KEPT = "janhyang:skins";

type Log = (name: string, type: "event" | "click", params?: Record<string, string | number>) => void;

export function rewardedAds(options: { note(line: string): void; log: Log }): SkinChannel | undefined {
  const { note, log } = options;
  try {
    if (!loadFullScreenAd.isSupported() || !showFullScreenAd.isSupported()) {
      note("ads: not supported by this Toss app");
      return undefined;
    }
  } catch (error) {
    note(`ads: unavailable: ${String(error)}`);
    return undefined;
  }

  let state: AdState = "idle";
  let showing = false;
  // The load's subscription stays open until its ad has been shown.
  let stopLoad: (() => void) | undefined;
  // Closes a shown ad's subscription that a touch settled before the ad reported closing.
  let lingering: (() => void) | undefined;
  const listeners: (() => void)[] = [];

  function set(next: AdState): void {
    if (state === next) return;
    state = next;
    for (const listener of listeners) listener();
  }

  function unsubscribeLoad(): void {
    const stop = stopLoad;
    stopLoad = undefined;
    try { stop?.(); } catch { /* Already gone. */ }
  }

  return {
    get state() { return state; },
    watch(listener) { listeners.push(listener); },
    prepare() {
      // One load at a time: an Android app loses events when a second starts early.
      if (showing || state === "loading" || state === "ready") return;
      unsubscribeLoad();
      set("loading");
      try {
        stopLoad = loadFullScreenAd({
          options: { adGroupId: REWARDED_AD },
          onEvent(event) {
            if (event.type === "loaded" && state === "loading") set("ready");
          },
          onError(error) {
            note(`ads: load failed: ${String(error)}`);
            log("skin_ad", "event", { result: "load_failed" });
            unsubscribeLoad();
            set("failed");
          },
        });
      } catch (error) {
        note(`ads: load failed: ${String(error)}`);
        set("failed");
      }
    },
    show(earned) {
      if (state !== "ready" || showing) return Promise.resolve("failed");
      // An earlier ad whose closing was never reported is surely gone now.
      lingering?.();
      lingering = undefined;
      showing = true;
      set("idle");
      log("skin_ad", "click");
      // This ad's load is spent once it shows; a new load must not be cut off by this one.
      const stopThisLoad = stopLoad;
      stopLoad = undefined;
      return new Promise((resolve) => {
        let rewarded = false;
        let shown = false;
        let settled = false;
        let closed = false;
        let stop: () => void = () => {};
        // The page may play again: the promise settles and the sound returns.
        function settle(outcome: "closed" | "failed"): void {
          if (settled) return;
          settled = true;
          document.removeEventListener("pointerdown", touched, true);
          try { stopThisLoad?.(); } catch { /* Already gone. */ }
          showing = false;
          log("skin_ad", "event", { result: rewarded ? "earned" : outcome });
          resolve(outcome);
        }
        // The ad has certainly closed: stop listening to it.
        function end(outcome: "closed" | "failed"): void {
          if (closed) return;
          closed = true;
          if (lingering === close) lingering = undefined;
          try { stop(); } catch { /* Already gone. */ }
          settle(outcome);
        }
        function close(): void { end("closed"); }
        // Some Android versions never report the ad closing, so a touch that
        // reaches the page settles it. The ad may still be up, though, so it
        // keeps listening: a reward that comes later is still given.
        function touched(): void {
          if (!shown) return;
          lingering = close;
          settle("closed");
        }
        document.addEventListener("pointerdown", touched, true);
        try {
          stop = showFullScreenAd({
            options: { adGroupId: REWARDED_AD },
            onEvent(event) {
              switch (event.type) {
                case "show":
                case "impression":
                  shown = true;
                  break;
                case "userEarnedReward":
                  // The only event that grants anything: closing early earns nothing.
                  if (!rewarded) {
                    rewarded = true;
                    if (settled) log("skin_ad", "event", { result: "earned_late" });
                    earned();
                  }
                  break;
                case "dismissed":
                  end("closed");
                  break;
                case "failedToShow":
                  end("failed");
                  break;
              }
            },
            onError(error) {
              note(`ads: show failed: ${String(error)}`);
              end("failed");
            },
          });
        } catch (error) {
          note(`ads: show failed: ${String(error)}`);
          end("failed");
        }
      });
    },
  };
}

/** The Toss app's own storage, which outlasts the page's. Old apps without ads still have it. */
export function keptSkins(note: (line: string) => void): SkinStore {
  return {
    async restore() {
      const text = await Storage.getItem(KEPT);
      return (text ?? "").split(",").map(Number);
    },
    remember(owned) {
      try {
        void Storage.setItem(KEPT, owned.join(",")).catch((error: unknown) => note(`skins: keep failed: ${String(error)}`));
      } catch (error) {
        note(`skins: keep failed: ${String(error)}`);
      }
    },
  };
}
