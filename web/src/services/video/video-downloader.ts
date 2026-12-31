import type { Page } from "playwright-core";
import type { VideoInfo } from "./video-types";

export interface VideoDownloader {
  readonly site: string;
  matches(url: URL): boolean;
  resolve(page: Page, url: URL, signal: AbortSignal): Promise<VideoInfo>;
  acceptsMedia(url: URL): boolean;
}
