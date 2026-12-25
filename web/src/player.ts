import { Fit, Layout, Rive, RuntimeLoader } from "@rive-app/webgl2-threads";
import wasmURL from "@rive-app/webgl2-threads/rive.wasm?url";
import fallbackURL from "@rive-app/webgl2-threads/rive_fallback.wasm?url";
import threadsURL from "@rive-app/webgl2-threads/rive_threads.wasm?url";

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
  /** Available on files that can sound strings with falling drops. */
  toggleRain?: () => void;
  createString(length: number): void;
  selectString(direction: -1 | 1): void;
  pluckString(strength: number): void;
  /** The kept strings and the notes last played on them by hand, as link text; "" when there is none. */
  letter(): string;
  /** Lays a received letter's strings on the water. A faulty letter changes nothing. */
  loadLetter(text: string, knownOwner?: number): void;
  /** Plays a received letter's notes, or stops them. */
  playLetter(): void;
  /** False for a Rive file older than tapping, which only pulls. */
  readonly canTap: boolean;
  /** Pressing a string rings it at once instead of taking hold of it. */
  setTapMode(on: boolean): void;
  /** False for a Rive file older than skins, which has one water. */
  readonly canSkin: boolean;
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
  // Bundle the installed binaries, including the compatibility fallback.
  RuntimeLoader.setWasmUrl(wasmURL);
  RuntimeLoader.setWasmFallbackUrl(fallbackURL);
  RuntimeLoader.setWasmThreadsUrl(threadsURL);

  const rive = await new Promise<Rive>((resolve, reject) => {
    let instance: Rive;
    const timeout = setTimeout(() => {
      instance.cleanup();
      reject(new Error("Rive loading timed out"));
    }, 30000);
    try {
      instance = new Rive({
        src: `${import.meta.env.BASE_URL}janhyang.riv`,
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
  const count = model?.number("stringCount");
  const selected = model?.number("selectedString");
  const frequency = model?.number("frequency");
  const notesPlayed = model?.number("notesPlayed");
  const lengthFraction = model?.number("lengthFraction");
  const pluckStrength = model?.number("pluckStrength");
  const create = model?.trigger("createString");
  const previous = model?.trigger("previousString");
  const next = model?.trigger("nextString");
  const pluck = model?.trigger("pluckString");
  const cursor = model?.string("cursor");
  const cancelGesture = model?.number("cancelGesture");
  const harmony = model?.number("harmony");
  const previewFrequency = model?.number("previewFrequency");
  const drawing = model?.number("drawing");
  const demoPlaying = model?.number("demoPlaying");
  const seed = model?.trigger("harmonyStrings");
  const phrase = model?.trigger("playPhrase");
  if (!count || !selected || !frequency || !notesPlayed || !lengthFraction || !pluckStrength ||
      !create || !previous || !next || !pluck || !cursor || !cancelGesture || !harmony ||
      !previewFrequency || !drawing || !demoPlaying || !seed || !phrase) {
    rive.cleanup();
    throw new Error("The instrument's controls are missing from the Rive file");
  }
  // Letters arrived with a later Rive file. A cached older file still plays.
  const letter = model?.string("letter");
  const letterIn = model?.string("letterIn");
  const letterOwner = model?.number("letterOwner");
  const playLetter = model?.trigger("playLetter");
  // Tapping arrived later still, and skins after it.
  const tapMode = model?.number("tapMode");
  const skin = model?.number("skin");
  // The same file also runs inside Toss. Older cached exports have no pond.
  const pond = import.meta.env.MODE === "toss" ? null : model?.number("pondEnabled");
  if (pond) pond.value = 1;
  canvas.toggleAttribute("data-pond", !!pond);
  // A manual note, an echo and a drop can all arrive in one advance.
  // A cached file without their positions keeps the sound centred.
  const notePan = model?.number("notePan");
  const echoPan = model?.number("echoPan");
  const rainPan = model?.number("rainPan");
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
    onInstrumentChange(state, notePan?.value ?? 0);
  };
  for (const property of stateProperties) property.on(emitState);
  emitState();
  // Strings answering a ripple arrived after skins. The file sounds them
  // itself; this is for the page that has to make the sound.
  const echoCount = model?.number("echoCount");
  const echoFrequency = model?.number("echoFrequency");
  const echoGain = model?.number("echoGain");
  const emitEcho = () => {
    if (echoFrequency && echoGain) onAutomaticNote(echoFrequency.value, echoGain.value, echoPan?.value ?? 0);
  };
  echoCount?.on(emitEcho);

  const toggleRain = model?.trigger("toggleRain");
  const rainPlaying = model?.number("rainPlaying");
  const rainFrequency = model?.number("rainFrequency");
  // Earlier files consumed a drop on its first hit and counted that catch as a note.
  const rainImpacts = model?.number("rainImpacts") ?? model?.number("rainCaught");
  const rainGain = model?.number("rainGain");
  let previousImpacts = 0;
  const emitRainNote = () => {
    const impacts = rainImpacts?.value ?? 0;
    if (rainPlaying?.value && rainFrequency && impacts > previousImpacts) {
      onAutomaticNote(rainFrequency.value, rainGain?.value ?? 0.625, rainPan?.value ?? 0);
    }
    previousImpacts = impacts;
  };
  rainImpacts?.on(emitRainNote);
  const emitRain = () => onRainChange((rainPlaying?.value ?? 0) > 0);
  rainPlaying?.on(emitRain);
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
    toggleRain: toggleRain && rainPlaying && rainFrequency && rainImpacts ? () => toggleRain.trigger() : undefined,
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
    letter() { return letter?.value ?? ""; },
    loadLetter(text, knownOwner = -1) {
      if (letterOwner) letterOwner.value = knownOwner;
      if (letterIn) letterIn.value = text;
    },
    playLetter() { playLetter?.trigger(); },
    canTap: Boolean(tapMode),
    setTapMode(on) { if (tapMode) tapMode.value = on ? 1 : 0; },
    canSkin: Boolean(skin),
    setSkin(id) { if (skin) skin.value = id; },
    setMuted(on) {
      muted = on;
      rive.volume = playing && !muted ? 1 : 0;
    },
    cleanup() {
      cursor.off(emitGesture);
      previewFrequency.off(emitGesture);
      drawing.off(emitGesture);
      for (const property of stateProperties) property.off(emitState);
      echoCount?.off(emitEcho);
      rainPlaying?.off(emitRain);
      rainImpacts?.off(emitRainNote);
      observer.disconnect();
      resolution.removeEventListener("change", watchResolution);
      cancelAnimationFrame(resizeFrame);
      rive.cleanup();
    },
  };
}
