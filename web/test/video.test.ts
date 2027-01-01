import assert from "node:assert/strict";
import { EventEmitter } from "node:events";
import { mkdtemp, readFile, readdir, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import path from "node:path";
import { test, type TestContext } from "node:test";
import { setTimeout as delay } from "node:timers/promises";
import { browserService } from "../src/browser/service";
import type { VideoTask } from "../src/video/types";
import { startApi } from "./server-client";

const url = "https://www.bilibili.com/video/BV1234567890";
const cdn = "https://media.bilivideo.com/";

test("invalid requests and unknown tasks fail before opening a page", async (t) => {
  const { client } = await startApi(t);
  for (const [body, code] of [
    [{ url: "file:///test" }, "INVALID_URL"],
    [{ url: "https://example.org/video" }, "UNSUPPORTED_VIDEO_SITE"],
    [{ url, outputDir: "relative.mp4" }, "INVALID_OUTPUT_DIR"],
    [{ url, outputDir: "relative-dir" }, "INVALID_OUTPUT_DIR"],
  ]) {
    const response = await client.post("/video/download", body);
    assert.equal(response.status, 400);
    assert.equal(response.data.error.code, code);
  }
  const status = await client.post("/video/download/status", { taskId: "missing" });
  assert.equal(status.status, 404);
  assert.equal(status.data.error.code, "VIDEO_TASK_NOT_FOUND");
});

async function fixture(t: TestContext) {
  const dir = await mkdtemp(path.join(tmpdir(), "gai-video-"));
  const outputDir = dir;
  t.after(() => rm(dir, { force: true, recursive: true }));
  const { client } = await startApi(t);
  let media: object;
  t.mock.method(browserService, "openPage", async () => Object.assign(new EventEmitter(), {
    locator: () => ({ first: () => ({ evaluate: async () => {} }) }),
    waitForFunction: async () => ({ dispose: async () => {} }),
    goto: async () => {},
    waitForTimeout: async () => {},
    waitForLoadState: async () => {},
    url: () => url,
    evaluate: async () => ({ title: "Test", scripts: ["window.__playinfo__=" + JSON.stringify({ data: media })], userAgent: "browser" }),
  }));
  const release = t.mock.method(browserService, "releasePage", async () => {});
  async function download(source: object): Promise<VideoTask> {
    media = source;
    const start = await client.post("/video/download", { url, outputDir });
    assert.equal(start.status, 202);
    assert.equal(start.data.status, "pending");
    for (let n = 0; n < 450; n++) {
      const { data } = await client.post<VideoTask>("/video/download/status", { taskId: start.data.taskId });
      if (data.status === "completed" || data.status === "failed") return data;
      await delay(30);
    }
    throw new Error("Timed out waiting for video task");
  }
  return { dir, outputDir, download, release };
}

test("preview, unsafe CDN redirect and truncated body leave no output or temporary files", async (t) => {
  const { dir, download, release } = await fixture(t);
  const requests = t.mock.method(globalThis, "fetch", async (address: URL) => {
    if (address.pathname === "/bad.mp4") return Response.redirect("http://127.0.0.1/private");
    return new Response(new Uint8Array(2));
  });
  assert.equal((await download({ is_preview: true })).error?.code, "VIDEO_PREVIEW_ONLY");
  assert.equal(requests.mock.callCount(), 0);
  const bad = await download({ timelength: 3000, durl: [{ url: cdn + "bad.mp4" }] });
  assert.equal(bad.error?.code, "VIDEO_DOWNLOAD_FAILED");
  assert.equal(requests.mock.callCount(), 1);
  const partial = await download({ timelength: 3000, durl: [{ url: cdn + "short.mp4", size: 100 }] });
  assert.equal(partial.error?.code, "VIDEO_VALIDATION_FAILED");
  assert.deepEqual(await readdir(dir), []);
  assert.equal(release.mock.callCount(), 3);
});

test("an error page with status 200 is never saved as media", async (t) => {
  const { dir, download } = await fixture(t);
  const types = ["text/html", "application/json", "application/problem+json; charset=utf-8", "application/xml"];
  let contentType = "";
  t.mock.method(globalThis, "fetch", async () => new Response("error", { headers: { "content-type": contentType } }));
  for (const type of types) {
    contentType = type;
    const task = await download({ timelength: 3000, durl: [{ url: cdn + "full.mp4" }] });
    assert.equal(task.error?.code, "VIDEO_DOWNLOAD_FAILED", type);
  }
  assert.deepEqual(await readdir(dir), []);
});

test("a mismatched content length cancels the response before writing", async (t) => {
  const { dir, download } = await fixture(t);
  let cancelled = false;
  const body = new ReadableStream({ cancel() { cancelled = true; } });
  t.mock.method(globalThis, "fetch", async () => new Response(body, { headers: { "content-length": "5" } }));
  const task = await download({ timelength: 3000, durl: [{ url: cdn + "full.mp4", size: 10 }] });
  assert.equal(task.error?.code, "VIDEO_VALIDATION_FAILED");
  assert.equal(cancelled, true);
  assert.deepEqual(await readdir(dir), []);
});

test("HTTP tasks return the original file paths and never combine tracks", async (t) => {
  const { dir, download } = await fixture(t);
  t.mock.method(globalThis, "fetch", async (address: URL) => new Response(Buffer.from(address.pathname)));
  const direct = await download({ timelength: 3000, durl: [{ url: cdn + "full.mp4" }] });
  assert.equal(direct.status, "completed");
  assert.equal(direct.duration, 3);
  assert.equal(direct.videoPath, path.join(dir, "video.mp4"));
  assert.ok(!("audioPath" in direct));
  assert.equal(await readFile(direct.videoPath!, "utf8"), "/full.mp4");
  const video = [{ baseUrl: cdn + "image.m4s" }];
  const audio = [{ baseUrl: cdn + "sound.m4s" }];
  const split = await download({ dash: { duration: 3, video, audio } });
  assert.equal(split.status, "completed");
  assert.equal(split.progress, 100);
  assert.equal(await readFile(split.videoPath!, "utf8"), "/image.m4s");
  assert.equal(await readFile(split.audioPath!, "utf8"), "/sound.m4s");
  const single = await download({ dash: { duration: 3, video } });
  assert.equal(single.videoPath, path.join(dir, "video (1).m4s"));
  assert.ok(!("audioPath" in single));
  assert.equal((await readdir(dir)).length, 4);
});

test("download counts every chunk and keeps the original bytes", async (t) => {
  const { download } = await fixture(t);
  t.mock.method(globalThis, "fetch", async () => {
    const body = new ReadableStream({
      start(controller) {
        controller.enqueue(new Uint8Array([0, 255]));
        controller.enqueue(new Uint8Array([42, 128, 1]));
        controller.close();
      },
    });
    return new Response(body, { headers: { "content-length": "5" } });
  });
  const task = await download({ timelength: 3000, durl: [{ url: cdn + "full.mp4" }] });
  assert.equal(task.status, "completed");
  assert.equal(task.downloadedBytes, 5);
  assert.equal(task.totalBytes, 5);
  assert.equal(task.progress, 100);
  assert.ok(task.videoPath);
  assert.deepEqual(await readFile(task.videoPath), Buffer.from([0, 255, 42, 128, 1]));
});

test("download reports combined size only when both track sizes are known", async (t) => {
  const { download } = await fixture(t);
  const video = [{ baseUrl: cdn + "video.m4s" }];
  const audio = [{ baseUrl: cdn + "audio.m4s" }];
  const media = { dash: { duration: 5, video, audio } };
  let includeAudioSize = true;
  t.mock.method(globalThis, "fetch", async (address: URL) => {
    if (address.pathname === "/video.m4s") return new Response(new Uint8Array(5), { headers: { "content-length": "5" } });
    const headers = new Headers();
    if (includeAudioSize) headers.set("content-length", "3");
    return new Response(new Uint8Array(3), { headers });
  });

  const known = await download(media);
  assert.equal(known.status, "completed");
  assert.equal(known.downloadedBytes, 8);
  assert.equal(known.totalBytes, 8);

  includeAudioSize = false;
  const unknown = await download(media);
  assert.equal(unknown.status, "completed");
  assert.equal(unknown.downloadedBytes, 8);
  assert.equal(unknown.totalBytes, undefined);
});
