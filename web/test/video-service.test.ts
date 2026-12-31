import assert from "node:assert/strict";
import { test } from "node:test";
import { setImmediate } from "node:timers/promises";
import type { Page } from "playwright-core";
import type { VideoDownloader } from "../src/services/video/video-downloader";
import { VideoService } from "../src/services/video/video-service";
import { VideoError, type VideoInfo } from "../src/services/video/video-types";

test("two active jobs share the queue, release failed pages and abort on shutdown", async () => {
  let opened = 0;
  let released = 0;
  let cancelled = 0;
  const first = Promise.withResolvers<VideoInfo>();
  const downloader: VideoDownloader = {
    site: "test",
    matches: () => true,
    acceptsMedia: () => false,
    resolve: async (_page, url, signal) => {
      if (url.pathname === "/1") return first.promise;
      return new Promise<VideoInfo>((_resolve, reject) => {
        signal.addEventListener("abort", () => {
          cancelled++;
          reject(signal.reason);
        });
      });
    },
  };
  const service = new VideoService([downloader], {
    openPage: async () => { opened++; return {} as Page; },
    releasePage: async () => { released++; },
  });
  const tasks = [1, 2, 3, 4].map((n) => service.submit("https://example.com/" + n));
  const states = () => tasks.map((task) => service.status(task.taskId).status);
  assert.deepEqual(states(), ["parsing", "parsing", "pending", "pending"]);
  await setImmediate();
  first.reject(new VideoError("VIDEO_NOT_FOUND", "Missing video"));
  await setImmediate();
  assert.deepEqual(states(), ["failed", "parsing", "parsing", "pending"]);
  assert.equal(released, 1);
  await service.close();
  assert.equal(cancelled, 2);
  assert.equal(opened, 3);
  assert.equal(released, 3);
  assert.throws(() => service.submit("https://example.com/5"), { code: "VIDEO_QUEUE_UNAVAILABLE" });
});
