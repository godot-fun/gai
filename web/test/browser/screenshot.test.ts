import assert from "node:assert/strict";
import { mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { test, type TestContext } from "node:test";
import type { Page } from "playwright-core";
import { HttpError } from "../../src/http";
import { captureScreenshot, readScreenshotOptions } from "../../src/browser/screenshot";

test("captureScreenshot skips blank paths", async () => {
  let called = false;
  const page = { screenshot: async () => { called = true; } } as unknown as Page;
  assert.deepEqual(await captureScreenshot(page, readScreenshotOptions("  ")), { screenshotPath: "", screenshotError: "" });
  assert.equal(called, false);
});

test("readScreenshotOptions rejects unusable paths before a page is opened", () => {
  assert.equal(readScreenshotOptions(undefined), undefined);
  assert.equal(readScreenshotOptions("  "), undefined);
  assert.throws(() => readScreenshotOptions(123), HttpError);
  assert.doesNotThrow(() => readScreenshotOptions(path.join(os.tmpdir(), "page.PNG")));
  assert.throws(() => readScreenshotOptions("page.webp"), HttpError);
  assert.throws(() => readScreenshotOptions(path.join(os.tmpdir(), "bad\0name.png")), HttpError);
  assert.throws(() => readScreenshotOptions(path.join(os.tmpdir(), "page.bmp")), HttpError);
});

async function checkScreenshot(t: TestContext, name: string, evaluate: () => Promise<void>) {
  const dir = await mkdtemp(path.join(os.tmpdir(), "gai-screenshot-"));
  t.after(() => rm(dir, { recursive: true, force: true }));
  const screenshotPath = path.join(dir, name);
  const page = {
    evaluate,
    async screenshot(options: { path: string }) {
      await writeFile(options.path, "image");
    },
  } as unknown as Page;

  const result = await captureScreenshot(page, readScreenshotOptions(screenshotPath));
  assert.deepEqual(result, { screenshotPath, screenshotError: "" });
  assert.equal(await readFile(screenshotPath, "utf8"), "image");
}

test("captureScreenshot still captures when a page never runs animation frames", async (t) => {
  await checkScreenshot(t, "hidden.png", () => new Promise<void>(() => {}));
});

test("captureScreenshot saves to the requested absolute path", async (t) => {
  await checkScreenshot(t, "nested/page.webp", async () => {});
});

test("explicit screenshots require a path and use the requested image format", () => {
  assert.throws(() => readScreenshotOptions(undefined, true), HttpError);
  assert.throws(() => readScreenshotOptions("  ", true), HttpError);
  const png = path.join(os.tmpdir(), "page.PNG");
  const jpeg = path.join(os.tmpdir(), "page.jpg");
  assert.deepEqual(readScreenshotOptions(png, true), { path: png, type: "png", quality: undefined });
  assert.deepEqual(readScreenshotOptions(jpeg, true), { path: jpeg, type: "jpeg", quality: 100 });
});
