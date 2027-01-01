import assert from "node:assert/strict";
import { once } from "node:events";
import { test } from "node:test";
import { setImmediate } from "node:timers/promises";
import type { Page } from "playwright-core";
import { VideoService } from "../../src/video/service";
import { VideoError, type VideoDownloader } from "../../src/video/types";

test("two active jobs share the queue, release failed pages and abort on shutdown", async () => {
  let opened = 0;
  let released = 0;
  let cancelled = 0;
  const downloader: VideoDownloader = {
    site: "test",
    matches: () => true,
    acceptsMedia: () => false,
    async resolve(_page, url, signal) {
      if (url.pathname === "/1") throw new VideoError("VIDEO_NOT_FOUND", "Missing video");
      await once(signal, "abort");
      cancelled++;
      throw signal.reason;
    },
  };
  const service = new VideoService([downloader], {
    openPage: async () => { opened++; return {} as Page; },
    releasePage: async () => { released++; },
  });
  const tasks = [1, 2, 3, 4].map((n) => service.submit("https://example.com/" + n));
  const states = () => tasks.map((task) => service.status(task.taskId).status);
  assert.deepEqual(states(), ["parsing", "parsing", "pending", "pending"]);
  // Let the first failure release its page and start the next job.
  await setImmediate();
  assert.deepEqual(states(), ["failed", "parsing", "parsing", "pending"]);
  assert.equal(released, 1);
  await service.close();
  assert.equal(cancelled, 2);
  assert.equal(opened, 3);
  assert.equal(released, 3);
  assert.throws(() => service.submit("https://example.com/5"), { code: "VIDEO_QUEUE_UNAVAILABLE" });
});
