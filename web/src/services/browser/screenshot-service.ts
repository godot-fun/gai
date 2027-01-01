import { mkdir } from "node:fs/promises";
import path from "node:path";
import type { Page } from "playwright-core";
import { HttpError, HttpStatus, optionalString, requireString } from "../../http";
import { errorMessage, raceTimeout, trimOrEmpty } from "../../utils";

// A hidden or script-blocked page never runs requestAnimationFrame; never wait longer than this.
const LAYOUT_SETTLE_TIMEOUT_MS = 1_000;

async function waitForPaint(page: Page, signal?: AbortSignal): Promise<void> {
  const frames = page.evaluate(async () => {
    await new Promise<number>(resolve => requestAnimationFrame(resolve));
    await new Promise<number>(resolve => requestAnimationFrame(resolve));
  });
  await raceTimeout(frames, LAYOUT_SETTLE_TIMEOUT_MS, signal);
}

export interface ScreenshotOptions {
  path: string;
  type: "png" | "jpeg" | "webp";
  quality: number | undefined;
}

/** Validate once before opening a page or executing any actions. */
export function readScreenshotOptions(value: unknown, required = false): ScreenshotOptions | undefined {
  const requestedPath = required ? requireString(value, "screenshotPath") : optionalString(value, "screenshotPath");
  const screenshotPath = trimOrEmpty(requestedPath);
  if (!screenshotPath) return;
  if (!path.isAbsolute(screenshotPath) || screenshotPath.includes("\0")) {
    throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_SCREENSHOT_PATH", "screenshotPath must be a valid absolute path");
  }

  const extension = path.extname(screenshotPath).toLowerCase();
  switch (extension) {
    case ".png":
      return { path: screenshotPath, type: "png", quality: undefined };
    case ".jpg":
    case ".jpeg":
      return { path: screenshotPath, type: "jpeg", quality: 100 };
    case ".webp":
      return { path: screenshotPath, type: "webp", quality: 100 };
    default:
      throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_SCREENSHOT_TYPE", "screenshotPath must end with png, jpg, jpeg, or webp");
  }
}

/** Captures the visible page when a non-blank absolute output path was requested. */
export async function captureScreenshot(page: Page, options?: ScreenshotOptions, timeout = 10_000, signal?: AbortSignal) {
  if (!options) return { screenshotPath: "", screenshotError: "" };

  try {
    await mkdir(path.dirname(options.path), { recursive: true });
    signal?.throwIfAborted();
    // Still try to capture pages that cannot run scripts.
    await waitForPaint(page, signal).catch(() => undefined);
    signal?.throwIfAborted();
    await page.screenshot({
      signal,
      ...options,
      fullPage: false,
      animations: "allow",
      caret: "hide",
      scale: "device",
      timeout: Math.min(timeout, 10_000),
    });
    return { screenshotPath: options.path, screenshotError: "" };
  } catch (error) {
    const screenshotError = errorMessage(error);
    if (!signal?.aborted) console.error("Screenshot failed", { screenshotPath: options.path, error: screenshotError });
    return { screenshotPath: "", screenshotError };
  }
}
