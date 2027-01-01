import assert from "node:assert/strict";
import { mkdtemp, readFile, rm } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import type { Page } from "playwright-core";
import { HttpError } from "../src/http";
import { captureScreenshot, readScreenshotOptions } from "../src/services/browser/screenshot-service";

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

test("captureScreenshot still captures when a page never runs animation frames", async () => {
  const temporaryDirectory = await mkdtemp(path.join(os.tmpdir(), "gai-screenshot-"));
  const screenshotPath = path.join(temporaryDirectory, "hidden.png");
  const page = {
    evaluate: async () => new Promise<void>(() => undefined),
    screenshot: async (options: { path?: string }) => {
      const { writeFile } = await import("node:fs/promises");
      await writeFile(options.path!, "image");
    },
  } as unknown as Page;

  try {
    assert.deepEqual(await captureScreenshot(page, readScreenshotOptions(screenshotPath)), { screenshotPath, screenshotError: "" });
  } finally {
    await rm(temporaryDirectory, { recursive: true, force: true });
  }
});

test("captureScreenshot saves to the requested absolute path", async () => {
  const temporaryDirectory = await mkdtemp(path.join(os.tmpdir(), "gai-screenshot-"));
  const screenshotPath = path.join(temporaryDirectory, "nested", "page.webp");
  const page = {
    evaluate: async () => undefined,
    screenshot: async (options: { path?: string }) => {
      const { writeFile } = await import("node:fs/promises");
      await writeFile(options.path!, "image");
    },
  } as unknown as Page;

  try {
    assert.deepEqual(await captureScreenshot(page, readScreenshotOptions(screenshotPath)), { screenshotPath, screenshotError: "" });
    assert.equal((await readFile(screenshotPath)).toString(), "image");
  } finally {
    await rm(temporaryDirectory, { recursive: true, force: true });
  }
});

test("explicit screenshots require a path and use the requested image format", () => {
  assert.throws(() => readScreenshotOptions(undefined, true), HttpError);
  assert.throws(() => readScreenshotOptions("  ", true), HttpError);
  const png = path.join(os.tmpdir(), "page.PNG");
  const jpeg = path.join(os.tmpdir(), "page.jpg");
  assert.deepEqual(readScreenshotOptions(png, true), { path: png, type: "png", quality: undefined });
  assert.deepEqual(readScreenshotOptions(jpeg, true), { path: jpeg, type: "jpeg", quality: 100 });
});
