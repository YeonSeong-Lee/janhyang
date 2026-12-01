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
// A touch can settle an ad that never reported closing (see show). Its
// subscription stays open this long for a late reward, unless it closes
// first or the visitor asks for the next ad.
const LINGER = 60_000;
// With no sign the ad appeared, a touch this long after asking means it never did.
const UNSEEN = 5_000;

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
  // Closes a shown ad's subscription that a touch settled before the ad
  // reported closing, and whether a load waits for that.
  let lingering: (() => void) | undefined;
  let deferred = false;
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

  function prepare(now = false): void {
    if (lingering) {
      // Loading beside an ad that may still be up could cost it its reward.
      if (!now) {
        deferred = true;
        set("held");
        return;
      }
      // The visitor asking for the next ad means the last one is gone.
      deferred = false;
      lingering();
    }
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
      log("skin_ad", "event", { result: "load_failed" });
      set("failed");
    }
  }

  return {
    get state() { return state; },
    watch(listener) { listeners.push(listener); },
    prepare,
    show(earned) {
      if (state !== "ready" || showing) return Promise.resolve("failed");
      showing = true;
      set("idle");
      log("skin_ad", "click");
      // This ad's load is spent once it shows; a new load must not be cut off by this one.
      const stopThisLoad = stopLoad;
      stopLoad = undefined;
      return new Promise((resolve) => {
        const asked = Date.now();
        let rewarded = false;
        let shown = false;
        let settled = false;
        let closed = false;
        let expiry = 0;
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
          window.clearTimeout(expiry);
          const waited = lingering === close;
          if (waited) lingering = undefined;
          try { stop(); } catch { /* Already gone. */ }
          settle(outcome);
          if (waited && deferred) {
            deferred = false;
            prepare();
          }
        }
        function close(): void { end("closed"); }
        // Some Android versions never report the ad closing, so a touch that
        // reaches the page settles it. The ad may still be up, though, so it
        // keeps listening for a while: a reward that comes later is still given.
        function touched(): void {
          // Before any sign of the ad, a touch soon after asking may land as it opens.
          if (!shown && Date.now() - asked < UNSEEN) return;
          lingering = close;
          expiry = window.setTimeout(close, LINGER);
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
