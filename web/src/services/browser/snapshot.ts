import { setTimeout as delay } from "node:timers/promises";
import type { Page } from "playwright-core";
import { maskPasswords, pruneSnapshot, secretValueRefs, shortenUrls } from "./aria";

/** A capture that lands mid-document is retried once after the page settles. */
const SNAPSHOT_ATTEMPTS = 2;
const SNAPSHOT_RETRY_DELAY_MS = 300;

/** Keeps a snapshot inside the budget the agent uses for other tool output. */
export const MAX_SNAPSHOT_CHARS = 24_000;
export const SNAPSHOT_TRUNCATED_SUFFIX = "\n... (snapshot truncated: use the markdown action, or open a narrower page)";

/** Stands in for a page that exposed no interactive element at all. */
export const EMPTY_PAGE_SNAPSHOT = "(page has no interactive elements; use the markdown action to read its text)";

/** Collects a snapshot, retrying once when the page is still loading. */
export async function takeSnapshot(page: Page, timeout: number, signal?: AbortSignal): Promise<string> {
  // A step that navigated may still be parsing; waiting here is what replaces a model-driven `wait`.
  await page.waitForLoadState("domcontentloaded", { timeout, signal }).catch(() => undefined);
  let text = "";
  for (let attempt = 0; attempt < SNAPSHOT_ATTEMPTS; attempt += 1) {
    // An empty snapshot usually means the document is still parsing or about to be replaced.
    signal?.throwIfAborted();
    if (attempt > 0) await delay(SNAPSHOT_RETRY_DELAY_MS, undefined, { signal });
    text = await readAriaSnapshot(page, timeout, signal);
    if (text.trim() !== "") break;
  }
  if (text.trim() === "") return EMPTY_PAGE_SNAPSHOT;
  const elements = pruneSnapshot(text);
  if (elements === "") return EMPTY_PAGE_SNAPSHOT;
  const textWithShortUrls = shortenUrls(elements, page.url());
  const passwords = await passwordRefs(page, elements, timeout, signal);
  signal?.throwIfAborted();
  return truncateSnapshot(maskPasswords(textWithShortUrls, passwords));
}

/** A typed secret must never travel back to the model, whatever the field is labelled. */
async function passwordRefs(page: Page, text: string, timeout: number, signal?: AbortSignal): Promise<Set<string>> {
  const masked = new Set<string>();
  await Promise.all(secretValueRefs(text).map(async (ref) => {
    const shouldMask = await page
      .locator(`aria-ref=${ref}`)
      .evaluate((element: Element) => element instanceof HTMLInputElement && element.type === "password", undefined, { timeout, signal })
      // A field detached since the snapshot could have contained a password.
      .catch(() => true);
    if (shouldMask) masked.add(ref);
  }));
  return masked;
}

/**
 * Playwright's agent-facing aria snapshot of the whole document: it prunes the tree, inlines iframe
 * content and hands out `[ref=...]` handles that `aria-ref=` selectors resolve again.
 */
async function readAriaSnapshot(page: Page, timeout: number, signal?: AbortSignal): Promise<string> {
  try {
    return await page.locator("body").ariaSnapshot({ mode: "ai", timeout, signal });
  } catch (error) {
    signal?.throwIfAborted();
    // A document without a body (an XML or SVG response) has nothing to read.
    console.error("Browser aria snapshot failed", error);
    return "";
  }
}

/** Cuts at a line boundary so a truncated snapshot never shows half a node, and reports that it was cut. */
export function truncateSnapshot(text: string): string {
  if (text.length <= MAX_SNAPSHOT_CHARS) return text;
  const cut = text.lastIndexOf("\n", MAX_SNAPSHOT_CHARS - SNAPSHOT_TRUNCATED_SUFFIX.length);
  const body = cut > 0 ? text.slice(0, cut) : text.slice(0, MAX_SNAPSHOT_CHARS - SNAPSHOT_TRUNCATED_SUFFIX.length);
  return `${body}${SNAPSHOT_TRUNCATED_SUFFIX}`;
}
