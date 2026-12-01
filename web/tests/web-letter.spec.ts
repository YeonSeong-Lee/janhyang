import { expect, test, type Page } from "@playwright/test";

// Stand in for the system share sheet; the page and signed instrument run normally.
function installShareSheet() {
  Object.defineProperty(navigator, "share", {
    configurable: true,
    value: async (data: ShareData) => { document.documentElement.dataset.shared = JSON.stringify(data); },
  });
  Object.defineProperty(navigator, "canShare", { configurable: true, value: () => true });
}

async function play(page: Page, count: number): Promise<void> {
  await page.locator("summary").click();
  await page.locator("#create-string").click();
  await expect(page.locator("#selection")).toContainText(`전체 ${count}개`);
  await page.locator("#pluck-string").click();
  await expect(page.locator("#selection")).toContainText("튕겼습니다");
  await page.locator("summary").click();
}

test("a water letter travels by link on the web and comes back as a reply", async ({ browser }) => {
  const sender = await browser.newPage({ locale: "ko-KR" });
  const reader = await browser.newPage({ locale: "ko-KR" });
  try {
    await sender.addInitScript(installShareSheet);
    await reader.addInitScript(installShareSheet);
    await sender.goto("/");
    await expect(sender.getByRole("button", { name: "일시정지", exact: true })).toBeEnabled();
    // Nothing to send before the visitor has played a note.
    await expect(sender.locator("#share")).toBeHidden();
    await play(sender, 1);
    const share = sender.getByRole("button", { name: "수면 편지 보내기" });
    await expect(share).toBeVisible();
    await share.click();
    await expect(sender.locator("html")).toHaveAttribute("data-shared", /letter=/);
    const sent = JSON.parse((await sender.locator("html").getAttribute("data-shared"))!) as ShareData;
    expect(sent.text).toBe("내가 만든 현과 연주를 수면 편지에 담았어요. 열어서 들어 보세요.");
    const link = new URL(sent.url!);
    expect(link.origin).toBe(new URL(sender.url()).origin);
    expect(link.searchParams.get("from")).toBe("share");
    expect(link.searchParams.get("letter")).toMatch(/^2~/);

    // As in the Toss test, one instrument plays at a time in this browser.
    await sender.goto("about:blank");
    await reader.goto(link.pathname + link.search);
    await expect(reader.locator("#status")).toHaveText("수면 편지가 도착했습니다. 들어 보고, 한 음 보태서 답장해 보세요.");
    const listen = reader.getByRole("button", { name: "받은 연주 듣기" });
    await expect(listen).toBeVisible();
    await listen.click();
    await expect(reader.locator("#status")).toHaveText("");
    await expect(reader.locator("#share")).toBeHidden();
    await play(reader, 2);
    const reply = reader.getByRole("button", { name: "답장 보내기" });
    await reply.click();
    await expect(reader.locator("html")).toHaveAttribute("data-shared", /reply=1/);
    const answered = JSON.parse((await reader.locator("html").getAttribute("data-shared"))!) as ShareData;
    expect(answered.text).toBe("보내 준 수면 편지에 답장했어요. 열어서 들어 보세요.");
    const [, lines, , writer] = new URL(answered.url!).searchParams.get("letter")!.split("~");
    expect(lines.split("_").map(line => Number(line.split(".")[5]))).toEqual([0, 1]);
    expect(writer).toBe("1");
  } finally {
    await Promise.all([sender.close(), reader.close()]);
  }
});

test("without a share sheet the letter is copied to the clipboard", async ({ page, context }) => {
  await context.grantPermissions(["clipboard-read", "clipboard-write"]);
  await page.addInitScript(() => {
    Object.defineProperty(navigator, "share", { configurable: true, value: undefined });
  });
  await page.goto("/");
  await expect(page.getByRole("button", { name: "일시정지", exact: true })).toBeEnabled();
  await play(page, 1);
  await page.locator("#share").click();
  await expect(page.locator("#status")).toHaveText("링크를 복사했습니다. 원하는 곳에 붙여 넣어 보내세요.");
  const copied = await page.evaluate(() => navigator.clipboard.readText());
  expect(copied).toMatch(/^내가 만든 현과 연주를 수면 편지에 담았어요\. .*\nhttp:\/\/127\.0\.0\.1:4187\/\?from=share&mood=0&letter=2~/);
});

test("a letter that does not parse leaves an empty surface and no greeting", async ({ page }) => {
  await page.goto("/?from=share&mood=1&letter=2~not-a-letter~~0");
  await expect(page.getByRole("button", { name: "일시정지", exact: true })).toBeEnabled();
  await expect(page.locator("#harmony-mood")).toHaveValue("1");
  await expect(page.locator("#listen")).toBeHidden();
  await expect(page.locator("#status")).not.toContainText("수면 편지");
});
