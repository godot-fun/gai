export interface VideoTrack {
  url: string;
  size?: number;
}

export interface VideoInfo {
  title: string;
  duration: number;
  referer: string;
  userAgent: string;
  source: { type: "mp4"; file: VideoTrack } | { type: "dash"; video: VideoTrack; audio?: VideoTrack };
}

export interface VideoTask {
  taskId: string;
  site: string;
  status: "pending" | "parsing" | "downloading" | "completed" | "failed";
  title?: string;
  downloadedBytes?: number;
  totalBytes?: number;
  progress?: number;
  videoPath?: string;
  audioPath?: string;
  duration?: number;
  error?: { code: string; message: string };
}

/** Only safe, caller-facing messages belong in task status. */
export class VideoError extends Error {
  title?: string;

  constructor(readonly code: string, message: string) {
    super(message);
  }
}
