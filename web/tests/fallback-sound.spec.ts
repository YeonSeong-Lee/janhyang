import { expect, test } from "@playwright/test";

// A host that can never be cross origin isolated, like the Android WebView
// inside Toss: no headers, and the isolation worker cannot register.
const unisolatedURL = "http://127.0.0.1:4188/janhyang/?debug";

test("without isolation, Web Audio plays each plucked note", async ({ page }) => {
  // Without isolation the file runs without threads, and on a machine without
  // a GPU it draws every frame on the main thread. A phone-sized screen keeps
  // that cheap for this test and the tests running beside it. The buttons get
  // their click directly, so nothing waits for a frame or for the help sheet.
  await page.setViewportSize({ width: 360, height: 640 });
  const press = (selector: string) => page.locator(selector).dispatchEvent("click");
  await page.addInitScript(() => {
    navigator.serviceWorker.register = () => Promise.reject(new Error("Registration blocked"));
    const played: number[] = [];
    (window as unknown as { played: number[] }).played = played;
    const start = AudioBufferSourceNode.prototype.start;
    AudioBufferSourceNode.prototype.start = function (...args: Parameters<typeof start>) {
      // The one-sample sound that wakes the context is not a note.
      if (this.buffer && this.buffer.length > 1) played.push(this.buffer.duration);
      return start.apply(this, args);
    };
  });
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
