import type { Page, Response } from "playwright-core";
import { isTimeoutError, raceTimeout } from "../utils";
import { VideoError, type VideoDownloader, type VideoInfo, type VideoSource, type VideoTrack } from "./types";

const pageHosts = new Set(["www.bilibili.com", "bilibili.com", "m.bilibili.com"]);
const PLAYER_WINDOW_MS = 10_000;
const PLAYER_START_TIMEOUT_MS = 15_000;
const PLAYER = ":is(#bilibili-player, #bofqi, .bpx-player-container)";
const PLAYER_VIDEO = PLAYER + " video";
const PLAY_BUTTON = ':is(.bpx-player-ctrl-play, .bpx-player-state-play, .bilibili-player-video-btn-start, [aria-label="播放"], [title="播放"]):visible';
const episodePath = /^\/bangumi\/play\/ep([1-9]\d*)\/?$/;
const videoPath = /^\/video\/(BV[0-9a-zA-Z]{10})\/?$/;
const loginRequired = () => new VideoError("VIDEO_LOGIN_REQUIRED", "Sign in to Bilibili in the built-in browser.");
const videoNotFound = () => new VideoError("VIDEO_NOT_FOUND", "Video not found.");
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
  if (payload.code === -101) throw loginRequired();
  if (payload.code === -404) throw videoNotFound();
  if (payload.code) throw denied();

  const result = payload.result ?? payload.data;
  const media = result?.video_info ?? result;
  const loggedIn = result?.user_status?.is_login;
  if (isPreview(result)) {
    let message = "The Bilibili player returned only a preview for this video.";
    if (loggedIn === false) message = "Bilibili returned a signed-out preview. Check the login in the built-in browser.";
    throw new VideoError("VIDEO_PREVIEW_ONLY", message);
  }
  if (media?.is_drm || result?.is_drm) throw new VideoError("VIDEO_DRM_PROTECTED", "This video uses DRM.");
  if (rights?.download === 0 || rights?.download === false) {
    let message = "Downloads are disabled for this video.";
    if (loggedIn) message = "Bilibili confirmed the browser is signed in, but downloads are disabled for this video.";
    throw new VideoError("VIDEO_DOWNLOAD_DISABLED", message);
  }
  if (!media) throw missing();
  return media;
}

function readDuration(media: Playback, expectedSeconds?: number): number {
  let seconds = (media.timelength ?? 0) / 1000;
  if (!seconds) seconds = media.dash?.duration ?? 0;
  if (!seconds) seconds = expectedSeconds ?? 0;
  if (!Number.isFinite(seconds) || seconds <= 0) throw missing();
  if (expectedSeconds && seconds < expectedSeconds - 2) throw missing();
  return seconds;
}

/** If audio was advertised but none is usable, try the complete MP4 instead. */
function readDash(media: Playback, duration: number, height: number): RankedPlayback | undefined {
  const dash = media.dash;
  if (!dash) return;
  const video = selectTrack(dash.video, "video");
  if (!video) return;
  const audio = selectTrack(dash.audio, "audio");
  if (dash.audio?.length && !audio) return;

  const source: VideoSource = { type: "dash", video: { url: video.url } };
  if (audio) source.audio = { url: audio.url };
  return { duration, height: video.height || height, source };
}

function readMp4(media: Playback, duration: number, height: number): RankedPlayback {
  if (media.durl?.length !== 1) throw missing();
  const file = media.durl[0];
  if (!file?.url) throw missing();
  if (!media.format?.includes("mp4") && !/\.mp4(\?|$)/i.test(file.url)) throw missing();
  if (file.length && file.length < duration * 1000 - 1000) throw missing();
  const source: VideoSource = { type: "mp4", file: { url: file.url, size: file.size } };
  return { duration, height, source };
}

function parseCandidate(payload: PlayResponse, rights?: Rights, expectedSeconds?: number): RankedPlayback {
  const media = readMedia(payload, rights);
  const duration = readDuration(media, expectedSeconds);
  const height = resolution(media.height, media.quality);
  return readDash(media, duration, height) ?? readMp4(media, duration, height);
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

async function clickPlayButton(page: Page, signal: AbortSignal): Promise<void> {
  const player = page.locator(PLAYER + ":visible").first();
  await player.hover({ timeout: 2_000, signal });
  const button = player.locator(PLAY_BUTTON).first();
  await button.waitFor({ state: "visible", timeout: 2_000, signal });
  // Autoplay may have started while the controls were appearing.
  const paused = await page.evaluate(selector => document.querySelector<HTMLVideoElement>(selector)?.paused, PLAYER_VIDEO);
  if (paused !== false) await button.click({ timeout: 1_000, signal });
}

/** Try autoplay, then the player controls, then the video element. */
async function waitForPlayback(page: Page, signal: AbortSignal): Promise<void> {
  const deadline = Date.now() + PLAYER_START_TIMEOUT_MS;
  const remaining = () => Math.max(1, deadline - Date.now());

  for (const attempt of ["autoplay", "button", "video"]) {
    try {
      if (attempt === "button") await clickPlayButton(page, signal);
      if (attempt === "video") {
        const video = page.locator(PLAYER_VIDEO).first();
        await video.evaluate(requestPlayback, undefined, { timeout: remaining(), signal });
      }

      const timeout = attempt === "video" ? remaining() : Math.min(3_000, remaining());
      const handle = await page.waitForFunction(isPlaying, PLAYER_VIDEO, { polling: 250, timeout, signal });
      await handle.dispose();
      return;
    } catch (error) {
      signal.throwIfAborted();
      if (!isTimeoutError(error)) throw error;
    }
  }
  // Some players return usable media even when no video element appears.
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
    if (response?.status() === 404) throw videoNotFound();
    await waitForPlayback(page, signal);
    await page.waitForTimeout(PLAYER_WINDOW_MS);
  } finally {
    page.off("response", listen);
  }

  // Allow a bounded grace period for bodies whose headers arrived before the cutoff.
  signal.throwIfAborted();
  await raceTimeout(Promise.all(pending), 2_000, signal);
  // Invalid or unfinished responses leave gaps in the original arrival order.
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

interface Selection {
  episode?: string;
  bvid?: string;
  part: number;
}

function readSelection(url: URL): Selection | undefined {
  if (!pageHosts.has(url.hostname)) return;
  const episode = episodePath.exec(url.pathname);
  if (episode) return { episode: episode[1], part: 1 };

  const video = videoPath.exec(url.pathname);
  if (!video) return;
  const part = url.searchParams.get("p") ?? "1";
  if (!/^[1-9]\d*$/.test(part)) return;
  return { bvid: video[1], part: Number(part) };
}

/** The page can omit its own IDs. Network responses may preload other episodes or parts. */
function matchesSelection(candidate: Candidate, selection: Selection, cid?: number): boolean {
  const { payload, query } = candidate;
  const result = payload.result ?? payload.data;
  if (selection.episode) {
    const episode = result?.play_view_business_info?.episode_info?.ep_id ?? query?.get("ep_id");
    if (episode == null && query) return false;
    if (episode != null && String(episode) !== selection.episode) return false;
  }

  const bvid = result?.arc?.bvid ?? query?.get("bvid");
  if (selection.bvid && bvid && bvid !== selection.bvid) return false;
  if (cid) {
    const content = result?.arc?.cid ?? query?.get("cid");
    if (content == null) return !query;
    return String(content) === String(cid);
  }
  if (selection.bvid && query) return bvid === selection.bvid;
  return true;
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
  if (final.username || final.password || final.port) throw missing();
  if (final.protocol !== "http:" && final.protocol !== "https:") throw missing();
  if (!pageHosts.has(final.hostname)) throw missing();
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

/** The embedded player may describe P1 even after a different part was requested. */
function selectResponses(selection: Selection, scripts: string[], received: Candidate[], next?: string | null) {
  const state = embedded<PageState>(scripts, /window\.__INITIAL_STATE__\s*=\s*(\{.*?\})\s*(?:;|$)/s);
  const video = state?.videoData;
  const rights = video?.rights ?? readPageRights(next);
  const part = video?.pages?.[selection.part - 1];
  if (selection.bvid && video?.bvid && video.bvid !== selection.bvid) throw missing();
  if (selection.part > 1 && !part) throw missing();

  const cid = part?.cid ?? state?.cid;
  const samePart = state?.cid ? state.cid === cid : selection.part === 1;
  if (selection.episode || samePart) {
    const initial = initialPlayback(scripts);
    if (initial) received.unshift({ payload: initial });
  }

  const payloads: PlayResponse[] = [];
  for (const item of received) {
    if (matchesSelection(item, selection, cid)) payloads.push(item.payload);
  }
  return { payloads, rights, duration: part?.duration };
}

export class BilibiliDownloader implements VideoDownloader {
  readonly site = "bilibili";

  matches(url: URL): boolean {
    if (url.hostname === "b23.tv") return /^\/[a-zA-Z0-9_-]+\/?$/.test(url.pathname);
    return readSelection(url) !== undefined;
  }

  acceptsMedia(url: URL): boolean {
    if (url.protocol !== "https:" || url.port) return false;
    return url.hostname.endsWith(".bilivideo.com") || url.hostname.endsWith(".bilivideo.cn");
  }

  async resolve(page: Page, raw: URL, signal: AbortSignal): Promise<VideoInfo> {
    const url = await resolveShortLink(raw, signal);
    const selection = readSelection(url);
    if (!selection) throw missing();

    const received = await collectResponses(page, url, signal);
    const final = new URL(page.url());
    if (final.hostname === "passport.bilibili.com") throw loginRequired();
    if (!pageHosts.has(final.hostname)) throw denied();
    if (final.pathname.replace(/\/$/, "") !== url.pathname.replace(/\/$/, "")) throw denied();

    const { title, scripts, next, userAgent } = await page.evaluate(readPlayerPage);
    const selected = selectResponses(selection, scripts, received, next);
    const displayName = selection.part > 1 ? title + " P" + selection.part : title;
    try {
      const media = parsePlayback(selected.payloads, selected.rights, selected.duration);
      return { ...media, title: displayName, referer: final.href, userAgent };
    } catch (error) {
      if (error instanceof VideoError) error.title = displayName;
      throw error;
    }
  }
}
