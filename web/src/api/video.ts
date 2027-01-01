import { optionalString, requireString, type JsonObject } from "../http";
import { videoService } from "../services/video/video-service";

export function downloadVideo(body: JsonObject) {
  const url = requireString(body.url, "url");
  const outputDir = optionalString(body.outputDir, "outputDir");
  return videoService.submit(url, outputDir);
}

export function videoStatus(body: JsonObject) {
  return videoService.status(requireString(body.taskId, "taskId"));
}
