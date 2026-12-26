import { type AddressInfo } from "node:net";
import { expect, test, type Page } from "@playwright/test";
import { build, preview } from "vite";

// Stand in for the native share sheet. The SDK, Toss web build and signed
// instrument all run normally, including the link returned to Share.sendMessage.
function installShareBridge() {
  const host = window as unknown as Window & {
    nativeEmitterMap: Record<string, { emit(event: string, value: unknown): void }>;
  };
  Object.assign(host, {
    __appsInTossConstants: { schemeUri: location.href, operationalEnvironment: "sandbox",
      safeAreaInsets: { top: 0, right: 0, bottom: 0, left: 0 } },
    ReactNativeWebView: { postMessage(message: string) {
      const { type, bridgeId, body } = JSON.parse(message);
      if (type !== "bridge") return;
      const { method, eventId, args } = body;
      if (method === "share") document.documentElement.dataset.shared = args[0].message.split("\n").at(-1);
      const result = method === "getTossShareLink" ? { shareLink: args[0].url } : undefined;
      host.nativeEmitterMap[bridgeId].emit(`${method}-${eventId}`, result);
    } },
  });
}

async function contribute(page: Page, address: URL, owners: number[]): Promise<URL> {
  await page.goto(address.href);
  await expect(page.getByRole("button", { name: "일시정지", exact: true })).toBeEnabled();
  if (address.search) await expect(page.locator("#listen")).toBeVisible();
  await page.locator("summary").click();
  await page.locator("#create-string").click();
  await expect(page.locator("#selection")).toContainText(`전체 ${owners.length}개`);
  await page.locator("#pluck-string").click();
  await expect(page.locator("#selection")).toContainText("튕겼어요");
  await page.locator("summary").click();
  await page.locator("#share").click();
  const html = page.locator("html");
  await expect(html).toHaveAttribute("data-shared", /^intoss:\/\/janhyang\?/);
  const link = new URL((await html.getAttribute("data-shared"))!);
  const [version, lines, notes, writer] = (link.searchParams.get("letter") ?? "").split("~");
  expect(version).toBe("2");
  expect(lines.split("_").map(line => Number(line.split(".")[5]))).toEqual(owners);
  expect(notes).toBeTruthy();
  expect(Number(writer)).toBe(owners.at(-1));
  await page.goto("about:blank");
  return new URL(link.search, address);
}

test("a forwarded water letter keeps each maker's colour and recognises a returning maker", async ({ browser }, testInfo) => {
  // A Toss build and five exchanges on three pages take about 20 s on a laptop
  // and more than the default 45 s on CI.
  test.setTimeout(150_000);
  // The normal web build excludes sharing. Build the same Toss entry used by the mini-app.
  const config = { mode: "toss", build: { outDir: testInfo.outputPath("dist-toss") }, logLevel: "error" } as const;
  await build(config);
  const server = await preview({ ...config, preview: { host: "127.0.0.1", port: 0 } });
  const players: Page[] = [];
  try {
    const { port } = server.httpServer.address() as AddressInfo;
    const home = new URL(`http://127.0.0.1:${port}/`);
    for (let i = 0; i < 3; i++) {
      const page = await browser.newPage({ locale: "ko-KR" });
      players.push(page);
      await page.addInitScript(installShareBridge);
    }
    const first = await contribute(players[0], home, [0]);
    const reply = await contribute(players[1], first, [0, 1]);
    const forward = await contribute(players[2], reply, [0, 1, 2]);
    await contribute(players[0], forward, [0, 1, 2, 0]);
    const legacy = new URL("?from=share&mood=0&letter=1~100.300.900.300.2200~0.50.0", home);
    await contribute(players[1], legacy, [0, 1]);
  } finally {
    await Promise.all(players.map(page => page.close()));
    await server.close();
  }
});
