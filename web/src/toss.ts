// Everything that only exists inside the Toss app: the water letter channel,
// rewarded ads for skins, analytics, haptics and the review request. Only the
// Toss build imports this module.
import { Analytics, Device, Environment, Review, SafeArea, Share } from "@apps-in-toss/web-framework";
import { locale } from "./i18n";
import { connectLetters, shareable, type LetterHost } from "./letters";
import type { Player } from "./player";
import type { SkinChannel, SkinStore } from "./skins";
import { keptSkins, rewardedAds } from "./toss-ads";
import { TOSS_APP_NAME } from "./toss-app";
import "./toss.css";

// A link preview is fetched from outside Toss, so the image has a public address.
const SHARE_IMAGE = "https://janhyang.yeonseong.dev/og-toss.png";
const STORAGE = "janhyang:toss:";

const shortcut = {
  ko: "오른쪽 위 ⋯ 메뉴에서 ‘홈 화면에 추가하기’를 누르면 다음에도 바로 열 수 있어요.",
  en: "Choose “Add to Home Screen” in the ⋯ menu at the top right to open this again in one tap.",
};

function stored(key: string): string | null {
  try { return localStorage.getItem(`${STORAGE}${key}`); } catch { return null; }
}

function store(key: string, value: string): void {
  try { localStorage.setItem(`${STORAGE}${key}`, value); } catch { /* This visit only. */ }
}

/** The query Toss opened the app with. Where it arrives is not documented, so read both places. */
function entryQuery(): URLSearchParams {
  const query = new URLSearchParams(location.search);
  try {
    const scheme = Environment.initialURL;
    const start = scheme.indexOf("?");
    if (start >= 0) {
      for (const [name, value] of new URLSearchParams(scheme.slice(start + 1))) {
        if (!query.has(name)) query.set(name, value);
      }
    }
  } catch { /* An older Toss app has no entry URL. */ }
  // A test link carries the query as one JSON value.
  try {
    const packed: unknown = JSON.parse(query.get("queryParams") ?? "null");
    if (packed && typeof packed === "object") {
      for (const [name, value] of Object.entries(packed)) if (!query.has(name)) query.set(name, String(value));
    }
  } catch { /* Not JSON; nothing to unpack. */ }
  return query;
}

export function connectToss(options: {
  mood(): number;
  setMood(index: number): void;
  announce(message: string): void;
  note(line: string): void;
  canPlay(): boolean;
  player(): Player | undefined;
  signal: AbortSignal;
}): { letters: LetterHost; ads?: SkinChannel; kept: SkinStore } | undefined {
  const bridge = window as { ReactNativeWebView?: unknown; __appsInTossConstants?: unknown };
  // The SDK throws without the app's bridge, as in a desktop preview of this build.
  if (bridge.ReactNativeWebView == null || bridge.__appsInTossConstants == null) {
    options.note("toss: no bridge; continuing as a plain page");
    return undefined;
  }

  function log(name: string, type: "event" | "click", params: Record<string, string | number> = {}): void {
    try {
      void Analytics.log({ log_name: name, log_type: type, params }).catch(() => {});
    } catch (error) {
      options.note(`toss: log ${name} failed: ${String(error)}`);
    }
  }

  // The transparent navigation bar and the home indicator cover the page's edges.
  function inset(area: { top: number; bottom: number }): void {
    document.documentElement.style.setProperty("--toss-top", `${area.top}px`);
    document.documentElement.style.setProperty("--toss-bottom", `${area.bottom}px`);
  }
  try {
    inset(SafeArea.get());
    options.signal.addEventListener("abort", SafeArea.subscribe({ onEvent: inset }), { once: true });
  } catch (error) {
    options.note(`toss: safe area unavailable: ${String(error)}`);
  }

  const query = entryQuery();
  const fromShare = query.get("from") === "share";
  // The isolation worker reloads a first visit once. That is still one visit.
  let visits = Number(stored("visits") ?? 0);
  let entered = false;
  try {
    entered = sessionStorage.getItem("janhyang:toss:entered") !== null;
    sessionStorage.setItem("janhyang:toss:entered", "1");
  } catch { /* Without session storage a reload counts twice. */ }
  if (!entered) {
    store("visits", String(++visits));
    log("enter", "event", { visits, referrer: query.get("referrer") ?? "", from_share: fromShare ? 1 : 0,
      letter: fromShare && shareable(query.get("letter") ?? "") ? 1 : 0 });
  }

  const hint = document.createElement("p");
  document.querySelector(".help-sheet")!.append(hint);
  const letters = connectLetters({
    ...options,
    query,
    storage: STORAGE,
    log,
    channel: {
      async link(path) {
        return await Share.createLink({ path: `intoss://${TOSS_APP_NAME}?${path}`, ogImageUrl: SHARE_IMAGE });
      },
      async send(message, link) {
        await Share.sendMessage({ message: `${message}\n${link}` });
        return "sent";
      },
    },
    played() {
      try { void Device.triggerHaptic({ type: "tap" }).catch(() => {}); } catch { /* Unsupported app version. */ }
    },
    async shared() {
      // Ask once, of someone who came back and liked it enough to share.
      if (visits >= 2 && stored("reviewed") === null && Review.request.isSupported()) {
        store("reviewed", "1");
        log("review_request", "event");
        await Review.request();
      }
    },
  });
  return {
    letters: {
      ...letters,
      language() {
        letters.language();
        hint.textContent = shortcut[locale === "ko" ? "ko" : "en"];
      },
    },
    ads: rewardedAds({ note: options.note, log }),
    kept: keptSkins(options.note),
  };
}
