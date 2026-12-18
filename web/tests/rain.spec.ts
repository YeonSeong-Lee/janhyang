import { expect, test, type Page } from "@playwright/test";

test.use({ viewport: { width: 390, height: 720 } });

// Rain advances at most 100 ms per rendered frame. At two frames per second
// the first drop can take 25 seconds to reach the last string. Allow another
// drop after resuming, keeping the normal timeouts for UI assertions.
const expectDrop = expect.configure({ timeout: 35_000 });
test.describe.configure({ timeout: 75_000 });

declare global {
  interface Window {
    rainPeak(): number;
    rainDurations: number[];
    rainBalances: number[];
  }
}

// Meter the signal headed to the speakers in both sound paths. The drop
// button is the only gesture: no manual pluck should be needed to hear it.
function meterSound() {
  const meters: AnalyserNode[] = [];
  const connect = AudioNode.prototype.connect;
  AudioNode.prototype.connect = function (this: AudioNode, ...args: [AudioNode | AudioParam, number?, number?]) {
    if (args[0] instanceof AudioDestinationNode) {
      const meter = this.context.createAnalyser();
      Reflect.apply(connect, this, [meter]);
      meters.push(meter);
    }
    return Reflect.apply(connect, this, args);
  } as typeof connect;
  const samples = new Float32Array(2048);
  window.rainPeak = () => {
    let peak = 0;
    for (const meter of meters) {
      meter.getFloatTimeDomainData(samples);
      for (const sample of samples) peak = Math.max(peak, Math.abs(sample));
    }
    return peak;
  };
}

// A host without isolation plays each automatic note through a Web Audio buffer.
function useFallbackAudio() {
  navigator.serviceWorker.register = () => Promise.reject(new Error("registration blocked"));
  window.rainDurations = [];
  window.rainBalances = [];
  const start = AudioBufferSourceNode.prototype.start;
  AudioBufferSourceNode.prototype.start = function (...args: Parameters<typeof start>) {
    if (this.buffer && this.buffer.length > 1) {
      window.rainDurations.push(this.buffer.duration);
      const left = this.buffer.getChannelData(0);
      const right = this.buffer.numberOfChannels === 2 ? this.buffer.getChannelData(1) : left;
      let balance = 0;
      for (let i = 0; i < Math.min(1024, left.length); i++) {
        balance += Math.abs(right[i]) - Math.abs(left[i]);
      }
      window.rainBalances.push(balance);
    }
    return start.apply(this, args);
  };
}

// Without isolation, software WebGL shares the main thread with the drop.
// Once input is complete, a zero-width backing buffer lets Rive skip painting
// while the CSS layout, collision simulation and Web Audio keep running.
async function stopPainting(page: Page): Promise<void> {
  await page.locator("#stage").evaluate((canvas: HTMLCanvasElement) => { canvas.width = 0; });
}

async function listenForPitches(page: Page, count: number): Promise<number[]> {
  await expectDrop.poll(() => page.evaluate(() => new Set(window.rainDurations).size)).toBe(count);
  return page.evaluate(() => window.rainDurations);
}

test("a new string drawn low on the water rings when the drop reaches it", async ({ page }) => {
  await page.addInitScript(useFallbackAudio);
  await page.goto("http://127.0.0.1:4188/janhyang/");
  const toggle = page.getByRole("button", { name: "물방울 놀이" });
  await expect(toggle).toBeEnabled();
  await page.mouse.move(42, 215);
  await page.mouse.down();
  await page.mouse.move(154, 215, { steps: 6 });
  await page.mouse.up();
  await expect(page.locator("#selection")).toContainText("전체 1개");
  await toggle.click();
  await expect(toggle).toHaveAttribute("aria-pressed", "true");
  await page.mouse.move(35, 525);
  await page.mouse.down();
  await page.mouse.move(170, 540, { steps: 6 });
  await page.mouse.up();
  await expect(page.locator("#selection")).toContainText("전체 2개");
  await stopPainting(page);
  const notes = await listenForPitches(page, 2);
  // The upper string repeats as the bead bounces. The longer one below sounds lower.
  expect(notes[1]).toBe(notes[0]);
  expect(notes.at(-1)).toBeGreaterThan(notes[0]);
  // Both drawn strings are entirely left of centre.
  expect(await page.evaluate(() => window.rainBalances.every(value => value < 0))).toBe(true);
  await expect(page.locator("#share")).toBeHidden();
});

for (const isolated of [true, false]) {
  test(`rain hits real strings and sounds with isolation ${isolated}`, async ({ page }) => {
    await page.addInitScript(meterSound);
    if (!isolated) await page.addInitScript(useFallbackAudio);
    await page.goto(isolated ? "/" : "http://127.0.0.1:4188/janhyang/");
    expect(await page.evaluate(() => crossOriginIsolated)).toBe(isolated);
    const toggle = page.getByRole("button", { name: "물방울 놀이" });
    await expect(toggle).toHaveAccessibleDescription(/현을 비스듬히/);
    await expect(toggle).toHaveAttribute("aria-pressed", "false");
    await toggle.click();
    await expect(toggle).toHaveAttribute("aria-pressed", "true");
    if (!isolated) await stopPainting(page);
    await expectDrop.poll(() => page.evaluate(() => window.rainPeak()),
      { intervals: [50, 100] }).toBeGreaterThan(0.001);
    if (!isolated) {
      // A rebound repeats a pitch before the same bead reaches the bottom string.
      // The three distinct pitches have progressively shorter pluck buffers.
      const notes = await listenForPitches(page, 3);
      const [low, middle, high] = [...new Set(notes)];
      expect(notes.length).toBeGreaterThan(3);
      expect(low).toBeGreaterThan(middle);
      expect(middle).toBeGreaterThan(high);
    }
    await expect(page.locator("#selection")).toContainText("전체 3개");
    await expect(page.locator("#share")).toBeHidden();

    await page.locator("#playback").click();
    await expect(toggle).toBeDisabled();
    if (!isolated) {
      const paused = await page.evaluate(() => window.rainDurations.length);
      await page.waitForTimeout(1600);
      expect(await page.evaluate(() => window.rainDurations.length)).toBe(paused);
      await page.locator("#playback").click();
      await expectDrop.poll(() => page.evaluate(() => window.rainDurations.length)).toBeGreaterThan(paused);
    } else {
      await page.locator("#playback").click();
    }
    await toggle.click();
    await expect(toggle).toHaveAttribute("aria-pressed", "false");
    await expect(page.locator("#selection")).toContainText("전체 3개");
  });
}
