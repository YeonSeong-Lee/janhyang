// Everything that only exists inside the Toss app: water letters, analytics,
// haptics and the review request. Only the Toss build imports this module.
import { Analytics, Device, Environment, Review, SafeArea, Share } from "@apps-in-toss/web-framework";
import { locale } from "./i18n";
import type { InstrumentState, Player } from "./player";
import { TOSS_APP_NAME } from "./toss-app";
import "./toss.css";

export interface TossHost {
  ready(player: Player): void;
  instrument(state: InstrumentState): void;
  language(): void;
}

// A link preview is fetched from outside Toss, so the image has a public address.
const SHARE_IMAGE = "https://janhyang.yeonseong.dev/og-toss.png";
const MOODS = 3;
// The Rive script validates every field after this envelope check.
const LEGACY_LETTER = /^1~[0-9._]{1,700}~[0-9._]{0,400}$/;
const COLORED_LETTER = /^2~[0-9._]{1,700}~[0-9._]{0,400}~([0-9]|1[0-5])$/;

function shareable(text: string): boolean {
  return LEGACY_LETTER.test(text) || COLORED_LETTER.test(text);
}

// A palette slot carries a random mark for this exchange. A device remembers
// only the marks it sent, so it can recognise its strings in a forwarded reply.
function readPalette(text: string): string[] {
  if (text.length > 16 * 17 - 1) return [];
  const marks = text.split(".");
  return marks.length <= 16 && marks.every(mark => mark === "" || /^[0-9a-f]{16}$/.test(mark)) ? marks : [];
}

const copy = {
  ko: {
    share: "수면 편지 보내기",
    reply: "답장 보내기",
    message: "수면에 선을 그으면 현이 돼요. 잔향에서 같이 연주해요.",
    song: "내가 만든 현과 연주를 수면 편지에 담았어요. 열어서 들어 보세요.",
    strings: "내가 만든 현을 수면 편지에 담았어요. 열어서 튕겨 보세요.",
    answer: "보내 준 수면 편지에 답장했어요. 열어서 들어 보세요.",
    listen: "받은 연주 듣기",
    stopListening: "듣기 멈추기",
    shareError: "공유를 열지 못했어요. 잠시 뒤 다시 시도해 주세요.",
    shortcut: "오른쪽 위 ⋯ 메뉴에서 ‘홈 화면에 추가하기’를 누르면 다음에도 바로 열 수 있어요.",
  },
  en: {
    share: "Send a water letter",
    reply: "Reply",
    message: "Draw a line across the water and it becomes a string. Play Janhyang with me.",
    song: "I put my strings and a little tune in a water letter. Open it and listen.",
    strings: "I put my strings in a water letter. Open it and pluck them.",
    answer: "I answered your water letter. Open it and listen.",
    listen: "Listen to the letter",
    stopListening: "Stop listening",
    shareError: "Sharing could not open. Please try again shortly.",
    shortcut: "Choose “Add to Home Screen” in the ⋯ menu at the top right to open this again in one tap.",
  },
};

function pitches(letter: string): string {
  return (letter.split("~")[1] ?? "").split("_").map(line => line.split(".")[4]).join(",");
}

function noteCount(letter: string): number {
  const notes = letter.split("~")[2] ?? "";
  return notes ? notes.split("_").length : 0;
}

function stored(key: string): string | null {
  try { return localStorage.getItem(`janhyang:toss:${key}`); } catch { return null; }
}

function store(key: string, value: string): void {
  try { localStorage.setItem(`janhyang:toss:${key}`, value); } catch { /* This visit only. */ }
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
}): TossHost | undefined {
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
  const sharedMood = Number(query.get("mood") ?? NaN);
  const fromShare = query.get("from") === "share";
  if (fromShare && Number.isInteger(sharedMood) && sharedMood >= 0 && sharedMood < MOODS) options.setMood(sharedMood);
  const incoming = query.get("letter") ?? "";
  const received = fromShare && shareable(incoming) ? incoming : "";
  const palette = COLORED_LETTER.test(received) ? readPalette(query.get("palette") ?? "") : [];
  const knownOwner = palette.findIndex(mark => mark !== "" && stored(`ink:${mark}`) !== null);
  let ownMark = knownOwner >= 0 ? palette[knownOwner] : undefined;
  const receivedNotes = noteCount(received);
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
      letter: received ? 1 : 0 });
  }

  const button = document.createElement("button");
  button.id = "share";
  button.type = "button";
  button.hidden = stored("played") === null;
  button.innerHTML = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 15V4M8 8l4-4 4 4M6 12v6a2 2 0 0 0 2 2h8a2 2 0 0 0 2-2v-6" /></svg>';
  document.querySelector(".controls details")!.after(button);
  const shortcut = document.createElement("p");
  document.querySelector(".help-sheet")!.append(shortcut);
  // Sound needs a touch first, so a received tune waits for this button.
  const listen = document.createElement("button");
  listen.id = "listen";
  listen.type = "button";
  listen.hidden = true;
  document.querySelector(".controls")!.before(listen);
  let listening = false;

  function text() { return copy[locale === "ko" ? "ko" : "en"]; }
  function labelListen(): void {
    listen.textContent = listening ? text().stopListening : text().listen;
    listen.setAttribute("aria-pressed", String(listening));
  }
  listen.addEventListener("click", () => {
    const player = options.player();
    if (!player || !options.canPlay()) return;
    if (!listening) log("letter_listen", "click", { notes: receivedNotes });
    listening = !listening;
    player.playLetter();
    labelListen();
  }, { signal: options.signal });

  async function link(withLetter: string): Promise<string> {
    let letter = withLetter ? `&letter=${encodeURIComponent(withLetter)}${received ? "&reply=1" : ""}` : "";
    const writer = COLORED_LETTER.exec(withLetter)?.[1];
    if (writer !== undefined) {
      if (ownMark === undefined) {
        const bytes = crypto.getRandomValues(new Uint8Array(8));
        ownMark = Array.from(bytes, byte => byte.toString(16).padStart(2, "0")).join("");
      }
      palette[Number(writer)] = ownMark;
      letter += `&palette=${palette.join(".")}`;
    }
    const made = await Share.createLink({
      path: `intoss://${TOSS_APP_NAME}?from=share&mood=${options.mood()}${letter}`,
      ogImageUrl: SHARE_IMAGE,
    });
    if (!made) throw new Error("empty share link");
    if (writer !== undefined) store(`ink:${ownMark}`, "1");
    return made;
  }

  let sharing = false;
  button.addEventListener("click", async () => {
    if (sharing) return;
    sharing = true;
    const words = text();
    let letter = options.player()?.letter() ?? "";
    if (!shareable(letter)) letter = "";
    const notes = noteCount(letter);
    log("share_tap", "click", { mood: options.mood(), strings: letter ? letter.split("~")[1].split("_").length : 0,
      notes, reply: received ? 1 : 0 });
    try {
      let shared: string;
      try {
        try {
          shared = await link(letter);
        } catch (error) {
          if (!letter) throw error;
          // The longest link Toss accepts is not documented. Send the invitation alone.
          options.note(`toss: letter link failed, sending the invitation: ${String(error)}`);
          log("share_link_fallback", "event", { length: letter.length });
          letter = "";
          shared = await link("");
        }
      } catch (error) {
        options.note(`toss: share link failed: ${String(error)}`);
        options.announce(words.shareError);
        // Clear it unless playback has announced something since.
        window.setTimeout(() => {
          if (document.querySelector("#status")?.textContent === words.shareError) options.announce("");
        }, 4000);
        return;
      }
      const message = !letter ? words.message : received ? words.answer : noteCount(letter) > 0 ? words.song : words.strings;
      // Closing the sheet without sending is not an error worth a message.
      await Share.sendMessage({ message: `${message}\n${shared}` });
      // The sheet closes the same way whether or not a message was sent.
      log("share_sheet_closed", "event", { mood: options.mood(), letter: letter ? 1 : 0 });
      // Ask once, of someone who came back and liked it enough to share.
      if (visits >= 2 && stored("reviewed") === null && Review.request.isSupported()) {
        store("reviewed", "1");
        log("review_request", "event");
        await Review.request();
      }
    } catch (error) {
      options.note(`toss: share ended early: ${String(error)}`);
    } finally {
      sharing = false;
    }
  }, { signal: options.signal });

  let previous: InstrumentState | undefined;
  // The first strings to appear are the received letter's, not the visitor's.
  let awaitingLetter = false;
  let handPlayed = false;
  const host: TossHost = {
    ready(player) {
      if (!received) return;
      awaitingLetter = true;
      player.loadLetter(received, knownOwner);
    },
    instrument(state) {
      const before = previous;
      previous = state;
      if (!before) return;
      if (before.count === 0 && state.count > 0) {
        // The script may refuse a letter this module let through, such as one cut short.
        if (awaitingLetter && pitches(options.player()?.letter() ?? "") === pitches(received)) {
          log("letter_shown", "event", { strings: state.count, notes: receivedNotes, reply: query.get("reply") === "1" ? 1 : 0 });
          listen.hidden = receivedNotes === 0;
        } else {
          if (awaitingLetter) options.note("toss: the received letter was refused");
          log("first_string", "event");
        }
        awaitingLetter = false;
      }
      if (listening && !state.demoPlaying) {
        listening = false;
        labelListen();
      }
      // Played back by the example or a letter, a note is not the visitor's own.
      if (state.notesPlayed <= before.notesPlayed || state.demoPlaying) return;
      if (!handPlayed) {
        handPlayed = true;
        log("first_note", "event", { from_share: fromShare ? 1 : 0, letter: received ? 1 : 0 });
        store("played", "1");
        // Sharing is offered only once there is a sound worth sending.
        button.hidden = false;
      }
      try { void Device.triggerHaptic({ type: "tap" }).catch(() => {}); } catch { /* Unsupported app version. */ }
    },
    language() {
      const words = text();
      const label = received ? words.reply : words.share;
      button.setAttribute("aria-label", label);
      button.title = label;
      shortcut.textContent = words.shortcut;
      labelListen();
    },
  };
  return host;
}
