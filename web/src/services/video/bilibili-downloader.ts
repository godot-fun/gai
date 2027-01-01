import type { Page, Response } from "playwright-core";
import { isTimeoutError, raceTimeout } from "../../utils";
import { VideoError, type VideoDownloader, type VideoInfo, type VideoSource, type VideoTrack } from "./video-types";

const pageHosts = new Set(["www.bilibili.com", "bilibili.com", "m.bilibili.com"]);
const PLAYER_WINDOW_MS = 10_000;
const PLAYER_START_TIMEOUT_MS = 15_000;
const PLAYER = ":is(#bilibili-player, #bofqi, .bpx-player-container)";
const PLAYER_VIDEO = PLAYER + " video";
const PLAY_BUTTON = ':is(.bpx-player-ctrl-play, .bpx-player-state-play, .bilibili-player-video-btn-start, [aria-label="播放"], [title="播放"]):visible';
const episodePath = /^\/bangumi\/play\/ep([1-9]\d*)\/?$/;
const videoPath = /^\/video\/(BV[0-9a-zA-Z]{10})\/?$/;
const missing = () => new VideoError("VIDEO_SOURCE_NOT_FOUND", "No matching complete MP4 or DASH source was found.");
const denied = () => new VideoError("VIDEO_ACCESS_DENIED", "This video is unavailable to the current browser account.");

interface Rights {
  allow_download?: number | boolean;
  download?: number | boolean;
  is_preview?: number | boolean;
}

interface PageState {
  videoData?: {
    bvid?: string;
    rights?: Rights;
    pages?: { cid: number; duration?: number }[];
  };
  cid?: number;
}

interface PageQuery {
  state?: { data?: { rights?: Rights } };
}

interface NextData {
  props?: { pageProps?: { dehydratedState?: { queries?: PageQuery[] } } };
}

interface Representation {
  id?: number;
  height?: number;
  bandwidth?: number;
  codecs?: string;
  baseUrl?: string;
  base_url?: string;
  mimeType?: string;
  mime_type?: string;
}

interface Mp4Track extends VideoTrack {
  length?: number;
}

interface Playback {
  quality?: number;
  height?: number;
  is_preview?: boolean | number;
  is_drm?: boolean | number;
  timelength?: number;
  dash?: { video?: Representation[]; audio?: Representation[]; duration?: number };
  durl?: Mp4Track[];
  format?: string;
}

interface PlayResult extends Playback {
  video_info?: Playback;
  user_status?: { is_login?: boolean };
  arc?: { cid?: number; bvid?: string };
  play_check?: { play_detail?: string };
  play_view_business_info?: { episode_info?: { ep_id?: number } };
}

interface PlayResponse {
  code?: number;
  data?: PlayResult;
  result?: PlayResult;
}

interface Candidate {
  payload: PlayResponse;
  query?: URLSearchParams;
}

// Progressive MP4 often reports only the Bilibili quality code.
const heights: Record<number, number> = {
  6: 240, 16: 360, 32: 480, 64: 720, 74: 720, 80: 1080, 112: 1080, 116: 1080,
  120: 2160, 125: 2160, 126: 2160, 127: 4320,
};

function resolution(height?: number, quality = 0): number {
  return height || heights[quality] || quality;
}

interface RankedTrack {
  url: string;
  height: number;
  compatible: boolean;
  bandwidth: number;
}

function isBetterTrack(track: RankedTrack, best: RankedTrack): boolean {
  if (track.height !== best.height) return track.height > best.height;
  if (track.compatible !== best.compatible) return track.compatible;
  return track.bandwidth > best.bandwidth;
}

function selectTrack(items: Representation[] = [], kind: "video" | "audio"): RankedTrack | undefined {
  const codec = kind === "video" ? /^avc/i : /^mp4a/i;
  let best: RankedTrack | undefined;
  for (const item of items) {
    const url = item?.baseUrl || item?.base_url;
    if (!url) continue;
    const mime = item.mimeType ?? item.mime_type ?? "mp4";
    if (!mime.includes("mp4")) continue;
    const track = {
      url,
      height: kind === "video" ? resolution(item.height, item.id) : 0,
      compatible: codec.test(item.codecs ?? ""),
      bandwidth: item.bandwidth ?? 0,
    };
    if (!best || isBetterTrack(track, best)) best = track;
  }
  return best;
}

// Season rights.is_preview describes the catalogue. A signed-in player may return
// PLAY_WHOLE for that same season, and playview omits is_preview for full DASH.
function isPreview(result?: PlayResult): boolean {
  if (!result) return false;
  if (result.is_preview || result.video_info?.is_preview) return true;
  return result.play_check?.play_detail === "PLAY_PREVIEW";
}

interface PlaybackChoice {
  source: VideoSource;
  duration: number;
}

interface RankedPlayback extends PlaybackChoice {
  height: number;
}

function readMedia(payload: PlayResponse, rights?: Rights): Playback {
  const result = payload.result ?? payload.data;
  const media = result?.video_info ?? result;
  if (payload.code === -101) throw new VideoError("VIDEO_LOGIN_REQUIRED", "Sign in to Bilibili in the built-in browser.");
  if (payload.code === -404) throw new VideoError("VIDEO_NOT_FOUND", "Video not found.");
  if (payload.code) throw denied();
  if (isPreview(result)) {
    const message = result?.user_status?.is_login === false
      ? "Bilibili returned a signed-out preview. Check the login in the built-in browser."
      : "The Bilibili player returned only a preview for this video.";
    throw new VideoError("VIDEO_PREVIEW_ONLY", message);
  }
  if (media?.is_drm || result?.is_drm) throw new VideoError("VIDEO_DRM_PROTECTED", "This video uses DRM.");
  if (rights?.download === 0 || rights?.download === false) {
    const message = result?.user_status?.is_login
      ? "Bilibili confirmed the browser is signed in, but downloads are disabled for this video."
      : "Downloads are disabled for this video.";
    throw new VideoError("VIDEO_DOWNLOAD_DISABLED", message);
  }
  if (!media) throw missing();
  return media;
}

function parseCandidate(payload: PlayResponse, rights?: Rights, expectedSeconds?: number): RankedPlayback {
  const media = readMedia(payload, rights);
  const duration = (media.timelength ?? 0) / 1000 || media.dash?.duration || expectedSeconds;
  if (!duration || !Number.isFinite(duration) || duration <= 0) throw missing();
  if (expectedSeconds && duration < expectedSeconds - 2) throw missing();
  const video = selectTrack(media.dash?.video, "video");
  const audio = selectTrack(media.dash?.audio, "audio");
  const height = resolution(media.height, media.quality);
  if (video && (audio || !media.dash?.audio?.length)) {
    const source: VideoSource = { type: "dash", video: { url: video.url } };
    if (audio) source.audio = { url: audio.url };
    return { duration, height: video.height || height, source };
  }
  const file = media.durl?.[0];
  if (!file?.url || media.durl?.length !== 1) throw missing();
  if (!media.format?.includes("mp4") && !/\.mp4(\?|$)/i.test(file.url)) throw missing();
  if (file.length && file.length < duration * 1000 - 1000) throw missing();
  return { duration, height, source: { type: "mp4", file: { url: file.url, size: file.size } } };
}

/** Keep audio paired with its video. At equal resolution prefer the newer response. */
export function parsePlayback(responses: PlayResponse[], rights?: Rights, expectedSeconds?: number): PlaybackChoice {
  let best: RankedPlayback | undefined;
  let failure: VideoError | undefined;
  for (const payload of responses) {
    try {
      const choice = parseCandidate(payload, rights, expectedSeconds);
      if (!best || choice.height >= best.height) best = choice;
    } catch (error) {
      if (!(error instanceof VideoError)) throw error;
      failure = error;
    }
  }
  if (!best) throw failure ?? missing();
  return { duration: best.duration, source: best.source };
}

// Camoufox can isolate page globals. Read the embedded JSON without executing any site script in Node.
function embedded<T>(scripts: string[], assignment: RegExp): T | undefined {
  for (const script of scripts) {
    const text = assignment.exec(script)?.[1];
    if (!text) continue;
    try {
      return JSON.parse(text);
    } catch {
      // A non-JSON initializer can still be resolved via the player response.
    }
  }
}

function isPlaying(selector: string): boolean {
  const video = document.querySelector(selector);
  if (!(video instanceof HTMLVideoElement)) return false;
  return !video.paused && video.readyState >= 2 && video.currentTime > 0;
}

/** Start playback without blocking the caller's time limit. */
function requestPlayback(video: Element): void {
  if (!(video instanceof HTMLVideoElement) || !video.paused) return;
  void video.play().catch(async (error: DOMException) => {
    if (error.name !== "NotAllowedError" || video.muted || !video.paused) return;
    video.muted = true;
    try {
      await video.play();
    } catch {
      video.muted = false;
    }
  });
}

/** Give the site first chance to start playback. All attempts share the same deadline. */
async function waitForPlayback(page: Page, signal: AbortSignal): Promise<void> {
  const deadline = Date.now() + PLAYER_START_TIMEOUT_MS;
  const remaining = () => Math.max(1, deadline - Date.now());

  async function playing(limit: number): Promise<boolean> {
    try {
      const timeout = Math.min(limit, remaining());
      const handle = await page.waitForFunction(isPlaying, PLAYER_VIDEO, { polling: 250, timeout, signal });
      await handle.dispose();
      return true;
    } catch (error) {
      signal.throwIfAborted();
      if (isTimeoutError(error)) return false;
      throw error;
    }
  }

  if (await playing(3_000)) return;

  try {
    const player = page.locator(PLAYER + ":visible").first();
    await player.hover({ timeout: 2_000, signal });
    const button = player.locator(PLAY_BUTTON).first();
    await button.waitFor({ state: "visible", timeout: 2_000, signal });
    // Autoplay may have started while the controls were appearing.
    const paused = await page.evaluate((selector) => document.querySelector<HTMLVideoElement>(selector)?.paused, PLAYER_VIDEO);
    if (paused !== false) await button.click({ timeout: 1_000, signal });
    if (await playing(3_000)) return;
  } catch (error) {
    signal.throwIfAborted();
    if (!isTimeoutError(error)) throw error;
  }

  try {
    const video = page.locator(PLAYER_VIDEO).first();
    await video.evaluate(requestPlayback, undefined, { timeout: remaining(), signal });
    await playing(remaining());
  } catch (error) {
    signal.throwIfAborted();
    // The player may provide usable media URLs without rendering a video element.
    if (!isTimeoutError(error)) throw error;
  }
}

/** Start before navigation and keep response order even when JSON bodies finish out of order. */
async function collectResponses(page: Page, url: URL, signal: AbortSignal): Promise<Candidate[]> {
  const received: Candidate[] = [];
  const pending: Promise<void>[] = [];
  async function readResponse(response: Response, query: URLSearchParams, index: number): Promise<void> {
    try {
      const payload: PlayResponse = await response.json();
      if (payload) received[index] = { payload, query };
    } catch {
      // A non-JSON response does not invalidate other player responses.
    }
  }

  function listen(response: Response): void {
    const api = new URL(response.url());
    if (api.hostname !== "api.bilibili.com") return;
    if (!/\/(playurl|playview)$/i.test(api.pathname)) return;
    pending.push(readResponse(response, api.searchParams, pending.length));
  }

  page.on("response", listen);
  try {
    const response = await page.goto(url.href, { waitUntil: "domcontentloaded", signal });
    if (response?.status() === 404) throw new VideoError("VIDEO_NOT_FOUND", "Video not found.");
    await waitForPlayback(page, signal);
    await page.waitForTimeout(PLAYER_WINDOW_MS);
  } finally {
    page.off("response", listen);
  }

  // Allow a bounded grace period for bodies whose headers arrived before the cutoff.
  signal.throwIfAborted();
  await raceTimeout(Promise.all(pending), 2_000, signal);
  return received.filter(Boolean);
}

function readPageRights(next: string | null | undefined): Rights | undefined {
  if (!next) return undefined;
  const data: NextData = JSON.parse(next);
  const queries = data.props?.pageProps?.dehydratedState?.queries ?? [];
  for (const query of queries) {
    const rights = query.state?.data?.rights;
    if (rights) return rights;
  }
}

function initialPlayback(scripts: string[]): PlayResponse | undefined {
  const ssr = embedded<{ data?: PlayResponse }>(scripts, /const playurlSSRData\s*=\s*(\{[^\n]+\})\s*;?\s*(?:\n|$)/);
  return ssr?.data ?? embedded<PlayResponse>(scripts, /window\.__playinfo__\s*=\s*(\{.*?\})\s*(?:;|$)/s);
}

function matchesSelection(candidate: Candidate, ep: string | undefined, bvid: string | undefined, cid?: number): boolean {
  const { payload, query } = candidate;
  const result = payload.result ?? payload.data;
  const episode = result?.play_view_business_info?.episode_info?.ep_id ?? query?.get("ep_id");
  const video = result?.arc?.bvid ?? query?.get("bvid");
  const content = result?.arc?.cid ?? query?.get("cid");
  // Embedded data belongs to this page. Network responses can also preload other videos.
  if (ep && (query || episode != null) && String(episode) !== ep) return false;
  if (bvid && video && bvid !== video) return false;
  if (!cid) return !query || !bvid || video === bvid;
  if (content == null) return !query;
  return String(content) === String(cid);
}

async function resolveShortLink(url: URL, signal: AbortSignal): Promise<URL> {
  if (url.hostname !== "b23.tv") return url;
  const short = new URL(url);
  short.protocol = "https:";
  const response = await fetch(short, { redirect: "manual", signal });
  await response.body?.cancel();
  const target = response.headers.get("location");
  if (response.status < 300 || response.status >= 400 || !target) throw missing();
  const final = new URL(target, short);
  if (final.username || final.password || final.port || !["http:", "https:"].includes(final.protocol) || !pageHosts.has(final.hostname)) throw missing();
  return final;
}

/** Runs inside the page. Copy only the scripts that contain player metadata. */
function readPlayerPage() {
  const scripts: string[] = [];
  for (const script of document.scripts) {
    const text = script.textContent ?? "";
    if (/playurlSSRData|__playinfo__|__INITIAL_STATE__/.test(text)) scripts.push(text);
  }
  const title = document.title.replace(/(-番剧-全集.*|_哔哩哔哩.*)$/, "");
  const next = document.getElementById("__NEXT_DATA__")?.textContent;
  return { title, scripts, next, userAgent: navigator.userAgent };
}

export class BilibiliDownloader implements VideoDownloader {
  readonly site = "bilibili";

  matches(url: URL): boolean {
    if (url.hostname === "b23.tv") return /^\/[a-zA-Z0-9_-]+\/?$/.test(url.pathname);
    if (!pageHosts.has(url.hostname)) return false;
    if (episodePath.test(url.pathname)) return true;
    if (!videoPath.test(url.pathname)) return false;
    const part = url.searchParams.get("p");
    return part === null || /^[1-9]\d*$/.test(part);
  }

  acceptsMedia(url: URL): boolean {
    return url.protocol === "https:" && !url.port && (url.hostname.endsWith(".bilivideo.com") || url.hostname.endsWith(".bilivideo.cn"));
  }

  async resolve(page: Page, raw: URL, signal: AbortSignal): Promise<VideoInfo> {
    const url = await resolveShortLink(raw, signal);
    if (!this.matches(url)) throw missing();
    const ep = episodePath.exec(url.pathname)?.[1];
    const bvid = videoPath.exec(url.pathname)?.[1];
    const part = bvid ? Number(url.searchParams.get("p") ?? 1) : 1;
    const received = await collectResponses(page, url, signal);
    const final = new URL(page.url());
    if (final.hostname === "passport.bilibili.com") throw new VideoError("VIDEO_LOGIN_REQUIRED", "Sign in to Bilibili in the built-in browser.");
    if (!pageHosts.has(final.hostname) || final.pathname.replace(/\/$/, "") !== url.pathname.replace(/\/$/, "")) throw denied();

    const { title, scripts, next, userAgent } = await page.evaluate(readPlayerPage);
    const state = embedded<PageState>(scripts, /window\.__INITIAL_STATE__\s*=\s*(\{.*?\})\s*(?:;|$)/s);
    const rights = state?.videoData?.rights ?? readPageRights(next);
    const selected = state?.videoData?.pages?.[part - 1];
    if (bvid && state?.videoData?.bvid && state.videoData.bvid !== bvid) throw missing();
    if (bvid && part > 1 && !selected) throw missing();
    const cid = selected?.cid ?? state?.cid;
    // Embedded playback may refer to the first part even when another part was requested.
    const samePart = state?.cid ? state.cid === cid : part === 1;
    if (!bvid || samePart) {
      const initial = initialPlayback(scripts);
      if (initial) received.unshift({ payload: initial });
    }
    const payloads: PlayResponse[] = [];
    for (const item of received) {
      if (matchesSelection(item, ep, bvid, cid)) payloads.push(item.payload);
    }
    const displayName = part > 1 ? title + " P" + part : title;
    try {
      const media = parsePlayback(payloads, rights, selected?.duration);
      return { ...media, title: displayName, referer: final.href, userAgent };
    } catch (error) {
      if (error instanceof VideoError) error.title = displayName;
      throw error;
    }
  }
}
