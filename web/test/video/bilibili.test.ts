import assert from "node:assert/strict";
import { EventEmitter } from "node:events";
import { test } from "node:test";
import { setImmediate } from "node:timers/promises";
import type { Page } from "playwright-core";
import { BilibiliDownloader, parsePlayback } from "../../src/video/bilibili";

const site = new BilibiliDownloader();
const episode = "https://www.bilibili.com/bangumi/play/ep744289?spm_id_from=333.337.0.0";
const video = "https://www.bilibili.com/video/BV1234567890?p=2";
const mp4 = { timelength: 3000, format: "mp4", durl: [{ url: "https://example.bilivideo.com/movie.mp4", length: 3000 }] };
const mp4Script = "window.__playinfo__=" + JSON.stringify({ data: mp4 });

test("Bilibili accepts episode, part and short links and validates CDN hosts", () => {
  for (const url of [episode, video, "https://b23.tv/abc123"]) assert.ok(site.matches(new URL(url)));
  for (const url of [video + "a", video.replace("www.bilibili.com", "fakebilibili.com"), "https://b23.tv/"]) {
    assert.equal(site.matches(new URL(url)), false);
  }
  assert.ok(site.acceptsMedia(new URL(mp4.durl[0].url)));
  assert.equal(site.acceptsMedia(new URL("https://cdn.bilivideo.com.example.org/movie.mp4")), false);
});

test("ep744289 preview is rejected even when a playable MP4 is present", () => {
  const video_info = { ...mp4, is_preview: true, timelength: 414420, durl: [{ ...mp4.durl[0], length: 60160 }] };
  assert.throws(() => parsePlayback([{ result: { video_info } }], { allow_download: 0 }), { code: "VIDEO_PREVIEW_ONLY" });
  const incomplete = { ...video_info, is_preview: false };
  assert.throws(() => parsePlayback([{ result: { video_info: incomplete } }]), { code: "VIDEO_SOURCE_NOT_FOUND" });
});

test("disabled downloads, DRM and login errors cannot become successful tasks", () => {
  assert.throws(() => parsePlayback([{ data: mp4 }], { download: 0 }), { code: "VIDEO_DOWNLOAD_DISABLED" });
  assert.throws(() => parsePlayback([{ data: { ...mp4, is_drm: 1 } }]), { code: "VIDEO_DRM_PROTECTED" });
  assert.throws(() => parsePlayback([{ code: -101 }]), { code: "VIDEO_LOGIN_REQUIRED" });
  assert.throws(() => parsePlayback([{ code: -404 }]), { code: "VIDEO_NOT_FOUND" });
});

test("DASH prefers highest resolution and compatible video and audio codecs", () => {
  const dash = {
    duration: 5,
    video: [
      { height: 720, codecs: "avc1", base_url: "small" },
      { height: 1080, codecs: "hev1", base_url: "hevc" },
      { height: 1080, codecs: "avc1", base_url: "full" },
    ],
    audio: [{ codecs: "mp4a", baseUrl: "sound" }, { codecs: "other", baseUrl: "other", bandwidth: 500000 }],
  };
  assert.deepEqual(parsePlayback([{ data: { dash } }]), {
    duration: 5, source: { type: "dash", video: { url: "full" }, audio: { url: "sound" } },
  });
});

test("DASH without audio is valid, but an unusable audio track falls back to a complete MP4", () => {
  const dash = { duration: 3, video: [{ baseUrl: "video" }] };
  const silent = parsePlayback([{ data: { ...mp4, dash } }]);
  assert.deepEqual(silent.source, { type: "dash", video: { url: "video" } });

  const audio = [{ baseUrl: "audio", mimeType: "audio/webm" }];
  const unsupported = { ...dash, audio };
  const fallback = parsePlayback([{ data: { ...mp4, dash: unsupported } }]);
  assert.equal(fallback.source.type, "mp4");
  assert.throws(() => parsePlayback([{ data: { dash: unsupported } }]), { code: "VIDEO_SOURCE_NOT_FOUND" });
});

function fakePage(url: string, scripts: string[], onLoad?: (events: EventEmitter) => void, next?: string) {
  const events = new EventEmitter();
  return Object.assign(events, {
    locator: () => { throw new Error("Unexpected player interaction"); },
    waitForFunction: async () => ({ dispose: async () => {} }),
    goto: async () => { onLoad?.(events); },
    waitForTimeout: async () => {},
    url: () => url,
    evaluate: async () => ({ scripts, title: "Title", userAgent: "Test", next }),
  }) as unknown as Page & EventEmitter;
}

function sendPlayview(page: EventEmitter, episodeId: number, result: object) {
  page.emit("response", {
    url: () => "https://api.bilibili.com/ogv/player/playview?ep_id=" + episodeId,
    json: async () => ({ code: 0, result }),
  });
}

test("playback tries the controls and then the video element only after timeouts", async (t) => {
  const page = fakePage(episode, [mp4Script]);
  const attempts: string[] = [];
  const timeout = new Error("player not ready");
  timeout.name = "TimeoutError";
  t.mock.method(page, "waitForFunction", async () => {
    attempts.push("check");
    throw timeout;
  });
  const player = {
    first: () => player,
    hover: async () => { attempts.push("controls"); throw timeout; },
    evaluate: async () => { attempts.push("video"); },
  };
  t.mock.method(page, "locator", () => player);
  const info = await site.resolve(page, new URL(episode), new AbortController().signal);
  assert.equal(info.source.type, "mp4");
  assert.deepEqual(attempts, ["check", "controls", "video", "check"]);
});

test("a network response without the requested episode ID cannot replace embedded playback", async () => {
  const page = fakePage(episode, [mp4Script], events => {
    events.emit("response", {
      url: () => "https://api.bilibili.com/ogv/player/playview",
      json: async () => ({ result: { ...mp4, height: 2160, timelength: 2000 } }),
    });
  });
  const info = await site.resolve(page, new URL(episode), new AbortController().signal);
  assert.equal(info.duration, 3);
});

test("a fast player response does not close the page before late updates", async (t) => {
  function send(page: EventEmitter, duration: number) {
    const dash = { duration, video: [{ baseUrl: "track" }] };
    sendPlayview(page, 744289, { video_info: { dash } });
  }
  const page = fakePage(episode, [], events => send(events, 10));
  const gate = Promise.withResolvers<void>();
  const wait = t.mock.method(page, "waitForTimeout", () => gate.promise);

  const read = t.mock.method(page, "evaluate");
  const pending = site.resolve(page, new URL(episode), new AbortController().signal);
  await setImmediate();
  assert.equal(wait.mock.calls[0].arguments[0], 10000);
  assert.equal(read.mock.callCount(), 0);
  send(page, 20);
  gate.resolve();
  assert.equal((await pending).duration, 20);
});

test("earlier 4K beats later 720p, other episodes and previews, keeping its own audio", async () => {
  const page = fakePage(episode, [], events => {
    function send(id: number, height: number, preview = false) {
      const dash = { duration: 10, video: [{ height, baseUrl: "v" + height }], audio: [{ baseUrl: "a" + height }] };
      sendPlayview(events, id, { video_info: { dash, is_preview: preview } });
    }
    send(744289, 2160);
    send(744290, 4320);
    send(744289, 4320, true);
    send(744289, 720);
  });
  const info = await site.resolve(page, new URL(episode), new AbortController().signal);
  assert.deepEqual(info.source, { type: "dash", video: { url: "v2160" }, audio: { url: "a2160" } });
});

test("reads the episode player JSON in an isolated browser world", async () => {
  const result = { play_view_business_info: { episode_info: { ep_id: 744289 } }, video_info: mp4 };
  const page = fakePage(episode, ["const playurlSSRData = " + JSON.stringify({ data: { result } }) + "\nconst player = {}"]);
  const info = await site.resolve(page, new URL(episode), new AbortController().signal);
  assert.equal(info.source.type, "mp4");
  assert.equal(info.duration, 3);
  assert.equal(page.listenerCount("response"), 0);
});

test("short links must redirect to a supported Bilibili video page", async (t) => {
  const page = fakePage(episode, [mp4Script]);
  const short = new URL("https://b23.tv/abcdef");
  let location = episode;
  t.mock.method(globalThis, "fetch", async () => Response.redirect(location));
  const signal = new AbortController().signal;
  assert.equal((await site.resolve(page, short, signal)).source.type, "mp4");
  location = "https://example.org/video/BV1234567890";
  await assert.rejects(site.resolve(page, short, signal), { code: "VIDEO_SOURCE_NOT_FOUND" });
});

test("signed-in playview supersedes the initial episode preview and a guest response", async () => {
  const initial = { result: { video_info: { ...mp4, is_preview: true } } };
  const state = { videoData: { rights: { is_preview: 1, allow_download: 1 } } };
  const page = fakePage(episode, [
    "const playurlSSRData = " + JSON.stringify({ data: initial }),
    "window.__INITIAL_STATE__=" + JSON.stringify(state),
  ]);
  page.waitForTimeout = async () => {
    sendPlayview(page, 744289, { ...initial.result, user_status: { is_login: false } });
    sendPlayview(page, 744290, { video_info: mp4 });
    await setImmediate();
    const dash = { duration: 414, video: [{ baseUrl: "full" }] };
    sendPlayview(page, 744289, { user_status: { is_login: true }, video_info: { dash } });
  };
  const info = await site.resolve(page, new URL(episode), new AbortController().signal);
  assert.equal(info.source.type, "dash");
  assert.equal(info.duration, 414);
  assert.equal(page.listenerCount("response"), 0);
});

test("ep744289 signed-in full playback is separate from the season download restriction", () => {
  const result = { user_status: { is_login: true }, play_check: { play_detail: "PLAY_WHOLE" }, video_info: { ...mp4, is_preview: false } };
  assert.equal(parsePlayback([{ result }], { is_preview: 1, allow_download: 0 }).source.type, "mp4");
  assert.equal(parsePlayback([{ result }], { is_preview: 1, allow_download: 1 }).source.type, "mp4");
});

test("an unmatched preview remains a preview at timeout and a cancelled wait releases the listener", async () => {
  const page = fakePage(episode, ['window.__playinfo__={"data":{"is_preview":true}}']);
  const controller = new AbortController();
  await assert.rejects(site.resolve(page, new URL(episode), controller.signal), { code: "VIDEO_PREVIEW_ONLY" });
  page.waitForTimeout = async () => controller.abort();
  await assert.rejects(site.resolve(page, new URL(episode), controller.signal), { name: "AbortError" });
  assert.equal(page.listenerCount("response"), 0);
});

test("multi-part navigation ignores other parts and waits for the selected CID", async () => {
  const state = { cid: 1, videoData: { pages: [{ cid: 1 }, { cid: 2, duration: 3 }] } };
  const page = fakePage(video, ["window.__INITIAL_STATE__=" + JSON.stringify(state) + ";"], (events) => {
    for (const cid of [1, 2]) events.emit("response", {
      url: () => "https://api.bilibili.com/x/player/wbi/playurl?cid=" + cid,
      json: async () => ({ data: cid === 1 ? { is_preview: true } : mp4 }),
    });
  });
  const info = await site.resolve(page, new URL(video), new AbortController().signal);
  assert.equal(info.source.type, "mp4");
  assert.equal(info.title, "Title P2");
});

test("page queries supply missing download permissions and explicit video rights take priority", async () => {
  const queries = [{}, { state: { data: { rights: { download: 0 } } } }];
  const next = JSON.stringify({ props: { pageProps: { dehydratedState: { queries } } } });
  const signal = new AbortController().signal;
  const restricted = fakePage(episode, [mp4Script], undefined, next);
  await assert.rejects(site.resolve(restricted, new URL(episode), signal), { code: "VIDEO_DOWNLOAD_DISABLED" });

  const state = "window.__INITIAL_STATE__=" + JSON.stringify({ videoData: { rights: { download: 1 } } });
  const allowed = fakePage(episode, [mp4Script, state], undefined, next);
  assert.equal((await site.resolve(allowed, new URL(episode), signal)).source.type, "mp4");
});
