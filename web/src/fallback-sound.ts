// The file makes its own sound on an audio thread, which a browser allows
// only on a cross origin isolated page. Some hosts never become isolated;
// Toss on Android reported `isolated: false` with the isolation worker in
// place. On an isolated page the runtime's threaded build can still fail to
// load. In both cases the same plucked string model as rive/pluck.as renders
// each note ahead of time and Web Audio plays it, which needs no isolation.

type AudioContextClass = typeof AudioContext;

const LINE = 4096;
const LINE_MASK = LINE - 1;
const DECAY_REFERENCE = 55;
const SUSTAIN = 5;
const MIX = 0.35;

export interface FallbackSound {
  /** Starts or resumes audio. Call it inside a user gesture. */
  unlock(): void;
  /** Plays one pluck. Silent until `unlock` has run once. */
  play(frequency: number, gain: number, pan?: number): void;
  /** Holds every sound, playing or to come, until released. */
  hold(held: boolean): void;
}

function audioContextClass(): AudioContextClass | undefined {
  return window.AudioContext ?? (window as unknown as { webkitAudioContext?: AudioContextClass }).webkitAudioContext;
}

/** Whether this browser can play the fallback at all. */
export function canPlayFallback(): boolean {
  return audioContextClass() !== undefined;
}

/** One pluck, the way rive/pluck.as strikes and runs a voice. */
export function renderPluck(rate: number, frequency: number, gain: number, random = Math.random): Float32Array {
  // Comparisons, not min and max, so NaN falls to a bound.
  if (!(frequency >= rate / (LINE - 1.5))) frequency = rate / (LINE - 1.5);
  if (frequency > rate / 2.5) frequency = rate / 2.5;
  if (!(gain >= 0)) gain = 0;
  if (gain > 1) gain = 1;
  const delay = Math.min(Math.max(rate / frequency - 0.5, 2), LINE - 2);
  const seconds = SUSTAIN * Math.sqrt(DECAY_REFERENCE / frequency) + 0.4;
  const feedback = Math.pow(0.001, 1 / (frequency * seconds));
  const out = new Float32Array(Math.ceil(rate * seconds * 1.2));
  const line = new Float32Array(LINE);
  const whole = Math.floor(delay);
  const part = delay - whole;
  const count = whole + 1;
  const soften = 0.85 - 0.6 * gain;
  let previous = 0;
  for (let i = 0; i < count; i++) {
    previous = previous * soften + (random() * 2 - 1) * gain * (1 - soften);
    line[(i - count) & LINE_MASK] = previous;
  }
  let head = 0;
  let last = 0;
  for (let i = 0; i < out.length; i++) {
    const near = line[(head - whole) & LINE_MASK];
    const far = line[(head - whole - 1) & LINE_MASK];
    const sample = near + (far - near) * part;
    line[head] = (sample + last) * 0.5 * feedback;
    last = sample;
    head = (head + 1) & LINE_MASK;
    out[i] = sample * MIX;
  }
  return out;
}

export function createFallbackSound(note: (message: string) => void): FallbackSound {
  let context: AudioContext | undefined;
  let held = false;
  return {
    unlock() {
      try {
        if (!context) {
          const Context = audioContextClass();
          if (!Context) return;
          context = new Context();
          // A first sound inside the gesture keeps a WebView from holding
          // the context suspended.
          const source = context.createBufferSource();
          source.buffer = context.createBuffer(1, 1, context.sampleRate);
          source.connect(context.destination);
          source.start();
          note(`fallback sound: ${context.sampleRate} Hz`);
        }
        // iOS also reports "interrupted" after the app returns from the background.
        if (!held && context.state !== "running" && context.state !== "closed") void context.resume().catch(() => {});
      } catch (error) {
        note(`fallback sound error: ${String(error)}`);
      }
    },
    play(frequency, gain, pan = 0) {
      if (held || !context || context.state === "closed" || !(frequency > 0)) return;
      try {
        const samples = renderPluck(context.sampleRate, frequency, gain);
        const buffer = context.createBuffer(pan ? 2 : 1, samples.length, context.sampleRate);
        const left = buffer.getChannelData(0);
        if (pan) {
          // Mirror the per-voice balance in rive/pluck.as.
          const right = buffer.getChannelData(1);
          for (let i = 0; i < samples.length; i++) {
            left[i] = samples[i] * (1 - pan);
            right[i] = samples[i] * (1 + pan);
          }
        } else {
          left.set(samples);
        }
        const source = context.createBufferSource();
        source.buffer = buffer;
        source.connect(context.destination);
        source.start();
      } catch (error) {
        note(`fallback sound error: ${String(error)}`);
      }
    },
    hold(on) {
      held = on;
      if (!context || context.state === "closed") return;
      void (on ? context.suspend() : context.resume()).catch(() => {});
    },
  };
}
