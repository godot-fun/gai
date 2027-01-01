import { createWriteStream } from "node:fs";
import { link, mkdir, mkdtemp, rm } from "node:fs/promises";
import { homedir } from "node:os";
import path from "node:path";
import { Readable } from "node:stream";
import { pipeline } from "node:stream/promises";
import { HttpError, HttpStatus } from "../http";
import { hasErrorCode } from "../utils";
import { VideoError, type VideoDownloader, type VideoInfo, type VideoSource, type VideoTask, type VideoTrack } from "./types";

const reserved = /^(con|prn|aux|nul|com\d|lpt\d)(\.|$)/i;
const MAX_REDIRECTS = 4;

export function validateOutputDir(output?: string): void {
  if (output === undefined) return;
  const missingDrive = process.platform === "win32" && !/^[a-z]:[\\/]/i.test(output);
  const relativePart = output.slice(path.parse(output).root.length);
  const invalidName = /[<>:"|?*\x00-\x1f]/.test(relativePart);
  if (missingDrive || !path.isAbsolute(output) || invalidName) {
    throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_OUTPUT_DIR", "outputDir must be an absolute local directory.");
  }
}

function defaultOutput(title: string): string {
  const safeTitle = title.replace(/[<>:"/\\|?*\x00-\x1f]/g, "_");
  // Count Unicode characters so the limit never splits a surrogate pair.
  const shortened = Array.from(safeTitle).slice(0, 100).join("");
  let name = shortened.trim().replace(/[. ]+$/, "");
  if (!name || reserved.test(name)) name = "video";
  return path.join(homedir(), "Downloads", name);
}

// Some CDNs return an HTML page or an API error with status 200.
function isErrorContent(response: Response): boolean {
  const type = response.headers.get("content-type") || "";
  const mime = type.split(";")[0].trim().toLowerCase();
  if (mime.startsWith("text/")) return true;
  if (!mime.startsWith("application/")) return false;
  // API errors include both application/json and types such as application/problem+json.
  return /[+/](json|xml)\b/.test(mime);
}

// Check every hop before connecting. Signed media links do not need the user's account cookies.
async function openTrack(track: VideoTrack, info: VideoInfo, site: VideoDownloader, signal: AbortSignal) {
  let url = new URL(track.url);
  const headers = { Referer: info.referer, "User-Agent": info.userAgent, "Accept-Encoding": "identity" };
  for (let redirects = 0; redirects <= MAX_REDIRECTS; redirects++) {
    if (url.username || url.password || !site.acceptsMedia(url)) break;
    const response = await fetch(url, { redirect: "manual", signal, headers });
    if (response.status !== 200 || !response.body || isErrorContent(response)) {
      await response.body?.cancel();
      const next = response.headers.get("location");
      if (!next || response.status < 300 || response.status >= 400) break;
      url = new URL(next, url);
      continue;
    }

    const size = Number(response.headers.get("content-length"));
    if (size && track.size && track.size !== size) {
      await response.body.cancel();
      throw new VideoError("VIDEO_VALIDATION_FAILED", "Unexpected media file size.");
    }
    if (size) track.size = size;
    return Readable.from(response.body, { objectMode: false });
  }
  throw new VideoError("VIDEO_DOWNLOAD_FAILED", "Media server did not provide a complete file.");
}

interface TrackFile extends VideoTrack {
  name: string;
}

function sourceFiles(source: VideoSource): TrackFile[] {
  if (source.type === "mp4") return [{ ...source.file, name: "video.mp4" }];
  const files = [{ ...source.video, name: "video.m4s" }];
  if (source.audio) files.push({ ...source.audio, name: "audio.m4s" });
  return files;
}

/** A percentage is meaningful only when all requested track sizes are known. */
function totalSize(files: TrackFile[]): number | undefined {
  let total = 0;
  for (const file of files) {
    if (!file.size || file.size < 0) return undefined;
    total += file.size;
  }
  return total;
}

function updateProgress(task: VideoTask, bytes: number): void {
  task.downloadedBytes = (task.downloadedBytes ?? 0) + bytes;
  if (!task.totalBytes) return;
  const tenths = Math.floor(1000 * task.downloadedBytes / task.totalBytes);
  task.progress = Math.min(99, tenths / 10);
}

async function download(info: VideoInfo, site: VideoDownloader, temp: string, task: VideoTask, signal: AbortSignal): Promise<string[]> {
  const files = sourceFiles(info.source);
  const cancel = new AbortController();
  const transferSignal = AbortSignal.any([signal, cancel.signal]);
  task.downloadedBytes = 0;

  async function downloadTrack(file: TrackFile): Promise<string> {
    const stream = await openTrack(file, info, site, transferSignal);
    task.totalBytes = totalSize(files);

    let received = 0;
    stream.on("data", (chunk: Uint8Array) => {
      received += chunk.length;
      updateProgress(task, chunk.length);
    });
    const output = createWriteStream(path.join(temp, file.name), { flags: "wx" });
    await pipeline(stream, output, { signal: transferSignal });
    if (!received || (file.size && received !== file.size)) {
      throw new VideoError("VIDEO_VALIDATION_FAILED", "Incomplete media file.");
    }
    return file.name;
  }

  const transfers = files.map(downloadTrack);
  try {
    return await Promise.all(transfers);
  } catch (error) {
    // Both tracks must stop writing before the temporary directory is removed.
    cancel.abort();
    await Promise.allSettled(transfers);
    throw error;
  }
}

/** A hard link atomically publishes a downloaded file without replacing a concurrent download. */
async function publish(temp: string, dir: string, filename: string, signal: AbortSignal): Promise<string> {
  const file = path.join(temp, filename);
  const { name, ext } = path.parse(filename);
  let candidate = path.join(dir, filename);
  let suffix = 1;
  while (true) {
    signal.throwIfAborted();
    try {
      await link(file, candidate);
      return candidate;
    } catch (error) {
      if (!hasErrorCode(error, "EEXIST")) throw error;
      candidate = path.join(dir, `${name} (${suffix})${ext}`);
      suffix++;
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
    for (const name of names) saved.push(await publish(temp, dir, name, signal));
    return { videoPath: saved[0], audioPath: saved[1] };
  } catch (error) {
    for (const file of saved) await rm(file, { force: true });
    throw error;
  } finally {
    await rm(temp, { recursive: true, force: true, maxRetries: 3 });
  }
}
