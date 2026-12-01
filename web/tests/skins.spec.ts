import { expect, test, type Page } from "@playwright/test";

function waterLog(page: Page): string[] {
  const lines: string[] = [];
  page.on("console", message => {
    const match = /\[janhyang\] skins: water (\d)/.exec(message.text());
    if (match) lines.push(match[1]);
  });
  return lines;
}

test("the open web offers every skin, paints the water with it and keeps it for the next visit", async ({ page }) => {
  const water = waterLog(page);
  await page.goto("/");
  await expect(page.getByRole("button", { name: "일시정지", exact: true })).toBeEnabled();
  await page.locator("summary").click();
  // The picker appears only for a Rive file that has skins.
  const picker = page.getByRole("group", { name: "수면 색" });
  await expect(picker).toBeVisible();
  const choices = picker.locator("button[data-skin]");
  await expect(choices).toHaveCount(4);
  await expect(picker.getByRole("button", { name: "밤", exact: true })).toHaveAttribute("aria-pressed", "true");
  await expect(picker.locator(".skin-lock:visible, .skin-locked:not([hidden])")).toHaveCount(0);
  await expect(picker.locator("#skin-offer")).toBeHidden();
  await expect.poll(() => water.at(-1)).toBe("0");

  await picker.getByRole("button", { name: "노을", exact: true }).click();
  await expect(picker.getByRole("button", { name: "노을", exact: true })).toHaveAttribute("aria-pressed", "true");
  await expect(picker.getByRole("button", { name: "밤", exact: true })).toHaveAttribute("aria-pressed", "false");
  await expect.poll(() => water.at(-1)).toBe("1");
  // Choosing a skin is a setting, not an ad: nothing is offered on the web.
  await expect(picker.locator("#skin-offer")).toBeHidden();
  expect(await page.evaluate(() => localStorage.getItem("janhyang:skin"))).toBe("1");

  water.length = 0;
  await page.reload();
  await expect(page.getByRole("button", { name: "일시정지", exact: true })).toBeEnabled();
  await expect.poll(() => water.at(-1)).toBe("1");
  await page.locator("summary").click();
  await expect(picker.getByRole("button", { name: "노을", exact: true })).toHaveAttribute("aria-pressed", "true");
});

test("a Rive file without skins hides the picker", async ({ page }) => {
  // Stands in for a cached file from before skins, which has no such property.
  await page.route("**/assets/player-*.js", async route => {
    const response = await route.fetch();
    const source = await response.text();
    const body = source.replace(/\.number\(\s*([`"'])skin\1\s*\)/, '.number("noSuchSkin")');
    expect(body).not.toBe(source);
    await route.fulfill({ response, body });
  });
  await page.goto("/");
  await expect(page.getByRole("button", { name: "일시정지", exact: true })).toBeEnabled();
  await page.locator("summary").click();
  await expect(page.locator("#language")).toBeVisible();
  await expect(page.locator("#skins")).toBeHidden();
});

test("while the water is paused the skins wait, as the harmony controls do", async ({ page }) => {
  await page.goto("/");
  await page.getByRole("button", { name: "일시정지", exact: true }).click();
  const play = page.getByRole("button", { name: "재생", exact: true });
  await expect(play).toBeVisible();
  await page.locator("summary").click();
  const dusk = page.getByRole("group", { name: "수면 색" }).getByRole("button", { name: "노을", exact: true });
  // A paused water would not show the change.
  await expect(dusk).toHaveAttribute("aria-disabled", "true");
  // Playwright waits for an aria-disabled button, so press it regardless.
  await dusk.click({ force: true });
  await expect(dusk).toHaveAttribute("aria-pressed", "false");
  await play.click();
  await expect(dusk).toHaveAttribute("aria-disabled", "false");
  await dusk.click();
  await expect(dusk).toHaveAttribute("aria-pressed", "true");
});
