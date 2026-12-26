import { locale, messages, numbers, setLanguage, translate, translateDocument } from "./i18n";
import { prepareIsolation } from "./isolation";
import type { GestureState, InstrumentState } from "./player";
import { harmonies, midiOf, noteName, centsFromNote, pitchLabel } from "./harmony";
import { createDragGuide } from "./drag-guide";
import { createPointerSession } from "./pointer-session";
import { createPlaybackSession, type PlaybackState } from "./playback-session";
import { canPlayFallback, createFallbackSound, type FallbackSound } from "./fallback-sound";
import { connectLetters, webChannel, type LetterHost } from "./letters";
import { connectSkins, type SkinHost } from "./skins";
import type { SkinAds, SkinStore } from "./skin-session";
import "./harmony.css";

const canvas = document.querySelector<HTMLCanvasElement>("#stage")!;
const report = document.querySelector<HTMLPreElement>("#report")!;
const notice = document.querySelector<HTMLDivElement>("#notice")!;
const status = document.querySelector<HTMLParagraphElement>("#status")!;
const loadingScreen = document.querySelector<HTMLElement>("#loading-screen")!;
const loadingCaption = document.querySelector<HTMLParagraphElement>("#loading-caption")!;
const waterIntro = document.querySelector<HTMLElement>(".water-intro")!;
const playback = document.querySelector<HTMLButtonElement>("#playback")!;
const playbackLabel = playback.querySelector("span")!;
const retry = document.querySelector<HTMLButtonElement>("#retry")!;
const instrumentControls = document.querySelector<HTMLFieldSetElement>("#instrument-controls")!;
const instrumentHint = document.querySelector<HTMLParagraphElement>("#instrument-hint")!;
const selection = document.querySelector<HTMLParagraphElement>("#selection")!;
const stringLength = document.querySelector<HTMLSelectElement>("#string-length")!;
const strength = document.querySelector<HTMLSelectElement>("#pluck-strength")!;
const createString = document.querySelector<HTMLButtonElement>("#create-string")!;
const previousString = document.querySelector<HTMLButtonElement>("#previous-string")!;
const nextString = document.querySelector<HTMLButtonElement>("#next-string")!;
const pluckString = document.querySelector<HTMLButtonElement>("#pluck-string")!;
const harmonyMood = document.querySelector<HTMLSelectElement>("#harmony-mood")!;
const harmonyGuide = document.querySelector<HTMLInputElement>("#harmony-guide")!;
const harmonyChord = document.querySelector<HTMLElement>("#harmony-chord")!;
const harmonyNotes = document.querySelector<HTMLElement>("#harmony-notes")!;
const harmonyNote = document.querySelector<HTMLElement>("#harmony-note")!;
const harmonyDescription = document.querySelector<HTMLElement>("#harmony-description")!;
const harmonyFeedback = document.querySelector<HTMLElement>("#harmony-feedback")!;
const harmonySeed = document.querySelector<HTMLButtonElement>("#harmony-seed")!;
const harmonyPluck = document.querySelector<HTMLButtonElement>("#harmony-pluck")!;
const harmonyDemo = document.querySelector<HTMLButtonElement>("#harmony-demo")!;
const tapMode = document.querySelector<HTMLButtonElement>("#tap-mode")!;
const tapLabel = tapMode.querySelector("span")!;
const rainMode = document.querySelector<HTMLButtonElement>("#rain-mode")!;
const rainHint = document.querySelector<HTMLElement>("#rain-hint")!;
const help = document.querySelector<HTMLDetailsElement>(".controls details")!;
const menu = help.querySelector("summary")!;
const languagePicker = document.querySelector<HTMLSelectElement>("#language")!;
const motion = window.matchMedia("(prefers-reduced-motion: reduce)");
const debug = new URLSearchParams(location.search).has("debug");
const lines: string[] = [];
const events = new AbortController();
let instrument: InstrumentState = { count: 0, selected: 0, frequency: 0, notesPlayed: 0, demoPlaying: false };
let lastPlucked = false;
let gesture: GestureState = { cursor: "crosshair", drawing: false, previewFrequency: 0 };
let harmonyIndex = 0;
// Not remembered between visits: turning it on is a click, which lets the
// first tap sound, as a touch press alone may not.
let tapping = false;
let adMuted = false;
let host: LetterHost | undefined;
let skins: SkinHost | undefined;
const dragGuide = createDragGuide(canvas, () => harmonyGuide.checked ? harmonyIndex : null);
const pointerSession = createPointerSession(canvas, {
  enabled: canPlayInstrument,
  guideEnabled: () => !help.open,
  show: dragGuide.render,
  stop: () => session.player?.stopGesture(),
});

const isolation = prepareIsolation(new URL(`${import.meta.env.BASE_URL}coi.js`, document.baseURI), note);
// Web Audio plays each note where the file cannot sound by itself.
let fallbackSound: FallbackSound | undefined;
// Isolation alone does not promise the file's sound; the loaded player tells.
let fileSounds = false;
// How hard a note sounds when the page cannot tell, the middle of the range.
const FALLBACK_GAIN = 0.6;
function startFallbackSound(): void {
  if (fallbackSound || !canPlayFallback()) return;
  const sound = fallbackSound = createFallbackSound(note);
  for (const type of ["pointerdown", "pointerup", "click", "keydown"] as const) {
    document.addEventListener(type, () => sound.unlock(), { capture: true, passive: true, signal: events.signal });
  }
}
// Without isolation the file's own sound cannot start, as Toss on Android
// showed, so there is no need to wait for the player's answer.
if (!window.crossOriginIsolated) startFallbackSound();
const session = createPlaybackSession({
  reducedMotion: motion.matches,
  audioUnavailable: () => !fileSounds && !fallbackSound,
  load: async (signal) => {
    if (await isolation === "reloading" || signal.aborted) return;
    const { createPlayer } = await import("./player");
    if (signal.aborted) return;
    const player = await createPlayer(canvas, note, updateInstrument, updateGesture,
      (frequency, gain, pan) => fallbackSound?.play(frequency, gain, pan),
      playing => rainMode.setAttribute("aria-pressed", String(playing)));
    fileSounds = player.soundRefusal === null;
    if (!fileSounds) startFallbackSound();
    rainMode.hidden = false;
    rainHint.hidden = false;
    player.setHarmony(harmonyIndex);
    player.setTapMode(tapping);
    host?.ready(player);
    skins?.ready(player);
    return player;
  },
  changed: renderPlayback,
  failed: (error) => note(`load error: ${String(error)}`),
});

function updateHarmony(): void {
  const ready = canPlayInstrument();
  harmonyMood.disabled = !ready;
  harmonySeed.hidden = instrument.count > 0;
  harmonyPluck.hidden = instrument.count === 0;
  harmonySeed.setAttribute("aria-disabled", String(!ready));
  harmonyPluck.setAttribute("aria-disabled", String(!ready || instrument.count === 0));
  harmonyDemo.setAttribute("aria-disabled", String(!ready || instrument.count === 0));
  const demo = ready && instrument.demoPlaying;
  harmonyDemo.setAttribute("aria-pressed", String(demo));
  harmonyDemo.textContent = demo ? messages.stopDemo : messages.demo;
  const frequency = gesture.drawing ? gesture.previewFrequency : instrument.frequency;
  const name = noteName(frequency);
  harmonyNote.textContent = name;
  harmonyNote.setAttribute("aria-label", translate(gesture.drawing ? "drawPitch" : "selectedPitch", { pitch: pitchLabel(frequency) }));
  const pitchClass = frequency > 0 && Math.abs(centsFromNote(frequency)) < 1 ? ((midiOf(frequency) % 12) + 12) % 12 : -1;
  for (const tone of harmonyNotes.children) {
    (tone as HTMLElement).dataset.active = String(Number((tone as HTMLElement).dataset.pitch) === pitchClass);
  }
  const message = session.state.phase === "failed" ? messages.afterReload
    : session.state.phase === "loading" ? messages.preparing
    : !ready ? messages.pressPlay
    : gesture.drawing ? frequency > 0 ? translate("drawnPitch", { pitch: pitchLabel(frequency) }) : messages.drawLonger
    : demo ? messages.demoFeedback
    : instrument.count === 0 ? messages.drawFeedback
    : instrument.count < 3 ? messages.moreStrings
    : tapping && !tapMode.hidden ? messages.tapPlayOwn
    : messages.playOwn;
  if (harmonyFeedback.textContent !== message) harmonyFeedback.textContent = message;
}

function showHarmony(): void {
  const harmony = harmonies[harmonyIndex];
  harmonyChord.textContent = harmony.chord;
  harmonyDescription.textContent = messages[harmony.hint];
  harmonyNotes.replaceChildren(...harmony.notes.map((pitch) => {
    const tone = document.createElement("span");
    tone.className = "harmony-tone";
    tone.dataset.pitch = String(pitch);
    tone.textContent = messages.noteNames[pitch];
    return tone;
  }));
  updateHarmony();
}

function note(line: string): void {
  if (debug) {
    lines.push(line);
    if (lines.length > 50) lines.shift();
    report.hidden = false;
    report.textContent = lines.join("\n");
  }
  console.info(`[janhyang] ${line}`);
}

function announce(message: string, visible = true): void {
  status.textContent = message;
  status.classList.toggle("visually-hidden", !visible);
  notice.classList.toggle("message", visible && Boolean(message));
}

function canPlayInstrument(): boolean { return session.canPlay; }

function syncSound(): void {
  const muted = adMuted || document.hidden;
  session.player?.setMuted(muted);
  fallbackSound?.hold(muted || !session.canPlay);
}

function updateInstrumentControls(): void {
  const ready = canPlayInstrument();
  createString.setAttribute("aria-disabled", String(!ready));
  for (const button of [previousString, nextString, pluckString]) {
    button.setAttribute("aria-disabled", String(!ready || instrument.count === 0));
  }
  instrumentHint.textContent = session.state.phase === "failed" ? messages.afterReload
    : session.state.phase === "loading" ? messages.loading
    : !ready ? messages.pressPlay : messages.keyboard;
  if (!ready) pointerSession.cancel();
  updateHarmony();
}

function renderSelection(): void {
  const description = instrument.count === 0 ? messages.empty : translate("selection", {
    count: numbers.format(instrument.count), selected: numbers.format(instrument.selected), pitch: pitchLabel(instrument.frequency),
  });
  const message = lastPlucked ? translate("played", { selection: description }) : description;
  if (selection.textContent !== message) selection.textContent = message;
}

function updateInstrument(state: InstrumentState, pan: number): void {
  lastPlucked = state.notesPlayed > instrument.notesPlayed;
  // The struck string is the selected one when the count moves.
  if (lastPlucked) fallbackSound?.play(state.frequency, FALLBACK_GAIN, pan);
  if (instrument.count === 0 && state.count > 0) waterIntro.toggleAttribute("data-played", true);
  const seeded = instrument.count === 0 && state.count > 0 && document.activeElement === harmonySeed;
  instrument = state;
  host?.instrument(state);
  renderSelection();
  updateInstrumentControls();
  if (seeded) harmonyDemo.focus();
}

function renderPlayback(state: Readonly<PlaybackState>): void {
  const loading = state.phase === "loading";
  const failed = state.phase === "failed";
  loadingScreen.hidden = state.curtain === "hidden";
  loadingScreen.setAttribute("aria-hidden", String(state.curtain !== "visible"));
  loadingScreen.dataset.state = state.curtain === "leaving" ? "leaving" : "loading";
  loadingCaption.textContent = state.slow ? messages.slowCaption : messages.preparing;
  // A received letter's greeting outlasts the routine "ready", not a pause or a fault.
  const greeting = host?.greeting() ?? "";
  if (greeting && (!state.announcement || state.announcement === "ready")) announce(greeting);
  else announce(state.announcement ? messages[state.announcement] : "", state.visibleAnnouncement);
  retry.hidden = !failed;
  if (failed && document.activeElement === playback) retry.focus();
  playback.hidden = failed;
  playback.dataset.phase = state.phase;
  playback.setAttribute("aria-disabled", String(loading));
  const action = loading ? messages.busy : state.phase === "playing" ? messages.pause : messages.play;
  // The button shows only an icon. The same word names it and serves as its tooltip.
  playbackLabel.textContent = action;
  playback.title = action;
  canvas.inert = state.phase !== "playing";
  rainMode.disabled = state.phase !== "playing";
  syncSound();
  updateInstrumentControls();
  skins?.playback();
}

function updateGesture(state: GestureState): void {
  gesture = state;
  pointerSession.observe(state);
  updateHarmony();
}

playback.addEventListener("click", () => session.toggle(), { signal: events.signal });
rainMode.addEventListener("click", () => {
  if (canPlayInstrument()) session.player?.toggleRain();
}, { signal: events.signal });

document.addEventListener("visibilitychange", syncSound, { signal: events.signal });

canvas.addEventListener("pointerdown", (event) => {
  if (event.button === 0 && canPlayInstrument()) waterIntro.toggleAttribute("data-played", true);
}, { signal: events.signal });

retry.addEventListener("click", () => location.reload(), { signal: events.signal });

harmonyMood.addEventListener("change", () => {
  if (!canPlayInstrument()) return;
  harmonyIndex = Number(harmonyMood.value);
  session.player!.setHarmony(harmonyIndex);
  showHarmony();
}, { signal: events.signal });
tapMode.addEventListener("click", () => {
  tapping = !tapping;
  tapMode.setAttribute("aria-pressed", String(tapping));
  session.player?.setTapMode(tapping);
  updateHarmony();
}, { signal: events.signal });

// The share capsule leaves a narrow dock too little room for some languages'
// labels, so there the mode keeps only its icon rather than grow a second line.
// Measured, since the room a label needs differs by language and by font. Only
// beside the share capsule: three controls leave enlarged text its room.
function fitTapMode(): void {
  tapMode.removeAttribute("data-compact");
  tapLabel.classList.remove("visually-hidden");
  const share = document.querySelector<HTMLElement>("#share");
  if (tapMode.hidden || !share || share.hidden) return;
  const height = tapLabel.getBoundingClientRect().height;
  tapLabel.style.whiteSpace = "nowrap";
  const line = tapLabel.getBoundingClientRect().height;
  tapLabel.style.whiteSpace = "";
  if (height <= line + 1) return;
  tapMode.toggleAttribute("data-compact", true);
  tapLabel.classList.add("visually-hidden");
}
window.addEventListener("resize", fitTapMode, { signal: events.signal });
// The share capsule and the mode both appear by losing `hidden`. The menu's
// contents change often while playing, so only the dock's own row counts.
const dock = document.querySelector<HTMLElement>(".controls")!;
const dockChanges = new MutationObserver(records => {
  if (records.some(record => record.target === dock || record.target.parentElement === dock)) fitTapMode();
});
dockChanges.observe(dock, { attributeFilter: ["hidden"], subtree: true, childList: true });
events.signal.addEventListener("abort", () => dockChanges.disconnect());
harmonySeed.addEventListener("click", () => {
  if (canPlayInstrument() && instrument.count === 0) session.player!.harmonyStrings();
}, { signal: events.signal });
harmonyPluck.addEventListener("click", () => {
  if (canPlayInstrument() && instrument.count > 0) session.player!.pluckString(Number(strength.value));
}, { signal: events.signal });
harmonyDemo.addEventListener("click", () => {
  if (canPlayInstrument() && instrument.count > 0) session.player!.playPhrase();
}, { signal: events.signal });
help.addEventListener("toggle", () => {
  if (help.open) {
    pointerSession.cancel();
  }
}, { signal: events.signal });

window.addEventListener("keydown", (event) => {
  if (event.key === "Escape" && canPlayInstrument()) {
    pointerSession.cancel();
  }
}, { signal: events.signal });

createString.addEventListener("click", () => {
  if (canPlayInstrument()) session.player!.createString(Number(stringLength.value));
}, { signal: events.signal });
previousString.addEventListener("click", () => {
  if (canPlayInstrument() && instrument.count > 0) session.player!.selectString(-1);
}, { signal: events.signal });
nextString.addEventListener("click", () => {
  if (canPlayInstrument() && instrument.count > 0) session.player!.selectString(1);
}, { signal: events.signal });
pluckString.addEventListener("click", () => {
  if (canPlayInstrument() && instrument.count > 0) session.player!.pluckString(Number(strength.value));
}, { signal: events.signal });

motion.addEventListener("change", () => session.setReducedMotion(motion.matches), { signal: events.signal });

window.addEventListener("error", (event) => note(`error: ${event.message}`), { signal: events.signal });
window.addEventListener("unhandledrejection", (event) => note(`rejection: ${String(event.reason)}`), { signal: events.signal });

function cleanup(persisted = false): void {
  session.dispose(persisted);
  if (persisted) return;
  events.abort();
  pointerSession.cleanup();
}

window.addEventListener("pagehide", (event) => cleanup(event.persisted), { signal: events.signal });
if (import.meta.hot) import.meta.hot.dispose(() => cleanup());

function renderLanguage(): void {
  languagePicker.value = locale;
  translateDocument(languagePicker.selectedOptions[0].dir);
  // The icon-only menu shows its name as a tooltip; the mode explains itself in one.
  menu.title = messages.menu;
  tapMode.title = messages.tapHint;
  rainMode.title = messages.rainHint;
  help.hidden = false;
  canvas.removeAttribute("lang");
  renderSelection();
  showHarmony();
  host?.language();
  skins?.language();
  pointerSession.observe(gesture);
  fitTapMode();
}

languagePicker.addEventListener("change", async () => {
  try {
    if (!await setLanguage(languagePicker.value) || events.signal.aborted) return;
  } catch (error) {
    if (events.signal.aborted) return;
    languagePicker.value = locale;
    note(`language load error: ${error}`);
    announce(messages.languageError);
    return;
  }
  try { localStorage.setItem(languagePicker.name, locale); } catch { /* Use the selection for this visit. */ }
  renderLanguage();
  renderPlayback(session.state);
}, { signal: events.signal });

async function start(): Promise<void> {
  // The player and the language file do not depend on each other. Reduced
  // motion downloads nothing until play, and a page about to reload for
  // isolation loads nothing twice. A failure is reported where it is awaited.
  if (window.crossOriginIsolated && !motion.matches) void import("./player").catch(() => {});
  await setLanguage(document.documentElement.lang).catch(error => note(`language load error: ${error}`));
  if (events.signal.aborted) return;
  const letters = {
    mood: () => harmonyIndex,
    setMood: (index: number) => {
      harmonyIndex = index;
      harmonyMood.value = String(index);
    },
    announce,
    note,
    canPlay: canPlayInstrument,
    player: () => session.player,
    signal: events.signal,
  };
  // Vite drops this branch, and with it the Toss SDK, from every other build.
  const toss = import.meta.env.MODE === "toss";
  let ads: SkinAds | undefined;
  let kept: SkinStore | undefined;
  if (toss) {
    try {
      const connected = (await import("./toss/toss")).connectToss(letters);
      host = connected?.letters;
      ads = connected?.ads;
      kept = connected?.kept;
    } catch (error) {
      note(`toss host unavailable: ${String(error)}`);
    }
    if (events.signal.aborted) return;
  } else {
    host = connectLetters({ ...letters, query: new URLSearchParams(location.search), storage: "janhyang:",
      channel: webChannel });
  }
  // The open web offers every skin. In Toss each further skin is a rewarded ad's prize.
  skins = connectSkins({
    storage: toss ? "janhyang:toss:" : "janhyang:",
    free: !toss,
    ads,
    store: kept,
    player: () => session.player,
    canPlay: canPlayInstrument,
    announce,
    note,
    // Toss asks a mini-app to fall silent while an ad plays and to sound again after it.
    quiet: (on) => {
      adMuted = on;
      syncSound();
      note(`ads: sound ${on ? "held" : "back"}`);
    },
    signal: events.signal,
  });
  // Revealed with its translation, so it never shows the Korean placeholder.
  tapMode.hidden = false;
  instrumentControls.hidden = false;
  renderLanguage();
  session.start();
}
void start();
