import { expect, test, type Page } from "@playwright/test";
import { moduleSource } from "./module-source";
import type { createSkinSession, SkinAdEvent, SkinAdResult } from "../src/skin-session";

type Failure = "none" | "callback" | "throw";
declare global {
  interface Window {
    skins: {
      session: ReturnType<typeof createSkinSession>;
      loads: { ready(): void; fail(error: unknown): void; stopped: number }[];
      shows: { event(event: SkinAdEvent): void; fail(error: unknown): void; stopped: number }[];
      behavior: { load: Failure; show: Failure };
      effects: string[];
      records: SkinAdResult[];
      writes: number[][];
      restore(ids: number[]): void;
    };
  }
}

async function setup(page: Page, options: {
  owned?: string; free?: boolean; unsupported?: boolean; restoring?: boolean; load?: Failure; show?: Failure;
} = {}): Promise<void> {
  await page.clock.install({ time: new Date("2026-01-01T00:00:00Z") });
  await page.route("**/skin-session-test", route => route.fulfill({ contentType: "text/html", body: "<!doctype html><title>Skin session</title>" }));
  await page.goto("/skin-session-test");
  // Pause before creating the session: RPC/assertion time must not cross a
  // deadline between 59,999 ms and 60,000 ms (or 4,999 ms and 5,000 ms).
  await page.clock.pauseAt(new Date("2026-01-01T01:00:00Z"));
  await page.evaluate(async ({ source, options }) => {
    const url = URL.createObjectURL(new Blob([source], { type: "text/javascript" }));
    const { createSkinSession } = await import(url) as typeof import("../src/skin-session");
    URL.revokeObjectURL(url);
    localStorage.clear();
    if (options.owned) localStorage.setItem("test:skins", options.owned);
    const loads: Window["skins"]["loads"] = [];
    const shows: Window["skins"]["shows"] = [];
    const effects: string[] = [];
    const records: SkinAdResult[] = [];
    const writes: number[][] = [];
    const behavior = { load: options.load ?? "none", show: options.show ?? "none" };
    let restore: (ids: number[]) => void = () => {};
    const restored = new Promise<number[]>(resolve => { restore = resolve; });
    const session = createSkinSession({
      storage: "test:", free: options.free ?? false,
      ads: options.unsupported || options.free ? undefined : {
        load(ready, fail) {
          const request = { ready, fail, stopped: 0 };
          loads.push(request);
          if (behavior.load === "throw") throw new Error("load throws");
          if (behavior.load === "callback") fail(new Error("load callback"));
          return () => { request.stopped++; };
        },
        show(event, fail) {
          const request = { event, fail, stopped: 0 };
          shows.push(request);
          if (behavior.show === "throw") throw new Error("show throws");
          if (behavior.show === "callback") fail(new Error("show callback"));
          return () => { request.stopped++; };
        },
        record(result) { records.push(result); },
      },
      store: options.restoring ? {
        restore: () => restored,
        remember(ids) { writes.push([...ids]); },
      } : undefined,
      changed() { effects.push("changed"); },
      stopGesture() { effects.push("stop"); },
      quiet(on) { effects.push("quiet:" + on); },
      earned(id) { effects.push("earned:" + id); },
      note() {},
    });
    window.skins = { session, loads, shows, effects, records, writes, restore, behavior };
    session.setAvailability(true, true);
  }, { source: await moduleSource("skin-session"), options });
}

async function start(page: Page, id = 1): Promise<void> {
  await page.evaluate(id => {
    const h = window.skins;
    h.session.setMenuOpen(true);
    h.session.choose(id);
    h.loads.at(-1)!.ready();
    h.session.requestReward();
    h.shows.at(-1)!.event("shown");
  }, id);
}
async function touch(page: Page): Promise<void> {
  await page.evaluate(() => document.dispatchEvent(new PointerEvent("pointerdown", { bubbles: true })));
}
async function state(page: Page) { return page.evaluate(() => window.skins.session.state); }

test("earning saves immediately, applies after return and ignores duplicate or ended rewards", async ({ page }) => {
  await setup(page, { restoring: true });
  await start(page);
  await page.evaluate(() => {
    window.skins.shows[0].event("earned");
    window.skins.shows[0].event("earned");
  });
  expect(await page.evaluate(() => localStorage.getItem("test:skins"))).toBe("1");
  expect(await page.evaluate(() => window.skins.writes)).toEqual([[1]]);
  expect((await state(page)).choices[0].selected).toBe(true);
  await page.evaluate(() => {
    window.skins.shows[0].event("closed");
    window.skins.shows[0].event("earned");
  });
  expect((await state(page)).choices[1].selected).toBe(true);
  expect(await page.evaluate(() => window.skins.effects.filter(effect => effect.startsWith("quiet:") || effect.startsWith("earned:"))))
    .toEqual(["quiet:true", "quiet:false", "earned:1"]);
  expect(await page.evaluate(() => window.skins.shows[0].stopped)).toBe(1);
});

for (const pick of [undefined, 1, 2]) {
  test("a late reward respects subsequent choice " + String(pick), async ({ page }) => {
    await setup(page);
    await start(page);
    await touch(page);
    expect((await state(page)).offer).toMatchObject({ waiting: false, disabled: false });
    expect(await page.evaluate(() => window.skins.loads.length)).toBe(1);
    if (pick !== undefined) await page.evaluate(id => window.skins.session.choose(id), pick);
    await page.evaluate(() => window.skins.shows[0].event("earned"));
    const view = await state(page);
    expect(view.choices[1].locked).toBe(false);
    expect(view.choices[1].selected).toBe(pick === undefined);
    expect(view.water).toBe(pick ?? 1);
    expect(await page.evaluate(() => window.skins.records)).toContain("earned_late");
  });
}

test("retry retires the old ad, and stale load or show callbacks cannot change the new request", async ({ page }) => {
  await setup(page);
  await start(page);
  await touch(page);
  await page.evaluate(() => window.skins.session.requestReward());
  expect(await page.evaluate(() => window.skins.loads.length)).toBe(2);
  expect(await page.evaluate(() => window.skins.shows[0].stopped)).toBe(1);
  await page.evaluate(() => {
    const h = window.skins;
    h.shows[0].event("earned");
    h.shows[0].fail(new Error("old show"));
    h.loads[0].ready();
    h.loads[0].fail(new Error("old load"));
  });
  expect((await state(page)).offer).toMatchObject({ waiting: true, error: false });
  expect(await page.evaluate(() => localStorage.getItem("test:skins"))).toBeNull();
  await page.evaluate(() => window.skins.loads[1].ready());
  expect((await state(page)).offer?.disabled).toBe(false);
});

test("a returned ad expires at 60 seconds and its later reward is ignored", async ({ page }) => {
  await setup(page);
  await start(page);
  await touch(page);
  await page.clock.runFor(59_999);
  expect(await page.evaluate(() => window.skins.shows[0].stopped)).toBe(0);
  await page.clock.runFor(1);
  expect(await page.evaluate(() => window.skins.shows[0].stopped)).toBe(1);
  expect(await page.evaluate(() => window.skins.loads.length)).toBe(2);
  await page.evaluate(() => window.skins.shows[0].event("earned"));
  expect((await state(page)).choices[1].locked).toBe(true);
});

test("disposal permits a pending reward and store merge without any screen effects or another ad", async ({ page }) => {
  await setup(page, { restoring: true });
  await start(page);
  const before = await page.evaluate(() => {
    window.skins.session.dispose();
    return [...window.skins.effects];
  });
  await page.clock.runFor(59_999);
  await page.evaluate(() => {
    window.skins.shows[0].event("earned");
    window.skins.restore([2]);
  });
  expect(await page.evaluate(() => localStorage.getItem("test:skins"))).toBe("1,2");
  expect(await page.evaluate(() => window.skins.writes.at(-1))).toEqual([1, 2]);
  expect(await page.evaluate(() => localStorage.getItem("test:skin"))).toBeNull();
  await page.clock.runFor(1);
  expect(await page.evaluate(() => window.skins.effects)).toEqual(before);
  expect(await page.evaluate(() => window.skins.loads.length)).toBe(1);
  expect(await page.evaluate(() => window.skins.shows[0].stopped)).toBe(1);
});

test("disposal starts a 60-second limit for an active ad and rejects rewards past it", async ({ page }) => {
  await setup(page);
  await start(page);
  await page.evaluate(() => window.skins.session.dispose());
  await page.clock.runFor(59_999);
  expect(await page.evaluate(() => window.skins.shows[0].stopped)).toBe(0);
  await page.clock.runFor(1);
  await page.evaluate(() => window.skins.shows[0].event("earned"));
  expect(await page.evaluate(() => window.skins.shows[0].stopped)).toBe(1);
  expect(await page.evaluate(() => localStorage.getItem("test:skins"))).toBeNull();
  expect(await page.evaluate(() => window.skins.loads.length)).toBe(1);
});

test("disposing a returned ad preserves its original deadline, including repeated disposal", async ({ page }) => {
  await setup(page);
  await start(page);
  await touch(page);
  await page.clock.runFor(40_000);
  await page.evaluate(() => window.skins.session.dispose());
  await page.clock.runFor(19_999);
  await page.evaluate(() => window.skins.session.dispose());
  expect(await page.evaluate(() => window.skins.shows[0].stopped)).toBe(0);
  await page.clock.runFor(1);
  expect(await page.evaluate(() => window.skins.shows[0].stopped)).toBe(1);
  expect(await page.evaluate(() => window.skins.loads.length)).toBe(1);
});

for (const event of ["closed", "failed"] as const) {
  test("a disposed ad releases its subscription immediately on " + event, async ({ page }) => {
    await setup(page);
    await start(page);
    const before = await page.evaluate(() => {
      window.skins.session.dispose();
      return [...window.skins.effects];
    });
    await page.evaluate(event => window.skins.shows[0].event(event), event);
    expect(await page.evaluate(() => window.skins.shows[0].stopped)).toBe(1);
    await page.clock.runFor(60_000);
    expect(await page.evaluate(() => window.skins.shows[0].stopped)).toBe(1);
    expect(await page.evaluate(() => window.skins.effects)).toEqual(before);
  });
}

test("disposal cancels a load and ignores callbacks and user actions afterwards", async ({ page }) => {
  await setup(page);
  const before = await page.evaluate(() => {
    const h = window.skins;
    h.session.setMenuOpen(true);
    h.session.choose(1);
    h.session.dispose();
    return [...h.effects];
  });
  await page.evaluate(() => {
    const h = window.skins;
    h.loads[0].ready();
    h.loads[0].fail(new Error("late"));
    h.session.setAvailability(true, true);
    h.session.setMenuOpen(true);
    h.session.choose(2);
    h.session.requestReward();
  });
  expect(await page.evaluate(() => window.skins.loads[0].stopped)).toBe(1);
  expect(await page.evaluate(() => window.skins.shows.length)).toBe(0);
  expect(await page.evaluate(() => window.skins.effects)).toEqual(before);
});

for (const restoreFirst of [true, false]) {
  test("restoration and a reward preserve their union; restoration first = " + restoreFirst, async ({ page }) => {
    await setup(page, { restoring: true });
    await start(page);
    if (restoreFirst) await page.evaluate(() => window.skins.restore([2, 99]));
    await page.evaluate(() => window.skins.shows[0].event("earned"));
    if (!restoreFirst) await page.evaluate(() => window.skins.restore([2, 99]));
    expect(await page.evaluate(() => localStorage.getItem("test:skins"))).toBe("1,2");
    expect(await page.evaluate(() => window.skins.writes.at(-1))).toEqual([1, 2]);
    await page.evaluate(() => window.skins.shows[0].event("closed"));
    expect((await state(page)).choices[1].selected).toBe(true);
  });
}

test("earning the final colour late prevents the deferred next load", async ({ page }) => {
  await setup(page, { owned: "1,2" });
  await start(page, 3);
  await touch(page);
  await page.evaluate(() => {
    window.skins.shows[0].event("earned");
    window.skins.shows[0].event("closed");
  });
  expect(await page.evaluate(() => window.skins.loads.length)).toBe(1);
  expect((await state(page)).choices.every(choice => !choice.locked)).toBe(true);
  expect((await state(page)).offer).toBeUndefined();
});

for (const failure of ["callback", "throw"] as const) {
  test("a synchronous load " + failure + " can be retried without leaking its subscription", async ({ page }) => {
    await setup(page, { load: failure });
    await page.evaluate(() => {
      window.skins.session.choose(1);
      window.skins.session.setAvailability(true, true);
    });
    expect((await state(page)).offer).toMatchObject({ error: true, waiting: false, disabled: false });
    expect(await page.evaluate(() => window.skins.loads.length)).toBe(1);
    expect(await page.evaluate(() => window.skins.loads[0].stopped)).toBe(failure === "callback" ? 1 : 0);
    await page.evaluate(() => {
      window.skins.behavior.load = "none";
      window.skins.session.requestReward();
      window.skins.loads[1].ready();
    });
    expect((await state(page)).offer).toMatchObject({ error: false, disabled: false });
  });
  test("a synchronous show " + failure + " restores sound once and cleans up", async ({ page }) => {
    await setup(page, { show: failure });
    await start(page);
    expect(await page.evaluate(() => window.skins.effects.filter(effect => effect.startsWith("quiet:"))))
      .toEqual(["quiet:true", "quiet:false"]);
    expect(await page.evaluate(() => window.skins.shows[0].stopped)).toBe(failure === "callback" ? 1 : 0);
    expect(await page.evaluate(() => window.skins.loads.length)).toBe(2);
    expect((await state(page)).choices[1].locked).toBe(true);
  });
}

test("an unseen ad ignores early touches and returns after five seconds", async ({ page }) => {
  await setup(page);
  await page.evaluate(() => {
    const h = window.skins;
    h.session.setMenuOpen(true);
    h.session.choose(1);
    h.loads[0].ready();
    h.session.requestReward();
  });
  await touch(page);
  await page.clock.runFor(4_999);
  await touch(page);
  expect((await state(page)).offer?.waiting).toBe(true);
  await page.clock.runFor(1);
  await touch(page);
  expect((await state(page)).offer?.disabled).toBe(false);
});

test("free colours, paused controls and unsupported players use the same interface", async ({ page }) => {
  await setup(page, { free: true });
  expect((await state(page)).choices.every(choice => !choice.locked)).toBe(true);
  await page.evaluate(() => {
    window.skins.session.choose(2);
    window.skins.session.setAvailability(true, false);
    window.skins.session.choose(3);
  });
  expect((await state(page)).water).toBe(2);
  expect((await state(page)).choices.every(choice => choice.disabled)).toBe(true);
  await page.evaluate(() => window.skins.session.setAvailability(false, true));
  expect((await state(page)).visible).toBe(false);
  expect(await page.evaluate(() => window.skins.loads.length)).toBe(0);
});

test("preview dismissal restores the selection", async ({ page }) => {
  await setup(page);
  await page.evaluate(() => {
    window.skins.session.setMenuOpen(true);
    window.skins.session.choose(2);
  });
  expect((await state(page)).water).toBe(2);
  await page.evaluate(() => window.skins.session.setMenuOpen(false));
  expect((await state(page)).water).toBe(0);
  expect((await state(page)).offer).toBeUndefined();
});

test("unsupported ads only offer earned colours", async ({ page }) => {
  await setup(page, { unsupported: true, owned: "2" });
  expect((await state(page)).choices.filter(choice => !choice.hidden).map(choice => choice.id)).toEqual([0, 2]);
});
