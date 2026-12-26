// Toss SDK adapter. The skin session owns retries, return timing and rewards.
import { loadFullScreenAd, showFullScreenAd, Storage } from "@apps-in-toss/web-framework";
import type { SkinAds, SkinStore } from "../skin-session";

export const REWARDED_AD: string = import.meta.env.VITE_TOSS_REWARDED_AD || "ait-ad-test-rewarded-id";
const KEPT = "janhyang:skins";
type Log = (name: string, type: "event" | "click", params?: Record<string, string | number>) => void;

export function rewardedAds(options: { note(line: string): void; log: Log }): SkinAds | undefined {
  try {
    if (!loadFullScreenAd.isSupported() || !showFullScreenAd.isSupported()) {
      options.note("ads: not supported by this Toss app");
      return undefined;
    }
  } catch (error) {
    options.note("ads: unavailable: " + String(error));
    return undefined;
  }
  return {
    load(ready, failed) {
      return loadFullScreenAd({
        options: { adGroupId: REWARDED_AD },
        onEvent(event) { if (event.type === "loaded") ready(); },
        onError: failed,
      });
    },
    show(event, failed) {
      return showFullScreenAd({
        options: { adGroupId: REWARDED_AD },
        onEvent(value) {
          switch (value.type) {
            case "show":
            case "impression": event("shown"); break;
            case "userEarnedReward": event("earned"); break;
            case "dismissed": event("closed"); break;
            case "failedToShow": event("failed"); break;
          }
        },
        onError: failed,
      });
    },
    record(result) {
      if (result === "click") options.log("skin_ad", "click");
      else options.log("skin_ad", "event", { result });
    },
  };
}

/** The app store outlasts the page's; old apps without ads still have it. */
export function keptSkins(note: (line: string) => void): SkinStore {
  return {
    async restore() {
      const text = await Storage.getItem(KEPT);
      return (text ?? "").split(",").map(Number);
    },
    remember(owned) {
      try {
        void Storage.setItem(KEPT, owned.join(",")).catch((error: unknown) => note("skins: keep failed: " + String(error)));
      } catch (error) {
        note("skins: keep failed: " + String(error));
      }
    },
  };
}
