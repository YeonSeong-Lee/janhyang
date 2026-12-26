import { Fit, Layout, Rive, RuntimeLoader } from "@rive-app/webgl2-threads";
import wasmURL from "@rive-app/webgl2-threads/rive.wasm?url";
import threadsURL from "@rive-app/webgl2-threads/rive_threads.wasm?url";
import riveURL from "./janhyang.riv?url";

export interface InstrumentState {
  count: number;
  selected: number;
  frequency: number;
  notesPlayed: number;
  demoPlaying: boolean;
}

export interface GestureState {
  cursor: string;
  drawing: boolean;
  previewFrequency: number;
}

export interface Player {
  play(): void;
  pause(): void;
  stopGesture(): void;
  setHarmony(id: number): void;
  harmonyStrings(): void;
  playPhrase(): void;
  /** Starts or stops the falling drops that sound the strings. */
  toggleRain(): void;
  createString(length: number): void;
  selectString(direction: -1 | 1): void;
  pluckString(strength: number): void;
  /** The kept strings and the notes last played on them by hand, as link text; "" when there is none. */
  letter(): string;
  /** Lays a received letter's strings on the water. A faulty letter changes nothing. */
  loadLetter(text: string, knownOwner?: number): void;
  /** Plays a received letter's notes, or stops them. */
  playLetter(): void;
  /** Pressing a string rings it at once instead of taking hold of it. */
  setTapMode(on: boolean): void;
  /** Paints the water and its ink in skin `id`; see rive/skin.as. */
  setSkin(id: number): void;
  /** Silences the file's own sound while something else, such as an ad, has the screen. */
  setMuted(muted: boolean): void;
  /** Why the loaded runtime cannot make the file's sound, or null when nothing rules it out. */
  readonly soundRefusal: string | null;
  cleanup(): void;
}

export async function createPlayer(
  canvas: HTMLCanvasElement,
  note: (message: string) => void,
  onInstrumentChange: (state: InstrumentState, pan: number) => void,
  onGestureChange: (state: GestureState) => void = () => {},
  onAutomaticNote: (frequency: number, gain: number, pan: number) => void = () => {},
  onRainChange: (playing: boolean) => void = () => {},
): Promise<Player> {
  // Bundle the installed binaries. There is no compatibility fallback: it is for
  // browsers without WebAssembly SIMD, which the instrument's own scripts need.
  // Null is explicit, as the runtime's default fetches one from a CDN.
  RuntimeLoader.setWasmUrl(wasmURL);
  RuntimeLoader.setWasmFallbackUrl(null);
  RuntimeLoader.setWasmThreadsUrl(threadsURL);

  const rive = await new Promise<Rive>((resolve, reject) => {
    let instance: Rive;
    const timeout = setTimeout(() => {
      instance.cleanup();
      reject(new Error("Rive loading timed out"));
    }, 30000);
    try {
      instance = new Rive({
        src: riveURL,
        canvas,
        autoplay: false,
        stateMachines: "State Machine 1",
        autoBind: true,
        tabIndex: -1,
        // Every finger reaches the script, which keeps one owner for a pull
        // and lets each finger ring its own string when tapping.
        enableMultiTouch: true,
        enableGPUCanvas: true,
        layout: new Layout({ fit: Fit.Layout }),
        onLoad: () => {
          clearTimeout(timeout);
          resolve(instance);
        },
        onLoadError: (event) => {
          clearTimeout(timeout);
          instance.cleanup();
          reject(new Error(String(event.data)));
        },
      });
    } catch (error) {
      clearTimeout(timeout);
      reject(error);
    }
  });

  // The runtime falls back to a build without threads, and so without sound,
  // whenever the threaded one fails to load. It answers for the build that
  // loaded, but its types leave this out.
  const runtime = await RuntimeLoader.awaitInstance() as unknown as
    { riveScripting?: { audioRefusal?(): string | null } };
  const soundRefusal = runtime.riveScripting?.audioRefusal?.() ?? null;

  const model = rive.viewModelInstance;
  // The file is built into the same bundle as this code, so anything missing
  // is a broken file rather than an older one.
  const found = <T>(value: T | null | undefined, name: string): T => {
    if (value) return value;
    rive.cleanup();
    throw new Error(`The Rive file has no "${name}"`);
  };
  const number = (name: string) => found(model?.number(name), name);
  const string = (name: string) => found(model?.string(name), name);
  const trigger = (name: string) => found(model?.trigger(name), name);
  const count = number("stringCount");
  const selected = number("selectedString");
  const frequency = number("frequency");
  const notesPlayed = number("notesPlayed");
  const lengthFraction = number("lengthFraction");
  const pluckStrength = number("pluckStrength");
  const create = trigger("createString");
  const previous = trigger("previousString");
  const next = trigger("nextString");
  const pluck = trigger("pluckString");
  const cursor = string("cursor");
  const cancelGesture = number("cancelGesture");
  const harmony = number("harmony");
  const previewFrequency = number("previewFrequency");
  const drawing = number("drawing");
  const demoPlaying = number("demoPlaying");
  const seed = trigger("harmonyStrings");
  const phrase = trigger("playPhrase");
  const letter = string("letter");
  const letterIn = string("letterIn");
  const letterOwner = number("letterOwner");
  const playLetter = trigger("playLetter");
  const tapMode = number("tapMode");
  const skin = number("skin");
  // The same file also runs inside Toss, which keeps the water without a pond.
  const pond = import.meta.env.MODE === "toss" ? null : number("pondEnabled");
  if (pond) pond.value = 1;
  canvas.toggleAttribute("data-pond", !!pond);
  // A manual note, an echo and a drop can all arrive in one advance.
  const notePan = number("notePan");
  const echoPan = number("echoPan");
  const rainPan = number("rainPan");
  const stateProperties = [count, selected, frequency, notesPlayed, demoPlaying];
  let previousState: InstrumentState | undefined;
  const emitState = () => {
    const state = { count: count.value, selected: selected.value, frequency: frequency.value,
      notesPlayed: notesPlayed.value, demoPlaying: demoPlaying.value > 0 };
    // Several properties can change in one Rive advance. Announce that
    // resulting state once, after the runtime has applied the whole action.
    if (previousState && Object.keys(state).every((key) =>
      state[key as keyof InstrumentState] === previousState![key as keyof InstrumentState])) return;
    previousState = state;
    onInstrumentChange(state, notePan.value);
  };
  for (const property of stateProperties) property.on(emitState);
  emitState();
  // The file sounds the strings that answer a ripple itself; this is for the
  // page that has to make the sound.
  const echoCount = number("echoCount");
  const echoFrequency = number("echoFrequency");
  const echoGain = number("echoGain");
  const emitEcho = () => onAutomaticNote(echoFrequency.value, echoGain.value, echoPan.value);
  echoCount.on(emitEcho);

  const toggleRain = trigger("toggleRain");
  const rainPlaying = number("rainPlaying");
  const rainFrequency = number("rainFrequency");
  const rainImpacts = number("rainImpacts");
  const rainGain = number("rainGain");
  let previousImpacts = 0;
  const emitRainNote = () => {
    const impacts = rainImpacts.value;
    if (rainPlaying.value && impacts > previousImpacts) {
      onAutomaticNote(rainFrequency.value, rainGain.value, rainPan.value);
    }
    previousImpacts = impacts;
  };
  rainImpacts.on(emitRainNote);
  const emitRain = () => onRainChange(rainPlaying.value > 0);
  rainPlaying.on(emitRain);
  emitRain();

  let playing = false;
  let muted = false;
  const emitGesture = () => {
    const value = playing ? cursor.value : "default";
    canvas.style.cursor = ["grab", "grabbing", "crosshair", "pointer"].includes(value) ? value : "default";
    onGestureChange({ cursor: value, drawing: playing && drawing.value > 0,
      previewFrequency: playing ? previewFrequency.value : 0 });
  };
  const cancel = () => {
    cancelGesture.value++;
    canvas.style.cursor = playing ? "crosshair" : "default";
  };
  cursor.on(emitGesture);
  previewFrequency.on(emitGesture);
  drawing.on(emitGesture);
  let resizeFrame = 0;
  let resolution: MediaQueryList;

  function resize(): void {
    resizeFrame = 0;
    rive.resizeDrawingSurfaceToCanvas();
    note(`resized: ${canvas.width}x${canvas.height} @${devicePixelRatio}x`);
  }

  function scheduleResize(): void {
    if (!resizeFrame) resizeFrame = requestAnimationFrame(resize);
  }

  function watchResolution(): void {
    resolution?.removeEventListener("change", watchResolution);
    resolution = matchMedia(`(resolution: ${devicePixelRatio}dppx)`);
    resolution.addEventListener("change", watchResolution);
    scheduleResize();
  }

  const observer = new ResizeObserver(scheduleResize);
  observer.observe(canvas);
  resize();
  watchResolution();
  note(`loaded: artboard "${rive.activeArtboard}"`);
  note(`canvas: ${canvas.width}x${canvas.height} @${devicePixelRatio}x`);
  note(`isolated: ${window.crossOriginIsolated}`);
  if (soundRefusal) note(`file sound off: ${soundRefusal}`);

  return {
    soundRefusal,
    play() {
      playing = true;
      rive.volume = muted ? 0 : 1;
      rive.play();
      emitGesture();
      note("play");
    },
    pause() {
      playing = false;
      cancel();
      rive.volume = 0;
      // Let the runtime finish its paused frame and reset its clock, so
      // resuming does not advance by the time spent paused.
      rive.pause();
      emitGesture();
      note("pause");
    },
    stopGesture() { cancel(); },
    setHarmony(id) { harmony.value = id === 1 || id === 2 ? id : 0; },
    harmonyStrings() { seed.trigger(); },
    playPhrase() { phrase.trigger(); },
    toggleRain() { toggleRain.trigger(); },
    createString(length) {
      lengthFraction.value = length;
      create.trigger();
    },
    selectString(direction) {
      (direction < 0 ? previous : next).trigger();
    },
    pluckString(strength) {
      pluckStrength.value = strength;
      pluck.trigger();
    },
    letter() { return letter.value; },
    loadLetter(text, knownOwner = -1) {
      letterOwner.value = knownOwner;
      letterIn.value = text;
    },
    playLetter() { playLetter.trigger(); },
    setTapMode(on) { tapMode.value = on ? 1 : 0; },
    setSkin(id) { skin.value = id; },
    setMuted(on) {
      muted = on;
      rive.volume = playing && !muted ? 1 : 0;
    },
    cleanup() {
      cursor.off(emitGesture);
      previewFrequency.off(emitGesture);
      drawing.off(emitGesture);
      for (const property of stateProperties) property.off(emitState);
      echoCount.off(emitEcho);
      rainPlaying.off(emitRain);
      rainImpacts.off(emitRainNote);
      observer.disconnect();
      resolution.removeEventListener("change", watchResolution);
      cancelAnimationFrame(resizeFrame);
      rive.cleanup();
    },
  };
}
