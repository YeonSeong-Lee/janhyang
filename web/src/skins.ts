// Skins: the colours of the water and the ink a pluck leaves in it. The web
// build offers every skin. The Toss build starts with the first and hands out
// each of the others for a rewarded ad watched to the end; its channel is
// the only place that knows about ads.
import { messages, translate } from "./i18n";
import type { Player } from "./player";
import "./skins.css";

// rive/skin.as paints the same skins in the same order.
const NAMES = ["skinNight", "skinDusk", "skinForest", "skinMoon"] as const;
export const SKINS = NAMES.length;

/**
 * "held": an ad a touch settled may still be on screen, so the next one
 * waits; asking for it (`prepare(true)`) loads it at once.
 */
export type AdState = "idle" | "held" | "loading" | "ready" | "failed";

export interface SkinChannel {
  readonly state: AdState;
  /** Called whenever `state` changes. */
  watch(listener: () => void): void;
  /**
   * Loads an ad unless one is loaded, loading or on show. `now` means the
   * visitor asked for it, so an ad whose closing was never reported is over.
   */
  prepare(now?: boolean): void;
  /**
   * Shows the loaded ad. `earned` runs the moment the viewer earns the reward,
   * before the ad closes. Settles once the ad has closed or failed to show.
   */
  show(earned: () => void): Promise<"closed" | "failed">;
}

/** Where an app keeps earned skins beyond the page's own storage. */
export interface SkinStore {
  restore(): Promise<number[]>;
  remember(owned: number[]): void;
}

export interface SkinHost {
  ready(player: Player): void;
  language(): void;
  /** The instrument started or stopped playing. */
  playback(): void;
}

function parse(text: string | null): number[] {
  return (text ?? "").split(",").map(Number).filter(id => Number.isInteger(id) && id > 0 && id < SKINS);
}

export function connectSkins(options: {
  /** Prefix for what this device remembers between visits. */
  storage: string;
  /** Every skin is open, as on the web. Otherwise only the first is, and `channel` earns the rest. */
  free: boolean;
  channel?: SkinChannel;
  store?: SkinStore;
  player(): Player | undefined;
  /** Whether the water is moving. A paused one would not show a change of skin. */
  canPlay(): boolean;
  announce(message: string): void;
  /** Hushes the instrument while an ad has the screen, and lets it sound again. */
  quiet(on: boolean): void;
  note(line: string): void;
  signal: AbortSignal;
}): SkinHost {
  const { channel, signal } = options;
  const keeper = options.store;
  const picker = document.querySelector<HTMLFieldSetElement>("#skins")!;
  const choices = [...picker.querySelectorAll<HTMLButtonElement>("button[data-skin]")];
  const offer = picker.querySelector<HTMLElement>("#skin-offer")!;
  const offerText = picker.querySelector<HTMLElement>("#skin-offer-text")!;
  const watch = picker.querySelector<HTMLButtonElement>("#skin-watch")!;
  const menu = document.querySelector<HTMLDetailsElement>(".controls details")!;

  function stored(key: string): string | null {
    try { return localStorage.getItem(`${options.storage}${key}`); } catch { return null; }
  }
  function store(key: string, value: string): void {
    try { localStorage.setItem(`${options.storage}${key}`, value); } catch { /* This visit only. */ }
  }

  const owned = new Set<number>([0, ...parse(stored("skins"))]);
  if (options.free) for (let id = 1; id < SKINS; id++) owned.add(id);
  const kept = Number(stored("skin"));
  let selected = owned.has(kept) ? kept : 0;
  // The locked skin whose offer is open, shown on the water meanwhile.
  let offered: number | undefined;
  let showing = false;
  let player: Player | undefined;
  let failed = false;
  // Picks and offers the visitor has made, so a late reward can tell whether
  // the visitor moved on.
  let picks = 0;

  function earned(): number[] {
    return [...owned].filter(skin => skin > 0).sort((a, b) => a - b);
  }

  function earnable(): boolean {
    return channel !== undefined && owned.size < SKINS;
  }

  let shown = -1;
  function apply(): void {
    const id = offered ?? selected;
    if (!player || id === shown) return;
    shown = id;
    player.setSkin(id);
    options.note(`skins: water ${id}`);
  }

  function render(): void {
    // A Toss app too old for ads shows only what was already earned.
    picker.hidden = !player?.canSkin || (owned.size === 1 && !earnable());
    // Like the harmony controls, skins wait for the water to move.
    const playing = options.canPlay();
    for (const choice of choices) {
      const id = Number(choice.dataset.skin);
      const locked = !owned.has(id);
      choice.hidden = locked && !earnable();
      choice.setAttribute("aria-disabled", String(!playing));
      choice.toggleAttribute("data-locked", locked);
      choice.toggleAttribute("data-offered", id === offered);
      choice.setAttribute("aria-pressed", String(!locked && id === selected));
      for (const mark of choice.querySelectorAll<HTMLElement | SVGElement>(".skin-lock, .skin-locked")) {
        mark.toggleAttribute("hidden", !locked);
      }
    }
    offer.hidden = offered === undefined;
    if (offered === undefined) return;
    const name = messages[NAMES[offered]];
    const state = channel?.state ?? "failed";
    // A failed show is reported until the next ad is ready.
    const text = state === "failed" || (failed && state !== "ready") ? messages.skinAdError
      : translate("skinOffer", { name });
    if (offerText.textContent !== text) offerText.textContent = text;
    // A held channel can be asked again, so its button stays live.
    const waiting = showing || state === "loading" || state === "idle";
    watch.textContent = waiting ? messages.skinPreparing : messages.skinWatch;
    watch.setAttribute("aria-disabled", String(waiting || !playing));
  }

  function choose(id: number): void {
    selected = id;
    offered = undefined;
    failed = false;
    store("skin", String(id));
    apply();
    render();
  }

  function close(): void {
    if (offered === undefined || showing) return;
    offered = undefined;
    failed = false;
    apply();
    render();
  }

  function notify(message: string): void {
    options.announce(message);
    // Clear it unless something else has been announced since.
    window.setTimeout(() => {
      if (document.querySelector("#status")?.textContent === message) options.announce("");
    }, 4000);
  }

  function reward(id: number): void {
    choose(id);
    announceEarned(id);
  }

  function announceEarned(id: number): void {
    notify(translate("skinEarned", { name: messages[NAMES[id]] }));
  }

  function grant(id: number): void {
    if (owned.has(id)) return;
    owned.add(id);
    const list = earned();
    store("skins", list.join(","));
    keeper?.remember(list);
    options.note(`skins: earned ${id}`);
  }

  for (const choice of choices) {
    choice.addEventListener("click", () => {
      const id = Number(choice.dataset.skin);
      if (showing || !options.canPlay()) return;
      picks++;
      if (owned.has(id)) { choose(id); return; }
      // A locked skin shows on the water while its offer is open.
      offered = id;
      failed = false;
      channel?.prepare();
      apply();
      render();
    }, { signal });
  }

  watch.addEventListener("click", async () => {
    const id = offered;
    if (id === undefined || !channel || showing || !options.canPlay()) return;
    if (channel.state !== "ready") {
      // After a failure the button asks again.
      channel.prepare(true);
      render();
      return;
    }
    showing = true;
    render();
    player?.stopGesture();
    options.quiet(true);
    let outcome: "closed" | "failed" = "closed";
    let settled = false;
    let picksThen = 0;
    try {
      outcome = await channel.show(() => {
        grant(id);
        if (!settled || signal.aborted) return;
        // A reward can arrive after a touch has already settled the ad. It
        // changes the water only if the visitor has picked nothing since.
        if (picks === picksThen) reward(id);
        else { render(); announceEarned(id); }
      });
    } finally {
      settled = true;
      picksThen = picks;
      options.quiet(false);
      showing = false;
    }
    if (signal.aborted) return;
    if (owned.has(id)) {
      reward(id);
    } else {
      failed = outcome === "failed";
      // The preview belongs to the open sheet.
      if (menu.open) render();
      else close();
    }
    if (earnable()) channel.prepare();
  }, { signal });

  menu.addEventListener("toggle", () => {
    // The sheet holds the only ad button, so an ad loads once someone opens it.
    if (menu.open) { if (earnable() && player?.canSkin) channel!.prepare(); }
    else close();
  }, { signal });

  channel?.watch(() => { if (!signal.aborted) render(); });
  // The app's own store outlasts the page's; what either remembers is earned.
  void keeper?.restore().then(list => {
    if (signal.aborted) return;
    const restored = list.filter(id => Number.isInteger(id) && id > 0 && id < SKINS);
    const before = owned.size;
    for (const id of restored) owned.add(id);
    const merged = earned();
    // Either store may lack what the other has, as when a reward was kept
    // before this answered and overwrote the app's list. Both get the union.
    if (merged.some(id => !restored.includes(id))) keeper!.remember(merged);
    if (owned.size === before) return;
    store("skins", merged.join(","));
    // The latest pick, which may have been made while this was on its way.
    const latest = Number(stored("skin"));
    if (owned.has(latest)) selected = latest;
    if (offered !== undefined && owned.has(offered)) offered = undefined;
    apply();
    render();
  }).catch(error => options.note(`skins: restore failed: ${String(error)}`));

  return {
    ready(next) {
      player = next;
      shown = -1;
      apply();
      render();
    },
    language: render,
    playback: render,
  };
}
