// Water letters: the share capsule, a received tune and the reply that sends
// it on. The web and Toss builds share this loop; each supplies a channel
// that turns a query into a link and hands the message to the platform.
import { messages } from "./i18n";
import type { InstrumentState, Player } from "./player";
import "./letters.css";

export interface LetterHost {
  ready(player: Player): void;
  instrument(state: InstrumentState): void;
  language(): void;
  /** The greeting for a received letter until the visitor answers it, or "". */
  greeting(): string;
}

export interface LetterChannel {
  /** Turns the entry query into a link someone else can open. */
  link(query: string): Promise<string>;
  /** Offers the message and link. "copied" means the page must say where the link went. */
  send(message: string, link: string): Promise<"sent" | "copied">;
}

type Log = (name: string, type: "event" | "click", params?: Record<string, string | number>) => void;

const MOODS = 3;
// The Rive script validates every field after this envelope check.
const LEGACY_LETTER = /^1~[0-9._]{1,700}~[0-9._]{0,400}$/;
const COLORED_LETTER = /^2~[0-9._]{1,700}~[0-9._]{0,400}~([0-9]|1[0-5])$/;

export function shareable(text: string): boolean {
  return LEGACY_LETTER.test(text) || COLORED_LETTER.test(text);
}

// A palette slot carries a random mark for this exchange. A device remembers
// only the marks it sent, so it can recognise its strings in a forwarded reply.
function readPalette(text: string): string[] {
  if (text.length > 16 * 17 - 1) return [];
  const marks = text.split(".");
  return marks.length <= 16 && marks.every(mark => mark === "" || /^[0-9a-f]{16}$/.test(mark)) ? marks : [];
}

function pitches(letter: string): string {
  return (letter.split("~")[1] ?? "").split("_").map(line => line.split(".")[4]).join(",");
}

function noteCount(letter: string): number {
  const notes = letter.split("~")[2] ?? "";
  return notes ? notes.split("_").length : 0;
}

export function connectLetters(options: {
  /** The query the page was opened with. */
  query: URLSearchParams;
  /** Prefix for what this device remembers between visits. */
  storage: string;
  channel: LetterChannel;
  mood(): number;
  setMood(index: number): void;
  announce(message: string): void;
  note(line: string): void;
  canPlay(): boolean;
  player(): Player | undefined;
  signal: AbortSignal;
  log?: Log;
  /** Each note the visitor plays by hand. */
  played?(): void;
  /** After the share sheet closed, whether or not anything was sent. */
  shared?(): Promise<void>;
}): LetterHost {
  const { query, channel, signal } = options;
  const log: Log = options.log ?? (() => {});

  function stored(key: string): string | null {
    try { return localStorage.getItem(`${options.storage}${key}`); } catch { return null; }
  }
  function store(key: string, value: string): void {
    try { localStorage.setItem(`${options.storage}${key}`, value); } catch { /* This visit only. */ }
  }

  const sharedMood = Number(query.get("mood") ?? NaN);
  const fromShare = query.get("from") === "share";
  if (fromShare && Number.isInteger(sharedMood) && sharedMood >= 0 && sharedMood < MOODS) options.setMood(sharedMood);
  const incoming = query.get("letter") ?? "";
  const received = fromShare && shareable(incoming) ? incoming : "";
  const palette = COLORED_LETTER.test(received) ? readPalette(query.get("palette") ?? "") : [];
  const knownOwner = palette.findIndex(mark => mark !== "" && stored(`ink:${mark}`) !== null);
  let ownMark = knownOwner >= 0 ? palette[knownOwner] : undefined;
  const receivedNotes = noteCount(received);

  const button = document.createElement("button");
  button.id = "share";
  button.type = "button";
  button.hidden = stored("played") === null;
  button.innerHTML = '<svg class="dock-icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 15V4M8 8l4-4 4 4M6 12v6a2 2 0 0 0 2 2h8a2 2 0 0 0 2-2v-6" /></svg>';
  button.addEventListener("animationend", () => button.removeAttribute("data-new"), { signal });
  document.querySelector(".controls details")!.after(button);
  // Sound needs a touch first, so a received tune waits for this button.
  const listen = document.createElement("button");
  listen.id = "listen";
  listen.type = "button";
  listen.hidden = true;
  document.querySelector(".controls")!.before(listen);
  let listening = false;
  // A received letter is greeted until the visitor listens or plays.
  let greeting = false;

  function labelListen(): void {
    listen.textContent = listening ? messages.letterStop : messages.letterListen;
    listen.setAttribute("aria-pressed", String(listening));
  }
  function greetingText(): string {
    return !greeting ? "" : receivedNotes > 0 ? messages.letterArrived : messages.letterArrivedStrings;
  }
  function dismissGreeting(): void {
    const text = greetingText();
    greeting = false;
    if (text && document.querySelector("#status")?.textContent === text) options.announce("");
  }
  listen.addEventListener("click", () => {
    const player = options.player();
    if (!player || !options.canPlay()) return;
    if (!listening) log("letter_listen", "click", { notes: receivedNotes });
    dismissGreeting();
    listening = !listening;
    player.playLetter();
    labelListen();
  }, { signal });

  async function link(withLetter: string): Promise<string> {
    let path = `from=share&mood=${options.mood()}`;
    if (withLetter) path += `&letter=${encodeURIComponent(withLetter)}${received ? "&reply=1" : ""}`;
    const writer = COLORED_LETTER.exec(withLetter)?.[1];
    if (writer !== undefined) {
      if (ownMark === undefined) {
        const bytes = crypto.getRandomValues(new Uint8Array(8));
        ownMark = Array.from(bytes, byte => byte.toString(16).padStart(2, "0")).join("");
      }
      palette[Number(writer)] = ownMark;
      path += `&palette=${palette.join(".")}`;
    }
    const made = await channel.link(path);
    if (!made) throw new Error("empty share link");
    if (writer !== undefined) store(`ink:${ownMark}`, "1");
    return made;
  }

  function notify(message: string): void {
    options.announce(message);
    // Clear it unless playback has announced something since.
    window.setTimeout(() => {
      if (document.querySelector("#status")?.textContent === message) options.announce("");
    }, 4000);
  }

  let sharing = false;
  button.addEventListener("click", async () => {
    if (sharing) return;
    sharing = true;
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
          // A platform may refuse a long link. Send the invitation alone.
          options.note(`letter link failed, sending the invitation: ${String(error)}`);
          log("share_link_fallback", "event", { length: letter.length });
          letter = "";
          shared = await link("");
        }
      } catch (error) {
        options.note(`share link failed: ${String(error)}`);
        notify(messages.letterError);
        return;
      }
      const message = !letter ? messages.letterInvite : received ? messages.letterAnswer
        : notes > 0 ? messages.letterSong : messages.letterStrings;
      let result: "sent" | "copied";
      try {
        result = await channel.send(message, shared);
      } catch (error) {
        // Closing a share sheet without sending is not an error worth a message.
        if ((error as DOMException)?.name === "AbortError") return;
        options.note(`share failed: ${String(error)}`);
        notify(messages.letterError);
        return;
      }
      if (result === "copied") notify(messages.letterCopied);
      // The sheet closes the same way whether or not a message was sent.
      log("share_sheet_closed", "event", { mood: options.mood(), letter: letter ? 1 : 0 });
      await options.shared?.();
    } catch (error) {
      options.note(`share ended early: ${String(error)}`);
    } finally {
      sharing = false;
    }
  }, { signal });

  let previous: InstrumentState | undefined;
  // The first strings to appear are the received letter's, not the visitor's.
  let awaitingLetter = false;
  let handPlayed = false;
  return {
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
          greeting = true;
          options.announce(greetingText());
        } else {
          if (awaitingLetter) options.note("the received letter was refused");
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
        dismissGreeting();
        // Sharing is offered only once there is a sound worth sending.
        if (button.hidden) {
          button.hidden = false;
          button.toggleAttribute("data-new", true);
        }
      }
      options.played?.();
    },
    language() {
      const label = received ? messages.letterReply : messages.letterShare;
      button.setAttribute("aria-label", label);
      button.title = label;
      labelListen();
    },
    greeting: greetingText,
  };
}

/** The open web: the system share sheet where there is one, the clipboard elsewhere. */
export const webChannel: LetterChannel = {
  async link(query) {
    const address = new URL(import.meta.env.BASE_URL, location.href);
    address.search = query;
    return address.href;
  },
  async send(message, link) {
    const data = { title: messages.brand, text: message, url: link };
    if (navigator.share && (!navigator.canShare || navigator.canShare(data))) {
      await navigator.share(data);
      return "sent";
    }
    await navigator.clipboard.writeText(`${message}\n${link}`);
    return "copied";
  },
};
