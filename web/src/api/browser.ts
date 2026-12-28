import type { IncomingMessage, ServerResponse } from "node:http";
import { optionalString, readJsonBody, requireInteger, requireObject, requireString, sendOk } from "../http";
import { readActions } from "../services/browser/browser-actions";
import { browserSessionManager } from "../services/browser/browser-session-manager";
import { validateScreenshotPath } from "../services/browser/screenshot-service";
import { registerApi, type ApiRoute } from "./route";

/** Reject malformed batches before acquiring a session. Live page failures return 200 with progress. */
export class BrowserExecuteApi implements ApiRoute {
  readonly method = "POST";
  readonly path = "/browser/execute";

  async handle(request: IncomingMessage, response: ServerResponse): Promise<void> {
    const body = requireObject(await readJsonBody(request));
    const sessionId = requireInteger(body.sessionId, "sessionId");
    const actions = readActions(body.actions);
    const screenshotPath = actions.at(-1)?.action === "screenshot"
      ? requireString(body.screenshotPath, "screenshotPath")
      : optionalString(body.screenshotPath, "screenshotPath");
    validateScreenshotPath(screenshotPath);
    const session = actions[0].action === "open" ? browserSessionManager.getOrCreate(sessionId) : browserSessionManager.get(sessionId);
    const controller = new AbortController();
    const cancel = (): void => controller.abort();
    response.once("close", cancel);
    response.once("timeout", cancel);
    try {
      const result = await session.execute(actions, screenshotPath, controller.signal);
      if (!controller.signal.aborted) sendOk(response, result);
    } finally {
      response.off("close", cancel);
      response.off("timeout", cancel);
    }
  }
}

export class BrowserCloseApi implements ApiRoute {
  readonly method = "POST";
  readonly path = "/browser/close";

  async handle(request: IncomingMessage, response: ServerResponse): Promise<void> {
    const body = requireObject(await readJsonBody(request));
    const sessionId = requireInteger(body.sessionId, "sessionId");
    await browserSessionManager.close(sessionId);
    sendOk(response, { status: "closed", sessionId });
  }
}

registerApi(new BrowserExecuteApi());
registerApi(new BrowserCloseApi());
