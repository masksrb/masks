import { mkdir } from "node:fs/promises";
import AxeBuilder from "@axe-core/playwright";
import { expect } from "@playwright/test";

const SCREENSHOTS = new URL("../screenshots/", import.meta.url).pathname;
const PHONE = { width: 390, height: 844 };

const CHANGING = [
  [/[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}/g, "<uuid>"],
  [/\b[A-Z2-7]{4}( [A-Z2-7]{4}){3,}\b/g, "<key>"],
  [/secret=[A-Z2-7]+/g, "secret=<key>"],
  [/\b[0-9a-f]{16}\b/g, "<code>"],
  [/Chrome on [\w/]+/g, "Chrome on <system>"],
  [/localhost:\d+/g, "localhost"],
];

async function settled(page) {
  await page.waitForLoadState("networkidle");
  await expect(page.locator("[aria-busy=true], .spinner")).toHaveCount(0);
  await page.evaluate(() => document.fonts.ready);
}

async function violations(page, name) {
  const { violations: found } = await new AxeBuilder({ page }).analyze();

  return found.flatMap((rule) =>
    rule.nodes.map(
      (node) =>
        `${name}: ${rule.id}: ${node.target.join(" ")}: ${node.any[0]?.message ?? node.failureSummary}`,
    ),
  );
}

async function outline(page) {
  const text = await page.locator("body").ariaSnapshot();

  return `${CHANGING.reduce((held, [changing, label]) => held.replace(changing, label), text)}\n`;
}

async function headings(page) {
  const lines = await page
    .getByRole("heading")
    .evaluateAll((found) =>
      found.map(
        (node) => `${node.tagName.toLowerCase()} ${node.textContent.trim()}`,
      ),
    );

  return `${lines.join("\n")}\n`;
}

export class Album {
  outlines = new Map();
  broken = [];

  async look(page, name, { whole = true } = {}) {
    await mkdir(SCREENSHOTS, { recursive: true });
    await settled(page);

    this.outlines.set(name, whole ? await outline(page) : await headings(page));

    const size = page.viewportSize();

    await this.#inspect(page, `${name}-light`);

    await page.emulateMedia({ colorScheme: "dark" });
    await this.#inspect(page, `${name}-dark`);

    await page.emulateMedia({ colorScheme: "light" });
    await page.setViewportSize(PHONE);
    await this.#inspect(page, `${name}-phone`);

    await page.setViewportSize(size);
  }

  async #inspect(page, name) {
    await page.screenshot({
      path: `${SCREENSHOTS}${name}.png`,
      fullPage: true,
      animations: "disabled",
    });

    this.broken.push(...(await violations(page, name)));
  }
}
