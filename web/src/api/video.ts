import { HttpStatus, optionalString, readJsonBody, requireObject, requireString, sendJson, sendOk } from "../http";
import { videoService } from "../services/video/video-service";
import { registerApi } from "./route";

registerApi({
  method: "POST",
  path: "/video/download",
  async handle(request, response) {
    const body = requireObject(await readJsonBody(request));
    const task = videoService.submit(requireString(body.url, "url"), optionalString(body.outputDir, "outputDir"));
    sendJson(response, HttpStatus.ACCEPTED, task);
  },
});

registerApi({
  method: "POST",
  path: "/video/download/status",
  async handle(request, response) {
    const body = requireObject(await readJsonBody(request));
    sendOk(response, videoService.status(requireString(body.taskId, "taskId")));
  },
});
