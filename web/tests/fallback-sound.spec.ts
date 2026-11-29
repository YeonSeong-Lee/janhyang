import { expect, test } from "@playwright/test";

// A host that can never be cross origin isolated, like the Android WebView
// inside Toss: no headers, and the isolation worker cannot register.
const unisolatedURL = "http://127.0.0.1:4188/janhyang/?debug";

test("without isolation, Web Audio plays each plucked note", async ({ page }) => {
  // The file runs without threads here, so give it more time than an isolated page.
  test.setTimeout(90_000);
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

  // Without isolation the file runs on the main thread, which is slow on a
  // machine without a GPU, so the buttons play rather than long drags.
  await page.locator("summary").click();
  for (const length of ["0.75", "0.3"]) {
    await page.locator("#string-length").selectOption(length);
    await page.locator("#create-string").click();
  }
  await expect(page.locator("#selection")).toContainText("전체 2개 중 2번째");
  // The short string, then the long one.
  await page.locator("#pluck-string").click();
  await expect.poll(() => page.evaluate(() => (window as unknown as { played: number[] }).played.length)).toBe(1);
  await page.locator("#previous-string").click();
  await expect(page.locator("#selection")).toContainText("전체 2개 중 1번째");
  await page.locator("#pluck-string").click();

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
