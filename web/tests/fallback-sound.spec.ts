import { expect, test, type Page } from "@playwright/test";

// A host that can never be cross origin isolated, like the Android WebView
// inside Toss: no headers, and the isolation worker cannot register.
const unisolatedURL = "http://127.0.0.1:4188/janhyang/?debug";

/** Lists the length of each note Web Audio plays, in `window.played`. */
async function recordNotes(page: Page): Promise<void> {
  await page.addInitScript(() => {
    const played: number[] = [];
    (window as unknown as { played: number[] }).played = played;
    const start = AudioBufferSourceNode.prototype.start;
    AudioBufferSourceNode.prototype.start = function (...args: Parameters<typeof start>) {
      // The one-sample sound that wakes the context is not a note.
      if (this.buffer && this.buffer.length > 1) played.push(this.buffer.duration);
      return start.apply(this, args);
    };
  });
}

test("without isolation, Web Audio plays each plucked note", async ({ page }) => {
  // Without isolation the file runs without threads, and on a machine without
  // a GPU it draws every frame on the main thread. A phone-sized screen keeps
  // that cheap for this test and the tests running beside it. The buttons get
  // their click directly, so nothing waits for a frame or for the help sheet.
  await page.setViewportSize({ width: 360, height: 640 });
  const press = (selector: string) => page.locator(selector).dispatchEvent("click");
  await page.addInitScript(() => {
    navigator.serviceWorker.register = () => Promise.reject(new Error("Registration blocked"));
  });
  await recordNotes(page);
  await page.goto(unisolatedURL);
  expect(await page.evaluate(() => crossOriginIsolated)).toBe(false);
  await expect(page.getByRole("button", { name: "일시정지", exact: true })).toBeEnabled();
  await expect(page.locator("#notice")).not.toContainText("소리를 재생할 수 없어");

  // The buttons play, rather than long drags.
  for (const [count, length] of [[1, "0.75"], [2, "0.3"]] as const) {
    await page.locator("#string-length").evaluate((select: HTMLSelectElement, value) => { select.value = value; }, length);
    await press("#create-string");
    await expect(page.locator("#selection")).toContainText(`전체 ${count}개 중 ${count}번째`);
  }
  // The short string, then the long one.
  await press("#pluck-string");
  await expect.poll(() => page.evaluate(() => (window as unknown as { played: number[] }).played.length)).toBe(1);
  await press("#previous-string");
  await expect(page.locator("#selection")).toContainText("전체 2개 중 1번째");
  await press("#pluck-string");

  await expect.poll(() => page.evaluate(() => (window as unknown as { played: number[] }).played.length)).toBe(2);
  const [short, long] = await page.evaluate(() => (window as unknown as { played: number[] }).played);
  // Each note follows the string that was struck: the long string sounds
  // lower, and a lower note rings longer.
  expect(long).toBeGreaterThan(short);
  await expect(page.getByRole("region", { name: "진단 정보" })).toContainText("fallback sound:");
});

test("an isolated page leaves the sound to the file", async ({ page }) => {
  await page.addInitScript(() => {
    (window as unknown as { played: number }).played = 0;
    const start = AudioBufferSourceNode.prototype.start;
    AudioBufferSourceNode.prototype.start = function (...args: Parameters<typeof start>) {
      (window as unknown as { played: number }).played++;
      return start.apply(this, args);
    };
  });
  await page.goto("/?debug");
  expect(await page.evaluate(() => crossOriginIsolated)).toBe(true);
  await expect(page.getByRole("button", { name: "일시정지", exact: true })).toBeEnabled();
  await page.mouse.move(100, 200);
  await page.mouse.down();
  await page.mouse.move(650, 200, { steps: 8 });
  await page.mouse.up();
  await page.mouse.move(300, 200);
  await page.mouse.down();
  await page.mouse.move(300, 260, { steps: 8 });
  await page.mouse.up();
  await page.locator("summary").click();
  await expect(page.locator("#selection")).toContainText("튕겼");
  expect(await page.evaluate(() => (window as unknown as { played: number }).played)).toBe(0);
});

// The runtime's threaded build, the only one with a sound of its own, can fail
// to load on an isolated page too: a dropped download, or a browser it refuses.
test("an isolated page without the threaded runtime plays each plucked note through Web Audio", async ({ page }) => {
  await page.setViewportSize({ width: 360, height: 640 });
  await page.route("**/rive_threads-*.wasm", route => route.abort());
  await recordNotes(page);
  await page.goto("/?debug");
  expect(await page.evaluate(() => crossOriginIsolated)).toBe(true);
  await expect(page.getByRole("button", { name: "일시정지", exact: true })).toBeEnabled();
  await expect(page.locator("#notice")).not.toContainText("소리를 재생할 수 없어");
  await page.locator("#create-string").dispatchEvent("click");
  await expect(page.locator("#selection")).toContainText("전체 1개 중 1번째");
  await page.locator("#pluck-string").dispatchEvent("click");
  await expect.poll(() => page.evaluate(() => (window as unknown as { played: number[] }).played.length)).toBe(1);
});

test("an isolated page that has neither sound says so", async ({ page }) => {
  await page.setViewportSize({ width: 360, height: 640 });
  await page.route("**/rive_threads-*.wasm", route => route.abort());
  await page.addInitScript(() => {
    for (const name of ["AudioContext", "webkitAudioContext"]) Reflect.deleteProperty(window, name);
  });
  await page.goto("/");
  expect(await page.evaluate(() => crossOriginIsolated)).toBe(true);
  await expect(page.getByRole("button", { name: "일시정지", exact: true })).toBeEnabled();
  await expect(page.locator("#notice")).toContainText("소리를 재생할 수 없어");
});
