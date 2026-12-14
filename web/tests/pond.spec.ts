import { expect, test } from "@playwright/test";

const viewport = { width: 320, height: 568 };
// show.wgsl locates the reflection in viewport fractions and sizes it by width in portrait.
const moon = { x: 0.784, y: 0.295, radius: 0.065 };
test.use({ viewport, locale: "en-US" });

test("the web pond shows both koi and moonlight before the first gesture", async ({ page }) => {
  await page.goto("/");
  const stage = page.locator("#stage");
  await expect(stage).toHaveAttribute("data-pond", "");

  // The English instructions wrap to several lines on this phone.
  const copy = await page.locator(".water-title p").boundingBox();
  expect(copy!.y + copy!.height).toBeLessThan(viewport.height * moon.y - viewport.width * moon.radius);

  // Sample the actual signed artboard after its splash. Broad colour ranges
  // leave the fish free to turn and swim, independent of the DOM overlay.
  await expect.poll(() => stage.evaluate((canvas: HTMLCanvasElement, moon) => {
    const ctx = document.createElement("canvas").getContext("2d")!;
    const width = ctx.canvas.width = canvas.clientWidth / 2;
    const height = ctx.canvas.height = canvas.clientHeight / 2;
    ctx.drawImage(canvas, 0, 0, width, height);
    const pixels = ctx.getImageData(0, 0, width, height).data;
    let red = 0;
    let blue = 0;
    for (let i = 0; i < pixels.length; i += 4) {
      const r = pixels[i], g = pixels[i + 1], b = pixels[i + 2];
      if (r > 130 && r > g * 1.35 && r > b * 1.45) red++;
      if (i > pixels.length * 0.4 && b > 120 && b > r * 1.4 && b > g * 1.1) blue++;
    }
    const centre = ctx.getImageData(width * moon.x, height * moon.y, 1, 1).data;
    return { redKoi: red > 15, blueKoi: blue > 15, moon: centre[0] > 150 && centre[1] > 150 };
  }, moon), { intervals: [500, 1000] }).toEqual({ redKoi: true, blueKoi: true, moon: true });
});
