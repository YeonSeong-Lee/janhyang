import { type AddressInfo } from "node:net";
import { expect, test, type Page } from "@playwright/test";
import { build, preview, type PreviewServer } from "vite";

type AdEvent = "show" | "impression" | "userEarnedReward" | "dismissed" | "failedToShow" | "|";

// Stand in for the Toss app's side of the bridge: rewarded ads that follow a
// script, and the app's own storage. The SDK and the Toss build run unchanged.
function installAdBridge(options: { ads: boolean; kept: string | null; holdStorage?: boolean }) {
  type Emitter = { emit(event: string, value: unknown): void };
  const host = window as unknown as Window & { nativeEmitterMap: Record<string, Emitter>; __ads: unknown };
  const ads = {
    script: ["show", "impression", "userEarnedReward", "dismissed"] as string[],
    // Loads answer at once unless held. Held ones, ad events after a "|", and the
    // app's storage when held from the start wait for release().
    hold: false,
    waiting: [] as (() => void)[],
    loads: 0,
    shows: 0,
    kept: options.kept,
    release() { for (const send of ads.waiting.splice(0)) send(); },
  };
  host.__ads = ads;
  Object.assign(host, {
    __appsInTossConstants: {
      schemeUri: location.href, operationalEnvironment: "sandbox",
      safeAreaInsets: { top: 0, right: 0, bottom: 0, left: 0 },
      ...(options.ads ? { isLoadFullScreenAdSupported: true, isShowFullScreenAdSupported: true } : {}),
    },
    ReactNativeWebView: { postMessage(message: string) {
      const { type, bridgeId, body } = JSON.parse(message);
      if (type !== "bridge") return;
      const { method, eventId, args } = body;
      const emitter = host.nativeEmitterMap[bridgeId];
      let result: unknown;
      if (method === "getStorageItem") {
        result = ads.kept;
        if (options.holdStorage) {
          ads.waiting.push(() => emitter.emit(`${method}-${eventId}`, result));
          return;
        }
      }
      if (method === "setStorageItem") ads.kept = args[0].value;
      if (method === "__subscribeAppEvent") {
        const { method: name, subscriptionId } = args[0];
        const send = (payload: unknown) => emitter.emit("postMessage/appsInTossEvent", { subscriptionId, kind: "event", payload });
        if (name === "loadFullScreenAd") {
          ads.loads++;
          const loaded = () => send({ type: "loaded" });
          if (ads.hold) ads.waiting.push(loaded);
          else setTimeout(loaded, 30);
        }
        if (name === "showFullScreenAd") {
          ads.shows++;
          // Events after a "|" wait for release(), as an ad still on screen would.
          let held = false;
          ads.script.forEach((event, i) => {
            if (event === "|") { held = true; return; }
            const fire = () => send(event === "userEarnedReward"
              ? { type: event, data: { unitType: "skin", unitAmount: 1 } } : { type: event });
            if (held) ads.waiting.push(fire);
            else setTimeout(fire, 40 * (i + 1));
          });
        }
      }
      emitter.emit(`${method}-${eventId}`, result);
    } },
  });
}

type Ads = { script: AdEvent[]; hold: boolean; loads: number; shows: number; kept: string | null; release(): void };
// Reads or changes the stand-in ads inside the page.
async function control<T>(page: Page, run: (ads: Ads) => T): Promise<T> {
  return await page.evaluate(`(${run.toString()})(window.__ads)`) as T;
}

function soundLog(page: Page): string[] {
  const lines: string[] = [];
  page.on("console", message => {
    const match = /\[janhyang\] (ads: sound \w+|skins: water \d)/.exec(message.text());
    if (match) lines.push(match[1]);
  });
  return lines;
}

test.describe.configure({ mode: "serial" });
let server: PreviewServer;
let home: URL;

test.beforeAll(async ({}, testInfo) => {
  test.setTimeout(120_000);
  // The web build has no ads. Build the same Toss entry the mini-app ships.
  const config = { mode: "toss", build: { outDir: testInfo.outputPath("dist-toss") }, logLevel: "error" } as const;
  await build(config);
  server = await preview({ ...config, preview: { host: "127.0.0.1", port: 0 } });
  home = new URL(`http://127.0.0.1:${(server.httpServer.address() as AddressInfo).port}/`);
});

test.afterAll(async () => { await server?.close(); });

async function open(page: Page, options: { ads: boolean; kept: string | null; holdStorage?: boolean }): Promise<void> {
  await page.addInitScript(installAdBridge, options);
  await page.goto(home.href);
  await expect(page.getByRole("button", { name: "일시정지", exact: true })).toBeEnabled();
  await page.locator("summary").click();
}

test("only an ad watched to the end gives a skin; closing early or a failed ad gives nothing", async ({ page }) => {
  const log = soundLog(page);
  await open(page, { ads: true, kept: null });
  await expect(page.locator("#stage")).not.toHaveAttribute("data-pond", "");
  const picker = page.getByRole("group", { name: "수면 색" });
  await expect(picker).toBeVisible();
  await expect(picker.getByRole("button", { name: "밤", exact: true })).toHaveAttribute("aria-pressed", "true");
  for (const name of ["노을", "숲", "달빛"]) {
    await expect(picker.getByRole("button", { name: `${name} 잠김`, exact: true })).toHaveAttribute("aria-pressed", "false");
  }
  // Opening the sheet with the ad button loads one ad, and only one.
  await expect.poll(() => control(page, ads => ads.loads)).toBe(1);

  const dusk = picker.locator('[data-skin="1"]');
  await dusk.click();
  const offer = page.locator("#skin-offer-text");
  const watch = page.locator("#skin-watch");
  await expect(offer).toHaveText("광고를 끝까지 보면 ‘노을’ 색을 받아요.");
  await expect(watch).toHaveText("광고 보고 받기");
  await expect(watch).toHaveAttribute("aria-disabled", "false");
  // The locked skin shows on the water while it is offered.
  await expect.poll(() => log.at(-1)).toBe("skins: water 1");

  // Closed before the reward: nothing is earned, and the sound comes back.
  await control(page, ads => { ads.script = ["show", "impression", "dismissed"]; });
  await watch.click();
  await expect.poll(() => log.filter(line => line.startsWith("ads:"))).toEqual(["ads: sound held", "ads: sound back"]);
  await expect(dusk).toHaveAttribute("data-locked", "");
  await expect(picker.getByRole("button", { name: "밤", exact: true })).toHaveAttribute("aria-pressed", "true");
  await expect(offer).toHaveText("광고를 끝까지 보면 ‘노을’ 색을 받아요.");
  // A shown ad is spent; the next one loads.
  await expect.poll(() => control(page, ads => ads.loads)).toBe(2);
  await expect(watch).toHaveAttribute("aria-disabled", "false");

  // An ad that fails to show earns nothing and says so until another is ready.
  await control(page, ads => { ads.script = ["failedToShow"]; ads.hold = true; });
  await watch.click();
  await expect(offer).toHaveText("광고를 불러오지 못했어요. 잠시 뒤 다시 시도해 주세요.");
  await expect(watch).toHaveText("광고 준비 중…");
  await expect(watch).toHaveAttribute("aria-disabled", "true");
  await expect(dusk).toHaveAttribute("data-locked", "");
  await control(page, ads => { ads.hold = false; ads.release(); });
  await expect(watch).toHaveAttribute("aria-disabled", "false");
  await expect(offer).toHaveText("광고를 끝까지 보면 ‘노을’ 색을 받아요.");

  // Watched to the end: the skin is the visitor's, on the water and kept by the app.
  await control(page, ads => { ads.script = ["show", "impression", "userEarnedReward", "dismissed"]; });
  await watch.click();
  await expect(picker.getByRole("button", { name: "노을", exact: true })).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#status")).toHaveText("‘노을’ 색을 받았어요.");
  await expect(page.locator("#skin-offer")).toBeHidden();
  expect(await page.evaluate(() => localStorage.getItem("janhyang:toss:skins"))).toBe("1");
  expect(await control(page, ads => ads.kept)).toBe("1");
  expect(await control(page, ads => ads.shows)).toBe(3);
  await expect.poll(() => log.filter(line => line.startsWith("ads:")).length).toBe(6);
  expect(log.at(-1)).toBe("ads: sound back");

  // Closing the sheet keeps the earned skin, and so does the next visit.
  await page.locator("summary").click();
  expect(log.filter(line => line.startsWith("skins:")).at(-1)).toBe("skins: water 1");
  await page.reload();
  await expect(page.getByRole("button", { name: "일시정지", exact: true })).toBeEnabled();
  await page.locator("summary").click();
  await expect(picker.getByRole("button", { name: "노을", exact: true })).toHaveAttribute("aria-pressed", "true");
});

test("a locked skin's preview leaves the water when the sheet closes", async ({ page }) => {
  const log = soundLog(page);
  await open(page, { ads: true, kept: null });
  await page.locator('#skins [data-skin="3"]').click();
  await expect.poll(() => log.at(-1)).toBe("skins: water 3");
  await page.locator("summary").click();
  await expect.poll(() => log.at(-1)).toBe("skins: water 0");
  await page.locator("summary").click();
  await expect(page.locator("#skin-offer")).toBeHidden();
});

test("an ad whose closing is never reported ends at the next touch", async ({ page }) => {
  // Some Android Toss versions never send `dismissed`.
  const log = soundLog(page);
  await open(page, { ads: true, kept: null });
  await page.locator('#skins [data-skin="2"]').click();
  await control(page, ads => { ads.script = ["show", "impression", "userEarnedReward"]; });
  await expect(page.locator("#skin-watch")).toHaveAttribute("aria-disabled", "false");
  await page.locator("#skin-watch").click();
  await expect.poll(() => control(page, ads => ads.kept)).toBe("2");
  await page.waitForTimeout(300);
  expect(log.filter(line => line.startsWith("ads:"))).toEqual(["ads: sound held"]);
  await page.locator("#settings-title").click();
  await expect.poll(() => log.filter(line => line.startsWith("ads:"))).toEqual(["ads: sound held", "ads: sound back"]);
  await expect(page.getByRole("button", { name: "숲", exact: true })).toHaveAttribute("aria-pressed", "true");
});

test("an ad that shows no sign of itself ends at a touch a few seconds later", async ({ page }) => {
  const log = soundLog(page);
  await open(page, { ads: true, kept: null });
  await page.locator('#skins [data-skin="2"]').click();
  await control(page, ads => { ads.script = []; });
  const watch = page.locator("#skin-watch");
  await expect(watch).toHaveAttribute("aria-disabled", "false");
  await watch.click();
  // A touch right away may land as the ad opens, so it is not taken as the end.
  await page.locator("#settings-title").click();
  await page.waitForTimeout(300);
  expect(log.filter(line => line.startsWith("ads:"))).toEqual(["ads: sound held"]);
  await page.waitForTimeout(5000);
  await page.locator("#settings-title").click();
  await expect.poll(() => log.filter(line => line.startsWith("ads:"))).toEqual(["ads: sound held", "ads: sound back"]);
  await expect(page.locator('#skins [data-skin="2"]')).toHaveAttribute("data-locked", "");
});

test("a touch while the ad is still up brings the sound back, holds the next load and still honours a later reward", async ({ page }) => {
  const log = soundLog(page);
  const sound = () => log.filter(line => line.startsWith("ads:"));
  await open(page, { ads: true, kept: null });
  const watch = page.locator("#skin-watch");
  await control(page, ads => { ads.script = ["show", "impression", "|", "userEarnedReward", "dismissed"]; });

  // Nothing picked meanwhile: the late reward puts its colour on the water.
  await page.locator('#skins [data-skin="3"]').click();
  await expect(watch).toHaveAttribute("aria-disabled", "false");
  await watch.click();
  await page.waitForTimeout(300);
  await page.locator("#settings-title").click();
  await expect.poll(sound).toEqual(["ads: sound held", "ads: sound back"]);
  await expect(page.locator('#skins [data-skin="3"]')).toHaveAttribute("data-locked", "");
  // No new ad loads beside one that may still be on screen, but the button
  // stays live, since asking again loads the next one at once.
  await page.waitForTimeout(300);
  expect(await control(page, ads => ads.loads)).toBe(1);
  await expect(watch).toHaveText("광고 보고 받기");
  await expect(watch).toHaveAttribute("aria-disabled", "false");
  await control(page, ads => ads.release());
  await expect(page.getByRole("button", { name: "달빛", exact: true })).toHaveAttribute("aria-pressed", "true");
  expect(await control(page, ads => ads.kept)).toBe("3");
  await expect(page.locator("#status")).toHaveText("‘달빛’ 색을 받았어요.");
  // Its closing lets the next ad load.
  await expect.poll(() => control(page, ads => ads.loads)).toBe(2);

  // A colour picked before the late reward stays on the water.
  await page.locator('#skins [data-skin="1"]').click();
  await expect(watch).toHaveAttribute("aria-disabled", "false");
  await watch.click();
  await page.waitForTimeout(300);
  await page.locator("#settings-title").click();
  await expect.poll(sound).toHaveLength(4);
  await page.getByRole("button", { name: "밤", exact: true }).click();
  await control(page, ads => ads.release());
  await expect.poll(() => control(page, ads => ads.kept)).toBe("1,3");
  await expect(page.locator('#skins [data-skin="1"]')).not.toHaveAttribute("data-locked");
  await expect(page.getByRole("button", { name: "밤", exact: true })).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#status")).toHaveText("‘노을’ 색을 받았어요.");
  // The notice clears itself.
  await expect(page.locator("#status")).toHaveText("", { timeout: 6000 });

  // Asking again while an ad lingers loads the next one at once.
  await page.locator('#skins [data-skin="2"]').click();
  await expect(watch).toHaveAttribute("aria-disabled", "false");
  const loads = await control(page, ads => ads.loads);
  await watch.click();
  await page.waitForTimeout(300);
  await page.locator("#settings-title").click();
  await expect.poll(sound).toHaveLength(6);
  await expect(watch).toHaveText("광고 보고 받기");
  expect(await control(page, ads => ads.loads)).toBe(loads);
  await watch.click();
  await expect.poll(() => control(page, ads => ads.loads)).toBe(loads + 1);
  await expect(watch).toHaveAttribute("aria-disabled", "false");
});

test("a colour earned before the app's store answers is kept there beside the restored ones", async ({ page }) => {
  await open(page, { ads: true, kept: "2", holdStorage: true });
  await page.locator('#skins [data-skin="1"]').click();
  await expect(page.locator("#skin-watch")).toHaveAttribute("aria-disabled", "false");
  await page.locator("#skin-watch").click();
  await expect(page.getByRole("button", { name: "노을", exact: true })).toHaveAttribute("aria-pressed", "true");
  // The reward overwrote the app's list before it answered with what it held.
  expect(await control(page, ads => ads.kept)).toBe("1");
  await control(page, ads => ads.release());
  await expect.poll(() => control(page, ads => ads.kept)).toBe("1,2");
  expect(await page.evaluate(() => localStorage.getItem("janhyang:toss:skins"))).toBe("1,2");
  await expect(page.locator('#skins [data-skin="2"]')).not.toHaveAttribute("data-locked");
  await expect(page.getByRole("button", { name: "노을", exact: true })).toHaveAttribute("aria-pressed", "true");
});

test("skins kept by the Toss app return, and an app without ads offers no locked ones", async ({ browser }) => {
  const restored = await browser.newPage({ locale: "ko-KR" });
  const empty = await browser.newPage({ locale: "ko-KR" });
  try {
    await open(restored, { ads: false, kept: "2" });
    const picker = restored.getByRole("group", { name: "수면 색" });
    await expect(picker.getByRole("button", { name: "숲", exact: true })).toBeVisible();
    await expect(picker.getByRole("button", { name: "밤", exact: true })).toBeVisible();
    await expect(picker.locator("button[data-skin]:visible")).toHaveCount(2);
    expect(await control(restored, ads => ads.loads)).toBe(0);
    await picker.getByRole("button", { name: "숲", exact: true }).click();
    await expect(picker.getByRole("button", { name: "숲", exact: true })).toHaveAttribute("aria-pressed", "true");

    await open(empty, { ads: false, kept: null });
    await expect(empty.locator("#language")).toBeVisible();
    await expect(empty.locator("#skins")).toBeHidden();
  } finally {
    await restored.close();
    await empty.close();
  }
});
