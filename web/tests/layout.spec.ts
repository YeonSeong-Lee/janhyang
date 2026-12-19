import AxeBuilder from "@axe-core/playwright";
import { expect, test } from "@playwright/test";

test("intro ripples travel during playback and rest after the first touch or with reduced motion", async ({ page }) => {
  await page.goto("/");
  const playback = page.locator("#playback");
  const ripples = page.locator(".water-ripples");
  const wave = page.locator(".title-wave");
  const crest = ripples.locator(":scope > :first-child");
  const position = () => crest.evaluate(el => getComputedStyle(el).transform);
  const resting = () => ripples.evaluate(el => el.getAnimations({ subtree: true }).every(a => a.playState === "paused"));

  await expect(playback).toHaveAttribute("data-phase", "playing");
  await expect(wave).toHaveCSS("animation-play-state", "running");
  await expect(wave.locator("polyline")).toHaveAttribute("stroke-width", "1.5");
  const start = await position();
  await expect.poll(position).not.toBe(start);
  await playback.click();
  await expect.poll(resting).toBe(true);
  await expect(wave).toHaveCSS("animation-play-state", "paused");
  await playback.click();
  await expect.poll(resting).toBe(false);
  await page.locator("#stage").click({ position: { x: 60, y: 100 } });
  await expect(page.locator(".water-intro")).toHaveCSS("opacity", "0");
  await expect(wave).toHaveCSS("animation-play-state", "paused");
  await expect.poll(resting).toBe(true);

  await page.emulateMedia({ reducedMotion: "reduce" });
  await page.reload();
  await expect(playback).toHaveAttribute("data-phase", "idle");
  await expect(wave).toHaveCSS("animation-name", "none");
  await expect(wave).toHaveCSS("clip-path", "none");
  const still = await position();
  await playback.click();
  await expect(playback).toHaveAttribute("data-phase", "playing");
  await expect.poll(resting).toBe(true);
  expect(await position()).toBe(still);
});

for (const viewport of [{ width: 1280, height: 800 }, { width: 360, height: 740 }, { width: 740, height: 360 }]) {
  test(`instrument controls remain accessible at ${viewport.width} × ${viewport.height}`, async ({ page }) => {
    await page.setViewportSize(viewport);
    await page.goto("/");
    await expect(page.getByRole("button", { name: "일시정지", exact: true })).toBeEnabled();
    const help = page.locator(".controls summary");
    const closedPosition = await help.boundingBox();
    await help.click();
    expect(await help.boundingBox()).toEqual(closedPosition);
    await page.getByRole("button", { name: "현 만들기", exact: true }).click();
    await expect(page.locator("#selection")).toContainText("전체 1개");
    const results = await new AxeBuilder({ page }).analyze();
    expect(results.violations).toEqual([]);
    expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBe(viewport.width);
    for (const id of ["language", "string-length", "create-string", "previous-string", "next-string", "pluck-strength", "pluck-string", "playback", "tap-mode"]) {
      const control = page.locator(`#${id}`);
      await control.scrollIntoViewIfNeeded();
      const bounds = await control.boundingBox();
      expect(bounds!.height).toBeGreaterThanOrEqual(44);
      expect(bounds!.x).toBeGreaterThanOrEqual(0);
      expect(bounds!.x + bounds!.width).toBeLessThanOrEqual(viewport.width);
      expect(bounds!.y).toBeGreaterThanOrEqual(0);
      expect(bounds!.y + bounds!.height).toBeLessThanOrEqual(viewport.height);
    }
  });
}

test("the controls keep their places between pause and play", async ({ page }) => {
  await page.goto("/");
  const pause = page.getByRole("button", { name: "일시정지", exact: true });
  await expect(pause).toBeEnabled();
  const places = () => page.locator("#playback, #tap-mode, .controls summary")
    .evaluateAll(controls => controls.map(control => control.getBoundingClientRect().toJSON()));
  const playing = await places();
  await pause.click();
  await expect(page.getByRole("button", { name: "재생", exact: true })).toBeEnabled();
  expect(await places()).toEqual(playing);
});

test("borders snapped to device pixels leave the three controls one height", async ({ page }) => {
  await page.emulateMedia({ reducedMotion: "reduce" });
  await page.goto("/");
  await expect(page.locator("#tap-mode")).toBeVisible();
  // Emulated device pixel ratios don't snap borders. Zoom does, as a 150% display or Android would.
  await page.addStyleTag({ content: ".controls { zoom: 1.5; }" });
  const heights = await page.locator("#playback, #tap-mode, .controls summary")
    .evaluateAll(controls => controls.map(control => control.getBoundingClientRect().height));
  for (const height of heights) expect(height).toBeCloseTo(heights[0], 1);
});

test("enlarged text scales play with its neighbours, and icon-only controls stay round", async ({ page }) => {
  await page.emulateMedia({ reducedMotion: "reduce" });
  await page.setViewportSize({ width: 1280, height: 700 });
  await page.goto("/");
  await expect(page.locator("#tap-mode")).toBeVisible();
  await page.addStyleTag({ content: ":root { font-size: 200%; }" });
  const bounds = (selector: string) => page.locator(selector).evaluate(element => element.getBoundingClientRect().toJSON());
  const play = await bounds("#playback");
  const menu = await bounds(".controls summary");
  expect(play.height).toBeCloseTo(menu.height, 0);
  expect(play.width).toBeCloseTo(play.height, 0);
  expect(menu.width).toBeCloseTo(menu.height, 0);
  // A narrow row needs the room for the mode's label, the only text left in it.
  await page.setViewportSize({ width: 320, height: 700 });
  for (const selector of ["#playback", ".controls summary"]) {
    const { width, height } = await bounds(selector);
    expect(width, selector).toBeCloseTo(44, 0);
    expect(height, selector).toBeCloseTo(44, 0);
  }
});

test("smaller text leaves the 44px capsules fully rounded", async ({ page }) => {
  await page.emulateMedia({ reducedMotion: "reduce" });
  await page.setViewportSize({ width: 320, height: 700 });
  await page.goto("/");
  await expect(page.locator("#tap-mode")).toBeVisible();
  await page.addStyleTag({ content: ":root { font-size: 75%; }" });
  const shapes = await page.locator("#playback, #tap-mode, .controls summary").evaluateAll(controls => controls.map(control => ({
    radius: parseFloat(getComputedStyle(control).borderTopLeftRadius),
    half: control.getBoundingClientRect().height / 2,
  })));
  for (const { radius, half } of shapes) expect(radius).toBeGreaterThanOrEqual(half - .5);
});
