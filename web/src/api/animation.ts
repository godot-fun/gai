import type { IncomingMessage, ServerResponse } from "node:http";
import { optionalPositiveNumber, readJsonBody, requireObject, requireString, sendOk } from "../http";
import { animationService } from "../services/animation-service";
import { registerApi } from "./route";

registerApi({
  method: "POST",
  path: "/animation/open",
  async handle(request: IncomingMessage, response: ServerResponse): Promise<void> {
    // Answers after the page has painted its paused first frame: the caller can then place the
    // window and start capturing without the load time landing inside the recording.
    const body = requireObject(await readJsonBody(request));
    sendOk(response, await animationService.open(
      requireString(body.htmlPath, "htmlPath"),
      optionalPositiveNumber(body.duration, "duration"),
    ));
  },
});

registerApi({
  method: "POST",
  path: "/animation/play",
  async handle(_request: IncomingMessage, response: ServerResponse): Promise<void> {
    // Presses Space and answers at once: the page has been open and paused since /animation/open.
    sendOk(response, await animationService.play());
  },
});

registerApi({
  method: "POST",
  path: "/animation/close",
  async handle(_request: IncomingMessage, response: ServerResponse): Promise<void> {
    // Closes the playback tab so the recording leaves nothing on screen behind it.
    await animationService.close();
    sendOk(response, { status: "closed" });
  },
});
