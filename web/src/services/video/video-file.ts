import { createWriteStream } from "node:fs";
import { link, mkdir, mkdtemp, rm } from "node:fs/promises";
import { homedir } from "node:os";
import path from "node:path";
import { Readable } from "node:stream";
import { pipeline } from "node:stream/promises";
import { HttpError, HttpStatus } from "../../http";
import type { VideoDownloader } from "./video-downloader";
import { VideoError, type VideoInfo, type VideoTask, type VideoTrack } from "./video-types";

const reserved = /^(con|prn|aux|nul|com\d|lpt\d)(\.|$)/i;
const errorContentType = /^(text\/|application\/(?:[\w.-]+\+)?(?:json|xml)\b)/i;

export function validateOutputDir(output?: string): void {
  if (output === undefined) return;
  const local = process.platform !== "win32" || /^[a-z]:[\\/]/i.test(output);
  if (!local || !path.isAbsolute(output) || /[<>:"|?*\x00-\x1f]/.test(output.slice(path.parse(output).root.length))) {
    throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_OUTPUT_DIR", "outputDir must be an absolute local directory.");
  }
}

function defaultOutput(title: string): string {
  const base = Array.from(title.replace(/[<>:"/\\|?*\x00-\x1f]/g, "_")).slice(0, 100).join("").trim().replace(/[. ]+$/, "");
  return path.join(homedir(), "Downloads", (!base || reserved.test(base) ? "video" : base));
}

// Check every hop before connecting. Signed media links do not need the user's account cookies.
async function openTrack(track: VideoTrack, info: VideoInfo, site: VideoDownloader, signal: AbortSignal) {
  let url = new URL(track.url);
  for (let redirects = 0; redirects <= 4; redirects++) {
    if (url.username || url.password || !site.acceptsMedia(url)) break;
    const response = await fetch(url, {
      redirect: "manual", signal,
      headers: { Referer: info.referer, "User-Agent": info.userAgent, "Accept-Encoding": "identity" },
    });
    const type = response.headers.get("content-type") ?? "";
    if (response.status === 200 && response.body && !errorContentType.test(type)) {
      return { body: response.body, length: Number(response.headers.get("content-length")) };
    }
    await response.body?.cancel();
    const next = response.headers.get("location");
    if (!next || response.status < 300 || response.status >= 400) break;
    url = new URL(next, url);
  }
  throw new VideoError("VIDEO_DOWNLOAD_FAILED", "Media server did not provide a complete file.");
}

function sourceFiles(source: VideoInfo["source"]) {
  if (source.type === "mp4") return [{ name: "video.mp4", track: source.file }];
  const files = [{ name: "video.m4s", track: source.video }];
  if (source.audio) files.push({ name: "audio.m4s", track: source.audio });
  return files;
}

async function download(info: VideoInfo, site: VideoDownloader, temp: string, task: VideoTask, signal: AbortSignal): Promise<string[]> {
  const files = sourceFiles(info.source);
  const cancel = new AbortController();
  const combined = AbortSignal.any([signal, cancel.signal]);
  const sizes = files.map(({ track }) => track.size ?? 0);
  task.downloadedBytes = 0;
  const transfers = files.map(async ({ name, track }, i) => {
    const { body, length } = await openTrack(track, info, site, combined);
    if (length && track.size && track.size !== length) throw new VideoError("VIDEO_VALIDATION_FAILED", "Unexpected media file size.");
    sizes[i] = length || sizes[i];
    if (sizes.every((n) => n > 0)) task.totalBytes = sizes.reduce((a, b) => a + b);
    let received = 0;
    const stream = Readable.from(body, { objectMode: false });
    stream.on("data", (chunk: Uint8Array) => {
      received += chunk.length;
      task.downloadedBytes = (task.downloadedBytes ?? 0) + chunk.length;
      if (task.totalBytes) {
        const tenths = Math.floor(1000 * task.downloadedBytes / task.totalBytes);
        task.progress = Math.min(99, tenths / 10);
      }
    });
    const output = createWriteStream(path.join(temp, name), { flags: "wx" });
    await pipeline(stream, output, { signal: combined });
    if (!received || (sizes[i] && received !== sizes[i])) throw new VideoError("VIDEO_VALIDATION_FAILED", "Incomplete media file.");
    return name;
  });
  try {
    return await Promise.all(transfers);
  } catch (error) {
    cancel.abort();
    await Promise.allSettled(transfers);
    throw error;
  }
}

/** A hard link atomically publishes a downloaded file without replacing a concurrent download. */
async function publish(file: string, target: string, signal: AbortSignal): Promise<string> {
  const { dir, name, ext } = path.parse(target);
  for (let n = 0; ; n++) {
    signal.throwIfAborted();
    const candidate = n === 0 ? target : path.join(dir, name + " (" + n + ")" + ext);
    try {
      await link(file, candidate);
      return candidate;
    } catch (error) {
      if ((error as NodeJS.ErrnoException).code !== "EEXIST") throw error;
    }
  }
}

export async function saveVideo(info: VideoInfo, site: VideoDownloader, outputDir: string | undefined, task: VideoTask, signal: AbortSignal) {
  const dir = outputDir ?? defaultOutput(info.title);
  signal.throwIfAborted();
  await mkdir(dir, { recursive: true });
  const temp = await mkdtemp(path.join(dir, ".video-download-"));
  const saved: string[] = [];
  try {
    const names = await download(info, site, temp, task, signal);
    for (const name of names) {
      saved.push(await publish(path.join(temp, name), path.join(dir, name), signal));
    }
    return { videoPath: saved[0], audioPath: saved[1], duration: info.duration };
  } catch (error) {
    await Promise.all(saved.map((file) => rm(file, { force: true })));
    throw error;
  } finally {
    await rm(temp, { recursive: true, force: true, maxRetries: 3 });
  }
}
