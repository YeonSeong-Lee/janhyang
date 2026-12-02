// DOM and translation adapter for the water-colour session.
import { messages, translate } from "./i18n";
import type { Player } from "./player";
import { createSkinSession, type SkinAds, type SkinState, type SkinStore } from "./skin-session";
import "./skins.css";

// rive/skin.as paints the same skins in the same order.
const NAMES = ["skinNight", "skinDusk", "skinForest", "skinMoon"] as const;

export interface SkinHost {
  ready(player: Player): void;
  language(): void;
  playback(): void;
}

export function connectSkins(options: {
  storage: string;
  free: boolean;
  ads?: SkinAds;
  store?: SkinStore;
  player(): Player | undefined;
  canPlay(): boolean;
  announce(message: string): void;
  quiet(on: boolean): void;
  note(line: string): void;
  signal: AbortSignal;
}): SkinHost {
  const { signal } = options;
  const picker = document.querySelector<HTMLFieldSetElement>("#skins")!;
  const choices = [...picker.querySelectorAll<HTMLButtonElement>("button[data-skin]")];
  const offer = picker.querySelector<HTMLElement>("#skin-offer")!;
  const offerText = picker.querySelector<HTMLElement>("#skin-offer-text")!;
  const watch = picker.querySelector<HTMLButtonElement>("#skin-watch")!;
  const menu = document.querySelector<HTMLDetailsElement>(".controls details")!;
  let player: Player | undefined;
  let shown = -1;
  let noticeTimer: number | undefined;

  function render(state: SkinState): void {
    if (signal.aborted) return;
    if (player && state.water !== shown) {
      shown = state.water;
      player.setSkin(shown);
      options.note("skins: water " + shown);
    }
    picker.hidden = !state.visible;
    for (const choice of choices) {
      const view = state.choices[Number(choice.dataset.skin)];
      choice.hidden = view.hidden;
      choice.setAttribute("aria-disabled", String(view.disabled));
      choice.toggleAttribute("data-locked", view.locked);
      choice.toggleAttribute("data-offered", view.offered);
      choice.setAttribute("aria-pressed", String(view.selected));
      for (const mark of choice.querySelectorAll<HTMLElement | SVGElement>(".skin-lock, .skin-locked")) {
        mark.toggleAttribute("hidden", !view.locked);
      }
    }
    offer.hidden = state.offer === undefined;
    if (!state.offer) return;
    const text = state.offer.error ? messages.skinAdError
      : translate("skinOffer", { name: messages[NAMES[state.offer.id]] });
    if (offerText.textContent !== text) offerText.textContent = text;
    watch.textContent = state.offer.waiting ? messages.skinPreparing : messages.skinWatch;
    watch.setAttribute("aria-disabled", String(state.offer.disabled));
  }

  const session = createSkinSession({
    ...options,
    changed: render,
    stopGesture: () => options.player()?.stopGesture(),
    earned(id) {
      const message = translate("skinEarned", { name: messages[NAMES[id]] });
      options.announce(message);
      window.clearTimeout(noticeTimer);
      noticeTimer = window.setTimeout(() => {
        if (!signal.aborted && document.querySelector("#status")?.textContent === message) options.announce("");
      }, 4000);
    },
  });
  for (const choice of choices) {
    choice.addEventListener("click", () => session.choose(Number(choice.dataset.skin)), { signal });
  }
  watch.addEventListener("click", () => session.requestReward(), { signal });
  menu.addEventListener("toggle", () => session.setMenuOpen(menu.open), { signal });
  function dispose(): void {
    window.clearTimeout(noticeTimer);
    session.dispose();
  }
  signal.addEventListener("abort", dispose, { once: true });
  if (signal.aborted) dispose();

  return {
    ready(next) {
      player = next;
      shown = -1;
      session.setAvailability(player.canSkin, options.canPlay());
    },
    language() { render(session.state); },
    playback() { session.setAvailability(Boolean(player?.canSkin), options.canPlay()); },
  };
}
