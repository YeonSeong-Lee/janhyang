import { expect, test, type Page } from "@playwright/test";

async function ready(page: Page): Promise<void> {
  await page.goto("/?debug");
  await expect(page.getByRole("button", { name: "일시정지", exact: true })).toBeEnabled();
}

async function draw(page: Page, y: number, endX = 650): Promise<void> {
  await page.mouse.move(100, y);
  await page.mouse.down();
  await page.mouse.move(endX, y, { steps: 8 });
  await page.mouse.up();
}

test("a string advertises grab, confirms the hold and releases it", async ({ page }) => {
  await ready(page);
  await draw(page, 200);
  const canvas = page.locator("#stage");
  await page.mouse.move(300, 200);
  await expect(canvas).toHaveCSS("cursor", "grab");
  await expect(page.locator("#drag-guide")).toHaveCSS("opacity", "0");
  await page.mouse.down();
  await expect(canvas).toHaveCSS("cursor", "grabbing");
  await page.mouse.move(300, 260, { steps: 8 });
  await expect(page.locator("#drag-guide")).toHaveAttribute("data-visible", "true");
  await expect(page.locator("#gesture-hint")).toContainText("당겼다가 놓아보세요");
  await page.mouse.up();
  await page.mouse.move(50, 500);
  await expect(canvas).toHaveCSS("cursor", "crosshair");
  await expect(page.locator("#drag-guide")).toHaveCSS("opacity", "0");
  await page.locator("summary").click();
  await expect(page.locator("#selection")).toContainText("전체 1개");
});

test("blur, pause and button actions cancel a held string", async ({ page }) => {
  await ready(page);
  await draw(page, 200);
  const canvas = page.locator("#stage");
  await page.mouse.move(300, 200);
  await page.mouse.down();
  await expect(canvas).toHaveCSS("cursor", "grabbing");
  await page.evaluate(() => window.dispatchEvent(new Event("blur")));
  await expect(canvas).toHaveCSS("cursor", "crosshair");
  await page.mouse.up();

  await page.mouse.move(300, 200);
  await page.mouse.down();
  await expect(canvas).toHaveCSS("cursor", "grabbing");
  // Keyboard activation must stop a gesture even with the mouse held down.
  await page.getByRole("button", { name: "일시정지", exact: true }).focus();
  await page.keyboard.press("Enter");
  await expect(canvas).toHaveJSProperty("inert", true);
  await expect(canvas).toHaveCSS("cursor", "default");
  await page.mouse.up();
  await page.keyboard.press("Enter");
  await page.mouse.move(50, 500);
  await expect(canvas).toHaveCSS("cursor", "crosshair");

  await page.locator("summary").click();
  await page.mouse.move(300, 200);
  await page.mouse.down();
  await expect(canvas).toHaveCSS("cursor", "grabbing");
  await page.getByRole("button", { name: "현 만들기", exact: true }).focus();
  await page.keyboard.press("Enter");
  await expect(canvas).toHaveCSS("cursor", "crosshair");
  await page.mouse.up();
  await expect(page.locator("#selection")).toContainText("전체 2개");
});

test("tapping rings a string on press without holding it, and pulling returns when it is off", async ({ page }) => {
  await ready(page);
  await draw(page, 200);
  const canvas = page.locator("#stage");
  const selection = page.locator("#selection");
  const feedback = page.locator("#harmony-feedback");
  const tapping = page.getByRole("button", { name: "누르기 연주", exact: true });
  await expect(tapping).toHaveAttribute("aria-pressed", "false");
  await expect(tapping).toHaveAccessibleDescription("켜면 현을 누르는 순간 바로 울려요. 빈 수면에 선을 그으면 새 현이 생겨요.");
  await tapping.click();
  await expect(tapping).toHaveAttribute("aria-pressed", "true");

  await page.mouse.move(300, 200);
  await expect(canvas).toHaveCSS("cursor", "pointer");
  await page.mouse.down();
  await expect(selection).toContainText("선택한 현을 튕겼습니다");
  await expect(canvas).not.toHaveCSS("cursor", "grabbing");
  await page.mouse.move(300, 320, { steps: 8 });
  await expect(page.locator("#drag-guide")).toHaveAttribute("data-visible", "false");
  await page.mouse.up();
  // Open water still draws, and the tap's drag made no string of its own.
  await draw(page, 450);
  await expect(selection).toContainText("전체 2개");
  await draw(page, 580);
  await expect(selection).toContainText("전체 3개");
  await expect(feedback).toHaveText("현을 눌러 나만의 순서로 연주해 보세요.");

  await tapping.click();
  await expect(tapping).toHaveAttribute("aria-pressed", "false");
  await expect(feedback).toHaveText("현을 당겼다 놓아 나만의 순서로 연주해 보세요.");
  // A string not yet rung, so it stands where it was drawn.
  await page.mouse.move(300, 450);
  await expect(canvas).toHaveCSS("cursor", "grab");
  await page.mouse.down();
  await expect(canvas).toHaveCSS("cursor", "grabbing");
  await page.mouse.up();
});

// Touch events built in the page, so one finger can lift while another stays down.
async function touch(page: Page, type: string, changed: [number, number, number][], down: [number, number, number][]) {
  await page.evaluate(({ type, changed, down }) => {
    const canvas = document.querySelector("#stage")!;
    const make = ([identifier, clientX, clientY]: number[]) => new Touch({ identifier, target: canvas, clientX, clientY });
    canvas.dispatchEvent(new TouchEvent(type, { bubbles: true, cancelable: true,
      changedTouches: changed.map(make), touches: down.map(make), targetTouches: down.map(make) }));
  }, { type, changed, down });
}

test.describe("several fingers", () => {
  test.use({ hasTouch: true });

  test("a second finger neither steals nor ends the first finger's pull", async ({ page }) => {
    await ready(page);
    await draw(page, 200);
    await draw(page, 400);
    const canvas = page.locator("#stage");
    const selection = page.locator("#selection");
    await touch(page, "touchstart", [[1, 300, 200]], [[1, 300, 200]]);
    await touch(page, "touchmove", [[1, 300, 240]], [[1, 300, 240]]);
    await expect(canvas).toHaveCSS("cursor", "grabbing");
    await touch(page, "touchstart", [[2, 300, 400]], [[1, 300, 240], [2, 300, 400]]);
    await touch(page, "touchmove", [[2, 300, 450]], [[1, 300, 240], [2, 300, 450]]);
    await touch(page, "touchend", [[2, 300, 450]], [[1, 300, 240]]);
    await expect(canvas).toHaveCSS("cursor", "grabbing");
    await expect(selection).toHaveText(/^전체 2개 중 1번째/);
    await touch(page, "touchend", [[1, 300, 250]], []);
    await expect(selection).toContainText("튕겼습니다. 전체 2개 중 1번째");
  });

  test("when tapping, each finger rings its own string, a resting first finger keeps the hand, and a drawing finger keeps its line", async ({ page }) => {
    await ready(page);
    await draw(page, 200);
    await draw(page, 400);
    await page.locator("#tap-mode").click();
    const selection = page.locator("#selection");
    await touch(page, "touchstart", [[1, 300, 200]], [[1, 300, 200]]);
    await expect(selection).toContainText("튕겼습니다. 전체 2개 중 1번째");
    await touch(page, "touchstart", [[2, 300, 400]], [[1, 300, 200], [2, 300, 400]]);
    await expect(selection).toContainText("튕겼습니다. 전체 2개 중 2번째");
    await touch(page, "touchend", [[2, 300, 400]], [[1, 300, 200]]);
    // The first finger keeps the hand while it rests, as the page's own
    // pointer guide assumes, so another finger draws no line meanwhile.
    await touch(page, "touchstart", [[5, 100, 560]], [[1, 300, 200], [5, 100, 560]]);
    await touch(page, "touchmove", [[5, 400, 560]], [[1, 300, 200], [5, 400, 560]]);
    await touch(page, "touchend", [[5, 400, 560]], [[1, 300, 200]]);
    await touch(page, "touchend", [[1, 300, 200]], []);
    await expect(selection).toContainText("전체 2개 중 2번째");
    await touch(page, "touchstart", [[3, 100, 560]], [[3, 100, 560]]);
    await touch(page, "touchmove", [[3, 400, 560]], [[3, 400, 560]]);
    await touch(page, "touchstart", [[4, 300, 200]], [[3, 400, 560], [4, 300, 200]]);
    await expect(selection).toContainText("튕겼습니다. 전체 2개 중 1번째");
    await touch(page, "touchend", [[4, 300, 200]], [[3, 400, 560]]);
    await touch(page, "touchmove", [[3, 500, 560]], [[3, 500, 560]]);
    await touch(page, "touchend", [[3, 500, 560]], []);
    await expect(selection).toContainText("전체 3개 중 3번째");
  });
});
