import { randomUUID } from "node:crypto";
import type { Page } from "playwright-core";
import { HttpError, HttpStatus } from "../../http";
import { isTimeoutError, parseHttpUrl, raceTimeout } from "../../utils";
import { browserService } from "../browser/browser-service";
import { BilibiliDownloader } from "./bilibili-downloader";
import { saveVideo, validateOutputDir } from "./video-file";
import { VideoError, type VideoDownloader, type VideoInfo, type VideoTask } from "./video-types";

const MAX_ACTIVE = 2;
const MAX_QUEUED = 32;
const RETENTION_MS = 60 * 60_000;
// Navigation, player startup, the full observation window and pending response bodies.
const PARSE_TIMEOUT_MS = 65_000;

interface VideoBrowser {
  openPage(): Promise<Page>;
  releasePage(page: Page): Promise<void>;
}

interface Job {
  task: VideoTask;
  downloader: VideoDownloader;
  url: URL;
  outputDir?: string;
}

export class VideoService {
  private readonly tasks = new Map<string, VideoTask>();
  private readonly queue: Job[] = [];
  private readonly active = new Set<Promise<void>>();
  private readonly stop = new AbortController();

  constructor(
    private readonly downloaders: VideoDownloader[] = [new BilibiliDownloader()],
    private readonly browser: VideoBrowser = browserService,
  ) {}

  submit(rawUrl: string, outputDir?: string): { taskId: string; status: "pending" } {
    const url = parseHttpUrl(rawUrl);
    if (!url || url.username || url.password || url.port) {
      throw new HttpError(HttpStatus.BAD_REQUEST, "INVALID_URL", "Expected an HTTP(S) video URL without credentials or a custom port.");
    }
    const downloader = this.downloaders.find((candidate) => candidate.matches(url));
    if (!downloader) throw new HttpError(HttpStatus.BAD_REQUEST, "UNSUPPORTED_VIDEO_SITE", "Unsupported video site or URL.");
    validateOutputDir(outputDir);
    if (this.stop.signal.aborted || this.queue.length >= MAX_QUEUED) {
      throw new HttpError(HttpStatus.SERVICE_UNAVAILABLE, "VIDEO_QUEUE_UNAVAILABLE", "Video downloads are currently unavailable.");
    }
    const task: VideoTask = { taskId: randomUUID(), site: downloader.site, status: "pending" };
    this.tasks.set(task.taskId, task);
    this.queue.push({ task, downloader, url, outputDir });
    this.startNext();
    return { taskId: task.taskId, status: "pending" };
  }

  status(taskId: string): VideoTask {
    const task = this.tasks.get(taskId);
    if (!task) throw new HttpError(HttpStatus.NOT_FOUND, "VIDEO_TASK_NOT_FOUND", "Video task not found.");
    return task;
  }

  async close(): Promise<void> {
    this.stop.abort();
    this.queue.length = 0;
    await Promise.all(this.active);
    this.tasks.clear();
  }

  private startNext(): void {
    if (this.active.size >= MAX_ACTIVE || this.stop.signal.aborted) return;
    const job = this.queue.shift();
    if (!job) return;
    const { taskId } = job.task;
    const work = this.run(job).finally(() => {
      this.active.delete(work);
      setTimeout(() => this.tasks.delete(taskId), RETENTION_MS).unref();
      this.startNext();
    });
    this.active.add(work);
  }

  private async resolve(job: Job, page: Page): Promise<VideoInfo> {
    const controller = new AbortController();
    const signal = AbortSignal.any([this.stop.signal, controller.signal]);
    try {
      signal.throwIfAborted();
      const parsing = job.downloader.resolve(page, job.url, signal);
      const info = await raceTimeout(parsing, PARSE_TIMEOUT_MS, signal);
      if (!info) throw new VideoError("VIDEO_PARSE_TIMEOUT", "Video page took too long to load.");
      return info;
    } catch (error) {
      if (isTimeoutError(error)) {
        throw new VideoError("VIDEO_PARSE_TIMEOUT", "Video page took too long to load.");
      }
      throw error;
    } finally {
      controller.abort();
    }
  }

  private async run(job: Job): Promise<void> {
    const { task, downloader, outputDir } = job;
    const signal = this.stop.signal;
    let page: Page | undefined;
    try {
      task.status = "parsing";
      page = await this.browser.openPage();
      const info = await this.resolve(job, page);
      task.title = info.title;
      task.status = "downloading";
      const file = await saveVideo(info, downloader, outputDir, task, signal);
      task.videoPath = file.videoPath;
      task.audioPath = file.audioPath;
      task.duration = file.duration;
      task.progress = 100;
      task.status = "completed";
    } catch (error: unknown) {
      failTask(task, error);
    } finally {
      // Keep playback running until all requested tracks have finished or been cancelled.
      if (page) await this.browser.releasePage(page);
    }
  }
}

/** Raw network errors can contain signed media URLs or private paths. */
function failTask(task: VideoTask, error: unknown): void {
  if (error instanceof VideoError || error instanceof HttpError) {
    if (error instanceof VideoError && error.title) task.title = error.title;
    task.error = { code: error.code, message: error.message };
  } else if (task.status === "parsing") {
    task.error = { code: "VIDEO_PARSE_FAILED", message: "Could not read the video page." };
  } else {
    task.error = { code: "VIDEO_DOWNLOAD_FAILED", message: "Could not save the video." };
  }
  task.status = "failed";
}

export const videoService = new VideoService();
