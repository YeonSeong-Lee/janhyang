// Owns choosing and earning water colours, including an ad whose reward
// arrives after the visitor can play again. DOM and Toss are adapters.
export const SKINS = 4;
const LINGER = 60_000;
const UNSEEN = 5_000;

export type SkinAdEvent = "shown" | "earned" | "closed" | "failed";
export type SkinAdResult = "click" | "earned" | "earned_late" | "closed" | "failed" | "load_failed";

/** The native ad connection. Ordering, retry and reward policy live here. */
export interface SkinAds {
  load(ready: () => void, failed: (error: unknown) => void): () => void;
  show(event: (event: SkinAdEvent) => void, failed: (error: unknown) => void): () => void;
  record(result: SkinAdResult): void;
}

/** Where an app keeps earned skins beyond the page's own storage. */
export interface SkinStore {
  restore(): Promise<number[]>;
  remember(owned: number[]): void;
}

export interface SkinState {
  readonly visible: boolean;
  readonly water: number;
  readonly choices: readonly {
    id: number; hidden: boolean; disabled: boolean; locked: boolean; selected: boolean; offered: boolean;
  }[];
  readonly offer?: { id: number; error: boolean; waiting: boolean; disabled: boolean };
}

interface Subscription {
  closed: boolean;
  stop?: () => void;
}

interface Reward extends Subscription {
  id: number;
  asked: number;
  shown: boolean;
  returned: boolean;
  rewarded: boolean;
  picks: number;
  load?: Subscription;
  deadline?: number;
  timer?: number;
}

function valid(id: number): boolean { return Number.isInteger(id) && id >= 0 && id < SKINS; }
function parse(text: string | null): number[] { return (text ?? "").split(",").map(Number).filter(valid); }

/** Callers and tests use the same choices, menu, reward request and lifetime. */
export function createSkinSession(options: {
  storage: string;
  free: boolean;
  ads?: SkinAds;
  store?: SkinStore;
  changed(state: SkinState): void;
  stopGesture(): void;
  quiet(on: boolean): void;
  earned(id: number): void;
  note(line: string): void;
}) {
  const { ads, store: keeper } = options;
  function stored(key: string): string | null {
    try { return localStorage.getItem(options.storage + key); } catch { return null; }
  }
  function store(key: string, value: string): void {
    try { localStorage.setItem(options.storage + key, value); } catch { /* This visit only. */ }
  }
  const owned = new Set([0, ...parse(stored("skins"))]);
  if (options.free) for (let id = 1; id < SKINS; id++) owned.add(id);
  const kept = Number(stored("skin"));
  let selected = owned.has(kept) ? kept : 0;
  let offered: number | undefined;
  let picks = 0;
  let menuOpen = false;
  let canSkin = false;
  let playing = false;
  let disposed = false;
  let failedShow = false;
  let loadState: "idle" | "loading" | "ready" | "failed" = "idle";
  let loading: Subscription | undefined;
  let ad: Reward | undefined;

  const earnable = () => ads !== undefined && owned.size < SKINS;
  const showing = () => ad !== undefined && !ad.returned;
  function snapshot(): SkinState {
    const disabled = disposed || !playing || showing();
    // A returned ad can be requested again even while its reward is pending.
    const waiting = showing() || (!ad && (loadState === "idle" || loadState === "loading"));
    return {
      visible: canSkin && (owned.size > 1 || earnable()),
      water: offered ?? selected,
      choices: Array.from({ length: SKINS }, (_, id) => ({
        id, hidden: !owned.has(id) && !earnable(), disabled,
        locked: !owned.has(id), selected: owned.has(id) && id === selected, offered: id === offered,
      })),
      offer: offered === undefined ? undefined : {
        id: offered, error: loadState === "failed" || (failedShow && loadState !== "ready"),
        waiting, disabled: disabled || waiting,
      },
    };
  }
  function publish(): void { if (!disposed) options.changed(snapshot()); }
  function stop(subscription: Subscription | undefined): void {
    if (!subscription || subscription.closed) return;
    subscription.closed = true;
    try { subscription.stop?.(); } catch { /* Already gone. */ }
  }
  // Native callbacks can run before the subscribe call returns its cleanup.
  function attach(subscription: Subscription, cleanup: () => void): void {
    if (subscription.closed) {
      try { cleanup(); } catch { /* Already gone. */ }
    } else subscription.stop = cleanup;
  }
  function earned(): number[] { return [...owned].filter(id => id > 0).sort((a, b) => a - b); }
  function grant(id: number): void {
    // Another live page may have written while this page awaited a late reward.
    for (const kept of parse(stored("skins"))) owned.add(kept);
    owned.add(id);
    const list = earned();
    store("skins", list.join(","));
    keeper?.remember(list);
    options.note("skins: earned " + id);
  }
  function select(id: number): void {
    selected = id;
    offered = undefined;
    failedShow = false;
    store("skin", String(id));
  }
  function reward(id: number): void {
    select(id);
    publish();
    options.earned(id);
  }

  function prepare(): void {
    if (disposed || !canSkin || !earnable() || ad || loading) return;
    const request: Subscription = { closed: false };
    loading = request;
    loadState = "loading";
    publish();
    function failed(error: unknown): void {
      if (disposed || loading !== request || request.closed) return;
      loading = undefined;
      stop(request);
      loadState = "failed";
      options.note("ads: load failed: " + String(error));
      ads!.record("load_failed");
      publish();
    }
    try {
      attach(request, ads!.load(() => {
        if (disposed || loading !== request || request.closed) return;
        loadState = "ready";
        publish();
      }, failed));
    } catch (error) { failed(error); }
  }

  function returned(current: Reward, outcome: "closed" | "failed"): void {
    if (current.returned) return;
    current.returned = true;
    current.picks = picks;
    document.removeEventListener("pointerdown", touched, true);
    stop(current.load);
    if (disposed) return;
    ads!.record(current.rewarded ? "earned" : outcome);
    options.quiet(false);
    if (owned.has(current.id)) reward(current.id);
    else {
      failedShow = outcome === "failed";
      if (!menuOpen) offered = undefined;
      publish();
    }
  }
  function end(current: Reward, outcome: "closed" | "failed"): void {
    if (ad !== current || current.closed) return;
    ad = undefined;
    window.clearTimeout(current.timer);
    stop(current);
    returned(current, outcome);
    // Recheck ownership now: the last colour may have arrived while waiting.
    prepare();
  }
  function waitForReward(current: Reward): void {
    if (current.deadline !== undefined) return;
    current.deadline = Date.now() + LINGER;
    current.timer = window.setTimeout(() => end(current, "closed"), LINGER);
  }
  function touched(): void {
    const current = ad;
    if (disposed || !current || current.returned || (!current.shown && Date.now() - current.asked < UNSEEN)) return;
    waitForReward(current);
    returned(current, "closed");
  }
  function show(id: number): void {
    const current: Reward = {
      id, asked: Date.now(), shown: false, returned: false, rewarded: false,
      picks, closed: false, load: loading,
    };
    loading = undefined;
    loadState = "idle";
    ad = current;
    publish();
    options.stopGesture();
    options.quiet(true);
    ads!.record("click");
    document.addEventListener("pointerdown", touched, true);
    function failed(error: unknown): void {
      if (ad !== current || current.closed) return;
      options.note("ads: show failed: " + String(error));
      end(current, "failed");
    }
    try {
      attach(current, ads!.show(event => {
        if (ad !== current || current.closed) return;
        if (current.deadline !== undefined && Date.now() >= current.deadline) { end(current, "closed"); return; }
        if (event === "shown") current.shown = true;
        else if (event === "closed" || event === "failed") end(current, event);
        else if (!current.rewarded) {
          current.rewarded = true;
          grant(id);
          if (disposed || !current.returned) return;
          ads!.record("earned_late");
          if (picks === current.picks) reward(id);
          else { publish(); options.earned(id); }
        }
      }, failed));
    } catch (error) { failed(error); }
  }

  // Restoration can outlive the screen. It still merges a reward saved first,
  // but never applies a colour or publishes to a disposed screen.
  void keeper?.restore().then(list => {
    const restored = list.filter(valid);
    for (const id of [...restored, ...parse(stored("skins"))]) owned.add(id);
    const merged = earned();
    if (merged.some(id => !restored.includes(id))) keeper!.remember(merged);
    store("skins", merged.join(","));
    if (disposed) return;
    const latest = Number(stored("skin"));
    if (owned.has(latest)) selected = latest;
    if (offered !== undefined && owned.has(offered)) offered = undefined;
    publish();
  }).catch(error => options.note("skins: restore failed: " + String(error)));

  return {
    get state(): SkinState { return snapshot(); },
    choose(id: number): void {
      if (disposed || !canSkin || !playing || showing() || !valid(id)) return;
      picks++;
      if (owned.has(id)) select(id);
      else if (earnable()) { offered = id; failedShow = false; prepare(); }
      publish();
    },
    setMenuOpen(open: boolean): void {
      if (disposed) return;
      menuOpen = open;
      if (open) prepare();
      else if (!showing()) { offered = undefined; failedShow = false; }
      publish();
    },
    requestReward(): void {
      if (disposed || !canSkin || !playing || showing() || offered === undefined || !ads) return;
      if (ad) { end(ad, "closed"); return; }
      if (loadState !== "ready") { prepare(); return; }
      show(offered);
    },
    setAvailability(supported: boolean, active: boolean): void {
      if (disposed) return;
      const becameSupported = !canSkin && supported;
      canSkin = supported;
      playing = active;
      if (menuOpen && becameSupported) prepare();
      publish();
    },
    dispose(): void {
      if (disposed) return;
      disposed = true;
      document.removeEventListener("pointerdown", touched, true);
      stop(loading);
      loading = undefined;
      if (ad) {
        stop(ad.load);
        // A running deadline is never extended by disposal.
        waitForReward(ad);
      }
    },
  };
}
